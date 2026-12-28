struct SongStep {
    let note: String?
    let duration: Double
}

struct Song {
    let title: String
    let steps: [SongStep]
}

enum Songbook {
// Single-line arrangements for the instrument's C4…C5 keyboard. A bare
// letter is a quarter, a suffix counts eighths, c is high C, R is a rest.
// Each tune has its own tempo. Bar lines are only for reading the scores.
private static func score(_ title: String, _ bpm: Double, _ notation: String) -> Song {
    let pitches = [
        "C": "C4", "C#": "Cs4", "D": "D4", "Eb": "Ds4", "E": "E4",
        "F": "F4", "F#": "Fs4", "G": "G4", "Ab": "Gs4", "A": "A4",
        "Bb": "As4", "B": "B4", "c": "C5"
    ]
    let steps = notation.split { $0.isWhitespace || $0 == "|" }.map { token -> SongStep in
        let name = String(token.prefix { !$0.isNumber })
        let count = token.dropFirst(name.count)
        let eighths = count.isEmpty ? 2.0 : Double(count) ?? 0
        precondition((name == "R" || pitches[name] != nil) && eighths > 0, "Invalid score: \(title) \(token)")
        return SongStep(note: pitches[name], duration: eighths * 30 / bpm)
    }
    return Song(title: title, steps: steps)
}

static let songs: [Song] = [
    score("生日快乐", 70, """
        C1.5 C0.5 | D C F | E4 C1.5 C0.5 | D C G | F4 C1.5 C0.5 |
        c A F | E D Bb1.5 Bb0.5 | A F G | F4
        """),
    score("小星星", 100, """
        C C G G | A A G4 | F F E E | D D C4 |
        G G F F | E E D4 | G G F F | E E D4 |
        C C G G | A A G4 | F F E E | D D C4
        """),
    score("欢乐颂", 112, """
        A A Bb c | c Bb A G | F F G A | A3 G1 G4 |
        A A Bb c | c Bb A G | F F G A | G3 F1 F4 |
        G G A F | G A1 Bb1 A F | G A1 Bb1 A1 G1 F | G C C R |
        A A Bb c | c Bb A G | F F G A | G3 F1 F4
        """),
    score("玛丽有只小羊羔", 92, """
        E3 D1 C D | E E E4 | D D D4 | E G G4 |
        E3 D1 C D | E E E E | D D E D | C6 R
        """),
    score("铃儿响叮当", 140, """
        E E E4 | E E E4 | E G C3 D1 | E6 R |
        F F F3 F1 | F E E E1 E1 | E D D E | D4 G4 |
        E E E4 | E E E4 | E G C3 D1 | E6 R |
        F F F3 F1 | F E E E1 E1 | G G F D | C6 R
        """),
    // Two passes of the ground followed by the chord tones and a variation.
    score("D 大调卡农", 94, """
        D4 A4 | B4 F#4 | G4 D4 | G4 A4 |
        D F# A E | B D F# A | G B D F# | G D A C# |
        F# D E A | D B C# F# | B G A D | B G C# A |
        D1 F#1 A1 G1 F#1 D1 F#1 E1 | D1 B1 D1 E1 F#1 A1 F#1 E1 |
        D1 B1 G1 A1 F#1 A1 F#1 D1 | G1 B1 A1 G1 A1 F#1 E1 C#1 | D6 R
        """),
    score("稻香·练习段", 94, """
        C E G A | G E D C | C E G A | c B A G |
        E G A c | B A G E | D E G E | C6 R |
        C E G A | G E D C | C E G A | c B A G |
        E G A c | B A G E | D E C6
        """),
    score("晴天·练习段", 88, """
        G G A B | c B A G | E G A G | E4 R |
        G G A B | c B A G | E G A c | B4 R |
        A A B c | c c B A | G A B G | E6 R |
        G G A B | c B A G | E D C6
        """),
    score("夜曲·练习段", 78, """
        A C5 B A | G E G A | C5 B A G | E4 R |
        A C5 B A | G E G A | C5 B A E | D4 R |
        E G A C5 | B A G E | G A B G | E6 R |
        A C5 B A | G E D C | C6 R
        """),
    score("海阔天空·练习段", 96, """
        E G A G | E D C4 | E G A c | B A G4 |
        E G A G | E D C4 | D E G A | G6 R |
        A A c B | A G E G | A c B A | G4 R |
        E G A G | E D C | D E C6
        """),
    score("平凡之路·练习段", 86, """
        C E G G | A G E D | C E G A | c B A4 |
        G E D C | E G A G | E D C D | E6 R |
        C E G A | c B A G | E G A c | B4 R |
        A G E D | C D E G | C6 R
        """),
    score("小幸运·练习段", 90, """
        G A c B | A G E4 | E G A c | B A G4 |
        G A c B | A G E D | C E G A | G6 R |
        E G A c | B A G E | D E G A | c4 R |
        B A G E | D E C6
        """),
    score("起风了·练习段", 82, """
        A A G E | G A c B | A G E4 | E G A G |
        E D C4 | A A G E | G A c B | A6 R |
        c B A G | E G A c | B A G E | D4 R |
        E G A G | E D C | C6 R
        """),
    score("告白气球·练习段", 104, """
        C E G A | G E D C | E G A c | B A G4 |
        C E G A | G E D C | D E G A | G6 R |
        E G A c | B A G E | D E G A | c4 R |
        B A G E | D E C6
        """),
    score("杨基歌", 154, """
        F F G A | F A G C | F F G A | F4 E4 |
        F F G A | Bb A G F | E C D E | F4 F4 |
        D3 E1 D C | D E F4 | E3 F1 E D | C4 E4 |
        D3 E1 D C | D E F D | C F E G | F6 R
        """),
    score("祝你圣诞快乐", 128, """
        C | F F1 G1 F1 E1 | D D D | G G1 A1 G1 F1 | E C C |
        A A1 Bb1 A1 G1 | F D C1 C1 | D G E | F4 C |
        F F F | E4 E | F E D | C4 C |
        A A1 Bb1 A1 G1 | F D C1 C1 | D G E | F4
        """),
    score("普世欢腾", 104, """
        c4 B3 A1 | G6 F | E4 D4 | C6 G |
        A6 A | B6 B | c6 R |
        c1 c1 B1 A1 G3 G1 | F1 E1 c1 c1 B1 A1 G |
        G1 F1 E E E | E1 E1 F G4 | F1 E1 D D D |
        D1 D1 E F4 | E1 D1 C c4 | A3 G1 F E | D4 C4
        """),
    score("勃拉姆斯摇篮曲", 84, """
        E1 E1 | G3 E1 E | G4 E1 G1 | c B A | A G E1 F1 |
        G E1 F1 G | G4 E1 G1 | c B A | A G E1 E1 |
        c A F | G4 E1 E1 | c A F | G4 E1 G1 |
        c B A | G4 E1 G1 | F D B | C4
        """),
    score("小鸭子", 132, """
        C D E F | G4 G4 | A A A A | G6 R |
        A A A A | G6 R | F F F F | E4 E4 |
        G G G G | C6 R | C D E F | G4 G4 |
        A A A A | G6 R | F F F F | E4 E4 |
        G G G G | C6 R
        """),
    score("康康舞", 152, """
        C D E F | G D G4 | F C F4 | E D E F |
        G A B c | B A G F | E D C D | E4 G4 |
        C D E F | G D G4 | F C F4 | E D E F |
        G A B c | B A G F | E G D G | C6 R
        """)
]
}
