import AVFoundation
import Foundation
import Observation
import SwiftUI
import os

// MARK: - ====================================================================
// MARK: - INSTRUMENT 4: STRUDEL STUDIO (Multi-Instrument 4-Bar Pure-Functional Song Composer)
// MARK: - ====================================================================

private enum StudioInstrument: Int, CaseIterable, Identifiable, Hashable, Sendable {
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

private enum StudioDrumVoice: Int, CaseIterable, Identifiable, Hashable, Sendable {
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

private enum StudioMusicalScale: String, CaseIterable, Identifiable, Hashable, Sendable {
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

private enum StudioSongTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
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

private enum StudioSongStarter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case euclideanMinimal
    case ambientPolyphony
    case acidBass
    case chiptuneArp
    case preludeDMinor
    case blankCanvas

    var id: String { rawValue }

    /// The 4 Wave-27 curated musical templates presented prominently in the template menu.
    static let curatedTemplates: [StudioSongStarter] = [
        .euclideanMinimal,
        .ambientPolyphony,
        .acidBass,
        .chiptuneArp,
    ]

    /// Graceful migration from legacy `"minimalGroove"` drafts.
    static func fromStored(_ raw: String) -> StudioSongStarter {
        if raw == "minimalGroove" { return .euclideanMinimal }
        return StudioSongStarter(rawValue: raw) ?? .preludeDMinor
    }

    var pickerLabel: String {
        switch self {
        case .euclideanMinimal: return "欧几里得极简"
        case .ambientPolyphony: return "环境复调"
        case .acidBass: return "酸性贝斯"
        case .chiptuneArp: return "芯片琶音"
        case .preludeDMinor: return "默认示范曲"
        case .blankCanvas: return "空白画布"
        }
    }

    var songTitle: String {
        switch self {
        case .euclideanMinimal: return "《欧几里得极简》"
        case .ambientPolyphony: return "《环境复调》"
        case .acidBass: return "《酸性贝斯》"
        case .chiptuneArp: return "《芯片琶音》"
        case .preludeDMinor: return "《λ 晨光回响》"
        case .blankCanvas: return "《自由空白画布》"
        }
    }

    var songSubtitle: String {
        switch self {
        case .euclideanMinimal: return "Euclidean Minimal · D Dorian"
        case .ambientPolyphony: return "Ambient Polyphony · C Major"
        case .acidBass: return "Acid Bassline · A Minor"
        case .chiptuneArp: return "Chiptune Arpeggio · D Minor"
        case .preludeDMinor: return "Prelude in D Minor"
        case .blankCanvas: return "From-Scratch 4-Bar Studio"
        }
    }

    var defaultScale: StudioMusicalScale {
        switch self {
        case .euclideanMinimal: return .dDorian
        case .ambientPolyphony: return .cMajor
        case .acidBass: return .aNaturalMinor
        case .chiptuneArp: return .dMinorPentatonic
        case .preludeDMinor: return .dMinorPentatonic
        case .blankCanvas: return .dMinorPentatonic
        }
    }

    var defaultBpm: Int {
        switch self {
        case .euclideanMinimal: return 118
        case .ambientPolyphony: return 88
        case .acidBass: return 132
        case .chiptuneArp: return 132
        case .preludeDMinor: return 104
        case .blankCanvas: return 104
        }
    }

    var defaultTransforms: [StudioSongTransform] {
        switch self {
        case .chiptuneArp: return [.arp]
        case .ambientPolyphony: return [.halfTime]
        default: return []
        }
    }
}

private enum StudioDraftSlot: String, CaseIterable, Identifiable, Hashable, Sendable {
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

private struct StudioExportedWAVItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
}

/// Pure 16-step polyphonic track pattern.
/// Melodic tracks store active pitch degrees (`0..<8`); drums store `StudioDrumVoice.rawValue` (`0..<5`).
private struct StudioTrackPattern: Equatable, Sendable, Codable {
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
private struct StudioSongBar: Equatable, Sendable, Codable {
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

/// Curated 4-bar song templates for instant inspiration & blank-canvas composition.
private enum StudioSongTemplates {
    static let barSectionTags: [String] = ["引子", "律动", "主奏", "高潮"]

    /// Default Template: 《λ 晨光回响 · Prelude in D Minor》
    /// 4-bar structured arrangement across all 5 instruments in D Minor Pentatonic at 104 BPM:
    /// - Bar 1 (Intro): Lush Electric Piano Dm7/Fadd9 chords + warm Pad + light Hi-Hat pulse
    /// - Bar 2 (Groove): Deep Bassline + Kick/Snare/Rim groove enters beneath chords + pickup lead
    /// - Bar 3 (Lead): Memorable D-minor pentatonic Lead Synth melody over full arrangement
    /// - Bar 4 (Climax & Turnaround): Expressive melodic peak + Clap accent cycling into Bar 1
    static let preludeDMinor: [StudioSongBar] = [
        // Bar 1: Intro (Lush chords + warm pad + airy hat pulse)
        StudioSongBar(
            lead: .empty,
            piano: .fromMap([
                0: [0, 1, 3, 4],   // Dm7 (D3 F3 A3 C4)
                6: [1, 3, 4],      // Syncopated gentle comp
                8: [1, 3, 4, 6],   // Fadd/Dm upper bloom (F3 A3 C4 F4)
                14: [2, 3, 5]      // Gsus/D passing shimmer
            ]),
            bass: .empty,
            pad: .fromMap([
                0: [0, 3],         // Warm D3 + A3 open fifth swell
                8: [1, 4]          // Warm F3 + C4 fifth swell
            ]),
            drums: .drums(
                hat: [0, 2, 4, 6, 8, 10, 12, 14],
                rim: [14]
            )
        ),
        // Bar 2: Groove (Deep bassline + Kick/Snare/Rim enters under chords)
        StudioSongBar(
            lead: .fromMap([
                14: [3],           // Subtle melodic pickup A4 -> C5 into Bar 3
                15: [4]
            ]),
            piano: .fromMap([
                0: [0, 1, 3, 4],   // Dm7
                6: [0, 1, 3],      // Warm comp
                8: [2, 4, 5],      // Gm7sus4 / C9sus4
                12: [3, 4, 5]      // Am7/D resolve
            ]),
            bass: .fromMap([
                0: [0],            // D2
                3: [0],            // D2
                6: [1],            // F2
                8: [2],            // G2
                10: [3],           // A2
                12: [4],           // C3
                14: [3]            // A2
            ]),
            pad: .fromMap([
                0: [0, 3],         // D3 + A3
                8: [2, 5]          // G3 + D4
            ]),
            drums: .drums(
                kick: [0, 6, 8, 10],
                snare: [4, 12],
                hat: [0, 2, 4, 6, 8, 10, 12, 14],
                rim: [3, 11, 15]
            )
        ),
        // Bar 3: Lead (Memorable D-minor pentatonic melody over full groove)
        StudioSongBar(
            lead: .fromMap([
                0: [5],            // D5
                2: [6],            // F5
                3: [5],            // D5
                4: [4],            // C5
                6: [3],            // A4
                8: [5],            // D5
                10: [4],           // C5
                12: [2],           // G4
                14: [3]            // A4
            ]),
            piano: .fromMap([
                0: [0, 1, 3, 4],   // Dm7
                4: [1, 3, 4],
                8: [1, 2, 4, 5],   // F6/9
                12: [2, 3, 5]      // Gsus
            ]),
            bass: .fromMap([
                0: [0],            // D2
                3: [0],            // D2
                6: [3],            // A2
                8: [1],            // F2
                10: [2],           // G2
                12: [2],           // G2
                14: [3]            // A2
            ]),
            pad: .fromMap([
                0: [0, 3, 5],      // D3-A3-D4 lush shimmer
                8: [1, 4]          // F3-C4
            ]),
            drums: .drums(
                kick: [0, 6, 8, 10],
                snare: [4, 12],
                hat: [0, 2, 4, 6, 8, 10, 12, 14],
                rim: [2, 7, 11]
            )
        ),
        // Bar 4: Climax & Turnaround (Expressive peak + Clap accent cycling into Bar 1)
        StudioSongBar(
            lead: .fromMap([
                0: [7],            // A5 climax peak
                2: [6],            // F5
                4: [5],            // D5
                6: [4],            // C5
                8: [6],            // F5
                10: [5],           // D5
                11: [4],           // C5
                12: [3],           // A4
                14: [2],           // G4
                15: [3]            // A4 turnaround
            ]),
            piano: .fromMap([
                0: [0, 1, 3, 5],   // Wide Dm
                6: [1, 3, 4],
                8: [2, 4, 5, 6],   // Gm9 color
                12: [3, 4, 6],     // Am7 turnaround
                14: [3, 5]         // A-D cadence
            ]),
            bass: .fromMap([
                0: [0],            // D2
                4: [1],            // F2
                6: [2],            // G2
                8: [2],            // G2
                10: [3],           // A2
                12: [3],           // A2
                14: [4],           // C3
                15: [3]            // A2
            ]),
            pad: .fromMap([
                0: [0, 3, 5],
                8: [3, 4, 5]
            ]),
            drums: .drums(
                kick: [0, 6, 8, 10, 14],
                snare: [4, 12],
                hat: [0, 2, 4, 6, 8, 10, 12, 14, 15],
                rim: [3, 9, 13],
                clap: [4, 12, 15]
            )
        )
    ]

    /// Curated Template 1: 《欧几里得极简 · Euclidean Minimal》
    /// Crisp E(5,16) kick & E(7,16) rim polyrhythms with sparse D-Dorian Rhodes stabs & sub-bass pulse.
    static let euclideanMinimal: [StudioSongBar] = {
        let drumA = StudioTrackPattern.drums(
            kick: [0, 3, 6, 10, 12],
            snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14],
            rim: [0, 2, 5, 7, 9, 12, 14]
        )
        let drumB = StudioTrackPattern.drums(
            kick: [0, 3, 6, 10, 13],
            snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14, 15],
            rim: [0, 2, 5, 7, 9, 12, 14],
            clap: [12, 15]
        )
        let bassA = StudioTrackPattern.fromMap([0: [0], 6: [0], 10: [3], 12: [4]])
        let bassB = StudioTrackPattern.fromMap([0: [0], 3: [2], 10: [4], 12: [3], 14: [2]])
        let pianoA = StudioTrackPattern.fromMap([0: [0, 2, 4], 6: [0, 2, 5], 12: [2, 4, 6]])
        let pianoB = StudioTrackPattern.fromMap([0: [0, 2, 4], 8: [1, 3, 5], 14: [2, 4, 6]])
        let leadB = StudioTrackPattern.fromMap([0: [4], 3: [5], 6: [7], 10: [5], 12: [4], 14: [2]])
        return [
            StudioSongBar(lead: .empty, piano: pianoA, bass: bassA, pad: .empty, drums: drumA),
            StudioSongBar(lead: .fromMap([10: [4], 12: [5], 14: [4]]), piano: pianoB, bass: bassA, pad: .fromMap([0: [0, 4]]), drums: drumA),
            StudioSongBar(lead: leadB, piano: pianoA, bass: bassB, pad: .fromMap([0: [0, 4], 8: [2, 5]]), drums: drumA),
            StudioSongBar(lead: leadB, piano: pianoB, bass: bassB, pad: .fromMap([0: [0, 4], 8: [3, 6]]), drums: drumB)
        ]
    }()

    /// Curated Template 2: 《环境复调 · Ambient Polyphony》
    /// Lush C-Major shimmering pad fifths, gentle Rhodes counter-melody, floating bell lead, subtle rim pulse.
    static let ambientPolyphony: [StudioSongBar] = [
        StudioSongBar(
            lead: .fromMap([0: [4], 6: [6], 12: [7]]),
            piano: .fromMap([0: [0, 2, 4], 4: [4], 8: [2, 4, 6], 12: [5]]),
            bass: .fromMap([0: [0], 8: [3]]),
            pad: .fromMap([0: [0, 4], 8: [2, 6]]),
            drums: .drums(hat: [4, 12], rim: [0, 10])
        ),
        StudioSongBar(
            lead: .fromMap([2: [5], 8: [4], 14: [2]]),
            piano: .fromMap([0: [1, 3, 5], 6: [4], 10: [2, 4, 7]]),
            bass: .fromMap([0: [1], 8: [4]]),
            pad: .fromMap([0: [1, 5], 8: [0, 4]]),
            drums: .drums(hat: [4, 12], rim: [6, 14])
        ),
        StudioSongBar(
            lead: .fromMap([0: [7], 4: [6], 8: [4], 12: [5], 14: [7]]),
            piano: .fromMap([0: [0, 2, 4, 6], 8: [3, 5, 7]]),
            bass: .fromMap([0: [0], 8: [5]]),
            pad: .fromMap([0: [0, 4, 7], 8: [3, 5]]),
            drums: .drums(kick: [0, 8], hat: [4, 12], rim: [2, 10])
        ),
        StudioSongBar(
            lead: .fromMap([0: [6], 6: [4], 10: [2], 14: [4]]),
            piano: .fromMap([0: [2, 4, 6], 8: [0, 2, 4]]),
            bass: .fromMap([0: [4], 8: [0]]),
            pad: .fromMap([0: [2, 5], 8: [0, 4]]),
            drums: .drums(kick: [0], hat: [4, 12], rim: [8, 14])
        )
    ]

    /// Curated Template 3: 《酸性贝斯 · Acid Bassline》
    /// Driving 16th-step syncopated A-Minor bass groove with four-on-the-floor kick, crisp claps & staccato accents.
    static let acidBass: [StudioSongBar] = {
        let drumMain = StudioTrackPattern.drums(
            kick: [0, 4, 8, 12],
            snare: [4, 12],
            hat: [2, 6, 10, 14, 15],
            clap: [4, 12]
        )
        let drumFill = StudioTrackPattern.drums(
            kick: [0, 4, 8, 12, 14],
            snare: [4, 12, 15],
            hat: [2, 6, 10, 14],
            rim: [11, 13],
            clap: [4, 12, 14, 15]
        )
        let acidA = StudioTrackPattern.fromMap([
            0: [0], 2: [0], 3: [2], 4: [0], 6: [4], 7: [3],
            8: [0], 10: [0], 11: [5], 12: [4], 14: [2], 15: [0]
        ])
        let acidB = StudioTrackPattern.fromMap([
            0: [0], 2: [2], 3: [4], 4: [5], 6: [4], 7: [2],
            8: [3], 10: [2], 11: [0], 12: [4], 14: [6], 15: [4]
        ])
        let stab = StudioTrackPattern.fromMap([2: [0, 2, 4], 10: [0, 2, 4]])
        let leadAccent = StudioTrackPattern.fromMap([0: [7], 6: [5], 10: [4], 14: [5]])
        return [
            StudioSongBar(lead: .empty, piano: .empty, bass: acidA, pad: .empty, drums: drumMain),
            StudioSongBar(lead: .empty, piano: stab, bass: acidA, pad: .empty, drums: drumMain),
            StudioSongBar(lead: leadAccent, piano: stab, bass: acidB, pad: .fromMap([0: [0, 4]]), drums: drumMain),
            StudioSongBar(lead: .fromMap([0: [7], 3: [6], 6: [5], 8: [7], 12: [4], 14: [6]]), piano: stab, bass: acidB, pad: .fromMap([0: [0, 4]]), drums: drumFill)
        ]
    }()

    /// Curated Template 4: 《芯片琶音 · Chiptune Arpeggio》
    /// Bright 8-bit inspired D-Minor Pentatonic arpeggios paired with `.arp` combinator and punchy crisp drums.
    static let chiptuneArp: [StudioSongBar] = {
        let chipDrum = StudioTrackPattern.drums(
            kick: [0, 6, 8, 14],
            snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14],
            rim: [3, 11]
        )
        let chipFill = StudioTrackPattern.drums(
            kick: [0, 6, 8, 10, 14],
            snare: [4, 12, 15],
            hat: [0, 2, 4, 6, 8, 10, 12, 14, 15],
            clap: [12, 14]
        )
        return [
            StudioSongBar(
                lead: .fromMap([0: [0, 3, 5], 4: [1, 4, 6], 8: [2, 5, 7], 12: [1, 4, 6]]),
                piano: .fromMap([0: [0, 3, 5], 8: [1, 4, 6]]),
                bass: .fromMap([0: [0], 4: [0], 8: [1], 12: [2]]),
                pad: .empty,
                drums: chipDrum
            ),
            StudioSongBar(
                lead: .fromMap([0: [3, 5, 7], 4: [2, 4, 6], 8: [1, 3, 5], 12: [0, 3, 5]]),
                piano: .fromMap([0: [2, 4, 6], 8: [0, 3, 5]]),
                bass: .fromMap([0: [2], 4: [2], 8: [3], 12: [0]]),
                pad: .empty,
                drums: chipDrum
            ),
            StudioSongBar(
                lead: .fromMap([0: [5], 2: [6], 4: [7], 6: [5], 8: [6], 10: [5], 12: [4], 14: [3]]),
                piano: .fromMap([0: [0, 3, 5], 4: [1, 4, 6], 8: [2, 5, 7], 12: [3, 5, 7]]),
                bass: .fromMap([0: [0], 2: [0], 4: [1], 6: [1], 8: [2], 10: [2], 12: [3], 14: [3]]),
                pad: .fromMap([0: [0, 3], 8: [2, 5]]),
                drums: chipDrum
            ),
            StudioSongBar(
                lead: .fromMap([0: [7], 2: [5], 4: [6], 6: [4], 8: [5, 7], 12: [3, 5, 7]]),
                piano: .fromMap([0: [1, 4, 6], 8: [2, 4, 7]]),
                bass: .fromMap([0: [1], 4: [2], 8: [3], 12: [4], 14: [3]]),
                pad: .fromMap([0: [1, 4], 8: [3, 5]]),
                drums: chipFill
            )
        ]
    }()

    /// Completely blank 4-bar canvas for 100% from-scratch creation.
    static let blankCanvas: [StudioSongBar] = Array(repeating: .empty, count: 4)

    static func bars(for starter: StudioSongStarter) -> [StudioSongBar] {
        switch starter {
        case .euclideanMinimal: return euclideanMinimal
        case .ambientPolyphony: return ambientPolyphony
        case .acidBass: return acidBass
        case .chiptuneArp: return chiptuneArp
        case .preludeDMinor: return preludeDMinor
        case .blankCanvas: return blankCanvas
        }
    }
}

/// Pure functional evaluation of `arp` unfolding (non-destructive: original chords remain intact).
private enum StudioPureEvaluator {
    /// Returns `(directSteps, arpEchoSteps)` for a given bar & instrument.
    /// When `arp` is active on melodic tracks (`piano`, `pad`, `lead`), chords with >= 2 notes
    /// unfold gracefully across subsequent empty steps so users both see and hear the arpeggio.
    static func evaluateArp(
        pattern: StudioTrackPattern,
        instrument: StudioInstrument,
        arpEnabled: Bool
    ) -> (primary: [Set<Int>], arpEchoes: [Set<Int>]) {
        guard arpEnabled && instrument.isMelodic else {
            return (pattern.steps, Array(repeating: [], count: 16))
        }

        var primary = pattern.steps
        var echoes = Array(repeating: Set<Int>(), count: 16)

        for step in 0..<16 {
            let chord = pattern.steps[step].sorted()
            guard chord.count >= 2 else { continue }
            // Keep lowest chord tone on the origin step, unfold upper tones onto consecutive open steps
            primary[step] = [chord[0]]
            for offset in 1..<chord.count {
                let targetStep = step + offset
                guard targetStep < 16 else { break }
                if pattern.steps[targetStep].isEmpty {
                    echoes[targetStep].insert(chord[offset])
                } else {
                    // Preserve harmony if the next step already carries user notes
                    primary[step].insert(chord[offset])
                }
            }
        }
        return (primary, echoes)
    }

    /// Maps playback step `0...15` to source pattern step accounting for `every 2 rev`.
    static func sourceStepIndex(playbackStep: Int, barIndex: Int, every2Rev: Bool) -> Int {
        if every2Rev && (barIndex % 2 == 1) {
            return 15 - playbackStep
        }
        return playbackStep
    }
}

// MARK: - Pure-Swift Real-Time Polyphonic Multi-Instrument DSP Engine

private struct StudioSynthTriggerEvent: Sendable {
    let instrument: StudioInstrument
    let frequency: Double          // Hz for melodic voices
    let drumVoice: StudioDrumVoice // Used when instrument == .drums
    let velocity: Float            // 0.0 ... 1.0
    let pan: Float                 // -1.0 (L) ... +1.0 (R)
    let durationScale: Double      // 1.0 normal, ~1.45 in halfTime
    let delaySamples: Int          // Sample-accurate micro-roll for arp chords
}

/// Lightweight JSON-serializable user composition draft for `StrudelSongStudioView`.
private struct StrudelSongStudioDraft: Codable, Equatable {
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

/// Thread-safe, zero-allocation steady-state DSP voice mixer invoked on the CoreAudio render thread.
private final class StudioSongDSPState: @unchecked Sendable {
    private static let maxPendingEvents = 128

    private struct PendingQueue {
        var events: [StudioSynthTriggerEvent] = []
        var clearRequested: Bool = false

        init() {
            events.reserveCapacity(StudioSongDSPState.maxPendingEvents)
        }
    }

    /// Precomputed per-sample multiplicative exponential decay factors (computed ONCE at init).
    private struct DecayFactors {
        let leadHarm: Float
        let leadMain: Float
        let pianoSecond: Float
        let pianoTine: Float
        let pianoMain: Float
        let bassBody: Float
        let bassPluck: Float
        let bassMain: Float
        let padSustain: Float
        let kickSweep: Float
        let kickBody: Float
        let kickClick: Float
        let snareShell: Float
        let snareWire: Float
        let hatMain: Float
        let rimSecond: Float
        let rimMain: Float
        let clapBurst1: Float
        let clapBurst2: Float
        let clapBurst3: Float
        let clapTail: Float

        init(dt: Double) {
            self.leadHarm = Float(exp(-6.8 * dt))
            self.leadMain = Float(exp(-5.0 * dt))
            self.pianoSecond = Float(exp(-3.8 * dt))
            self.pianoTine = Float(exp(-24.0 * dt))
            self.pianoMain = Float(exp(-2.45 * dt))
            self.bassBody = Float(exp(-6.2 * dt))
            self.bassPluck = Float(exp(-18.0 * dt))
            self.bassMain = Float(exp(-3.6 * dt))
            self.padSustain = Float(exp(-1.35 * dt))
            self.kickSweep = Float(exp(-39.0 * dt))
            self.kickBody = Float(exp(-17.5 * dt))
            self.kickClick = Float(exp(-260.0 * dt))
            self.snareShell = Float(exp(-34.0 * dt))
            self.snareWire = Float(exp(-23.0 * dt))
            self.hatMain = Float(exp(-72.0 * dt))
            self.rimSecond = Float(exp(-48.0 * dt))
            self.rimMain = Float(exp(-38.0 * dt))
            self.clapBurst1 = Float(exp(-220.0 * dt))
            self.clapBurst2 = Float(exp(-210.0 * dt))
            self.clapBurst3 = Float(exp(-190.0 * dt))
            self.clapTail = Float(exp(-17.5 * dt))
        }
    }

    private struct VoiceSlot {
        var active: Bool = false
        var instrument: StudioInstrument = .lead
        var drumVoice: StudioDrumVoice = .kick
        var frequency: Double = 440.0
        var velocity: Float = 0.7
        var gainL: Float = 0.7
        var gainR: Float = 0.7
        var phase1: Double = 0.0
        var phase2: Double = 0.0
        var phaseInc1: Double = 0.0
        var phaseInc2: Double = 0.0
        var elapsedSeconds: Double = 0.0
        var durationSeconds: Double = 0.35
        var delayRemaining: Int = 0
        var prevNoise: Float = 0.0
        var fastFadeOut: Bool = false
        var fastFadeGain: Float = 1.0
        // Precomputed multiplicative envelope states & per-sample decay multipliers (zero exp() in render loop)
        var env1: Float = 1.0
        var env2: Float = 1.0
        var env3: Float = 1.0
        var env4: Float = 1.0
        var decayMul1: Float = 1.0
        var decayMul2: Float = 1.0
        var decayMul3: Float = 1.0
        var decayMul4: Float = 1.0
    }

    private let sampleRate: Double
    private let invSampleRate: Double
    private let decayFactors: DecayFactors
    private let queueLock = OSAllocatedUnfairLock(initialState: PendingQueue())

    // Audio-thread exclusive fixed buffers (zero allocation during render)
    private var voices: [VoiceSlot]
    private var scratchEvents: [StudioSynthTriggerEvent]
    private var rngState: UInt32 = 0x5EED_CAFE

    init(sampleRate: Double) {
        let safeRate = sampleRate > 8_000 ? sampleRate : 44_100
        self.sampleRate = safeRate
        self.invSampleRate = 1.0 / safeRate
        self.decayFactors = DecayFactors(dt: 1.0 / safeRate)
        self.voices = Array(repeating: VoiceSlot(), count: 40)
        self.scratchEvents = []
        self.scratchEvents.reserveCapacity(Self.maxPendingEvents)
    }

    func enqueue(_ events: [StudioSynthTriggerEvent]) {
        guard !events.isEmpty else { return }
        queueLock.withLock { queue in
            let remaining = max(0, Self.maxPendingEvents - queue.events.count)
            if remaining > 0 {
                queue.events.append(contentsOf: events.prefix(remaining))
            }
        }
    }

    func requestClearAll() {
        queueLock.withLock { queue in
            queue.events.removeAll(keepingCapacity: true)
            queue.clearRequested = true
        }
    }

    @inline(__always)
    private func nextNoise() -> Float {
        rngState = rngState &* 1_664_525 &+ 1_013_904_223
        let normalized = Float(rngState >> 9) / Float(1 << 23)
        return (normalized * 2.0) - 1.0
    }

    private func selectVoiceSlotIndex() -> Int {
        var targetIndex = -1
        var oldestRatio: Double = -1.0
        var oldestIndex = 0

        for idx in 0..<voices.count {
            if !voices[idx].active {
                targetIndex = idx
                break
            }
            let ratio = voices[idx].elapsedSeconds / max(voices[idx].durationSeconds, 0.05)
            if ratio > oldestRatio {
                oldestRatio = ratio
                oldestIndex = idx
            }
        }

        return targetIndex >= 0 ? targetIndex : oldestIndex
    }

    private func resolveVoiceDuration(for event: StudioSynthTriggerEvent) -> Double {
        switch event.instrument {
        case .lead:
            return 0.38 * event.durationScale
        case .piano:
            return 0.96 * event.durationScale
        case .bass:
            return 0.44 * event.durationScale
        case .pad:
            return 1.55 * event.durationScale
        case .drums:
            switch event.drumVoice {
            case .kick: return 0.21
            case .snare: return 0.16
            case .hat: return 0.055
            case .rim: return 0.095
            case .clap: return 0.21
            }
        }
    }

    private func spawnVoice(from event: StudioSynthTriggerEvent) {
        // Keep bass clean & punchy by smoothly damping any prior active bass voice over 12ms
        if event.instrument == .bass && event.delaySamples == 0 {
            for idx in 0..<voices.count where voices[idx].active && voices[idx].instrument == .bass {
                voices[idx].fastFadeOut = true
            }
        }

        let slotIndex = selectVoiceSlotIndex()
        let baseDuration = resolveVoiceDuration(for: event)

        // Equal-power stereo panning
        let clampedPan = min(max(event.pan, -1.0), 1.0)
        let angle = (Double(clampedPan) + 1.0) * (Double.pi * 0.25)

        let clampedFreq = max(28.0, min(event.frequency, 8_000.0))
        let twoPiDt = 2.0 * Double.pi * invSampleRate
        let df = decayFactors

        var phaseInc1 = 0.0
        var phaseInc2 = 0.0
        var decayMul1: Float = 1.0
        var decayMul2: Float = 1.0
        var decayMul3: Float = 1.0
        var decayMul4: Float = 1.0

        switch event.instrument {
        case .lead:
            phaseInc1 = twoPiDt * clampedFreq
            phaseInc2 = twoPiDt * (clampedFreq * 1.0022)
            decayMul1 = df.leadHarm
            decayMul2 = df.leadMain
        case .piano:
            phaseInc1 = twoPiDt * clampedFreq
            phaseInc2 = twoPiDt * 4.4
            decayMul1 = df.pianoSecond
            decayMul2 = df.pianoTine
            decayMul3 = df.pianoMain
        case .bass:
            phaseInc1 = twoPiDt * clampedFreq
            decayMul1 = df.bassBody
            decayMul2 = df.bassPluck
            decayMul3 = df.bassMain
        case .pad:
            phaseInc1 = twoPiDt * (clampedFreq * 0.9968)
            phaseInc2 = twoPiDt * (clampedFreq * 1.0032)
            decayMul1 = df.padSustain
        case .drums:
            switch event.drumVoice {
            case .kick:
                decayMul1 = df.kickSweep
                decayMul2 = df.kickBody
                decayMul3 = df.kickClick
            case .snare:
                phaseInc1 = twoPiDt * 190.0
                decayMul1 = df.snareShell
                decayMul2 = df.snareWire
            case .hat:
                phaseInc1 = twoPiDt * 6480.0
                phaseInc2 = twoPiDt * 9120.0
                decayMul1 = df.hatMain
            case .rim:
                phaseInc1 = twoPiDt * 680.0
                decayMul1 = df.rimSecond
                decayMul2 = df.rimMain
            case .clap:
                decayMul1 = df.clapBurst1
                decayMul2 = df.clapBurst2
                decayMul3 = df.clapBurst3
                decayMul4 = df.clapTail
            }
        }

        voices[slotIndex] = VoiceSlot(
            active: true,
            instrument: event.instrument,
            drumVoice: event.drumVoice,
            frequency: clampedFreq,
            velocity: min(max(event.velocity, 0.05), 1.0),
            gainL: Float(cos(angle)),
            gainR: Float(sin(angle)),
            phase1: 0.0,
            phase2: 0.0,
            phaseInc1: phaseInc1,
            phaseInc2: phaseInc2,
            elapsedSeconds: 0.0,
            durationSeconds: baseDuration,
            delayRemaining: max(0, event.delaySamples),
            prevNoise: 0.0,
            fastFadeOut: false,
            fastFadeGain: 1.0,
            env1: 1.0,
            env2: 1.0,
            env3: 1.0,
            env4: 1.0,
            decayMul1: decayMul1,
            decayMul2: decayMul2,
            decayMul3: decayMul3,
            decayMul4: decayMul4
        )
    }

    func render(frameCount: Int, audioBufferList: UnsafeMutablePointer<AudioBufferList>) {
        let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard !abl.isEmpty else { return }

        let leftPtr = abl[0].mData?.assumingMemoryBound(to: Float.self)
        let rightPtr = abl.count > 1 ? abl[1].mData?.assumingMemoryBound(to: Float.self) : nil
        guard let outLBuf = leftPtr else { return }
        renderCore(frameCount: frameCount, outLBuf: outLBuf, rightPtr: rightPtr)
    }

    /// Pure-Swift offline stereo Float32 render path sharing the exact synthesis core as real-time CoreAudio.
    func renderOffline(frameCount: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        renderCore(frameCount: frameCount, outLBuf: left, rightPtr: right)
    }

    /// Non-blocking drain of pending trigger queue (zero priority inversion & zero heap allocation on CoreAudio RT thread).
    private func drainPendingEvents() {
        scratchEvents.removeAll(keepingCapacity: true)
        let drainedClear: Bool? = queueLock.withLockIfAvailable { queue -> Bool in
            let cleared = queue.clearRequested
            queue.clearRequested = false
            if !queue.events.isEmpty {
                let copyCount = min(queue.events.count, Self.maxPendingEvents)
                for idx in 0..<copyCount {
                    self.scratchEvents.append(queue.events[idx])
                }
                queue.events.removeAll(keepingCapacity: true)
            }
            return cleared
        }

        if drainedClear == true {
            for idx in 0..<voices.count {
                voices[idx].active = false
            }
        }
        for idx in 0..<scratchEvents.count {
            spawnVoice(from: scratchEvents[idx])
        }
    }

    @inline(__always)
    private static func renderMelodicSample(
        voice: inout VoiceSlot,
        t: Double,
        dur: Double
    ) -> (Float, Float) {
        switch voice.instrument {
        case .lead:
            // Warm harmonic pluck/lead with slight detuned unison (+3.8 cents)
            voice.phase1 += voice.phaseInc1
            voice.phase2 += voice.phaseInc2
            let p1 = voice.phase1
            let p2 = voice.phase2
            let harmEnv = voice.env1
            let decay = voice.env2
            voice.env1 = harmEnv * voice.decayMul1
            voice.env2 = decay * voice.decayMul2
            let w1 = Float(sin(p1))
                + 0.34 * Float(sin(2.0 * p1)) * harmEnv
                + 0.16 * Float(sin(3.0 * p1)) * harmEnv
                + 0.06 * Float(sin(4.0 * p1)) * harmEnv
            let w2 = Float(sin(p2)) + 0.22 * Float(sin(2.0 * p2)) * harmEnv
            let attack = Float(min(1.0, t / 0.006))
            let tail = Float(min(1.0, (dur - t) / 0.035))
            let mono = (w1 * 0.65 + w2 * 0.35) * attack * decay * tail * voice.velocity * 0.27
            return (mono * voice.gainL, mono * voice.gainR)

        case .piano:
            // Lush Rhodes-style electric piano: warm fundamental + bell tine strike + gentle tremolo
            voice.phase1 += voice.phaseInc1
            let p = voice.phase1
            let tremPhase = voice.phase2
            voice.phase2 = tremPhase + voice.phaseInc2
            let secondEnv = voice.env1
            let tineEnv = voice.env2
            let decay = voice.env3
            voice.env1 = secondEnv * voice.decayMul1
            voice.env2 = tineEnv * voice.decayMul2
            voice.env3 = decay * voice.decayMul3
            let fundamental = Float(sin(p)) * 0.80
            let second = Float(sin(2.0 * p)) * secondEnv * 0.22
            let tine = (Float(sin(4.0 * p)) * 0.14 + Float(sin(7.0 * p)) * 0.06) * tineEnv
            let tremolo = 1.0 + 0.045 * Float(sin(tremPhase))
            let attack = Float(min(1.0, t / 0.004))
            let tail = Float(min(1.0, (dur - t) / 0.065))
            let mono = (fundamental + second + tine) * tremolo * attack * decay * tail * voice.velocity * 0.23
            return (mono * voice.gainL, mono * voice.gainR)

        case .bass:
            // Tight sub-bass fundamental + warm analog low-pass triangle body
            voice.phase1 += voice.phaseInc1
            let p = voice.phase1
            let bodyEnv = voice.env1
            let pluckEnv = voice.env2
            let decay = voice.env3
            voice.env1 = bodyEnv * voice.decayMul1
            voice.env2 = pluckEnv * voice.decayMul2
            voice.env3 = decay * voice.decayMul3
            let sub = Float(sin(p)) * 0.72
            let body = Float(sin(2.0 * p)) * bodyEnv * 0.28
            let pluck = Float(sin(3.0 * p)) * pluckEnv * 0.11
            let attack = Float(min(1.0, t / 0.005))
            let tail = Float(min(1.0, (dur - t) / 0.030))
            let mono = (sub + body + pluck) * attack * decay * tail * voice.velocity * 0.40
            return (mono * voice.gainL, mono * voice.gainR)

        case .pad:
            // Silky slow-attack shimmering 5th/octave string swell with natural stereo width
            voice.phase1 += voice.phaseInc1
            voice.phase2 += voice.phaseInc2
            let p1 = voice.phase1
            let p2 = voice.phase2
            let rawAtk = Float(min(1.0, t / 0.22))
            let attack = rawAtk * rawAtk
            let sustainDecay = voice.env1
            if t >= 0.24 {
                voice.env1 = sustainDecay * voice.decayMul1
            }
            let tail = Float(min(1.0, (dur - t) / 0.22))
            let env = attack * sustainDecay * tail * voice.velocity * 0.165
            let shimmer1 = Float(sin(p1)) + 0.12 * Float(sin(1.5 * p1)) + 0.14 * Float(sin(2.0 * p1))
            let shimmer2 = Float(sin(p2)) + 0.12 * Float(sin(1.5 * p2)) + 0.14 * Float(sin(2.0 * p2))
            return (
                (shimmer1 * 0.74 + shimmer2 * 0.26) * env,
                (shimmer1 * 0.26 + shimmer2 * 0.74) * env
            )

        case .drums:
            return (0.0, 0.0)
        }
    }

    @inline(__always)
    private static func renderDrumSample(
        voice: inout VoiceSlot,
        t: Double,
        dur: Double,
        twoPiDt: Double,
        noise n: Float
    ) -> Float {
        let prevN = voice.prevNoise
        voice.prevNoise = n
        let attack = Float(min(1.0, t / 0.0018))
        let tail = Float(min(1.0, (dur - t) / 0.015))

        switch voice.drumVoice {
        case .kick:
            let sweepEnv = voice.env1
            let bodyEnv = voice.env2
            let clickEnv = voice.env3
            voice.env1 = sweepEnv * voice.decayMul1
            voice.env2 = bodyEnv * voice.decayMul2
            voice.env3 = clickEnv * voice.decayMul3
            let sweepFreq = 48.0 + 112.0 * Double(sweepEnv)
            voice.phase1 += twoPiDt * sweepFreq
            let body = Float(sin(voice.phase1)) * bodyEnv
            let click = clickEnv * 0.14
            return (body + click) * attack * tail * voice.velocity * 0.62

        case .snare:
            let p1 = voice.phase1
            voice.phase1 = p1 + voice.phaseInc1
            let shellEnv = voice.env1
            let wireEnv = voice.env2
            voice.env1 = shellEnv * voice.decayMul1
            voice.env2 = wireEnv * voice.decayMul2
            let shell = Float(sin(p1)) * shellEnv * 0.34
            let wireNoise = (n - prevN * 0.32) * wireEnv * 0.44
            return (shell + wireNoise) * attack * tail * voice.velocity * 0.50

        case .hat:
            let p1 = voice.phase1
            let p2 = voice.phase2
            voice.phase1 = p1 + voice.phaseInc1
            voice.phase2 = p2 + voice.phaseInc2
            let hatEnv = voice.env1
            voice.env1 = hatEnv * voice.decayMul1
            let hpNoise = (n - prevN * 0.84) * 0.28
            let metallic = Float(sin(p1)) * 0.10 + Float(sin(p2)) * 0.06
            return (hpNoise + metallic) * hatEnv * attack * tail * voice.velocity * 0.38

        case .rim:
            let p1 = voice.phase1
            voice.phase1 = p1 + voice.phaseInc1
            let f2Env = voice.env1
            let mainEnv = voice.env2
            voice.env1 = f2Env * voice.decayMul1
            voice.env2 = mainEnv * voice.decayMul2
            let f1 = Float(sin(p1))
            let f2 = Float(sin(2.0 * p1)) * f2Env * 0.30
            return (f1 + f2) * mainEnv * attack * tail * voice.velocity * 0.40

        case .clap:
            // Layered triple micro-burst studio handclap + airy tail
            let burst1: Float
            if t < 0.009 {
                burst1 = voice.env1
                voice.env1 = burst1 * voice.decayMul1
            } else {
                burst1 = 0.0
            }
            let burst2: Float
            if t >= 0.011 && t < 0.020 {
                let e2 = voice.env2
                voice.env2 = e2 * voice.decayMul2
                burst2 = e2 * 0.90
            } else {
                burst2 = 0.0
            }
            let burst3: Float
            if t >= 0.022 && t < 0.032 {
                let e3 = voice.env3
                voice.env3 = e3 * voice.decayMul3
                burst3 = e3 * 0.95
            } else {
                burst3 = 0.0
            }
            let reverbTail: Float
            if t >= 0.022 {
                let e4 = voice.env4
                voice.env4 = e4 * voice.decayMul4
                reverbTail = e4 * 0.62
            } else {
                reverbTail = 0.0
            }
            let bpNoise = (n - prevN * 0.45)
            let env = max(max(burst1, burst2), max(burst3, reverbTail))
            return bpNoise * env * tail * voice.velocity * 0.48
        }
    }

    private func renderCore(
        frameCount: Int,
        outLBuf: UnsafeMutablePointer<Float>,
        rightPtr: UnsafeMutablePointer<Float>?
    ) {
        drainPendingEvents()

        let twoPiDt = 2.0 * Double.pi * invSampleRate
        let dt = invSampleRate
        let fastFadeStep = Float(dt / 0.012) // 12ms click-free bass damping

        voices.withUnsafeMutableBufferPointer { voiceBuf in
            let voiceCount = voiceBuf.count

            for frame in 0..<frameCount {
                var mixL: Float = 0.0
                var mixR: Float = 0.0

                for idx in 0..<voiceCount {
                    guard voiceBuf[idx].active else { continue }

                    if voiceBuf[idx].delayRemaining > 0 {
                        voiceBuf[idx].delayRemaining -= 1
                        continue
                    }

                    let t = voiceBuf[idx].elapsedSeconds
                    let dur = voiceBuf[idx].durationSeconds
                    if t >= dur {
                        voiceBuf[idx].active = false
                        continue
                    }

                    var sampleL: Float
                    var sampleR: Float

                    if voiceBuf[idx].instrument == .drums {
                        let n = nextNoise()
                        let mono = Self.renderDrumSample(
                            voice: &voiceBuf[idx],
                            t: t,
                            dur: dur,
                            twoPiDt: twoPiDt,
                            noise: n
                        )
                        sampleL = mono * voiceBuf[idx].gainL
                        sampleR = mono * voiceBuf[idx].gainR
                    } else {
                        (sampleL, sampleR) = Self.renderMelodicSample(
                            voice: &voiceBuf[idx],
                            t: t,
                            dur: dur
                        )
                    }

                    if voiceBuf[idx].fastFadeOut {
                        voiceBuf[idx].fastFadeGain -= fastFadeStep
                        if voiceBuf[idx].fastFadeGain <= 0.0 {
                            voiceBuf[idx].active = false
                            continue
                        }
                        sampleL *= voiceBuf[idx].fastFadeGain
                        sampleR *= voiceBuf[idx].fastFadeGain
                    }

                    mixL += sampleL
                    mixR += sampleR
                    voiceBuf[idx].elapsedSeconds = t + dt
                }

                // Warm soft-clipping master bus limiter (mathematically guarantees zero digital clipping)
                let outL = tanhf(mixL * 0.92) * 0.82
                let outR = tanhf(mixR * 0.92) * 0.82

                if let outRBuf = rightPtr {
                    outLBuf[frame] = outL
                    outRBuf[frame] = outR
                } else {
                    outLBuf[frame] = (outL + outR) * 0.5
                }
            }
        }
    }
}

/// Safe, zero-external-file polyphonic 5-instrument synthesizer (`AVAudioEngine` + `AVAudioSourceNode`).
/// Strictly STOPPED by default (0% idle CPU), starts lazily off-main-actor on a dedicated serial audio queue
/// only on user Play or note audition, auto-releases after audition silence, and tears down cleanly on
/// disappear / background / workspace switch.
@MainActor
private final class StudioSongSynthEngine {
    /// Accessed exclusively on `audioQueue`.
    private final class SynthCore: @unchecked Sendable {
        var engine: AVAudioEngine?
        var sourceNode: AVAudioSourceNode?
        var dspState: StudioSongDSPState?
        var isRunning: Bool = false
    }

    private let audioQueue = DispatchQueue(label: "com.haskelllearning.audio.songsynth", qos: .userInitiated)
    private let core = SynthCore()
    private let generationLock = OSAllocatedUnfairLock(initialState: UInt64(0))
    private let activeDSPLock = OSAllocatedUnfairLock<StudioSongDSPState?>(initialState: nil)
    private let sampleRateLock = OSAllocatedUnfairLock<Double>(initialState: 44_100)
    private var isDesiredActive: Bool = false
    private var auditionAutoStopTask: Task<Void, Never>?

    deinit {
        generationLock.withLock { $0 &+= 1 }
        let oldDSP = activeDSPLock.withLock { dsp -> StudioSongDSPState? in
            let prev = dsp
            dsp = nil
            return prev
        }
        oldDSP?.requestClearAll()
        let coreRef = core
        audioQueue.async {
            coreRef.dspState?.requestClearAll()
            coreRef.engine?.stop()
            coreRef.engine?.reset()
            coreRef.engine = nil
            coreRef.sourceNode = nil
            coreRef.dspState = nil
            coreRef.isRunning = false
        }
    }

    var sampleRate: Double {
        sampleRateLock.withLock { $0 }
    }

    func prepareAndStartIfPossible() {
        auditionAutoStopTask?.cancel()
        auditionAutoStopTask = nil
        guard !isDesiredActive else { return }
        isDesiredActive = true
        let startGen = generationLock.withLock { gen -> UInt64 in
            gen &+= 1
            return gen
        }

        let coreRef = core
        let genLock = generationLock
        let dspLock = activeDSPLock
        let rateLock = sampleRateLock

        audioQueue.async {
            guard genLock.withLock({ $0 }) == startGen else { return }
            guard !coreRef.isRunning else { return }

            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.ambient, options: [.mixWithOthers])
                try session.setActive(true, options: [])
            } catch {
                // Gracefully degrade on Simulator or restricted routes without stalling UI
            }

            guard genLock.withLock({ $0 }) == startGen else { return }

            let newEngine = AVAudioEngine()
            let hwRate = newEngine.outputNode.outputFormat(forBus: 0).sampleRate
            let resolvedRate = hwRate > 8_000 ? hwRate : 44_100
            guard let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: resolvedRate, channels: 2) else {
                return
            }

            let newDSP = StudioSongDSPState(sampleRate: resolvedRate)
            let newSource = AVAudioSourceNode(format: stereoFormat) { _, _, frameCount, audioBufferList -> OSStatus in
                newDSP.render(frameCount: Int(frameCount), audioBufferList: audioBufferList)
                return noErr
            }

            newEngine.attach(newSource)
            newEngine.connect(newSource, to: newEngine.mainMixerNode, format: stereoFormat)
            newEngine.mainMixerNode.outputVolume = 0.78

            do {
                guard genLock.withLock({ $0 }) == startGen else {
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                newEngine.prepare()
                try newEngine.start()
                // Guard against a stop/background race that arrived while AVAudioEngine.start() ran
                guard genLock.withLock({ $0 }) == startGen else {
                    newDSP.requestClearAll()
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                coreRef.engine = newEngine
                coreRef.sourceNode = newSource
                coreRef.dspState = newDSP
                coreRef.isRunning = true
                rateLock.withLock { $0 = resolvedRate }
                dspLock.withLock { $0 = newDSP }
            } catch {
                newEngine.stop()
                newEngine.reset()
                coreRef.engine = nil
                coreRef.sourceNode = nil
                coreRef.dspState = nil
                coreRef.isRunning = false
                dspLock.withLock { $0 = nil }
            }
        }
    }

    func trigger(_ events: [StudioSynthTriggerEvent]) {
        guard isDesiredActive, !events.isEmpty else { return }
        if let dsp = activeDSPLock.withLock({ $0 }) {
            dsp.enqueue(events)
            return
        }
        // Cold-start path: serialize immediately behind in-flight audioQueue engine start so beat 0 plays cleanly
        let expectedGen = generationLock.withLock { $0 }
        let coreRef = core
        let genLock = generationLock
        audioQueue.async {
            guard genLock.withLock({ $0 }) == expectedGen, coreRef.isRunning else { return }
            coreRef.dspState?.enqueue(events)
        }
    }

    /// Plays a gentle instant preview note when the user paints on the sequencer while paused,
    /// then automatically tears down `AVAudioEngine` after 1.8s of silence to preserve 0% idle CPU.
    func audition(_ event: StudioSynthTriggerEvent, keepAliveForPlayback: Bool) {
        if !isDesiredActive {
            prepareAndStartIfPossible()
        }
        trigger([event])

        if !keepAliveForPlayback {
            auditionAutoStopTask?.cancel()
            auditionAutoStopTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                guard !Task.isCancelled else { return }
                self?.stopAndRelease()
            }
        }
    }

    func stopAndRelease() {
        auditionAutoStopTask?.cancel()
        auditionAutoStopTask = nil
        isDesiredActive = false
        generationLock.withLock { $0 &+= 1 }
        let oldDSP = activeDSPLock.withLock { dsp -> StudioSongDSPState? in
            let prev = dsp
            dsp = nil
            return prev
        }
        oldDSP?.requestClearAll()

        let coreRef = core
        audioQueue.async {
            coreRef.dspState?.requestClearAll()
            coreRef.engine?.stop()
            coreRef.engine?.reset()
            coreRef.engine = nil
            coreRef.sourceNode = nil
            coreRef.dspState = nil
            coreRef.isRunning = false
        }
    }
}

/// Snapshot of current song composition synced into `SongPlaybackClock` without triggering view invalidations.
private struct StudioPlaybackSnapshot: Sendable {
    var bars: [StudioSongBar] = StudioSongTemplates.preludeDMinor
    var scale: StudioMusicalScale = .dMinorPentatonic
    var bpm: Int = 104
    var mutedInstruments: Set<StudioInstrument> = []
    var soloedInstruments: Set<StudioInstrument> = []
    var activeTransforms: [StudioSongTransform] = []
    var loopSingleBar: Bool = false
    var focusedBarIndex: Int = 0

    func isAudible(_ instrument: StudioInstrument) -> Bool {
        if !soloedInstruments.isEmpty {
            return soloedInstruments.contains(instrument)
        }
        return !mutedInstruments.contains(instrument)
    }

    var hasSwing: Bool { activeTransforms.contains(.swing) }
    var hasEvery2Rev: Bool { activeTransforms.contains(.every2Rev) }
    var hasArp: Bool { activeTransforms.contains(.arp) }
    var hasHalfTime: Bool { activeTransforms.contains(.halfTime) }
    var transposeSemitones: Int { activeTransforms.contains(.transposePlus2) ? 2 : 0 }
}

/// Isolated 120fps playback clock observed ONLY by `SongPlayheadCanvas`, `SongPlayTransportButton`,
/// `SongPlaybackReadoutBadge`, and `SongBarPlayingBeacon` — guarantees ZERO scrolling or parent view invalidation!
@MainActor
@Observable
private final class SongPlaybackClock {
    var isPlaying: Bool = false
    var currentBar: Int = 0
    var currentStep: Int = 0
    var activeDisplayStep: Int = 0
    var stepPulseCount: Int = 0

    @ObservationIgnored private var playbackTask: Task<Void, Never>?
    @ObservationIgnored private let synthEngine = StudioSongSynthEngine()
    @ObservationIgnored private var snapshot = StudioPlaybackSnapshot()

    func sync(_ newSnapshot: StudioPlaybackSnapshot) {
        self.snapshot = newSnapshot
    }

    func auditionCell(instrument: StudioInstrument, rowValue: Int) {
        let transpose = snapshot.transposeSemitones
        let event: StudioSynthTriggerEvent
        if instrument == .drums {
            let voice = StudioDrumVoice(rawValue: rowValue) ?? .kick
            event = StudioSynthTriggerEvent(
                instrument: .drums,
                frequency: 0,
                drumVoice: voice,
                velocity: 0.72,
                pan: Self.drumPan(for: voice),
                durationScale: 1.0,
                delaySamples: 0
            )
        } else {
            let midi = snapshot.scale.midiNote(forDegree: rowValue, instrument: instrument, transposeSemitones: transpose)
            let freq = StudioMusicalScale.frequency(forMidi: midi)
            event = StudioSynthTriggerEvent(
                instrument: instrument,
                frequency: freq,
                drumVoice: .kick,
                velocity: 0.78,
                pan: Self.melodicPan(for: instrument, degree: rowValue),
                durationScale: snapshot.hasHalfTime ? 1.35 : 1.0,
                delaySamples: 0
            )
        }
        synthEngine.audition(event, keepAliveForPlayback: isPlaying)
    }

    func start(fromBar startBar: Int) {
        stop()
        synthEngine.prepareAndStartIfPossible()
        let clampedBar = min(max(startBar, 0), 3)
        currentBar = clampedBar
        currentStep = 0
        activeDisplayStep = StudioPureEvaluator.sourceStepIndex(
            playbackStep: 0,
            barIndex: clampedBar,
            every2Rev: snapshot.hasEvery2Rev
        )
        isPlaying = true

        playbackTask = Task { @MainActor [weak self] in
            let clock = ContinuousClock()
            var nextTick = clock.now
            var barCursor = clampedBar
            var stepCursor = 0

            while !Task.isCancelled {
                guard let self, self.isPlaying else { break }
                let cfg = self.snapshot

                if cfg.loopSingleBar {
                    barCursor = min(max(cfg.focusedBarIndex, 0), 3)
                }

                let sourceStep = StudioPureEvaluator.sourceStepIndex(
                    playbackStep: stepCursor,
                    barIndex: barCursor,
                    every2Rev: cfg.hasEvery2Rev
                )

                self.currentBar = barCursor
                self.currentStep = stepCursor
                self.activeDisplayStep = sourceStep
                self.stepPulseCount &+= 1

                let events = Self.collectEvents(
                    forBar: barCursor,
                    sourceStep: sourceStep,
                    config: cfg,
                    sampleRate: self.synthEngine.sampleRate
                )
                self.synthEngine.trigger(events)

                let baseStepSeconds = 60.0 / Double(max(cfg.bpm, 60)) / 4.0
                let tempoMultiplier = cfg.hasHalfTime ? 2.0 : 1.0
                let swingFactor: Double = cfg.hasSwing
                    ? ((stepCursor % 2 == 0) ? 1.22 : 0.78)
                    : 1.0
                let stepDuration = baseStepSeconds * tempoMultiplier * swingFactor

                nextTick += .seconds(stepDuration)
                try? await Task.sleep(until: nextTick, clock: clock)
                guard !Task.isCancelled else { break }

                stepCursor += 1
                if stepCursor >= 16 {
                    stepCursor = 0
                    if !self.snapshot.loopSingleBar {
                        barCursor = (barCursor + 1) % 4
                    }
                }
            }
        }
    }

    func stop() {
        playbackTask?.cancel()
        playbackTask = nil
        isPlaying = false
        synthEngine.stopAndRelease()
    }

    nonisolated private static func melodicPan(for instrument: StudioInstrument, degree: Int) -> Float {
        switch instrument {
        case .lead:
            return 0.12
        case .piano:
            // Subtle natural stereo piano keybed spread
            return Float(-0.22 + (Double(degree) / 7.0) * 0.34)
        case .bass:
            return 0.0
        case .pad:
            return 0.0
        case .drums:
            return 0.0
        }
    }

    nonisolated private static func drumPan(for voice: StudioDrumVoice) -> Float {
        switch voice {
        case .kick: return 0.0
        case .snare: return -0.04
        case .hat: return 0.18
        case .rim: return -0.16
        case .clap: return 0.12
        }
    }

    nonisolated fileprivate static func collectEvents(
        forBar barIndex: Int,
        sourceStep: Int,
        config: StudioPlaybackSnapshot,
        sampleRate: Double
    ) -> [StudioSynthTriggerEvent] {
        guard config.bars.indices.contains(barIndex) else { return [] }
        let bar = config.bars[barIndex]
        let durationScale = config.hasHalfTime ? 1.45 : 1.0
        let transpose = config.transposeSemitones
        var events: [StudioSynthTriggerEvent] = []
        events.reserveCapacity(12)

        for instrument in StudioInstrument.allCases {
            guard config.isAudible(instrument) else { continue }
            let rawPattern = bar[instrument]

            if instrument == .drums {
                let voices = rawPattern.steps[sourceStep]
                for rawVoice in voices {
                    guard let drum = StudioDrumVoice(rawValue: rawVoice) else { continue }
                    let accentVel: Float = (sourceStep % 4 == 0) ? 0.88 : 0.72
                    events.append(
                        StudioSynthTriggerEvent(
                            instrument: .drums,
                            frequency: 0,
                            drumVoice: drum,
                            velocity: accentVel,
                            pan: drumPan(for: drum),
                            durationScale: 1.0,
                            delaySamples: 0
                        )
                    )
                }
            } else {
                let eval = StudioPureEvaluator.evaluateArp(
                    pattern: rawPattern,
                    instrument: instrument,
                    arpEnabled: config.hasArp
                )
                let combined = eval.primary[sourceStep].union(eval.arpEchoes[sourceStep]).sorted()
                guard !combined.isEmpty else { continue }

                // Gentle polyphonic gain compensation so 4-note chords never overpower solo notes
                let polyScale: Float = combined.count > 1
                    ? (1.0 / sqrt(Float(combined.count) * 0.72))
                    : 1.0
                let baseVelocity: Float = (instrument == .pad) ? 0.74 : 0.84

                for (chordIdx, degree) in combined.enumerated() {
                    let midi = config.scale.midiNote(
                        forDegree: degree,
                        instrument: instrument,
                        transposeSemitones: transpose
                    )
                    let freq = StudioMusicalScale.frequency(forMidi: midi)
                    // Micro-harp roll on simultaneous chord tones when arp is active
                    let microDelay = (config.hasArp && combined.count > 1)
                        ? Int(sampleRate * 0.028 * Double(chordIdx))
                        : 0
                    events.append(
                        StudioSynthTriggerEvent(
                            instrument: instrument,
                            frequency: freq,
                            drumVoice: .kick,
                            velocity: min(1.0, baseVelocity * polyScale),
                            pan: melodicPan(for: instrument, degree: degree),
                            durationScale: durationScale,
                            delaySamples: microDelay
                        )
                    )
                }
            }
        }
        return events
    }
}

// MARK: - Instrument 04 Main Workspace View

private enum StrudelStudioLoopMode: String, CaseIterable, Identifiable, Hashable {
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

private struct StrudelDestructiveDialogsModifier: ViewModifier {
    @Binding var showClearWholeSong: Bool
    @Binding var pendingClearSlot: StudioDraftSlot?
    let onConfirmClearWholeSong: () -> Void
    let onConfirmClearSlot: (StudioDraftSlot) -> Void

    private var slotDialogPresented: Binding<Bool> {
        Binding(
            get: { pendingClearSlot != nil },
            set: { presented in
                if !presented {
                    pendingClearSlot = nil
                }
            }
        )
    }

    private var slotDialogTitle: String {
        if let slot = pendingClearSlot {
            return "清空\(slot.title)已保存的草稿？"
        }
        return "清空槽位草稿？"
    }

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "清空整首 4 小节曲目？",
                isPresented: $showClearWholeSong,
                titleVisibility: .visible
            ) {
                Button("清空整曲", role: .destructive) {
                    onConfirmClearWholeSong()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将清空当前全部 4 小节的音符与鼓点编排，此操作无法撤销。")
            }
            .confirmationDialog(
                slotDialogTitle,
                isPresented: slotDialogPresented,
                titleVisibility: .visible,
                presenting: pendingClearSlot
            ) { slot in
                Button("清空\(slot.title)", role: .destructive) {
                    onConfirmClearSlot(slot)
                    pendingClearSlot = nil
                }
                Button("取消", role: .cancel) {
                    pendingClearSlot = nil
                }
            } message: { slot in
                Text("将永久删除\(slot.title)中保存的编曲草稿。")
            }
    }
}

public struct StrudelSongStudioView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var bars: [StudioSongBar] = StudioSongTemplates.preludeDMinor
    @State private var activeStarter: StudioSongStarter = .preludeDMinor
    @State private var isUserEdited: Bool = false
    @State private var editingBarIndex: Int = 2 // Open directly on Bar 3 so users immediately see the rich Lead + Chord + Bass groove!
    @State private var selectedInstrument: StudioInstrument = .lead
    @State private var selectedScale: StudioMusicalScale = .dMinorPentatonic
    @State private var bpm: Int = 104
    @State private var loopSingleBar: Bool = false
    @State private var mutedInstruments: Set<StudioInstrument> = []
    @State private var soloedInstruments: Set<StudioInstrument> = []
    @State private var activeTransforms: [StudioSongTransform] = []

    /// Strictly isolated 120fps clock: NEVER read in parent `body`!
    @State private var playbackClock = SongPlaybackClock()

    // Draft persistence, 3 persistent slots, WAV offline render & debounced syntax highlighting state
    @State private var activeSlot: StudioDraftSlot = .slot1
    @State private var isRenderingWAV: Bool = false
    @State private var exportedWAVItem: StudioExportedWAVItem? = nil
    @State private var wavExportTask: Task<Void, Never>? = nil
    @State private var didRestoreDraft: Bool = false
    @State private var lastPersistedDraftJSON: String? = nil
    @State private var draftSaveTask: Task<Void, Never>? = nil
    @State private var highlightedStrudelCode: AttributedString = AttributedString("")
    @State private var highlightDebounceTask: Task<Void, Never>? = nil
    @State private var showClearWholeSongConfirmation: Bool = false
    @State private var pendingClearSlot: StudioDraftSlot? = nil

    private static let bpmPresets: [Int] = [88, 104, 118, 132]

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900 && horizontalSizeClass != .compact
    }

    private var isCompactNarrow: Bool {
        horizontalSizeClass == .compact || (playgroundWidth > 0 && playgroundWidth < 520)
    }

    private var currentBar: StudioSongBar {
        bars[min(max(editingBarIndex, 0), 3)]
    }

    private var transposeSemitones: Int {
        activeTransforms.contains(.transposePlus2) ? 2 : 0
    }

    private var hasArp: Bool {
        activeTransforms.contains(.arp)
    }

    private var hasEvery2Rev: Bool {
        activeTransforms.contains(.every2Rev)
    }

    public var body: some View {
        let activeBar = currentBar
        let activePattern = activeBar[selectedInstrument]
        let arpEval = StudioPureEvaluator.evaluateArp(
            pattern: activePattern,
            instrument: selectedInstrument,
            arpEnabled: hasArp
        )
        let ghostSteps = computeHarmonicGhostSteps(in: activeBar, excluding: selectedInstrument)

        VStack(alignment: .leading, spacing: 16) {
            // 1. Song Masthead, Starter Switchers & Transport Strip
            songHeaderAndTransportPlate

            // 2. 4-Bar Arrangement Strip + Scale Picker & Bar Actions
            arrangementAndScaleSection

            // 3. 5-Instrument Track Mixer Bar (主奏 | 电钢 | 贝斯 | 弦乐 | 鼓组)
            trackMixerSection(activeBar: activeBar)

            // 4. 120fps Single-Canvas Interactive Piano Roll / Drum Sequencer
            sequencerStageSection(
                activePattern: activePattern,
                arpPrimarySteps: arpEval.primary,
                arpEchoSteps: arpEval.arpEchoes,
                ghostSteps: ghostSteps
            )

            HairlineDivider()

            // 5. Pure-Function Song Combinators + Live Haskell / Strudel `stack [ ... ]` Code Well
            combinatorsAndCodeWellSection
        }
        .onAppear {
            restoreDraftIfNeeded()
            syncClockSnapshot()
            if highlightedStrudelCode.characters.isEmpty {
                refreshHighlightedCodeImmediately()
            }
        }
        .onChange(of: bars) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: selectedScale) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: bpm) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: loopSingleBar) { _, _ in
            syncClockSnapshot()
            scheduleDraftSave()
        }
        .onChange(of: editingBarIndex) { _, _ in
            syncClockSnapshot()
            scheduleDraftSave()
        }
        .onChange(of: selectedInstrument) { _, _ in
            scheduleDraftSave()
        }
        .onChange(of: mutedInstruments) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: soloedInstruments) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: activeTransforms) { _, _ in
            syncClockSnapshot()
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onChange(of: activeStarter) { _, _ in
            scheduleCodeHighlightUpdate()
            scheduleDraftSave()
        }
        .onDisappear {
            playbackClock.stop()
            wavExportTask?.cancel()
            wavExportTask = nil
            isRenderingWAV = false
            highlightDebounceTask?.cancel()
            highlightDebounceTask = nil
            flushPendingDraftSave()
        }
        .sheet(item: $exportedWAVItem) { item in
            StudioActivityShareSheet(url: item.url)
                .ignoresSafeArea()
        }
        .modifier(
            StrudelDestructiveDialogsModifier(
                showClearWholeSong: $showClearWholeSongConfirmation,
                pendingClearSlot: $pendingClearSlot,
                onConfirmClearWholeSong: clearWholeSong,
                onConfirmClearSlot: clearSlot
            )
        )
        .background(ReductionActiveModeAudioGuard {
            playbackClock.stop()
            flushPendingDraftSave()
        })
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                playbackClock.stop()
                flushPendingDraftSave()
            }
        }
        .onChange(of: store.reductionSubmode) { _, mode in
            if mode != .playgrounds {
                playbackClock.stop()
                flushPendingDraftSave()
            }
        }
        .onChange(of: store.selectedPlayground) { _, kind in
            if kind != .songStudio {
                playbackClock.stop()
                flushPendingDraftSave()
            }
        }
    }

    @ViewBuilder
    private var combinatorsAndCodeWellSection: some View {
        if isWideLandscape {
            HStack(alignment: .top, spacing: 24) {
                combinatorsSection
                    .frame(width: min(max(playgroundWidth * 0.36, 310), 388), alignment: .topLeading)

                strudelCodeWellSection
                    .padding(.leading, 24)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 0.5)
                    }
            }
        } else {
            VStack(alignment: .leading, spacing: 18) {
                combinatorsSection
                HairlineDivider()
                strudelCodeWellSection
            }
        }
    }

    // MARK: Section 1 — Song Header, Starters & Hardware Transport

    private var songHeaderAndTransportPlate: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Top row: Active Song Title + Starter Template Switchers
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    songTitleGroup
                    Spacer(minLength: 8)
                    starterSwitcherStrip
                }

                VStack(alignment: .leading, spacing: 10) {
                    songTitleGroup
                    starterSwitcherStrip
                }
            }

            // Bottom row: Primary Play/Stop + Live Position Badge + Loop Mode + BPM + Offline WAV Export
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    SongPlayTransportButton(
                        clock: playbackClock,
                        onStart: {
                            playbackClock.start(fromBar: loopSingleBar ? editingBarIndex : 0)
                        }
                    )
                    SongPlaybackReadoutBadge(
                        clock: playbackClock,
                        loopSingleBar: loopSingleBar
                    )
                    Spacer(minLength: 6)
                    loopModeToggle
                    studioBpmStepper
                    wavExportButton
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        SongPlayTransportButton(
                            clock: playbackClock,
                            onStart: {
                                playbackClock.start(fromBar: loopSingleBar ? editingBarIndex : 0)
                            }
                        )
                        SongPlaybackReadoutBadge(
                            clock: playbackClock,
                            loopSingleBar: loopSingleBar
                        )
                        Spacer(minLength: 0)
                        wavExportButton
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            loopModeToggle
                            Spacer(minLength: 4)
                            studioBpmStepper
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            loopModeToggle
                            ScrollView(.horizontal, showsIndicators: false) {
                                studioBpmStepper
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
    }

    private var songTitleGroup: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(activeStarter.songTitle)
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            Text(isUserEdited ? "已编修 · \(selectedScale.displayName)" : activeStarter.songSubtitle)
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
        }
    }

    private var starterSwitcherStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                draftSlotsPillBar
                templatePickerMenu
            }
        }
    }

    /// 3 Persistent Draft Slots (曲目 1 / 曲目 2 / 曲目 3) backed by `store.strudelStudioSlotsJSON`.
    private var draftSlotsPillBar: some View {
        HStack(spacing: 2) {
            ForEach(StudioDraftSlot.allCases) { slot in
                let isSelected = activeSlot == slot
                let hasSaved = store.strudelStudioSlotsJSON[slot.rawValue] != nil
                Button {
                    selectOrLoadSlot(slot)
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(hasSaved ? palette.verified : palette.mutedInk.opacity(0.32))
                            .frame(width: 5.5, height: 5.5)
                        Text(slot.title)
                            .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                            .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.secondaryInk)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: EditorialMetrics.minTapTarget - 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(isSelected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                    )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .contextMenu {
                    Button {
                        saveCurrentToSlot(slot)
                    } label: {
                        Label("保存当前编曲至\(slot.title)", systemImage: "square.and.arrow.down")
                    }
                    if hasSaved {
                        Button(role: .destructive) {
                            StudioHaptics.tap()
                            pendingClearSlot = slot
                        } label: {
                            Label("清空\(slot.title)", systemImage: "trash")
                        }
                    }
                }
                .accessibilityLabel("\(slot.title)\(hasSaved ? "，已保存草稿" : "，空槽位")")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            Button {
                saveCurrentToSlot(activeSlot)
            } label: {
                Image(systemName: "square.and.arrow.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.accent)
                    .frame(minWidth: EditorialMetrics.minTapTarget - 4, minHeight: EditorialMetrics.minTapTarget - 4)
            }
            .buttonStyle(StudioTactileButtonStyle())
            .accessibilityLabel("保存当前曲目到\(activeSlot.title)")
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(palette.linen))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))
    }

    /// Compact Musical Template Menu (4 Curated Presets + Default & Blank).
    private var templatePickerMenu: some View {
        Menu {
            Section("精选音乐模板") {
                ForEach(StudioSongStarter.curatedTemplates) { starter in
                    Button {
                        loadStarter(starter)
                    } label: {
                        Label(
                            starter.pickerLabel,
                            systemImage: (activeStarter == starter && !isUserEdited) ? "checkmark" : "music.note"
                        )
                    }
                }
            }
            Divider()
            Button {
                loadStarter(.preludeDMinor)
            } label: {
                Label(StudioSongStarter.preludeDMinor.pickerLabel, systemImage: "sparkles")
            }
            Button {
                loadStarter(.blankCanvas)
            } label: {
                Label(StudioSongStarter.blankCanvas.pickerLabel, systemImage: "square.dashed")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "music.note.list")
                    .font(.caption.weight(.semibold))
                Text("模板")
                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.mutedInk)
            }
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: EditorialMetrics.minTapTarget)
            .background(Capsule(style: .continuous).fill(palette.elevatedSurface))
            .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.75))
        }
        .accessibilityIdentifier("strudel_template_menu")
        .accessibilityLabel("切换音乐模板")
    }

    private var wavExportButton: some View {
        Button {
            exportWAVOffline()
        } label: {
            HStack(spacing: 5) {
                if isRenderingWAV {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                }
                Text(isRenderingWAV ? "渲染中" : "导出 WAV")
                    .font(EditorialFonts.scaled(12, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialOutlineButtonStyle(compact: true))
        .disabled(isRenderingWAV)
        .accessibilityIdentifier("strudel_export_wav_button")
        .accessibilityLabel("离线渲染并导出 4 小节 WAV 音频")
    }

    private var loopModeToggle: some View {
        StudioLiquidSegmentedControl(
            options: StrudelStudioLoopMode.allCases,
            selection: loopSingleBar ? .singleBar : .fullSong,
            style: .compact,
            accessibilityTitle: "播放循环模式",
            title: \.title,
            accessibilityId: { mode in
                mode == .fullSong ? "strudel_loop_full" : "strudel_loop_single"
            },
            onSelect: { newMode in
                let targetSingleBar = (newMode == .singleBar)
                guard loopSingleBar != targetSingleBar else { return }
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    loopSingleBar = targetSingleBar
                }
            }
        )
    }

    private var studioBpmStepper: some View {
        HStack(spacing: 1) {
            ForEach(Self.bpmPresets, id: \.self) { value in
                let selected = bpm == value
                Button {
                    StudioHaptics.selection()
                    bpm = value
                } label: {
                    Text("\(value)")
                        .font(EditorialFonts.scaledCode(11.5, weight: selected ? .bold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(selected ? palette.tintedSelectionInk : palette.secondaryInk)
                        .frame(minWidth: EditorialMetrics.minTapTarget - 4, minHeight: EditorialMetrics.minTapTarget - 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selected ? palette.tintedSelectionFill : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(selected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("\(value) BPM")
            }

            Text("BPM")
                .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 8)
        }
        .padding(.vertical, 2)
        .padding(.leading, 2)
        .background(Capsule(style: .continuous).fill(palette.linen))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))
    }

    // MARK: Section 2 — 4-Bar Arrangement Timeline & Scale / Creative Bar Actions

    private var arrangementAndScaleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 4 Arrangement Bar Cards (2×2 grid on compact iPhone so each card breathes cleanly; 4-across on wide)
            if isCompactNarrow {
                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        barArrangementCard(barIndex: 0)
                        barArrangementCard(barIndex: 1)
                    }
                    HStack(spacing: 8) {
                        barArrangementCard(barIndex: 2)
                        barArrangementCard(barIndex: 3)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { barIdx in
                        barArrangementCard(barIndex: barIdx)
                    }
                }
            }

            // Scale Picker + Per-Bar Creative Actions
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    scalePickerContent
                    Spacer(minLength: 6)
                    barCreativeActionsContent
                }

                VStack(alignment: .leading, spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        scalePickerContent
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        barCreativeActionsContent
                    }
                }
            }
        }
    }

    private func barArrangementCard(barIndex: Int) -> some View {
        let isEditing = editingBarIndex == barIndex
        let bar = bars[barIndex]
        let sectionTag = StudioSongTemplates.barSectionTags[barIndex]
        let isReversedBar = hasEvery2Rev && (barIndex % 2 == 1)

        return Button {
            guard editingBarIndex != barIndex else { return }
            StudioHaptics.selection()
            EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                editingBarIndex = barIndex
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) {
                    Text("Bar \(barIndex + 1)")
                        .font(EditorialFonts.scaledCode(12, weight: .bold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(isEditing ? palette.tintedSelectionInk : palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Text(isReversedBar ? "rev" : sectionTag)
                        .font(EditorialFonts.scaled(10.5, weight: .medium, scale: fontScale))
                        .foregroundStyle(isReversedBar ? palette.tintedSelectionInk : palette.mutedInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Spacer(minLength: 2)

                    SongBarPlayingBeacon(clock: playbackClock, barIndex: barIndex)
                }

                // Mini 5-instrument activity strip (instant visual song structure map)
                HStack(spacing: 3) {
                    ForEach(StudioInstrument.allCases) { inst in
                        let hasNotes = !bar[inst].isEmpty
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(hasNotes ? inst.accentColor(in: palette) : palette.linen)
                            .frame(height: 4)
                            .opacity(hasNotes ? (isAudibleInMixer(inst) ? 0.92 : 0.25) : 0.7)
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .fill(isEditing ? palette.tintedSelectionFill : palette.folio)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                    .strokeBorder(
                        isEditing ? palette.tintedSelectionBorder : palette.hairline,
                        lineWidth: isEditing ? 1.0 : 0.7
                    )
            )
            .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
        }
        .buttonStyle(StudioTactileButtonStyle())
        .accessibilityLabel("小节 Bar \(barIndex + 1) \(sectionTag)，共 \(bar.totalNoteCount) 个音符")
        .accessibilityAddTraits(isEditing ? .isSelected : [])
    }

    private var scalePickerContent: some View {
        HStack(spacing: 6) {
            Image(systemName: "music.quarternote.3")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.mutedInk)
                .padding(.trailing, 2)
                .accessibilityHidden(true)

            ForEach(StudioMusicalScale.allCases) { scale in
                let isSelected = selectedScale == scale
                Button {
                    guard selectedScale != scale else { return }
                    StudioHaptics.selection()
                    selectedScale = scale
                } label: {
                    Text(scale.displayName)
                        .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                        .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 11)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isSelected ? 1.0 : 0.7
                                )
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("切换音阶 \(scale.displayName)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var barCreativeActionsContent: some View {
        HStack(spacing: 6) {
            Button {
                copyCurrentBarToNext()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.right.doc.on.clipboard")
                        .font(.caption2.weight(.semibold))
                    Text("复制到下节")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("复制当前小节到下一节")

            Button {
                clearCurrentBar()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "eraser")
                        .font(.caption2.weight(.semibold))
                    Text("清空本节")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true))
            .accessibilityLabel("清空当前小节全部乐器")

            StudioResetButton(
                title: "重置默认模板",
                reduceMotion: reduceMotion,
                accessibilityLabel: "重置默认示范曲模板"
            ) {
                loadStarter(.preludeDMinor, fireHaptics: false)
            }

            Button {
                StudioHaptics.tap()
                showClearWholeSongConfirmation = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "trash")
                        .font(.caption2.weight(.semibold))
                    Text("清空整曲")
                        .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                }
            }
            .buttonStyle(EditorialOutlineButtonStyle(compact: true, tint: palette.vermilion))
            .accessibilityLabel("清空整首 4 小节曲目")
        }
    }

    // MARK: Section 3 — 5-Instrument Track Mixer Bar

    private func trackMixerSection(activeBar: StudioSongBar) -> some View {
        let isCompactWidth = playgroundWidth > 0 && playgroundWidth < 720

        return Group {
            if isCompactWidth {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(StudioInstrument.allCases) { inst in
                            mixerChannelCard(instrument: inst, bar: activeBar)
                                .frame(width: 146)
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ForEach(StudioInstrument.allCases) { inst in
                        mixerChannelCard(instrument: inst, bar: activeBar)
                    }
                }
            }
        }
    }

    private func mixerChannelCard(instrument: StudioInstrument, bar: StudioSongBar) -> some View {
        let isSelected = selectedInstrument == instrument
        let isMuted = mutedInstruments.contains(instrument)
        let isSoloed = soloedInstruments.contains(instrument)
        let isAudible = isAudibleInMixer(instrument)
        let barCount = bar[instrument].noteCount
        let songHasNotes = bars.contains { !$0[instrument].isEmpty }
        let toneColor = instrument.accentColor(in: palette)

        return VStack(alignment: .leading, spacing: 8) {
            // Primary select area
            Button {
                StudioHaptics.selection()
                EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                    selectedInstrument = instrument
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(songHasNotes ? toneColor : palette.hairline)
                        .frame(width: 7, height: 7)
                        .opacity(isAudible ? 1.0 : 0.30)

                    Text(instrument.shortName)
                        .font(EditorialFonts.scaled(13.5, weight: isSelected ? .bold : .semibold, scale: fontScale))
                        .foregroundStyle(isSelected ? toneColor : palette.ink)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    Text(barCount > 0 ? "\(barCount)" : "·")
                        .font(EditorialFonts.scaledCode(11, weight: .semibold, scale: fontScale).monospacedDigit())
                        .foregroundStyle(barCount > 0 ? (isSelected ? toneColor : palette.secondaryInk) : palette.mutedInk)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(instrument.fullName)，当前小节 \(barCount) 个音符")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            mixerMuteSoloControls(instrument: instrument, isMuted: isMuted, isSoloed: isSoloed)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .fill(isSelected ? toneColor.opacity(palette.isDark ? 0.16 : 0.09) : palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                .strokeBorder(isSelected ? toneColor : palette.hairline, lineWidth: isSelected ? 1.25 : 0.7)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.sm, palette: palette)
        .opacity(isAudible ? 1.0 : 0.56)
    }

    private func mixerMuteSoloControls(
        instrument: StudioInstrument,
        isMuted: Bool,
        isSoloed: Bool
    ) -> some View {
        HStack(spacing: 5) {
            Text(instrument.codeName)
                .font(EditorialFonts.scaledCode(10, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            Spacer(minLength: 2)

            Button {
                toggleMute(instrument)
            } label: {
                Text("M")
                    .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(isMuted ? palette.accentForeground : palette.secondaryInk)
                    .frame(width: 28, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(isMuted ? palette.vermilion : palette.linen)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle())
            .accessibilityLabel(isMuted ? "取消静音 \(instrument.shortName)" : "静音 \(instrument.shortName)")

            Button {
                toggleSolo(instrument)
            } label: {
                Text("S")
                    .font(EditorialFonts.scaledCode(10.5, weight: .bold, scale: fontScale))
                    .foregroundStyle(isSoloed ? palette.tintedSelectionInk : palette.secondaryInk)
                    .frame(width: 28, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .fill(isSoloed ? palette.tintedSelectionFill : palette.linen)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.xs, style: .continuous)
                            .strokeBorder(isSoloed ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(StudioTactileButtonStyle())
            .accessibilityLabel(isSoloed ? "取消独奏 \(instrument.shortName)" : "独奏 \(instrument.shortName)")
        }
    }

    // MARK: Section 4 — 120fps Single-Canvas Piano Roll / Drum Sequencer

    private func sequencerStageSection(
        activePattern: StudioTrackPattern,
        arpPrimarySteps: [Set<Int>],
        arpEchoSteps: [Set<Int>],
        ghostSteps: [Set<Int>]
    ) -> some View {
        let isReversedActiveBar = hasEvery2Rev && (editingBarIndex % 2 == 1)

        return VStack(alignment: .leading, spacing: 8) {
            // Crisp sequencer header bar
            HStack(alignment: .center, spacing: 8) {
                Circle()
                    .fill(selectedInstrument.accentColor(in: palette))
                    .frame(width: 8, height: 8)

                Text("Bar \(editingBarIndex + 1) · \(selectedInstrument.fullName)")
                    .font(EditorialFonts.scaled(13.5, weight: .semibold, scale: fontScale))
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)

                if isReversedActiveBar {
                    EditorialBadge("every 2 rev 倒序播放", tone: .accent)
                } else if hasArp && selectedInstrument.isMelodic {
                    EditorialBadge("arp 琶音展开中", tone: .verified)
                }

                Spacer(minLength: 6)

                if !activePattern.isEmpty {
                    Button {
                        clearCurrentTrackInBar()
                    } label: {
                        Text("清本轨")
                            .font(EditorialFonts.scaled(11.5, weight: .medium, scale: fontScale))
                    }
                    .buttonStyle(EditorialGhostButtonStyle())
                    .accessibilityLabel("清空当前小节的\(selectedInstrument.shortName)音轨")
                }
            }

            // Unified GPU Piano Roll / Drum Grid Canvas + Isolated 120fps Playhead Overlay
            SongSequencerStage(
                instrument: selectedInstrument,
                scale: selectedScale,
                transposeSemitones: transposeSemitones,
                baseSteps: activePattern.steps,
                arpPrimarySteps: arpPrimarySteps,
                arpEchoSteps: arpEchoSteps,
                ghostSteps: ghostSteps,
                hasArp: hasArp,
                editingBarIndex: editingBarIndex,
                playbackClock: playbackClock,
                onSetCell: { step, rowValue, active in
                    setNote(step: step, rowValue: rowValue, active: active)
                },
                onToggleCell: { step, rowValue in
                    toggleNote(step: step, rowValue: rowValue)
                }
            )
        }
    }

    // MARK: Section 5 — Pure-Function Song Combinators & Live Haskell/Strudel Code

    private var combinatorsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("纯函数编曲变换器")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer()

                if !activeTransforms.isEmpty {
                    Button {
                        StudioHaptics.tap()
                        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                            activeTransforms.removeAll()
                        }
                    } label: {
                        Text("清空变换")
                            .font(EditorialFonts.scaled(12, weight: .medium, scale: fontScale))
                    }
                    .buttonStyle(EditorialGhostButtonStyle())
                }
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(StudioSongTransform.allCases) { transform in
                    let isActive = activeTransforms.contains(transform)
                    Button {
                        toggleTransform(transform)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "plus.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.accent)

                            Text(transform.haskellCode)
                                .font(EditorialFonts.scaledCode(12, weight: isActive ? .bold : .semibold, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.ink)

                            Text(transform.chineseCaption)
                                .font(EditorialFonts.scaled(11, weight: .medium, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk.opacity(0.82) : palette.mutedInk)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: EditorialMetrics.minTapTarget)
                        .background(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .fill(isActive ? palette.tintedSelectionFill : palette.elevatedSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                                .strokeBorder(
                                    isActive ? palette.tintedSelectionBorder : palette.hairline,
                                    lineWidth: isActive ? 1.0 : 0.75
                                )
                        )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .accessibilityLabel("切换纯函数编曲变换 \(transform.haskellCode) \(transform.chineseCaption)")
                    .accessibilityAddTraits(isActive ? .isSelected : [])
                }
            }
        }
    }

    private var strudelCodeWellSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("stack :: [Pattern a] -> Pattern a")
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            VStack(alignment: .leading, spacing: 6) {
                Text(highlightedStrudelCode)
                    .font(EditorialFonts.scaledCode(12.5, weight: .medium, scale: fontScale))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .fill(palette.codeWell)
            )
            .overlay(
                RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 0.75)
            )
            .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        }
    }

    // MARK: Pure Code Generation & Song Editing Logic

    private var generatedStrudelHaskellCode: String {
        let effectiveBpm = activeTransforms.contains(.halfTime) ? bpm / 2 : bpm
        var lines: [String] = []
        lines.append("-- \(activeStarter.songTitle) · \(selectedScale.displayName) · \(effectiveBpm) BPM")
        lines.append("song :: Pattern ControlMap")

        let headerPrefix: String
        if activeTransforms.isEmpty {
            headerPrefix = "song = stack"
        } else {
            let chain = activeTransforms.reversed().map(\.haskellCode).joined(separator: " . ")
            headerPrefix = "song = \(chain) $ stack"
        }
        lines.append(headerPrefix)

        for (idx, instrument) in StudioInstrument.allCases.enumerated() {
            let prefix = idx == 0 ? "  [ " : "  , "
            let barPatterns = bars.map { bar in
                formatBarPattern(bar[instrument], instrument: instrument)
            }
            let combinedBars = "<\(barPatterns.joined(separator: " "))>"
            let fnName = instrument.isMelodic ? "note" : "s"
            let muteTag: String = {
                if !soloedInstruments.isEmpty {
                    return soloedInstruments.contains(instrument) ? " -- solo" : " -- dimmed"
                }
                return mutedInstruments.contains(instrument) ? " -- muted" : ""
            }()
            lines.append("\(prefix)\(fnName) \"\(combinedBars)\" # s \"\(instrument.codeName)\"\(muteTag)")
        }
        lines.append("  ]")
        return lines.joined(separator: "\n")
    }

    private func formatBarPattern(_ pattern: StudioTrackPattern, instrument: StudioInstrument) -> String {
        guard !pattern.isEmpty else { return "~" }

        var tokens: [String] = []
        for step in 0..<16 {
            let cell = pattern.steps[step]
            guard !cell.isEmpty else { continue }
            if instrument.isMelodic {
                let sorted = cell.sorted().map { degree in
                    selectedScale.strudelNote(forDegree: degree, instrument: instrument, transposeSemitones: transposeSemitones)
                }
                if sorted.count == 1 {
                    tokens.append(sorted[0])
                } else {
                    tokens.append("[\(sorted.joined(separator: ","))]")
                }
            } else {
                let sorted = cell.sorted().compactMap { StudioDrumVoice(rawValue: $0)?.codeLabel }
                if sorted.count == 1 {
                    tokens.append(sorted[0])
                } else if !sorted.isEmpty {
                    tokens.append("[\(sorted.joined(separator: ","))]")
                }
            }
        }
        guard !tokens.isEmpty else { return "~" }
        let condensed = tokens.prefix(6).joined(separator: " ")
        let suffix = tokens.count > 6 ? " .." : ""
        return "[\(condensed)\(suffix)]"
    }

    private func computeHarmonicGhostSteps(in bar: StudioSongBar, excluding instrument: StudioInstrument) -> [Set<Int>] {
        guard instrument.isMelodic else { return Array(repeating: [], count: 16) }
        var ghosts = Array(repeating: Set<Int>(), count: 16)
        for other in StudioInstrument.allCases where other.isMelodic && other != instrument {
            guard isAudibleInMixer(other) else { continue }
            let otherPattern = bar[other]
            for step in 0..<16 {
                ghosts[step].formUnion(otherPattern.steps[step])
            }
        }
        return ghosts
    }

    private func isAudibleInMixer(_ instrument: StudioInstrument) -> Bool {
        if !soloedInstruments.isEmpty {
            return soloedInstruments.contains(instrument)
        }
        return !mutedInstruments.contains(instrument)
    }

    private func syncClockSnapshot() {
        playbackClock.sync(
            StudioPlaybackSnapshot(
                bars: bars,
                scale: selectedScale,
                bpm: bpm,
                mutedInstruments: mutedInstruments,
                soloedInstruments: soloedInstruments,
                activeTransforms: activeTransforms,
                loopSingleBar: loopSingleBar,
                focusedBarIndex: editingBarIndex
            )
        )
    }

    private func toggleNote(step: Int, rowValue: Int) {
        guard bars.indices.contains(editingBarIndex) else { return }
        let inserted = bars[editingBarIndex][selectedInstrument].toggle(step: step, value: rowValue)
        isUserEdited = true
        StudioHaptics.tap()
        if inserted {
            playbackClock.auditionCell(instrument: selectedInstrument, rowValue: rowValue)
        }
    }

    private func setNote(step: Int, rowValue: Int, active: Bool) {
        guard bars.indices.contains(editingBarIndex) else { return }
        let changed = bars[editingBarIndex][selectedInstrument].set(step: step, value: rowValue, active: active)
        guard changed else { return }
        isUserEdited = true
        StudioHaptics.selection()
        if active {
            playbackClock.auditionCell(instrument: selectedInstrument, rowValue: rowValue)
        }
    }

    private func toggleMute(_ instrument: StudioInstrument) {
        StudioHaptics.selection()
        if mutedInstruments.contains(instrument) {
            mutedInstruments.remove(instrument)
        } else {
            mutedInstruments.insert(instrument)
            soloedInstruments.remove(instrument)
        }
    }

    private func toggleSolo(_ instrument: StudioInstrument) {
        StudioHaptics.selection()
        if soloedInstruments.contains(instrument) {
            soloedInstruments.remove(instrument)
        } else {
            soloedInstruments.insert(instrument)
            mutedInstruments.remove(instrument)
        }
    }

    private func toggleTransform(_ transform: StudioSongTransform) {
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            if let idx = activeTransforms.firstIndex(of: transform) {
                activeTransforms.remove(at: idx)
            } else {
                activeTransforms.append(transform)
            }
        }
    }

    private func copyCurrentBarToNext() {
        let nextBar = (editingBarIndex + 1) % 4
        StudioHaptics.impact()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            bars[nextBar] = bars[editingBarIndex]
            editingBarIndex = nextBar
            isUserEdited = true
        }
        store.showHud(
            icon: "arrow.right.doc.on.clipboard",
            message: "已将 Bar \(nextBar == 0 ? 4 : nextBar) 复制到 Bar \(nextBar + 1)",
            tone: .accent
        )
    }

    private func clearCurrentBar() {
        StudioHaptics.tap()
        bars[editingBarIndex] = .empty
        isUserEdited = true
        store.showHud(icon: "eraser", message: "已清空 Bar \(editingBarIndex + 1)", tone: .neutral)
    }

    private func clearCurrentTrackInBar() {
        StudioHaptics.tap()
        bars[editingBarIndex][selectedInstrument] = .empty
        isUserEdited = true
    }

    private func clearWholeSong() {
        StudioHaptics.tap()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            bars = StudioSongTemplates.blankCanvas
            activeStarter = .blankCanvas
            isUserEdited = false
            mutedInstruments.removeAll()
            soloedInstruments.removeAll()
            activeTransforms.removeAll()
            editingBarIndex = 0
        }
        store.showHud(icon: "sparkles", message: "已清空整曲，自由从零编曲", tone: .neutral)
    }

    private func loadStarter(_ starter: StudioSongStarter, fireHaptics: Bool = true) {
        if fireHaptics {
            StudioHaptics.impact()
        }
        if starter == .preludeDMinor {
            // Resetting to the default 《λ 晨光回响》 template immediately clears any saved custom draft
            draftSaveTask?.cancel()
            draftSaveTask = nil
            lastPersistedDraftJSON = nil
            store.saveStrudelStudioDraft(nil)
        }
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            activeStarter = starter
            isUserEdited = false
            mutedInstruments.removeAll()
            soloedInstruments.removeAll()
            bars = StudioSongTemplates.bars(for: starter)
            selectedScale = starter.defaultScale
            bpm = starter.defaultBpm
            activeTransforms = starter.defaultTransforms
            switch starter {
            case .preludeDMinor:
                editingBarIndex = 2
                selectedInstrument = .lead
                loopSingleBar = false
            case .euclideanMinimal:
                editingBarIndex = 0
                selectedInstrument = .drums
            case .ambientPolyphony:
                editingBarIndex = 0
                selectedInstrument = .pad
            case .acidBass:
                editingBarIndex = 0
                selectedInstrument = .bass
            case .chiptuneArp:
                editingBarIndex = 0
                selectedInstrument = .lead
            case .blankCanvas:
                editingBarIndex = 0
                selectedInstrument = .piano
            }
        }
        store.showHud(icon: "music.note.list", message: "已加载 \(starter.songTitle)", tone: .accent)
    }

    private func selectOrLoadSlot(_ slot: StudioDraftSlot) {
        StudioHaptics.selection()
        activeSlot = slot
        guard let savedJSON = store.strudelStudioSlotsJSON[slot.rawValue],
              !savedJSON.isEmpty else {
            store.showHud(icon: "tray", message: "\(slot.title) 为空 · 点右侧图标保存", tone: .neutral)
            return
        }
        if applyDraftJSON(savedJSON) {
            store.showHud(icon: "music.note", message: "已载入 \(slot.title)", tone: .accent)
        }
    }

    private func saveCurrentToSlot(_ slot: StudioDraftSlot) {
        guard let json = encodeCurrentDraftJSON() else { return }
        StudioHaptics.success()
        activeSlot = slot
        store.saveStrudelStudioSlot(json, forSlot: slot.rawValue)
        store.showHud(icon: "checkmark.circle.fill", message: "已保存至 \(slot.title)", tone: .accent)
    }

    private func clearSlot(_ slot: StudioDraftSlot) {
        StudioHaptics.tap()
        store.saveStrudelStudioSlot(nil, forSlot: slot.rawValue)
        store.showHud(icon: "trash", message: "已清空 \(slot.title)", tone: .neutral)
    }

    private func exportWAVOffline() {
        guard !isRenderingWAV else { return }
        StudioHaptics.impact()
        isRenderingWAV = true

        let snapshot = StudioPlaybackSnapshot(
            bars: bars,
            scale: selectedScale,
            bpm: bpm,
            mutedInstruments: mutedInstruments,
            soloedInstruments: soloedInstruments,
            activeTransforms: activeTransforms,
            loopSingleBar: false,
            focusedBarIndex: 0
        )
        let slug = activeStarter.rawValue

        wavExportTask?.cancel()
        wavExportTask = Task {
            do {
                let fileURL = try await Task.detached(priority: .userInitiated) {
                    try StrudelOfflineWAVRenderer.render4BarWAV(snapshot: snapshot, titleSlug: slug)
                }.value
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    isRenderingWAV = false
                    exportedWAVItem = StudioExportedWAVItem(url: fileURL)
                }
            } catch {
                await MainActor.run {
                    isRenderingWAV = false
                    store.showHud(icon: "exclamationmark.triangle", message: "WAV 导出失败", tone: .neutral)
                }
            }
        }
    }

    // MARK: Debounced Cache-Safe Syntax Highlighting & Local Draft Persistence

    private var isPristineDefaultTemplate: Bool {
        !isUserEdited
            && activeStarter == .preludeDMinor
            && bars == StudioSongTemplates.preludeDMinor
            && selectedScale == .dMinorPentatonic
            && bpm == 104
            && mutedInstruments.isEmpty
            && soloedInstruments.isEmpty
            && activeTransforms.isEmpty
            && selectedInstrument == .lead
            && !loopSingleBar
    }

    private func refreshHighlightedCodeImmediately() {
        highlightDebounceTask?.cancel()
        highlightDebounceTask = nil
        let code = generatedStrudelHaskellCode
        highlightedStrudelCode = HaskellSyntaxHighlighter.highlight(
            code,
            onDarkWell: true,
            bypassCache: true
        )
    }

    private func scheduleCodeHighlightUpdate() {
        highlightDebounceTask?.cancel()
        let code = generatedStrudelHaskellCode
        highlightDebounceTask = Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            let rendered = await Task.detached(priority: .userInitiated) {
                HaskellSyntaxHighlighter.highlight(
                    code,
                    onDarkWell: true,
                    bypassCache: true
                )
            }.value
            guard !Task.isCancelled else { return }
            highlightedStrudelCode = rendered
        }
    }

    private func encodeCurrentDraftJSON() -> String? {
        let draft = StrudelSongStudioDraft(
            bpm: bpm,
            bars: bars,
            mutedInstruments: mutedInstruments.map(\.rawValue).sorted(),
            soloedInstruments: soloedInstruments.map(\.rawValue).sorted(),
            selectedInstrument: selectedInstrument.rawValue,
            selectedScale: selectedScale.rawValue,
            activeStarter: activeStarter.rawValue,
            activeTransforms: activeTransforms.map(\.rawValue),
            editingBarIndex: editingBarIndex,
            loopSingleBar: loopSingleBar,
            isUserEdited: isUserEdited
        )
        guard let data = try? JSONEncoder().encode(draft) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func restoreDraftIfNeeded() {
        guard !didRestoreDraft else { return }
        didRestoreDraft = true
        guard let json = store.strudelStudioDraftJSON, !json.isEmpty else { return }
        _ = applyDraftJSON(json)
    }

    @discardableResult
    private func applyDraftJSON(_ json: String) -> Bool {
        guard let data = json.data(using: .utf8),
              let draft = try? JSONDecoder().decode(StrudelSongStudioDraft.self, from: data),
              !draft.bars.isEmpty else {
            return false
        }

        // Defensively normalize bars to 4 sanitized bars so corrupt or partial JSON can never crash
        let normalizedBars: [StudioSongBar] = (0..<4).map { idx in
            guard draft.bars.indices.contains(idx) else { return .empty }
            return Self.sanitizedBar(draft.bars[idx])
        }
        let clampedBpm = min(max(draft.bpm, 60), 200)
        let restoredMuted = Set(draft.mutedInstruments.compactMap(StudioInstrument.init(rawValue:)))
        let restoredSoloed = Set(draft.soloedInstruments.compactMap(StudioInstrument.init(rawValue:)))
        let restoredInstrument = StudioInstrument(rawValue: draft.selectedInstrument) ?? .lead
        let restoredScale = StudioMusicalScale(rawValue: draft.selectedScale) ?? .dMinorPentatonic
        let restoredStarter = StudioSongStarter.fromStored(draft.activeStarter)
        let restoredTransforms = draft.activeTransforms.compactMap(StudioSongTransform.init(rawValue:))
        let clampedBarIndex = min(max(draft.editingBarIndex, 0), 3)

        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            bars = normalizedBars
            bpm = clampedBpm
            mutedInstruments = restoredMuted
            soloedInstruments = restoredSoloed
            selectedInstrument = restoredInstrument
            selectedScale = restoredScale
            activeStarter = restoredStarter
            activeTransforms = restoredTransforms
            editingBarIndex = clampedBarIndex
            loopSingleBar = draft.loopSingleBar
            isUserEdited = draft.isUserEdited
        }
        lastPersistedDraftJSON = encodeCurrentDraftJSON()
        refreshHighlightedCodeImmediately()
        return true
    }

    private static func sanitizedBar(_ bar: StudioSongBar) -> StudioSongBar {
        func clampPattern(_ pattern: StudioTrackPattern, maxExclusive: Int) -> StudioTrackPattern {
            let clamped = pattern.steps.map { stepSet in
                stepSet.filter { $0 >= 0 && $0 < maxExclusive }
            }
            return StudioTrackPattern(steps: clamped)
        }
        return StudioSongBar(
            lead: clampPattern(bar.lead, maxExclusive: 8),
            piano: clampPattern(bar.piano, maxExclusive: 8),
            bass: clampPattern(bar.bass, maxExclusive: 8),
            pad: clampPattern(bar.pad, maxExclusive: 8),
            drums: clampPattern(bar.drums, maxExclusive: StudioDrumVoice.allCases.count)
        )
    }

    private func scheduleDraftSave() {
        guard didRestoreDraft else { return }
        if isPristineDefaultTemplate && store.strudelStudioDraftJSON == nil {
            draftSaveTask?.cancel()
            draftSaveTask = nil
            return
        }
        draftSaveTask?.cancel()
        draftSaveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            draftSaveTask = nil
            persistDraftNow()
        }
    }

    private func flushPendingDraftSave() {
        guard draftSaveTask != nil else { return }
        draftSaveTask?.cancel()
        draftSaveTask = nil
        persistDraftNow()
    }

    private func persistDraftNow() {
        if isPristineDefaultTemplate {
            if store.strudelStudioDraftJSON != nil {
                lastPersistedDraftJSON = nil
                store.saveStrudelStudioDraft(nil)
            }
            return
        }
        guard let json = encodeCurrentDraftJSON(), json != lastPersistedDraftJSON else { return }
        lastPersistedDraftJSON = json
        store.saveStrudelStudioDraft(json)
    }
}

// MARK: - Isolated 120fps Leaf Views (Observe ONLY SongPlaybackClock)

private struct SongPlayTransportButton: View {
    @Environment(\.studioFontScale) private var fontScale

    let clock: SongPlaybackClock
    let onStart: () -> Void

    var body: some View {
        let isPlaying = clock.isPlaying
        Button {
            if isPlaying {
                StudioHaptics.tap()
                clock.stop()
            } else {
                StudioHaptics.impact()
                onStart()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.caption.weight(.bold))
                Text(isPlaying ? "停止" : "试听整曲")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
        .accessibilityLabel(isPlaying ? "停止试听" : "开始试听整曲")
    }
}

private struct SongPlaybackReadoutBadge: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let clock: SongPlaybackClock
    let loopSingleBar: Bool

    var body: some View {
        let isPlaying = clock.isPlaying
        let barNum = clock.currentBar + 1
        let stepNum = clock.currentStep + 1

        HStack(spacing: 6) {
            Circle()
                .fill(isPlaying ? palette.verified : palette.mutedInk.opacity(0.45))
                .frame(width: 6.5, height: 6.5)

            Text(
                isPlaying
                    ? String(format: "BAR %d · %02d/16", barNum, stepNum)
                    : (loopSingleBar ? "READY · 单节" : "READY · 4 小节")
            )
            .font(EditorialFonts.scaledCode(11.5, weight: .semibold, scale: fontScale).monospacedDigit())
            .foregroundStyle(isPlaying ? palette.ink : palette.secondaryInk)
            .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 34)
        .background(
            Capsule(style: .continuous)
                .fill(palette.linen)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(isPlaying ? palette.verified.opacity(0.42) : palette.hairline, lineWidth: 0.7)
        )
    }
}

private struct SongBarPlayingBeacon: View {
    @Environment(\.editorialPalette) private var palette

    let clock: SongPlaybackClock
    let barIndex: Int

    var body: some View {
        let isActiveBar = clock.isPlaying && clock.currentBar == barIndex
        Circle()
            .fill(isActiveBar ? palette.verified : Color.clear)
            .frame(width: 6, height: 6)
            .overlay(
                Circle()
                    .strokeBorder(isActiveBar ? palette.verified.opacity(0.35) : Color.clear, lineWidth: 3)
                    .frame(width: 11, height: 11)
            )
    }
}

// MARK: - 120fps Single-Canvas Interactive Note Sequencer (`SongSequencerStage`)

private struct SongSequencerGeometry {
    let rulerWidth: CGFloat
    let headerHeight: CGFloat
    let gridRect: CGRect
    let rowCount: Int
    let stepWidth: CGFloat
    let rowHeight: CGFloat

    init(size: CGSize, isMelodic: Bool) {
        self.rulerWidth = isMelodic ? 58 : 74
        self.headerHeight = 22
        self.rowCount = isMelodic ? 8 : StudioDrumVoice.allCases.count
        let rightPad: CGFloat = 8
        let bottomPad: CGFloat = 6
        let gridW = max(16, size.width - rulerWidth - rightPad)
        let gridH = max(16, size.height - headerHeight - bottomPad)
        self.gridRect = CGRect(x: rulerWidth, y: headerHeight, width: gridW, height: gridH)
        self.stepWidth = gridW / 16.0
        self.rowHeight = gridH / CGFloat(rowCount)
    }

    func cell(at point: CGPoint, isMelodic: Bool) -> (step: Int, rowValue: Int)? {
        guard gridRect.contains(point) else { return nil }
        let step = min(max(Int((point.x - gridRect.minX) / stepWidth), 0), 15)
        let visualRow = min(max(Int((point.y - gridRect.minY) / rowHeight), 0), rowCount - 1)
        // Melodic piano roll places highest pitch (degree 7) at visualRow 0, lowest (degree 0) at bottom
        let rowValue = isMelodic ? (rowCount - 1 - visualRow) : visualRow
        return (step, rowValue)
    }

    func visualRow(forRowValue rowValue: Int, isMelodic: Bool) -> Int {
        isMelodic ? (rowCount - 1 - rowValue) : rowValue
    }

    func cellRect(step: Int, visualRow: Int) -> CGRect {
        CGRect(
            x: gridRect.minX + CGFloat(step) * stepWidth,
            y: gridRect.minY + CGFloat(visualRow) * rowHeight,
            width: stepWidth,
            height: rowHeight
        )
    }
}

private struct SongSequencerStage: View {
    private enum BrushDragIntent {
        case undecided
        case painting
        case verticalScroll
    }

    @Environment(\.editorialPalette) private var palette

    let instrument: StudioInstrument
    let scale: StudioMusicalScale
    let transposeSemitones: Int
    let baseSteps: [Set<Int>]
    let arpPrimarySteps: [Set<Int>]
    let arpEchoSteps: [Set<Int>]
    let ghostSteps: [Set<Int>]
    let hasArp: Bool
    let editingBarIndex: Int
    let playbackClock: SongPlaybackClock
    let onSetCell: (Int, Int, Bool) -> Void
    let onToggleCell: (Int, Int) -> Void

    @State private var canvasSize: CGSize = CGSize(width: 720, height: 304)
    @State private var dragIntent: BrushDragIntent = .undecided
    @State private var dragPaintTargetState: Bool = true
    @State private var lastDraggedKey: Int = -1
    @State private var lastDragPaintEndUptime: TimeInterval = 0

    private var stageHeight: CGFloat {
        instrument.isMelodic ? 304 : 226
    }

    var body: some View {
        ZStack {
            // Layer 1: Static / Edit-Driven Note Matrix Canvas (ZERO dependency on playbackClock!)
            SongSequencerNotesCanvas(
                instrument: instrument,
                scale: scale,
                transposeSemitones: transposeSemitones,
                baseSteps: baseSteps,
                arpPrimarySteps: arpPrimarySteps,
                arpEchoSteps: arpEchoSteps,
                ghostSteps: ghostSteps,
                hasArp: hasArp,
                palette: palette
            )
            .allowsHitTesting(false)

            // Layer 2: Isolated 120fps Playhead Overlay (observes ONLY playbackClock!)
            SongPlayheadCanvas(
                clock: playbackClock,
                editingBarIndex: editingBarIndex,
                instrument: instrument,
                activeSteps: hasArp && instrument.isMelodic
                    ? zip(arpPrimarySteps, arpEchoSteps).map { $0.union($1) }
                    : baseSteps,
                palette: palette
            )
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity)
        .frame(height: stageHeight)
        .background(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .fill(palette.folio)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.75)
        )
        .studioTopHighlight(cornerRadius: StudioRadius.md, palette: palette)
        .clipShape(RoundedRectangle(cornerRadius: StudioRadius.md, style: .continuous))
        .contentShape(Rectangle())
        .onGeometryChange(for: CGSize.self) { proxy in
            let w = proxy.size.width.isFinite ? proxy.size.width.rounded() : 720
            let h = proxy.size.height.isFinite ? proxy.size.height.rounded() : 304
            return CGSize(width: max(w, 64), height: max(h, 64))
        } action: { newSize in
            if canvasSize != newSize {
                canvasSize = newSize
            }
        }
        .simultaneousGesture(
            SpatialTapGesture()
                .onEnded { tap in
                    guard dragIntent != .painting else { return }
                    guard ProcessInfo.processInfo.systemUptime - lastDragPaintEndUptime > 0.14 else { return }
                    let geo = SongSequencerGeometry(size: canvasSize, isMelodic: instrument.isMelodic)
                    guard let hit = geo.cell(at: tap.location, isMelodic: instrument.isMelodic) else { return }
                    onToggleCell(hit.step, hit.rowValue)
                }
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .onChanged { gesture in
                    let geo = SongSequencerGeometry(size: canvasSize, isMelodic: instrument.isMelodic)
                    if dragIntent == .undecided {
                        let dx = abs(gesture.translation.width)
                        let dy = abs(gesture.translation.height)
                        if dy > dx * 1.45 && dy > 10 {
                            dragIntent = .verticalScroll
                            return
                        }
                        if dx >= 8 || (dx >= 4 && dy >= 4) {
                            dragIntent = .painting
                            if let startHit = geo.cell(at: gesture.startLocation, isMelodic: instrument.isMelodic) {
                                let alreadyActive = baseSteps[startHit.step].contains(startHit.rowValue)
                                dragPaintTargetState = !alreadyActive
                                let key = startHit.step * 16 + startHit.rowValue
                                lastDraggedKey = key
                                onSetCell(startHit.step, startHit.rowValue, dragPaintTargetState)
                            } else {
                                dragPaintTargetState = true
                            }
                        } else {
                            return
                        }
                    }

                    guard dragIntent == .painting else { return }
                    guard let hit = geo.cell(at: gesture.location, isMelodic: instrument.isMelodic) else { return }
                    let key = hit.step * 16 + hit.rowValue
                    guard key != lastDraggedKey else { return }
                    lastDraggedKey = key
                    onSetCell(hit.step, hit.rowValue, dragPaintTargetState)
                }
                .onEnded { _ in
                    if dragIntent == .painting {
                        lastDragPaintEndUptime = ProcessInfo.processInfo.systemUptime
                    }
                    dragIntent = .undecided
                    lastDraggedKey = -1
                }
        )
        .accessibilityIdentifier("song_sequencer_canvas")
        .accessibilityLabel("\(instrument.fullName) 16 步交互式音序画布，轻点或滑动绘制音符")
    }
}

/// GPU-backed architectural note grid canvas (ZERO observation of playback clock).
private struct SongSequencerNotesCanvas: View {
    let instrument: StudioInstrument
    let scale: StudioMusicalScale
    let transposeSemitones: Int
    let baseSteps: [Set<Int>]
    let arpPrimarySteps: [Set<Int>]
    let arpEchoSteps: [Set<Int>]
    let ghostSteps: [Set<Int>]
    let hasArp: Bool
    let palette: EditorialPalette

    var body: some View {
        Canvas { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 80, size.height > 80 else { return }
            let geo = SongSequencerGeometry(size: size, isMelodic: instrument.isMelodic)
            let accent = instrument.accentColor(in: palette)

            // 1. Subtle ruler column backdrop
            let rulerBg = CGRect(x: 0, y: 0, width: geo.rulerWidth, height: size.height)
            context.fill(Path(rulerBg), with: .color(palette.linen.opacity(palette.isDark ? 0.48 : 0.55)))

            // 2. Top step ruler header strip
            let headerRect = CGRect(x: geo.rulerWidth, y: 0, width: size.width - geo.rulerWidth, height: geo.headerHeight)
            context.fill(Path(headerRect), with: .color(palette.linen.opacity(palette.isDark ? 0.30 : 0.36)))

            // 3. Alternating 4-step beat column tinting (Beats 1 & 3 vs Beats 2 & 4)
            for beat in 0..<4 {
                if beat % 2 == 1 {
                    let beatRect = CGRect(
                        x: geo.gridRect.minX + CGFloat(beat * 4) * geo.stepWidth,
                        y: geo.gridRect.minY,
                        width: geo.stepWidth * 4.0,
                        height: geo.gridRect.height
                    )
                    context.fill(Path(beatRect), with: .color(palette.linen.opacity(palette.isDark ? 0.24 : 0.30)))
                }
            }

            // 4. Horizontal row bands & pitch / drum labels
            for visualRow in 0..<geo.rowCount {
                let y = geo.gridRect.minY + CGFloat(visualRow) * geo.rowHeight
                let rowValue = instrument.isMelodic ? (geo.rowCount - 1 - visualRow) : visualRow

                // Highlight tonic / octave rows subtly across all scales
                let isRootRow = instrument.isMelodic && scale.semitoneIntervals.indices.contains(rowValue)
                    && (scale.semitoneIntervals[rowValue] % 12 == 0)
                if isRootRow {
                    let rootBand = CGRect(x: geo.gridRect.minX, y: y, width: geo.gridRect.width, height: geo.rowHeight)
                    context.fill(Path(rootBand), with: .color(accent.opacity(palette.isDark ? 0.05 : 0.035)))
                }

                // Horizontal hairline divider
                var hLine = Path()
                hLine.move(to: CGPoint(x: 0, y: y))
                hLine.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(hLine, with: .color(palette.hairline.opacity(0.85)), style: StrokeStyle(lineWidth: 0.6))

                // Left pitch or drum label
                let labelText: String
                if instrument.isMelodic {
                    labelText = scale.displayLabel(
                        forDegree: rowValue,
                        instrument: instrument,
                        transposeSemitones: transposeSemitones
                    )
                } else {
                    labelText = (StudioDrumVoice(rawValue: rowValue) ?? .kick).rowLabel
                }

                let resolvedText = Text(labelText)
                    .font(.system(size: instrument.isMelodic ? 11 : 10.5, weight: isRootRow ? .bold : .medium, design: .monospaced))
                    .foregroundStyle(isRootRow ? palette.ink : palette.secondaryInk)

                context.draw(
                    resolvedText,
                    at: CGPoint(x: geo.rulerWidth * 0.5, y: y + geo.rowHeight * 0.5),
                    anchor: .center
                )
            }

            // 5. Vertical 16-step grid hairlines + stronger 4-beat measure bars + top beat numerals
            for step in 0...16 {
                let x = geo.gridRect.minX + CGFloat(step) * geo.stepWidth
                let isBeatBoundary = (step % 4 == 0)
                var vLine = Path()
                vLine.move(to: CGPoint(x: x, y: isBeatBoundary ? 0 : geo.headerHeight))
                vLine.addLine(to: CGPoint(x: x, y: geo.gridRect.maxY))
                context.stroke(
                    vLine,
                    with: .color(isBeatBoundary ? palette.structuralRule.opacity(0.55) : palette.hairline.opacity(0.75)),
                    style: StrokeStyle(lineWidth: isBeatBoundary ? 1.0 : 0.55)
                )

                if step < 16 {
                    let centerX = x + geo.stepWidth * 0.5
                    let stepLabel = isBeatBoundary ? "\(step / 4 + 1)" : "·"
                    let numeral = Text(stepLabel)
                        .font(.system(size: isBeatBoundary ? 10.5 : 9, weight: isBeatBoundary ? .bold : .regular, design: .monospaced).monospacedDigit())
                        .foregroundStyle(isBeatBoundary ? palette.secondaryInk : palette.mutedInk.opacity(0.65))
                    context.draw(numeral, at: CGPoint(x: centerX, y: geo.headerHeight * 0.5), anchor: .center)
                }
            }

            // 6. Harmonic ghost silhouettes of OTHER melodic tracks (subtle structural guidance)
            if instrument.isMelodic {
                for step in 0..<16 {
                    let ghosts = ghostSteps[step]
                    guard !ghosts.isEmpty else { continue }
                    for degree in ghosts {
                        let vRow = geo.visualRow(forRowValue: degree, isMelodic: true)
                        let rect = geo.cellRect(step: step, visualRow: vRow).insetBy(dx: 4.0, dy: 5.0)
                        let capsule = Path(roundedRect: rect, cornerRadius: 4.5, style: .continuous)
                        context.fill(capsule, with: .color(palette.secondaryInk.opacity(palette.isDark ? 0.14 : 0.10)))
                    }
                }
            }

            // 7. Unfolded `arp` echo capsules (when arp combinator is active on melodic tracks)
            if hasArp && instrument.isMelodic {
                for step in 0..<16 {
                    let echoes = arpEchoSteps[step]
                    guard !echoes.isEmpty else { continue }
                    for degree in echoes {
                        let vRow = geo.visualRow(forRowValue: degree, isMelodic: true)
                        let rect = geo.cellRect(step: step, visualRow: vRow).insetBy(dx: 3.5, dy: 4.0)
                        let capsule = Path(roundedRect: rect, cornerRadius: 6, style: .continuous)
                        context.fill(capsule, with: .color(accent.opacity(palette.isDark ? 0.24 : 0.16)))
                        context.stroke(
                            capsule,
                            with: .color(accent.opacity(0.72)),
                            style: StrokeStyle(lineWidth: 1.1, dash: [3, 2])
                        )
                    }
                }
            }

            // 8. Active editable note capsules (sculpted matte tactile pills)
            for step in 0..<16 {
                let activeValues = baseSteps[step]
                guard !activeValues.isEmpty else { continue }
                for value in activeValues {
                    let vRow = geo.visualRow(forRowValue: value, isMelodic: instrument.isMelodic)
                    let rect = geo.cellRect(step: step, visualRow: vRow).insetBy(dx: 2.8, dy: 3.2)
                    let capsule = Path(roundedRect: rect, cornerRadius: 6.5, style: .continuous)

                    // Subtle visual cue if arp unfolded this chord note onto a later step
                    let isArpOriginUnfolded = hasArp && instrument.isMelodic && !arpPrimarySteps[step].contains(value)
                    context.fill(capsule, with: .color(accent.opacity(isArpOriginUnfolded ? 0.42 : 0.94)))

                    // Delicate top architectural rim highlight for hardware-pad tactility
                    if rect.width > 8 && rect.height > 8 && !isArpOriginUnfolded {
                        var rim = Path()
                        rim.move(to: CGPoint(x: rect.minX + 4.5, y: rect.minY + 1.5))
                        rim.addLine(to: CGPoint(x: rect.maxX - 4.5, y: rect.minY + 1.5))
                        context.stroke(
                            rim,
                            with: .color(palette.accentForeground.opacity(palette.isDark ? 0.28 : 0.34)),
                            style: StrokeStyle(lineWidth: 1.0, lineCap: .round)
                        )
                    }
                }
            }
        }
    }
}

/// Isolated 120fps playhead overlay observing ONLY `SongPlaybackClock`.
private struct SongPlayheadCanvas: View {
    let clock: SongPlaybackClock
    let editingBarIndex: Int
    let instrument: StudioInstrument
    let activeSteps: [Set<Int>]
    let palette: EditorialPalette

    var body: some View {
        // Explicitly read @Observable properties at top of `body` so Observation tracks 120fps updates reliably
        let isPlaying = clock.isPlaying
        let playingBar = clock.currentBar
        let displayStep = clock.activeDisplayStep
        let _ = clock.stepPulseCount

        Canvas { context, size in
            guard isPlaying, size.width.isFinite, size.height.isFinite, size.width > 80, size.height > 80 else {
                return
            }

            let geo = SongSequencerGeometry(size: size, isMelodic: instrument.isMelodic)

            if playingBar == editingBarIndex {
                let colRect = CGRect(
                    x: geo.gridRect.minX + CGFloat(displayStep) * geo.stepWidth,
                    y: geo.headerHeight,
                    width: geo.stepWidth,
                    height: geo.gridRect.height
                )

                // Soft Studio Indigo playhead beam
                context.fill(
                    Path(colRect),
                    with: .color(palette.accent.opacity(palette.isDark ? 0.17 : 0.11))
                )

                // Crisp left leading edge hairline
                var leadEdge = Path()
                leadEdge.move(to: CGPoint(x: colRect.minX + 0.75, y: 0))
                leadEdge.addLine(to: CGPoint(x: colRect.minX + 0.75, y: geo.gridRect.maxY))
                context.stroke(
                    leadEdge,
                    with: .color(palette.accent.opacity(0.85)),
                    style: StrokeStyle(lineWidth: 1.5)
                )

                // Top playhead jewel dot in step ruler
                let dotCenter = CGPoint(x: colRect.midX, y: geo.headerHeight * 0.5)
                let dotRect = CGRect(x: dotCenter.x - 4.0, y: dotCenter.y - 4.0, width: 8.0, height: 8.0)
                context.fill(Path(ellipseIn: dotRect), with: .color(palette.accent))

                // Crisp luminous strike ring on active note cells hit by the playhead
                if activeSteps.indices.contains(displayStep) {
                    for value in activeSteps[displayStep] {
                        let vRow = geo.visualRow(forRowValue: value, isMelodic: instrument.isMelodic)
                        let rect = geo.cellRect(step: displayStep, visualRow: vRow).insetBy(dx: 1.8, dy: 2.2)
                        let halo = Path(roundedRect: rect, cornerRadius: 7.5, style: .continuous)
                        context.stroke(
                            halo,
                            with: .color(palette.accentForeground.opacity(palette.isDark ? 0.85 : 0.90)),
                            style: StrokeStyle(lineWidth: 1.5)
                        )
                    }
                }
            } else {
                // While editing another bar, show a subtle non-intrusive top progress bar across the ruler
                let fraction = CGFloat(displayStep + 1) / 16.0
                let progressRect = CGRect(
                    x: geo.gridRect.minX,
                    y: geo.headerHeight - 2.0,
                    width: geo.gridRect.width * fraction,
                    height: 2.0
                )
                context.fill(Path(progressRect), with: .color(palette.verified.opacity(0.65)))
            }
        }
    }
}


// MARK: - Pure-Swift Offline 44.1kHz 16-Bit Stereo PCM WAV Renderer & Share Sheet

private enum StrudelOfflineWAVRenderer {
    static let sampleRate: Int = 44_100
    static let channels: Int = 2
    static let bitsPerSample: Int = 16

    /// Renders a complete 4-bar composition off-main-thread into a standard 44.1kHz 16-bit stereo PCM `.wav`
    /// inside `NSTemporaryDirectory()`, honoring BPM, scale, mute/solo, swing, halfTime, arp, every2Rev, and transpose.
    static func render4BarWAV(snapshot: StudioPlaybackSnapshot, titleSlug: String) throws -> URL {
        let rate = Double(sampleRate)
        let dsp = StudioSongDSPState(sampleRate: rate)

        let baseStepSeconds = 60.0 / Double(max(snapshot.bpm, 60)) / 4.0
        let tempoMultiplier = snapshot.hasHalfTime ? 2.0 : 1.0

        // Precompute exact per-step frame counts across all 4 bars (64 steps) + 1.5s decay tail
        var stepFrameCounts: [Int] = []
        stepFrameCounts.reserveCapacity(64)
        var totalFrames = 0
        for barIdx in 0..<4 {
            _ = barIdx
            for stepCursor in 0..<16 {
                let swingFactor: Double = snapshot.hasSwing
                    ? ((stepCursor % 2 == 0) ? 1.22 : 0.78)
                    : 1.0
                let frames = max(1, Int((baseStepSeconds * tempoMultiplier * swingFactor * rate).rounded()))
                stepFrameCounts.append(frames)
                totalFrames += frames
            }
        }
        let tailFrames = Int(1.5 * rate)
        totalFrames += tailFrames

        // Allocate stereo Float32 scratch chunk and interleaved Int16 PCM payload
        let maxChunk = max(stepFrameCounts.max() ?? 4096, 4096)
        var leftChunk = [Float](repeating: 0, count: maxChunk)
        var rightChunk = [Float](repeating: 0, count: maxChunk)

        let dataByteCount = totalFrames * channels * (bitsPerSample / 8)
        var wavData = Data(capacity: 44 + dataByteCount)

        // Write standard 44-byte RIFF / WAVE PCM header (little-endian)
        func appendASCII(_ s: String) {
            wavData.append(contentsOf: s.utf8)
        }
        func appendUInt32LE(_ value: UInt32) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { wavData.append(contentsOf: $0) }
        }
        func appendUInt16LE(_ value: UInt16) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { wavData.append(contentsOf: $0) }
        }

        appendASCII("RIFF")
        appendUInt32LE(UInt32(36 + dataByteCount))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendUInt32LE(16) // PCM fmt chunk size
        appendUInt16LE(1)  // AudioFormat = 1 (Linear PCM)
        appendUInt16LE(UInt16(channels))
        appendUInt32LE(UInt32(sampleRate))
        appendUInt32LE(UInt32(sampleRate * channels * (bitsPerSample / 8)))
        appendUInt16LE(UInt16(channels * (bitsPerSample / 8)))
        appendUInt16LE(UInt16(bitsPerSample))
        appendASCII("data")
        appendUInt32LE(UInt32(dataByteCount))

        var pcmScratch = [Int16](repeating: 0, count: maxChunk * 2)

        func renderAndAppend(frames: Int) {
            var remaining = frames
            while remaining > 0 {
                let count = min(remaining, maxChunk)
                leftChunk.withUnsafeMutableBufferPointer { lBuf in
                    rightChunk.withUnsafeMutableBufferPointer { rBuf in
                        guard let lPtr = lBuf.baseAddress, let rPtr = rBuf.baseAddress else { return }
                        dsp.renderOffline(frameCount: count, left: lPtr, right: rPtr)
                    }
                }
                for i in 0..<count {
                    let clL = max(-1.0, min(1.0, leftChunk[i]))
                    let clR = max(-1.0, min(1.0, rightChunk[i]))
                    pcmScratch[i * 2] = Int16((clL * 32767.0).rounded()).littleEndian
                    pcmScratch[i * 2 + 1] = Int16((clR * 32767.0).rounded()).littleEndian
                }
                pcmScratch.withUnsafeBytes { raw in
                    if let base = raw.baseAddress {
                        wavData.append(base.assumingMemoryBound(to: UInt8.self), count: count * 4)
                    }
                }
                remaining -= count
            }
        }

        // Render all 4 bars (64 steps)
        var stepCounter = 0
        for barIdx in 0..<4 {
            for stepCursor in 0..<16 {
                let sourceStep = StudioPureEvaluator.sourceStepIndex(
                    playbackStep: stepCursor,
                    barIndex: barIdx,
                    every2Rev: snapshot.hasEvery2Rev
                )
                let events = SongPlaybackClock.collectEvents(
                    forBar: barIdx,
                    sourceStep: sourceStep,
                    config: snapshot,
                    sampleRate: rate
                )
                if !events.isEmpty {
                    dsp.enqueue(events)
                }
                renderAndAppend(frames: stepFrameCounts[stepCounter])
                stepCounter += 1
            }
        }
        // Natural decay tail
        renderAndAppend(frames: tailFrames)

        let safeSlug = titleSlug.filter { $0.isLetter || $0.isNumber || $0 == "_" }
        let fileName = "strudel_\(safeSlug.isEmpty ? "track" : safeSlug)_\(snapshot.bpm)bpm.wav"
        let outURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent(fileName)
        try wavData.write(to: outURL, options: .atomic)
        return outURL
    }
}

