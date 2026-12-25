import Foundation

// MARK: - Pure Functional Pattern Evaluation, Ghosting & Strudel/Haskell Code Generation

/// Pure functional evaluation of `arp` unfolding (non-destructive: original chords remain intact),
/// step reversal, harmonic ghost projection, bar sanitization, and Haskell/Strudel code emission.
enum StudioPureEvaluator {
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

    static func computeHarmonicGhostSteps(
        in bar: StudioSongBar,
        excluding instrument: StudioInstrument,
        isAudible: (StudioInstrument) -> Bool
    ) -> [Set<Int>] {
        guard instrument.isMelodic else { return Array(repeating: [], count: 16) }
        var ghosts = Array(repeating: Set<Int>(), count: 16)
        for other in StudioInstrument.allCases where other.isMelodic && other != instrument {
            guard isAudible(other) else { continue }
            let otherPattern = bar[other]
            for step in 0..<16 {
                ghosts[step].formUnion(otherPattern.steps[step])
            }
        }
        return ghosts
    }

    static func sanitizedBar(_ bar: StudioSongBar) -> StudioSongBar {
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

    static func generateStrudelHaskellCode(
        activeStarter: StudioSongStarter,
        selectedScale: StudioMusicalScale,
        bpm: Int,
        bars: [StudioSongBar],
        mutedInstruments: Set<StudioInstrument>,
        soloedInstruments: Set<StudioInstrument>,
        activeTransforms: [StudioSongTransform],
        transposeSemitones: Int
    ) -> String {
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
                formatBarPattern(
                    bar[instrument],
                    instrument: instrument,
                    scale: selectedScale,
                    transposeSemitones: transposeSemitones
                )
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

    static func formatBarPattern(
        _ pattern: StudioTrackPattern,
        instrument: StudioInstrument,
        scale: StudioMusicalScale,
        transposeSemitones: Int
    ) -> String {
        guard !pattern.isEmpty else { return "~" }

        var tokens: [String] = []
        for step in 0..<16 {
            let cell = pattern.steps[step]
            guard !cell.isEmpty else { continue }
            if instrument.isMelodic {
                let sorted = cell.sorted().map { degree in
                    scale.strudelNote(forDegree: degree, instrument: instrument, transposeSemitones: transposeSemitones)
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
}
