import Foundation
import SwiftUI

// MARK: - Strudel Song Studio Domain Models

enum StudioInstrument: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case lead = 0
    case piano = 1
    case bass = 2
    case pad = 3
    case drums = 4

    var id: Int { rawValue }

    var shortName: String {
        switch self {
        case .lead: return "主奏"
        case .piano: return "电钢"
        case .bass: return "贝斯"
        case .pad: return "弦乐"
        case .drums: return "鼓组"
        }
    }

    var fullName: String {
        switch self {
        case .lead: return "主奏合成器"
        case .piano: return "电钢和弦"
        case .bass: return "深沉贝斯"
        case .pad: return "氛围弦乐"
        case .drums: return "打击鼓组"
        }
    }

    var codeName: String {
        switch self {
        case .lead: return "lead"
        case .piano: return "epiano"
        case .bass: return "bass"
        case .pad: return "pad"
        case .drums: return "drums"
        }
    }

    var iconName: String {
        switch self {
        case .lead: return "waveform.path"
        case .piano: return "pianokeys"
        case .bass: return "tuningfork"
        case .pad: return "wind"
        case .drums: return "circle.hexagongrid"
        }
    }

    var isMelodic: Bool {
        self != .drums
    }

    var rowCount: Int {
        isMelodic ? 8 : StudioDrumVoice.allCases.count
    }

    /// Semitone shift relative to Lead's base register (octave 4).
    var registerSemitoneOffset: Int {
        switch self {
        case .lead: return 0
        case .piano: return -12
        case .bass: return -24
        case .pad: return -12
        case .drums: return 0
        }
    }

    /// Distinct, harmonious per-voice studio instrument colors (WCAG-calibrated for 柔白 & 墨夜)
    /// so musical note data NEVER visually collides with the sole `#2B4ACB` primary transport CTA.
    func accentColor(in palette: EditorialPalette) -> Color {
        switch self {
        case .lead:
            // Slate-indigo (#3E5C9A Light / #7E9EE0 Dark)
            return palette.isDark
                ? Color(red: 0x7E / 255.0, green: 0x9E / 255.0, blue: 0xE0 / 255.0)
                : Color(red: 0x3E / 255.0, green: 0x5C / 255.0, blue: 0x9A / 255.0)
        case .piano:
            // Deep teal (#1F6A73 Light / #66B8C2 Dark)
            return palette.isDark
                ? Color(red: 0x66 / 255.0, green: 0xB8 / 255.0, blue: 0xC2 / 255.0)
                : Color(red: 0x1F / 255.0, green: 0x6A / 255.0, blue: 0x73 / 255.0)
        case .bass:
            // Warm ochre (#8E6334 Light / #D4A46A Dark)
            return palette.isDark
                ? Color(red: 0xD4 / 255.0, green: 0xA4 / 255.0, blue: 0x6A / 255.0)
                : Color(red: 0x8E / 255.0, green: 0x63 / 255.0, blue: 0x34 / 255.0)
        case .pad:
            // Muted plum (#6A4B8A Light / #B292D6 Dark)
            return palette.isDark
                ? Color(red: 0xB2 / 255.0, green: 0x92 / 255.0, blue: 0xD6 / 255.0)
                : Color(red: 0x6A / 255.0, green: 0x4B / 255.0, blue: 0x8A / 255.0)
        case .drums:
            // Terracotta (#B04A3A Light / #E07A68 Dark)
            return palette.isDark
                ? Color(red: 0xE0 / 255.0, green: 0x7A / 255.0, blue: 0x68 / 255.0)
                : Color(red: 0xB0 / 255.0, green: 0x4A / 255.0, blue: 0x3A / 255.0)
        }
    }
}

enum StudioDrumVoice: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case kick = 0
    case snare = 1
    case hat = 2
    case rim = 3
    case clap = 4

    var id: Int { rawValue }

    var codeLabel: String {
        switch self {
        case .kick: return "bd"
        case .snare: return "sn"
        case .hat: return "hh"
        case .rim: return "rm"
        case .clap: return "cp"
        }
    }

    var chineseName: String {
        switch self {
        case .kick: return "底鼓"
        case .snare: return "军鼓"
        case .hat: return "踩镲"
        case .rim: return "木鱼"
        case .clap: return "拍手"
        }
    }

    var rowLabel: String {
        "\(codeLabel) \(chineseName)"
    }
}

enum StudioMusicalScale: String, CaseIterable, Identifiable, Hashable, Sendable {
    case dMinorPentatonic = "dMinPent"
    case cMajor = "cMaj"
    case aNaturalMinor = "aMin"
    case dDorian = "dDor"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .dMinorPentatonic: return "D 小调五声"
        case .cMajor: return "C 大调"
        case .aNaturalMinor: return "A 自然小调"
        case .dDorian: return "D 多利亚"
        }
    }

    var shortCode: String {
        switch self {
        case .dMinorPentatonic: return "D:minorPent"
        case .cMajor: return "C:major"
        case .aNaturalMinor: return "A:minor"
        case .dDorian: return "D:dorian"
        }
    }

    /// Lead register root MIDI note (D4=62, C4=60, A4=69).
    var leadRootMidi: Int {
        switch self {
        case .dMinorPentatonic: return 62
        case .cMajor: return 60
        case .aNaturalMinor: return 69
        case .dDorian: return 62
        }
    }

    /// 8 ascending scale-degree semitone offsets (degree 0 = lowest, degree 7 = highest).
    var semitoneIntervals: [Int] {
        switch self {
        case .dMinorPentatonic:
            return [0, 3, 5, 7, 10, 12, 15, 19] // D4, F4, G4, A4, C5, D5, F5, A5
        case .cMajor:
            return [0, 2, 4, 5, 7, 9, 11, 12]   // C4, D4, E4, F4, G4, A4, B4, C5
        case .aNaturalMinor:
            return [0, 2, 3, 5, 7, 8, 10, 12]   // A4, B4, C5, D5, E5, F5, G5, A5
        case .dDorian:
            return [0, 2, 3, 5, 7, 9, 10, 12]   // D4, E4, F4, G4, A4, B4, C5, D5
        }
    }

    func midiNote(forDegree degree: Int, instrument: StudioInstrument, transposeSemitones: Int = 0) -> Int {
        let clamped = min(max(degree, 0), semitoneIntervals.count - 1)
        return leadRootMidi + semitoneIntervals[clamped] + instrument.registerSemitoneOffset + transposeSemitones
    }

    static func frequency(forMidi midi: Int) -> Double {
        440.0 * pow(2.0, Double(midi - 69) / 12.0)
    }

    static func noteName(forMidi midi: Int, lowercase: Bool = false) -> String {
        let names = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
        let pc = ((midi % 12) + 12) % 12
        let octave = (midi / 12) - 1
        let raw = "\(names[pc])\(octave)"
        return lowercase ? raw.lowercased() : raw
    }

    func displayLabel(forDegree degree: Int, instrument: StudioInstrument, transposeSemitones: Int = 0) -> String {
        let midi = midiNote(forDegree: degree, instrument: instrument, transposeSemitones: transposeSemitones)
        return Self.noteName(forMidi: midi, lowercase: false)
    }

    func strudelNote(forDegree degree: Int, instrument: StudioInstrument, transposeSemitones: Int = 0) -> String {
        let midi = midiNote(forDegree: degree, instrument: instrument, transposeSemitones: transposeSemitones)
        return Self.noteName(forMidi: midi, lowercase: true)
    }
}

enum StudioSongTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
    case swing
    case every2Rev
    case transposePlus2
    case arp
    case halfTime

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .swing: return "swing"
        case .every2Rev: return "every 2 rev"
        case .transposePlus2: return "transpose (+2)"
        case .arp: return "arp"
        case .halfTime: return "halfTime"
        }
    }

    var chineseCaption: String {
        switch self {
        case .swing: return "摇摆律动"
        case .every2Rev: return "偶节镜像"
        case .transposePlus2: return "全曲升调"
        case .arp: return "和弦琶音化"
        case .halfTime: return "半速氛围"
        }
    }
}

enum StudioDraftSlot: String, CaseIterable, Identifiable, Hashable, Sendable {
    case slot1 = "slot_1"
    case slot2 = "slot_2"
    case slot3 = "slot_3"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slot1: return "曲目 1"
        case .slot2: return "曲目 2"
        case .slot3: return "曲目 3"
        }
    }
}

enum StrudelStudioLoopMode: String, CaseIterable, Identifiable, Hashable {
    case fullSong
    case singleBar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fullSong: return "整曲循环"
        case .singleBar: return "单节精修"
        }
    }
}

/// Pure 16-step polyphonic track pattern.
/// Melodic tracks store active pitch degrees (`0..<8`); drums store `StudioDrumVoice.rawValue` (`0..<5`).
struct StudioTrackPattern: Equatable, Sendable, Codable {
    var steps: [Set<Int>]

    init(steps: [Set<Int>] = Array(repeating: [], count: 16)) {
        if steps.count == 16 {
            self.steps = steps
        } else {
            var normalized = Array(repeating: Set<Int>(), count: 16)
            for idx in 0..<min(16, steps.count) {
                normalized[idx] = steps[idx]
            }
            self.steps = normalized
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let decoded = try container.decode([[Int]].self)
        var normalized = Array(repeating: Set<Int>(), count: 16)
        for idx in 0..<min(16, decoded.count) {
            normalized[idx] = Set(decoded[idx])
        }
        self.steps = normalized
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(steps.map { $0.sorted() })
    }

    static let empty = StudioTrackPattern()

    var noteCount: Int {
        steps.reduce(0) { $0 + $1.count }
    }

    var isEmpty: Bool {
        steps.allSatisfy(\.isEmpty)
    }

    mutating func toggle(step: Int, value: Int) -> Bool {
        guard steps.indices.contains(step) else { return false }
        if steps[step].contains(value) {
            steps[step].remove(value)
            return false
        } else {
            steps[step].insert(value)
            return true
        }
    }

    mutating func set(step: Int, value: Int, active: Bool) -> Bool {
        guard steps.indices.contains(step) else { return false }
        if active {
            return steps[step].insert(value).inserted
        } else {
            return steps[step].remove(value) != nil
        }
    }

    static func fromMap(_ map: [Int: [Int]]) -> StudioTrackPattern {
        var result = Array(repeating: Set<Int>(), count: 16)
        for (step, values) in map where (0..<16).contains(step) {
            result[step].formUnion(values)
        }
        return StudioTrackPattern(steps: result)
    }

    static func drums(
        kick: [Int] = [],
        snare: [Int] = [],
        hat: [Int] = [],
        rim: [Int] = [],
        clap: [Int] = []
    ) -> StudioTrackPattern {
        var result = Array(repeating: Set<Int>(), count: 16)
        for s in kick where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.kick.rawValue) }
        for s in snare where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.snare.rawValue) }
        for s in hat where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.hat.rawValue) }
        for s in rim where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.rim.rawValue) }
        for s in clap where (0..<16).contains(s) { result[s].insert(StudioDrumVoice.clap.rawValue) }
        return StudioTrackPattern(steps: result)
    }
}

/// Complete 5-instrument bar (16 steps per instrument).
struct StudioSongBar: Equatable, Sendable, Codable {
    var lead: StudioTrackPattern = .empty
    var piano: StudioTrackPattern = .empty
    var bass: StudioTrackPattern = .empty
    var pad: StudioTrackPattern = .empty
    var drums: StudioTrackPattern = .empty

    static let empty = StudioSongBar()

    subscript(_ instrument: StudioInstrument) -> StudioTrackPattern {
        get {
            switch instrument {
            case .lead: return lead
            case .piano: return piano
            case .bass: return bass
            case .pad: return pad
            case .drums: return drums
            }
        }
        set {
            switch instrument {
            case .lead: lead = newValue
            case .piano: piano = newValue
            case .bass: bass = newValue
            case .pad: pad = newValue
            case .drums: drums = newValue
            }
        }
    }

    var totalNoteCount: Int {
        lead.noteCount + piano.noteCount + bass.noteCount + pad.noteCount + drums.noteCount
    }
}

/// Lightweight JSON-serializable user composition draft for `StrudelSongStudioView`.
struct StrudelSongStudioDraft: Codable, Equatable {
    var version: Int = 1
    var bpm: Int
    var bars: [StudioSongBar]
    var mutedInstruments: [Int]
    var soloedInstruments: [Int]
    var selectedInstrument: Int
    var selectedScale: String
    var activeStarter: String
    var activeTransforms: [String]
    var editingBarIndex: Int
    var loopSingleBar: Bool
    var isUserEdited: Bool
}
