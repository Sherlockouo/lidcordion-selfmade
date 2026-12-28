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
    score("两只老虎", 92, """
        F G A F | F G A F | A Bb c4 | A Bb c4 |
        c1 Bb1 A1 G1 F c | c1 Bb1 A1 G1 F c | F C F4 | F C F4
        """),
    score("粉刷匠", 152, """
        G E G E | G E C4 | D F E D | G6 R |
        G E G E | G E C4 | D F E D | C6 R |
        D D F F | E C G4 | D F E D | G6 R |
        G E G E | G E C4 | D F E D | C6 R
        """),
    score("新年好", 108, """
        F F F | C6 | A A A | F6 | F A c | c4 R | Bb A G | G4 R |
        G A Bb | Bb4 R | A G A | F4 R | F A G | C4 R | E G F | F4 R
        """),
    score("小蜜蜂", 118, """
        G F E4 | D E F D | C6 R |
        E F G E | F G A G | E F G E | F G A G |
        G F E4 | D E F D | C6 R
        """),
    score("伦敦桥", 94, """
        G3 A1 G F | E F G4 | D E F4 | E F G4 |
        G3 A1 G F | E F G4 | D4 G4 | E C4 R
        """),
    score("划小船", 112, """
        C3 C3 C D1 E3 | E D1 E F1 G5 R1 |
        c1 c1 c1 G1 G1 G1 E1 E1 E1 C1 C1 C1 | G F1 E D1 C5 R1 |
        C3 C3 C D1 E3 | E D1 E F1 G5 R1 |
        c1 c1 c1 G1 G1 G1 E1 E1 E1 C1 C1 C1 | G F1 E D1 C6
        """),
    score("哦，苏珊娜", 124, """
        C1 D1 | E G G3 A1 | G E C3 D1 | E E D D | E4 D C1 D1 |
        E G G3 A1 | G E C3 D1 | E E D D | C6 R |
        F4 F4 | A A G4 | E E C D | E4 D C1 D1 |
        E G G3 A1 | G E C3 D1 | E E D D | C6 R
        """),
    score("当圣徒走进来", 132, """
        C E F | G6 R | R C E F | G6 R | R C E F |
        G4 E4 | C4 E4 | D6 R | R E E D |
        C6 C | E4 G4 | G F4 R | R F E F |
        G4 E4 | C4 D4 | C6 R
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
