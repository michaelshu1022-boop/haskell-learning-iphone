import Foundation

// MARK: - Curated Song Starters & 4-Bar Arrangement Templates

enum StudioSongStarter: String, CaseIterable, Identifiable, Hashable, Sendable {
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

/// Curated 4-bar song templates for instant inspiration & blank-canvas composition.
enum StudioSongTemplates {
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
