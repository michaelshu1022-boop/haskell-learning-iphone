import Foundation
import SwiftUI

// MARK: - GPU-Backed Sequencer Note Matrix & 120fps Playhead Canvases

/// GPU-backed architectural note grid canvas (ZERO observation of playback clock).
struct SongSequencerNotesCanvas: View {
    let instrument: StudioInstrument
    let scale: StudioMusicalScale
    let transposeSemitones: Int
    let baseSteps: [Set<Int>]
    let arpPrimarySteps: [Set<Int>]
    let arpEchoSteps: [Set<Int>]
    let ghostSteps: [Set<Int>]
    let hasArp: Bool
    let palette: EditorialPalette

    init(
        instrument: StudioInstrument,
        scale: StudioMusicalScale,
        transposeSemitones: Int,
        baseSteps: [Set<Int>],
        arpPrimarySteps: [Set<Int>],
        arpEchoSteps: [Set<Int>],
        ghostSteps: [Set<Int>],
        hasArp: Bool,
        palette: EditorialPalette
    ) {
        self.instrument = instrument
        self.scale = scale
        self.transposeSemitones = transposeSemitones
        self.baseSteps = baseSteps
        self.arpPrimarySteps = arpPrimarySteps
        self.arpEchoSteps = arpEchoSteps
        self.ghostSteps = ghostSteps
        self.hasArp = hasArp
        self.palette = palette
    }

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
struct SongPlayheadCanvas: View {
    let clock: SongPlaybackClock
    let editingBarIndex: Int
    let instrument: StudioInstrument
    let activeSteps: [Set<Int>]
    let palette: EditorialPalette

    init(
        clock: SongPlaybackClock,
        editingBarIndex: Int,
        instrument: StudioInstrument,
        activeSteps: [Set<Int>],
        palette: EditorialPalette
    ) {
        self.clock = clock
        self.editingBarIndex = editingBarIndex
        self.instrument = instrument
        self.activeSteps = activeSteps
        self.palette = palette
    }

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
