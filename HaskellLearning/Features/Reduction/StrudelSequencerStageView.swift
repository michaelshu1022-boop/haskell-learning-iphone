import Foundation
import SwiftUI

// MARK: - Isolated 120fps Leaf Views (Observe ONLY SongPlaybackClock)

struct SongPlayTransportButton: View {
    @Environment(\.studioFontScale) private var fontScale

    let clock: SongPlaybackClock
    let onStart: () -> Void

    init(clock: SongPlaybackClock, onStart: @escaping () -> Void) {
        self.clock = clock
        self.onStart = onStart
    }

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

struct SongPlaybackReadoutBadge: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale

    let clock: SongPlaybackClock
    let loopSingleBar: Bool

    init(clock: SongPlaybackClock, loopSingleBar: Bool) {
        self.clock = clock
        self.loopSingleBar = loopSingleBar
    }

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

struct SongBarPlayingBeacon: View {
    @Environment(\.editorialPalette) private var palette

    let clock: SongPlaybackClock
    let barIndex: Int

    init(clock: SongPlaybackClock, barIndex: Int) {
        self.clock = clock
        self.barIndex = barIndex
    }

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

struct SongSequencerGeometry {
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

struct SongSequencerStage: View {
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

    init(
        instrument: StudioInstrument,
        scale: StudioMusicalScale,
        transposeSemitones: Int,
        baseSteps: [Set<Int>],
        arpPrimarySteps: [Set<Int>],
        arpEchoSteps: [Set<Int>],
        ghostSteps: [Set<Int>],
        hasArp: Bool,
        editingBarIndex: Int,
        playbackClock: SongPlaybackClock,
        onSetCell: @escaping (Int, Int, Bool) -> Void,
        onToggleCell: @escaping (Int, Int) -> Void
    ) {
        self.instrument = instrument
        self.scale = scale
        self.transposeSemitones = transposeSemitones
        self.baseSteps = baseSteps
        self.arpPrimarySteps = arpPrimarySteps
        self.arpEchoSteps = arpEchoSteps
        self.ghostSteps = ghostSteps
        self.hasArp = hasArp
        self.editingBarIndex = editingBarIndex
        self.playbackClock = playbackClock
        self.onSetCell = onSetCell
        self.onToggleCell = onToggleCell
    }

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
