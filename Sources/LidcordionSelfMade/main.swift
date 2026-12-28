import SwiftUI
import AppKit
import AVFoundation
import IOKit.hid
import Combine

// A small self-contained recreation of the hinge-played accordion idea.
// The HID identifiers are the public-facing values discovered by inspecting
// Apple's sensor registry. The rest of the instrument is intentionally local.

private let noteFrequencies: [String: Double] = [
    "C4": 261.63, "D4": 293.66, "E4": 329.63, "F4": 349.23,
    "G4": 392.00, "A4": 440.00, "B4": 493.88, "C5": 523.25,
    "D5": 587.33, "E5": 659.25,
    "Cs4": 277.18, "Ds4": 311.13, "Fs4": 369.99, "Gs4": 415.30, "As4": 466.16
]

private let melodyKeys: [UInt16: (String, String)] = [
    3: ("C4", "F"), 5: ("D4", "G"), 4: ("E4", "H"), 38: ("F4", "J"),
    40: ("G4", "K"), 37: ("A4", "L"), 41: ("B4", ";"), 39: ("C5", "'")
]

private let sharpKeys: [UInt16: (String, String)] = [
    17: ("Cs4", "T"), 16: ("Ds4", "Y"), 34: ("Fs4", "I"), 31: ("Gs4", "O"), 35: ("As4", "P")
]

private let chordKeys: [UInt16: ([String], String)] = [
    8: (["C4", "E4", "G4"], "F"),
    45: (["D4", "Fs4", "A4"], "Dm"),
    9: (["F4", "A4", "C5"], "C"),
    46: (["A4", "C5", "E4"], "Am"),
    11: (["G4", "B4", "D4"], "G"),
    43: (["E4", "Gs4", "B4"], "Em")
]

private struct OscillatorVoice {
    var frequency: Double
    var phase: Double = 0
    var amplitude: Double = 0
    var held = true
}

private final class BellowsSynth {
    private let engine = AVAudioEngine()
    private lazy var source: AVAudioSourceNode = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList in
        self?.render(audioBufferList, frameCount: frameCount)
        return noErr
    }
    private let lock = NSLock()
    private var voices: [Int: OscillatorVoice] = [:]
    private var pressure = 0.0
    private var renderedPressure = 0.22
    private var renderedSample: Float = 0
    private let sampleRate = 44_100.0

    init() {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.9
        startIfNeeded()
    }

    private func startIfNeeded() {
        guard !engine.isRunning else { return }
        do {
            engine.prepare()
            try engine.start()
        } catch {
            NSLog("Audio engine could not start: %@", error.localizedDescription)
        }
    }

    func setPressure(_ value: Double) {
        lock.lock(); pressure = min(max(value, 0), 1.0); lock.unlock()
    }

    func noteOn(id: Int, frequency: Double) {
        startIfNeeded()
        lock.lock()
        if var existing = voices[id] {
            // Re-triggering a note updates its pitch and restores the attack.
            // This is required for repeated notes in automatic playback.
            existing.frequency = frequency
            existing.held = true
            existing.amplitude = max(existing.amplitude, 0.08)
            voices[id] = existing
        } else {
            voices[id] = OscillatorVoice(frequency: frequency, amplitude: 0.08)
        }
        lock.unlock()
    }

    func noteOff(id: Int) {
        lock.lock()
        voices[id]?.held = false
        lock.unlock()
    }

    func releaseAll() {
        lock.lock()
        for id in voices.keys { voices[id]?.held = false }
        lock.unlock()
    }

    private func render(_ audioBufferList: UnsafeMutablePointer<AudioBufferList>, frameCount: UInt32) {
        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        let count = Int(frameCount)
        lock.lock()
        var localVoices = voices
        let localPressure = pressure
        lock.unlock()

        var samples = [Float](repeating: 0, count: count)
        // A held key remains audible while the lid is still. Movement adds
        // air and raises the level, but zero velocity does not mute the note.
        let targetPressure = max(localPressure, 0.22)
        var smoothPressure = renderedPressure
        for index in 0..<count {
            var mixed = 0.0
            for key in localVoices.keys {
                guard var voice = localVoices[key] else { continue }
                if voice.held {
                    voice.amplitude += (1 - voice.amplitude) * 0.0025
                } else {
                    voice.amplitude *= 0.9992
                }
                let wave = sin(voice.phase * 2 * Double.pi) + 0.22 * sin(voice.phase * 4 * Double.pi)
                mixed += wave * voice.amplitude
                voice.phase += voice.frequency / sampleRate
                if voice.phase >= 1 { voice.phase -= 1 }
                localVoices[key] = voice
            }
            smoothPressure += (targetPressure - smoothPressure) * 0.0008
            let rawSample = Float(tanh(mixed * 0.18) * smoothPressure * 0.68)
            // A short output low-pass catches note/air edges without making
            // the oscillator dull. Attack/release above smooth the voices,
            // this stage smooths the final summed waveform.
            renderedSample += (rawSample - renderedSample) * 0.30
            samples[index] = renderedSample
        }
        lock.lock()
        renderedPressure = smoothPressure
        lock.unlock()
        // Merge the audio-thread state back without replacing control events
        // that arrived while the buffer was rendering. The latest held flag
        // and frequency always win, while phase and envelope come from the
        // rendered buffer. This prevents dropped notes and stuck releases.
        lock.lock()
        var mergedVoices = voices
        for (id, local) in localVoices {
            guard var current = mergedVoices[id] else {
                mergedVoices[id] = local
                continue
            }
            var rendered = local
            rendered.held = current.held
            rendered.frequency = current.frequency
            current = rendered
            mergedVoices[id] = current
        }
        voices = mergedVoices.filter { $0.value.held || $0.value.amplitude > 0.001 }
        lock.unlock()

        for buffer in buffers {
            guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let frames = min(Int(buffer.mDataByteSize) / MemoryLayout<Float>.size, samples.count)
            for index in 0..<frames { data[index] = samples[index] }
        }
    }
}

private final class LidAngleSensor: ObservableObject {
    @Published private(set) var angle: Double = 90
    @Published private(set) var velocity: Double = 0
    @Published private(set) var available = false

    private let manager: IOHIDManager
    private var device: IOHIDDevice?
    private var timer: Timer?
    private var previousAngle = 90.0
    private var previousTime = Date()

    init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let match: [String: Any] = [
            kIOHIDVendorIDKey: 0x05AC,
            kIOHIDPrimaryUsagePageKey: 0x20,
            kIOHIDPrimaryUsageKey: 0x8A
        ]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        _ = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        reconnect()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.poll() }
    }

    deinit {
        timer?.invalidate()
        if let device { IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone)) }
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    func reconnect() {
        guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else { return }
        for candidate in devices {
            if IOHIDDeviceOpen(candidate, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess,
               read(candidate) != nil {
                device = candidate
                available = true
                return
            }
        }
        available = false
    }

    private func read(_ device: IOHIDDevice) -> Double? {
        var report = [UInt8](repeating: 0, count: 8)
        var length = CFIndex(report.count)
        let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 1, &report, &length)
        guard result == kIOReturnSuccess, length >= 3 else { return nil }
        let raw = Int(report[1]) | (Int(report[2]) << 8)
        guard raw <= 200 else { return nil }
        return Double(raw)
    }

    private func poll() {
        guard let device, let next = read(device) else { available = false; return }
        let now = Date(), dt = max(now.timeIntervalSince(previousTime), 1.0 / 120.0)
        let instant = (next - previousAngle) / dt
        angle = next
        velocity = velocity * 0.72 + instant * 0.28
        previousAngle = next
        previousTime = now
    }
}

private final class InstrumentModel: ObservableObject {
    @Published var heldCodes = Set<UInt16>()
    @Published var angle = 90.0
    @Published private(set) var visualAngle = 90.0
    @Published var speed = 0.0
    @Published var pressure = 0.0
    @Published var sensorAvailable = false
    @Published var message = "就绪 · 菜单或数字键 1–6"
    @Published private(set) var toastMessage = ""
    @Published private(set) var toastSubline = ""
    @Published private(set) var toastVisible = false
    @Published private(set) var autoHeldCodes = Set<UInt16>()

    let sensor = LidAngleSensor()
    private let synth = BellowsSynth()
    private var cancellables: Set<AnyCancellable> = []
    private var keyMonitor: Any?
    private var upMonitor: Any?
    private var flagsMonitor: Any?
    private var simulatedAngle = 90.0
    private var simulatedTimer: Timer?
    private var demoDirection = 0.0
    private var toastTimer: Timer?
    private var songTimer: Timer?
    private var songIndex = 0
    private var songSteps: [SongStep] = []
    private var songTitle = ""
    private var songCurrentCode: UInt16?
    private let songVoiceID = 9000

    init() {
        sensorAvailable = sensor.available
        observeSensor()
        installKeyboardCapture()
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in self?.releaseAll() }
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.releaseAll() }
    }

    deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let upMonitor { NSEvent.removeMonitor(upMonitor) }
        if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        simulatedTimer?.invalidate()
        songTimer?.invalidate()
        toastTimer?.invalidate()
    }

    // The hinge angle drives the wide physical bellows silhouette.
    var bellowsWidth: CGFloat { CGFloat(190 + min(max((visualAngle - 35) / 105, 0), 1) * 590) }

    func observeSensor() {
        sensor.$angle.combineLatest(sensor.$velocity).sink { [weak self] angle, velocity in
            guard let self else { return }
            // While an arrow key is held, the short demo override owns the
            // visual and audio state so a recording can show a continuous
            // bellows motion even when the physical lid is still.
            guard self.simulatedTimer == nil else { return }
            self.angle = angle
            // The HID report is quantized to whole degrees. A short one-pole
            // low-pass keeps the visual width stable while retaining a direct
            // 60 Hz response to deliberate lid motion.
            self.visualAngle += (angle - self.visualAngle) * 0.24
            self.speed = velocity
            let targetPressure = min(abs(velocity) / 125, 1)
            // First airflow smoothing stage. The synth applies a second
            // audio-rate pressure filter before samples reach the mixer.
            self.pressure += (targetPressure - self.pressure) * 0.24
            self.sensorAvailable = self.sensor.available
            self.synth.setPressure(self.pressure)
            if self.pressure > 0.05 && self.songTimer == nil {
                self.message = "演奏中 · 气流 \(Int(self.pressure * 100))%"
            }
        }.store(in: &cancellables)
    }

    private func installKeyboardCapture() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            // Leave system shortcuts and text-input combinations to macOS.
            // Shift remains available for the chord-extension gesture.
            let systemModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
            if !event.modifierFlags.intersection(systemModifiers).isEmpty { return event }
            if event.isARepeat { return nil }
            self.handleDown(event.keyCode, flags: event.modifierFlags)
            return nil
        }
        upMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak self] event in
            let systemModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
            if !event.modifierFlags.intersection(systemModifiers).isEmpty { return event }
            self?.handleUp(event.keyCode)
            return nil
        }
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            if event.modifierFlags.contains(.shift) == false { self?.releaseChordExtensions() }
            return event
        }
    }

    private func handleDown(_ code: UInt16, flags: NSEvent.ModifierFlags) {
        if code == 53 { NSApplication.shared.keyWindow?.close(); return }
        if code == 36 {
            sensor.reconnect()
            message = sensor.available ? "传感器已连接" : "未检测到传感器"
            showToast("传感器状态", subline: message)
            return
        }
        if code == 49 { releaseAll(); return }
        if code == 126 { startDemo(direction: 1); return }
        if code == 125 { startDemo(direction: -1); return }
        if let song = [18: 0, 19: 1, 20: 2, 21: 3, 22: 4, 23: 5][code] { startSong(song); return }
        guard !heldCodes.contains(code) else { return }
        heldCodes.insert(code)
        if let (note, keyLabel) = melodyKeys[code] ?? sharpKeys[code] {
            synth.noteOn(id: Int(code), frequency: noteFrequencies[note] ?? 440)
            message = "音符 · \(note)"
            showToast("", subline: keyLabel)
        } else if let (notes, label) = chordKeys[code] {
            for (index, note) in notes.enumerated() { synth.noteOn(id: Int(code) * 10 + index, frequency: noteFrequencies[note] ?? 440) }
            message = "和弦 · \(label)"
            let physicalKey = chordKeyLabel(code)
            showToast("", subline: physicalKey)
            if flags.contains(.shift) { synth.noteOn(id: Int(code) * 10 + 9, frequency: noteFrequencies["C5"] ?? 523) }
        }
    }

    // Mouse controls use the same mapping as the physical keyboard. Keeping
    // this entry point here makes press/release semantics identical for both
    // input devices and keeps heldCodes as the single source of truth.
    func pointerDown(_ code: UInt16) {
        handleDown(code, flags: [])
    }

    private func handleUp(_ code: UInt16) {
        if code == 126 || code == 125 {
            stopDemo()
            return
        }
        guard heldCodes.remove(code) != nil else { return }
        if melodyKeys[code] != nil || sharpKeys[code] != nil { synth.noteOff(id: Int(code)) }
        if let chord = chordKeys[code] {
            for index in chord.0.indices { synth.noteOff(id: Int(code) * 10 + index) }
            synth.noteOff(id: Int(code) * 10 + 9)
        }
    }

    func pointerUp(_ code: UInt16) {
        handleUp(code)
    }

    func isHeld(_ code: UInt16) -> Bool {
        heldCodes.contains(code) || autoHeldCodes.contains(code)
    }

    private func releaseChordExtensions() { }

    func playSongFromMenu(index: Int) {
        startSong(index)
    }

    private func startSong(_ index: Int) {
        guard Songbook.songs.indices.contains(index) else { return }
        stopSong(resetMessage: false)
        songTitle = Songbook.songs[index].title
        songSteps = Songbook.songs[index].steps
        songIndex = 0
        message = "正在播放：\(songTitle)"
        advanceSong()
    }

    private func noteKeyLabel(_ note: String?) -> String {
        guard let note else { return "—" }
        if let pair = melodyKeys.first(where: { $0.value.0 == note }) { return pair.value.1 }
        if let pair = sharpKeys.first(where: { $0.value.0 == note }) { return pair.value.1 }
        return "?"
    }

    private func noteKeyCode(_ note: String?) -> UInt16? {
        guard let note else { return nil }
        if let pair = melodyKeys.first(where: { $0.value.0 == note }) { return pair.key }
        if let pair = sharpKeys.first(where: { $0.value.0 == note }) { return pair.key }
        return nil
    }

    private func chordKeyLabel(_ code: UInt16) -> String {
        [8: "C", 45: "N", 9: "V", 46: "M", 11: "B", 43: ","][code] ?? "?"
    }

    private func nextKeyPreview(after index: Int) -> String {
        let upcoming = songSteps.dropFirst(index + 1).prefix(3).map { noteKeyLabel($0.note) }
        return upcoming.isEmpty ? "结束" : upcoming.joined(separator: "、")
    }

    private func advanceSong() {
        guard songIndex < songSteps.count else {
            stopSong(resetMessage: true)
            return
        }
        if let currentCode = songCurrentCode {
            synth.noteOff(id: songVoiceID)
            autoHeldCodes.remove(currentCode)
            songCurrentCode = nil
        }
        let step = songSteps[songIndex]
        let stepNumber = songIndex + 1
        let progress = "第 \(stepNumber) 步"
        if let note = step.note {
            synth.noteOn(id: songVoiceID, frequency: noteFrequencies[note] ?? 440)
            songCurrentCode = noteKeyCode(note)
            if let currentCode = songCurrentCode { autoHeldCodes.insert(currentCode) }
            let key = noteKeyLabel(note)
            message = "正在播放：\(songTitle) · \(progress)"
            showPlaybackOverlay(title: "正在播放", subline: key)
        } else {
            message = "正在播放：\(songTitle) · \(progress)"
            showPlaybackOverlay(title: "正在播放", subline: "—")
        }
        songIndex += 1
        let duration = max(step.duration, 0.08)
        songTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.advanceSong()
        }
    }

    private func stopSong(resetMessage: Bool) {
        songTimer?.invalidate()
        songTimer = nil
        synth.noteOff(id: songVoiceID)
        if let currentCode = songCurrentCode { autoHeldCodes.remove(currentCode) }
        songCurrentCode = nil
        songSteps.removeAll()
        songIndex = 0
        if resetMessage {
            message = "就绪 · 菜单或数字键 1–6"
            toastVisible = false
        }
    }

    func releaseAll() {
        heldCodes.removeAll()
        stopDemo()
        stopSong(resetMessage: false)
        synth.releaseAll()
        message = "就绪 · 菜单或数字键 1–6"
        toastTimer?.invalidate()
        toastVisible = false
        toastSubline = ""
        autoHeldCodes.removeAll()
    }

    private func startDemo(direction: Double) {
        demoDirection = direction
        guard simulatedTimer == nil else { return }
        message = "演示 · 按住 ↑/↓ 模拟开合"
        showToast("演示模式", subline: "按住 ↑/↓ 模拟开合")
        simulatedTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.advanceDemo()
        }
    }

    private func stopDemo() {
        simulatedTimer?.invalidate()
        simulatedTimer = nil
        demoDirection = 0
    }

    private func advanceDemo() {
        let previous = simulatedAngle
        simulatedAngle = min(max(simulatedAngle + demoDirection * 1.4, 25), 150)
        angle = simulatedAngle
        visualAngle += (simulatedAngle - visualAngle) * 0.24
        let instant = (simulatedAngle - previous) * 60
        speed = speed * 0.72 + instant * 0.28
        let targetPressure = min(abs(speed) / 125, 1)
        pressure += (targetPressure - pressure) * 0.24
        synth.setPressure(pressure)
        if songTimer == nil {
            message = "演示 · 气流 \(Int(pressure * 100))%"
        }
    }

    private func showToast(_ text: String, subline: String = "") {
        toastTimer?.invalidate()
        toastMessage = text
        toastSubline = subline
        toastVisible = true
        toastTimer = Timer.scheduledTimer(withTimeInterval: 1.45, repeats: false) { [weak self] _ in
            self?.toastVisible = false
        }
    }

    private func showPlaybackOverlay(title: String, subline: String) {
        toastTimer?.invalidate()
        toastMessage = title
        toastSubline = subline
        toastVisible = true
    }
}

private final class KeyboardCaptureView: NSView {
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { true }
}

private struct KeyboardSink: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = KeyboardCaptureView(frame: .zero)
        view.wantsLayer = true
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.makeFirstResponder(view)
        }
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) { }
}

private struct BoardView: View {
    @ObservedObject var model: InstrumentModel

    var body: some View {
        GeometryReader { proxy in
            // Keep the 1512×982 artwork inside the actual content area. The
            // previous fixed-size child could be centered against a larger
            // layout proposal and hide the top overlay behind a title bar on
            // smaller resizable windows.
            let content = proxy.size
            // Reserve a real band above the board for the key prompt. The
            // accordion starts below that band instead of sitting behind the
            // prompt when the window is resized.
            let reservedTop = min(164, max(150, content.height * 0.19))
            let boardHeight = max(240, content.height - reservedTop)
            let scale = min(content.width / 1512, boardHeight / 982)
            let canvasSize = CGSize(width: 1512 * scale, height: 982 * scale)
            let toastWidth = min(540, max(320, content.width - 48))
            let toastScale = min(1, toastWidth / 576)
            // Keep the prompt close to the content edge without touching the
            // title bar when the window is short.
            let toastTop = max(22, min(30, content.height * 0.03))
            ZStack(alignment: .top) {
                Color(hex: 0xf2c600)
                VStack(spacing: 0) {
                    Color.clear.frame(height: reservedTop)
                    AccordionArtwork(model: model)
                        .frame(width: 1512, height: 982)
                        .scaleEffect(scale)
                        .frame(width: canvasSize.width, height: canvasSize.height)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                // Keep the prompt as a fixed overlay so its visibility state
                // cannot re-propose the board's layout or make it disappear.
                OverlayToast(model: model)
                    .frame(width: 576, height: 112)
                    .scaleEffect(toastScale, anchor: .top)
                    .padding(.top, toastTop)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .background(Color(hex: 0xf2c600))
    }
}

private struct OverlayToast: View {
    @ObservedObject var model: InstrumentModel

    var body: some View {
        VStack(spacing: 6) {
            if model.toastVisible {
                if !model.toastMessage.isEmpty {
                    Text(model.toastMessage)
                        .font(.system(size: 15, weight: .black, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(Color(hex: 0x2c211d))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                if !model.toastSubline.isEmpty {
                    Text(model.toastSubline)
                        .font(.system(size: 25, weight: .black, design: .rounded))
                        .foregroundStyle(Color(hex: 0x1b1918))
                        .lineLimit(1)
                        .minimumScaleFactor(0.58)
                        .truncationMode(.tail)
                }
            }
        }
        .frame(width: 540, height: 112)
        .padding(.horizontal, 18)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color(hex: 0xfffdf6)))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0x1b1918), lineWidth: 4))
        .shadow(color: Color.black.opacity(0.14), radius: 8, y: 3)
        .opacity(model.toastVisible ? 1 : 0)
        .scaleEffect(model.toastVisible ? 1 : 0.96)
        .animation(.easeOut(duration: 0.16), value: model.toastVisible)
        .allowsHitTesting(false)
    }
}

private struct AccordionArtwork: View {
    @ObservedObject var model: InstrumentModel

    var body: some View {
        let panelOffset = (model.bellowsWidth - 190) / 2
        let leftBase: CGFloat = -246
        let rightBase: CGFloat = 275
        ZStack {
            Color(hex: 0xf2c600)
            // Keep the two rigid plates tied to the same hinge layout state.
            // Only the bellows width changes. This avoids HStack re-centering
            // each plate on a different frame while the sensor is moving.
            ZStack {
                LeftHandPanel(model: model)
                    .offset(x: leftBase - panelOffset)
                BellowsArtwork(model: model)
                RightHandPanel(model: model)
                    .offset(x: rightBase + panelOffset)
            }
            .frame(height: 760)
            .shadow(color: Color.black.opacity(0.14), radius: 9, y: 9)
        }
    }
}

private struct LeftHandPanel: View {
    @ObservedObject var model: InstrumentModel

    private let chords: [(String, String, UInt16)] = [("C", "F", 8), ("N", "Dm", 45), ("V", "C", 9), ("M", "Am", 46), ("B", "G", 11), (",", "Em", 43)]

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22)
                .fill(Color(hex: 0xeeeCE1))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(hex: 0x1b1918), lineWidth: 8))
            VStack(spacing: 18) {
                LCDView(model: model)
                    .frame(height: 134)
                LazyVGrid(columns: [GridItem(.fixed(104)), GridItem(.fixed(104))], spacing: 12) {
                    ForEach(Array(chords.enumerated()), id: \.offset) { _, chord in
                        ChordButton(model: model, code: chord.2, label: chord.0, detail: chord.1, active: active(chord.2))
                    }
                }
                Spacer(minLength: 8)
                HStack(spacing: 10) {
                    RegisterButton(label: "B", active: false)
                    RegisterButton(label: "M", active: false)
                }
                HStack(spacing: 10) {
                    RegisterButton(label: "L", active: false)
                    RegisterButton(label: "H", active: false)
                }
            }
            .padding(25)
        }
        .frame(width: 302, height: 760)
    }

    private func active(_ code: UInt16) -> Bool { model.isHeld(code) }
}

private struct LCDView: View {
    @ObservedObject var model: InstrumentModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("LIDCORDION")
                    .font(.system(size: 14, weight: .black, design: .monospaced))
                    .tracking(1)
                Spacer()
                Text(model.sensorAvailable ? "●" : "○")
                    .font(.system(size: 14, weight: .black, design: .monospaced))
            }
            .frame(height: 20, alignment: .leading)
            Text(model.message)
                .font(.system(size: 17, weight: .black, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, minHeight: 23, maxHeight: 23, alignment: .leading)
            HStack {
                Text("机盖 \(Int(model.angle))°")
                Spacer()
                Text("气流 \(Int(model.pressure * 100))%")
            }
            .font(.system(size: 12, weight: .bold, design: .monospaced))
        }
        .foregroundStyle(Color(hex: 0x173b2c))
        .padding(15)
        .background(Color(hex: 0x87a863))
        .overlay(Rectangle().stroke(Color(hex: 0x173b2c), lineWidth: 5))
        .frame(height: 134, alignment: .topLeading)
        .clipped()
    }
}

private struct ChordButton: View {
    @ObservedObject var model: InstrumentModel
    let code: UInt16
    let label: String
    let detail: String
    let active: Bool

    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 28, weight: .black, design: .rounded))
            Text(detail)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .opacity(0.78)
        }
        .foregroundStyle(Color.white)
        .frame(width: 104, height: 104)
        .background(Circle().fill(active ? Color(hex: 0xe84b2d) : Color(hex: 0x1b1918)))
        .overlay(Circle().stroke(Color(hex: 0x1b1918), lineWidth: 4))
        .scaleEffect(active ? 0.94 : 1)
        .animation(.easeOut(duration: 0.08), value: active)
        .contentShape(Circle())
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in model.pointerDown(code) }
            .onEnded { _ in model.pointerUp(code) })
    }
}

private struct RegisterButton: View {
    let label: String
    let active: Bool

    var body: some View {
        Text(label)
            .font(.system(size: 19, weight: .black, design: .rounded))
            .foregroundStyle(Color.white)
            .frame(width: 58, height: 58)
            .background(Circle().fill(active ? Color(hex: 0xe84b2d) : Color(hex: 0x1b1918)))
            .overlay(Circle().stroke(Color(hex: 0x1b1918), lineWidth: 3))
    }
}

private struct RightHandPanel: View {
    @ObservedObject var model: InstrumentModel
    private let whiteKeys: [(String, UInt16, Color)] = [
        ("F", 3, Color(hex: 0xe1523a)), ("G", 5, Color(hex: 0xeba33b)),
        ("H", 4, Color(hex: 0x57a56a)), ("J", 38, Color(hex: 0x4b91ba)),
        ("K", 40, Color(hex: 0xe1523a)), ("L", 37, Color(hex: 0xeba33b)),
        (";", 41, Color(hex: 0x57a56a)), ("'", 39, Color(hex: 0x4b91ba))
    ]
    private let blackKeys: [(String, UInt16)] = [("T",17), ("Y",16), ("I",34), ("O",31), ("P",35)]

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 22)
                .fill(Color(hex: 0xeeeCE1))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(hex: 0x1b1918), lineWidth: 8))
            ZStack(alignment: .topLeading) {
                VStack(spacing: 4) {
                    ForEach(Array(whiteKeys.enumerated()), id: \.offset) { _, key in
                        TrebleWhiteKey(model: model, code: key.1, label: key.0, active: model.isHeld(key.1), accent: key.2)
                    }
                }
                .padding(.leading, 126)
                .padding(.top, 28)
                VStack(spacing: 23) {
                    ForEach(0..<7, id: \.self) { index in
                        Circle()
                            .fill(index.isMultiple(of: 2) ? Color(hex: 0x1b1918) : Color(hex: 0xc7c3b7))
                            .frame(width: 22, height: 22)
                            .overlay(Circle().stroke(Color(hex: 0x1b1918), lineWidth: 3))
                    }
                }
                .padding(.leading, 27)
                .padding(.top, 41)
                VStack(spacing: 0) {
                    ForEach(Array(blackKeys.enumerated()), id: \.offset) { index, key in
                            TrebleBlackKey(model: model, code: key.1, label: key.0, active: model.isHeld(key.1))
                            .offset(y: CGFloat(index) * 73 + 35)
                    }
                }
                .padding(.leading, 105)
                .padding(.top, 24)
            }
        }
        .frame(width: 360, height: 760)
    }
}

private struct TrebleWhiteKey: View {
    @ObservedObject var model: InstrumentModel
    let code: UInt16
    let label: String
    let active: Bool
    let accent: Color

    var body: some View {
        HStack(spacing: 12) {
            Spacer(minLength: 0)
            Text(label)
                .font(.system(size: 22, weight: .black, design: .rounded))
                .frame(width: 38)
            Circle().fill(accent).frame(width: 14, height: 14)
        }
        .padding(.horizontal, 15)
        .frame(width: 202, height: 70)
        .foregroundStyle(Color(hex: 0x1b1918))
        .background(RoundedRectangle(cornerRadius: 7).fill(active ? Color(hex: 0xffa44c) : Color(hex: 0xf4e8c5)))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(hex: 0x1b1918), lineWidth: 4))
        .scaleEffect(active ? 0.95 : 1, anchor: .leading)
        .animation(.easeOut(duration: 0.08), value: active)
        .contentShape(RoundedRectangle(cornerRadius: 7))
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in model.pointerDown(code) }
            .onEnded { _ in model.pointerUp(code) })
    }
}

private struct TrebleBlackKey: View {
    @ObservedObject var model: InstrumentModel
    let code: UInt16
    let label: String
    let active: Bool

    var body: some View {
        Text(label)
            .font(.system(size: 16, weight: .black, design: .rounded))
            .foregroundStyle(Color.white)
            .frame(width: 118, height: 42)
            .background(RoundedRectangle(cornerRadius: 6).fill(active ? Color(hex: 0xe1523a) : Color(hex: 0x2c211d)))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(hex: 0x160f0d), lineWidth: 4))
            .scaleEffect(active ? 0.94 : 1, anchor: .leading)
            .animation(.easeOut(duration: 0.08), value: active)
        .contentShape(RoundedRectangle(cornerRadius: 6))
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in model.pointerDown(code) }
            .onEnded { _ in model.pointerUp(code) })
    }
}

private struct BellowsArtwork: View {
    @ObservedObject var model: InstrumentModel

    var body: some View {
        let width = model.bellowsWidth
        ZStack {
            BellowsEndCap(left: true)
                .frame(width: 30, height: 760)
                .offset(x: -width / 2 + 15)
            HStack(spacing: -1) {
                ForEach(0..<13, id: \.self) { index in
                    BellowsFold(index: index)
                        .frame(width: max((width - 56) / 13, 18), height: 760)
                }
            }
            .frame(width: width - 56, height: 760)
            BellowsEndCap(left: false)
                .frame(width: 30, height: 760)
                .offset(x: width / 2 - 15)
        }
        .frame(width: width, height: 760)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

private struct BellowsFold: View {
    let index: Int

    var body: some View {
        ZStack {
            Rectangle().fill(index.isMultiple(of: 2) ? Color(hex: 0xd94033) : Color(hex: 0xa9272d))
            Rectangle()
                .fill(Color(hex: 0xff8a51).opacity(index.isMultiple(of: 2) ? 0.7 : 0.22))
                .frame(width: 4)
                .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle()
                .fill(Color(hex: 0x651b27).opacity(0.58))
                .frame(width: 4)
                .frame(maxWidth: .infinity, alignment: .trailing)
            VStack {
                ZigzagBand(color: Color(hex: 0xf4dfae))
                    .frame(height: 26)
                Spacer()
                ZigzagBand(color: Color(hex: 0xd8c496))
                    .frame(height: 26)
            }
        }
    }
}

private struct ZigzagBand: View {
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                let step = max(proxy.size.width / 2, 2)
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: step, y: proxy.size.height * 0.52))
                path.addLine(to: CGPoint(x: step * 2, y: 0))
                path.addLine(to: CGPoint(x: step * 2, y: proxy.size.height))
                path.addLine(to: CGPoint(x: step, y: proxy.size.height * 0.48))
                path.addLine(to: CGPoint(x: 0, y: proxy.size.height))
                path.closeSubpath()
            }
            .fill(color)
        }
    }
}

private struct BellowsEndCap: View {
    let left: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x1b1918))
            Rectangle()
                .fill(Color(hex: 0x1b1918))
                .frame(width: 6)
                .frame(maxWidth: .infinity, alignment: left ? .leading : .trailing)
        }
    }
}

private struct ContentView: View {
    @ObservedObject var model: InstrumentModel

    var body: some View {
        BoardView(model: model)
    }
}

private extension Color {
    init(hex: UInt32) { self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255) }
}

private final class InteractiveWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var keyboardCapture: KeyboardCaptureView?
    private let model = InstrumentModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let appMenu = NSMenu(title: "Lidcordion Self-Made")
        appMenu.addItem(withTitle: "关于 Lidcordion Self-Made", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 Lidcordion Self-Made", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let appMenuItem = NSMenuItem(title: "Lidcordion Self-Made", action: nil, keyEquivalent: "")
        appMenuItem.submenu = appMenu

        let songsMenu = NSMenu(title: "曲目")
        for (index, song) in Songbook.songs.enumerated() {
            let item = NSMenuItem(title: "\(index + 1). \(song.title)", action: #selector(playSongFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            songsMenu.addItem(item)
        }
        let autoPlayItem = NSMenuItem(title: "自动播放", action: nil, keyEquivalent: "")
        autoPlayItem.submenu = songsMenu
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let windowMenuItem = NSMenuItem(title: "窗口", action: nil, keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        let mainMenu = NSMenu()
        mainMenu.addItem(appMenuItem)
        mainMenu.addItem(autoPlayItem)
        mainMenu.addItem(windowMenuItem)
        NSApp.mainMenu = mainMenu

        let content = ContentView(model: model)
        let hosting = NSHostingView(rootView: content)
        let capture = KeyboardCaptureView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
        capture.alphaValue = 0.01
        hosting.addSubview(capture)
        keyboardCapture = capture
        // On multi-display setups NSScreen.main can point at a virtual display
        // with a negative origin. Prefer the primary visible display so the
        // recording window is always created on the screen the user sees.
        let targetScreen = NSScreen.screens.first(where: { $0.frame.origin == .zero })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1512, height: 982)
        // Start close to the artwork aspect ratio so the top card and both
        // side panels remain visible. Leave a margin for the desktop and
        // title bar, while still allowing the user to resize the window.
        let artworkAspect = 1512.0 / 982.0
        let maximumWidth = min(1420.0, visibleFrame.width - 72.0)
        let maximumHeight = min(900.0, visibleFrame.height - 72.0)
        var width = maximumWidth
        var height = min(maximumHeight, width / artworkAspect)
        if height < maximumHeight {
            width = min(maximumWidth, maximumHeight * artworkAspect)
            height = width / artworkAspect
        }
        let minimumWidth = min(960.0, maximumWidth)
        let minimumHeight = min(624.0, maximumHeight)
        if width < minimumWidth || height < minimumHeight {
            width = minimumWidth
            height = min(maximumHeight, max(minimumHeight, width / artworkAspect))
        }
        let windowFrame = NSRect(
            x: visibleFrame.midX - width / 2,
            y: visibleFrame.midY - height / 2,
            width: width,
            height: height
        )
        let window = InteractiveWindow(contentRect: windowFrame, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Lidcordion Self-Made"
        window.titleVisibility = .visible
        window.titlebarAppearsTransparent = false
        window.minSize = NSSize(width: minimumWidth, height: minimumHeight)
        window.contentView = hosting
        window.isOpaque = true
        window.backgroundColor = NSColor(calibratedRed: 0.949, green: 0.776, blue: 0.0, alpha: 1)
        window.hasShadow = true
        window.level = .normal
        window.ignoresMouseEvents = false
        window.acceptsMouseMovedEvents = true
        window.collectionBehavior = [.fullScreenAuxiliary]
        window.setFrame(windowFrame, display: true)
        self.window = window
        DispatchQueue.main.async {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(capture)
        }
    }

    @objc private func playSongFromMenu(_ sender: NSMenuItem) { model.playSongFromMenu(index: sender.tag) }

    func applicationDidBecomeActive(_ notification: Notification) {
        // AppKit keeps a normal window's key status. Do not steal focus back
        // from another application after the user switches away.
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let window, let keyboardCapture else { return true }
        if flag { return true }
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(keyboardCapture)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

private let application = NSApplication.shared
application.setActivationPolicy(.regular)
private let delegate = AppDelegate()
application.delegate = delegate
withExtendedLifetime(delegate) { application.run() }
