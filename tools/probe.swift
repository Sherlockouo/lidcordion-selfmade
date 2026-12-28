import Foundation
import IOKit.hid

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
let matching: [String: Any] = [
    kIOHIDVendorIDKey: 0x05AC,
    kIOHIDPrimaryUsagePageKey: 0x20,
    kIOHIDPrimaryUsageKey: 0x8A
]
IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
_ = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))

func read(_ device: IOHIDDevice) -> Int? {
    var report = [UInt8](repeating: 0, count: 8)
    var length = CFIndex(report.count)
    let status = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 1, &report, &length)
    guard status == kIOReturnSuccess, length >= 3 else { return nil }
    let value = Int(report[1]) | (Int(report[2]) << 8)
    return value <= 200 ? value : nil
}

guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>, !devices.isEmpty else {
    print("NO_SENSOR vendor=0x05AC usagePage=0x20 usage=0x8A")
    exit(2)
}

var found = false
for device in devices {
    guard IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { continue }
    if let angle = read(device) {
        found = true
        print("SENSOR_OK vendor=0x05AC usagePage=0x20 usage=0x8A angle=\(angle)°")
    }
}
if !found { print("SENSOR_FOUND_BUT_READ_FAILED"); exit(3) }
