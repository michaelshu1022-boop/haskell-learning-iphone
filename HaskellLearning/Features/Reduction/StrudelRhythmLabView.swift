import AVFoundation
import Foundation
import Observation
import SwiftUI
import os

// MARK: - ====================================================================
// MARK: - INSTRUMENT 3: STRUDEL RHYTHM (Single Signature 16-Step Radial Wheel)
// MARK: - ====================================================================

private enum RhythmVoice: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case kick = 0
    case snare = 1
    case hat = 2
    case rim = 3

    var id: Int { rawValue }

    var codeLabel: String {
        switch self {
        case .kick: return "bd"
        case .snare: return "sn"
        case .hat: return "hh"
        case .rim: return "rm"
        }
    }

    var chineseName: String {
        switch self {
        case .kick: return "底鼓"
        case .snare: return "军鼓"
        case .hat: return "踩镲"
        case .rim: return "木鱼"
        }
    }

    /// The 3 primary accent brushes for direct radial wheel editing.
    static let wheelBrushes: [RhythmVoice] = [.kick, .snare, .rim]
}

/// Single calibrated signature Haskell/Tidal groove (eliminates redundant preset style tabs).
private enum StrudelSignaturePattern {
    static let tidalPattern: String = "bd hh sn hh [bd,hh] hh sn hh"

    static let baseSteps: [Set<RhythmVoice>] = [
        [.kick], [], [.hat], [],
        [.snare], [], [.hat], [],
        [.kick, .hat], [], [.hat], [],
        [.snare], [], [.hat], []
    ]
}

private enum StrudelTransform: String, CaseIterable, Identifiable, Hashable, Sendable {
    case fast2
    case rev
    case every2Rev
    case shift2
    case maskEven
    case euclid5

    var id: String { rawValue }

    var haskellCode: String {
        switch self {
        case .fast2: return "fast 2"
        case .rev: return "rev"
        case .every2Rev: return "every 2 rev"
        case .shift2: return "(2/16 ~>)"
        case .maskEven: return "mask even"
        case .euclid5: return "euclid 5 16"
        }
    }

    var shortCaption: String {
        switch self {
        case .fast2: return "倍速"
        case .rev: return "倒放"
        case .every2Rev: return "偶周倒放"
        case .shift2: return "移相 +2"
        case .maskEven: return "偶步掩码"
        case .euclid5: return "欧几里得"
        }
    }

    func apply(to steps: [Set<RhythmVoice>], cycleIndex: Int) -> [Set<RhythmVoice>] {
        guard steps.count == 16 else { return steps }

        switch self {
        case .fast2:
            return (0..<16).map { i in
                let srcA = (i * 2) % 16
                let srcB = (srcA + 1) % 16
                return steps[srcA].union(steps[srcB])
            }
        case .rev:
            return Array(steps.reversed())
        case .every2Rev:
            return (cycleIndex % 2 == 1) ? Array(steps.reversed()) : steps
        case .shift2:
            return (0..<16).map { i in
                steps[(i - 2 + 16) % 16]
            }
        case .maskEven:
            return (0..<16).map { i in
                (i % 2 == 0) ? steps[i] : []
            }
        case .euclid5:
            // Deterministic Bjorklund Euclidean rhythm E(5, 16) -> steps 0, 3, 6, 10, 13
            let euclidIndices: Set<Int> = [0, 3, 6, 10, 13]
            return (0..<16).map { i in
                var cell = steps[i]
                if euclidIndices.contains(i) {
                    cell.insert(.rim)
                }
                return cell
            }
        }
    }
}

/// Safe, zero-dependency pure-Swift procedural percussion synthesizer (`AVAudioEngine`).
/// Strictly STOPPED by default, initialized lazily off-main-actor on a dedicated serial audio queue
/// only when the user explicitly taps Play, and torn down immediately on Pause / disappear / background / workspace switch.
@MainActor
private final class StudioRhythmAudioEngine {
    /// Accessed exclusively on `audioQueue`.
    private final class AudioCore: @unchecked Sendable {
        var engine: AVAudioEngine?
        var playerNodes: [RhythmVoice: AVAudioPlayerNode] = [:]
        var buffers: [RhythmVoice: AVAudioPCMBuffer] = [:]
        var isRunning: Bool = false
    }

    private let audioQueue = DispatchQueue(label: "com.haskelllearning.audio.rhythm", qos: .userInitiated)
    private let core = AudioCore()
    private let generationLock = OSAllocatedUnfairLock(initialState: UInt64(0))
    private var isDesiredActive: Bool = false

    deinit {
        generationLock.withLock { $0 &+= 1 }
        let coreRef = core
        audioQueue.async {
            for node in coreRef.playerNodes.values {
                node.stop()
            }
            coreRef.engine?.stop()
            coreRef.engine?.reset()
            coreRef.engine = nil
            coreRef.playerNodes.removeAll()
            coreRef.buffers.removeAll()
            coreRef.isRunning = false
        }
    }

    func prepareAndStartIfPossible() {
        guard !isDesiredActive else { return }
        isDesiredActive = true
        let startGen = generationLock.withLock { gen -> UInt64 in
            gen &+= 1
            return gen
        }

        let coreRef = core
        let genLock = generationLock
        audioQueue.async {
            guard genLock.withLock({ $0 }) == startGen else { return }
            guard !coreRef.isRunning else { return }

            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.ambient, options: [.mixWithOthers])
                try session.setActive(true, options: [])
            } catch {
                // Gracefully degrade on Simulator or restricted audio routes without stalling UI
            }

            guard genLock.withLock({ $0 }) == startGen else { return }

            let newEngine = AVAudioEngine()
            guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else {
                return
            }

            var nodes: [RhythmVoice: AVAudioPlayerNode] = [:]
            var synthesized: [RhythmVoice: AVAudioPCMBuffer] = [:]

            for voice in RhythmVoice.allCases {
                guard genLock.withLock({ $0 }) == startGen else {
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                let node = AVAudioPlayerNode()
                newEngine.attach(node)
                newEngine.connect(node, to: newEngine.mainMixerNode, format: format)
                nodes[voice] = node
                if let buffer = Self.synthesizeBuffer(for: voice, format: format) {
                    synthesized[voice] = buffer
                }
            }

            newEngine.mainMixerNode.outputVolume = 0.55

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
                    newEngine.stop()
                    newEngine.reset()
                    return
                }
                for node in nodes.values {
                    node.play()
                }
                coreRef.engine = newEngine
                coreRef.playerNodes = nodes
                coreRef.buffers = synthesized
                coreRef.isRunning = true
            } catch {
                // Simulator without audio device: release cleanly and allow visual-only playback
                newEngine.stop()
                newEngine.reset()
                coreRef.engine = nil
                coreRef.playerNodes.removeAll()
                coreRef.buffers.removeAll()
                coreRef.isRunning = false
            }
        }
    }

    func trigger(_ voices: Set<RhythmVoice>) {
        guard isDesiredActive, !voices.isEmpty else { return }
        let expectedGen = generationLock.withLock { $0 }
        let coreRef = core
        let genLock = generationLock

        audioQueue.async {
            guard genLock.withLock({ $0 }) == expectedGen, coreRef.isRunning else { return }
            for voice in voices {
                guard let node = coreRef.playerNodes[voice], let buffer = coreRef.buffers[voice] else { continue }
                if !node.isPlaying {
                    node.play()
                }
                node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
            }
        }
    }

    func stopAndRelease() {
        isDesiredActive = false
        generationLock.withLock { $0 &+= 1 }
        let coreRef = core
        audioQueue.async {
            for node in coreRef.playerNodes.values {
                node.stop()
            }
            coreRef.engine?.stop()
            coreRef.engine?.reset()
            coreRef.engine = nil
            coreRef.playerNodes.removeAll()
            coreRef.buffers.removeAll()
            coreRef.isRunning = false
        }
    }

    private nonisolated static func synthesizeBuffer(for voice: RhythmVoice, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let duration: Double = {
            switch voice {
            case .kick: return 0.145
            case .snare: return 0.095
            case .hat: return 0.040
            case .rim: return 0.075
            }
        }()
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return nil }
        buffer.frameLength = frameCount
        guard let channel = buffer.floatChannelData?[0] else { return nil }

        var rngState: UInt32 = 0x5EED_1234
        func nextNoise() -> Float {
            rngState = rngState &* 1664525 &+ 1013904223
            let normalized = Float(rngState >> 9) / Float(1 << 23)
            return (normalized * 2.0) - 1.0
        }

        var phase: Double = 0
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let sample: Float
            switch voice {
            case .kick:
                let freq = 46.0 + 96.0 * exp(-t * 36.0)
                phase += (2.0 * .pi * freq) / sampleRate
                let env = Float(exp(-t * 24.0))
                sample = sin(Float(phase)) * env * 0.72
            case .snare:
                let env = Float(exp(-t * 38.0))
                let body = sin(Float(2.0 * .pi * 188.0 * t)) * Float(exp(-t * 48.0)) * 0.30
                let noise = nextNoise() * env * 0.36
                sample = body + noise
            case .hat:
                let env = Float(exp(-t * 88.0))
                let shimmer = sin(Float(2.0 * .pi * 6420.0 * t)) * 0.12
                sample = (nextNoise() * 0.22 + shimmer) * env
            case .rim:
                // Minimalist marimba / woodblock chime
                let env = Float(exp(-t * 42.0))
                let f1 = sin(Float(2.0 * .pi * 660.0 * t))
                let f2 = sin(Float(2.0 * .pi * 1320.0 * t)) * 0.25
                sample = (f1 + f2) * env * 0.42
            }
            // Gentle 2ms fade-in prevents clicks
            let fadeIn = Float(min(1.0, t / 0.002))
            channel[i] = sample * fadeIn
        }
        return buffer
    }
}

/// Isolated 60/120fps playback & wheel pulse state observed ONLY by `StrudelCycleWheelStage`,
/// `StrudelCycleIndicatorPill`, and `StrudelPlayToggleButton` — guarantees ZERO parent view
/// invalidations across the scrolling workspace while playing or scrolling.
@MainActor
@Observable
private final class StrudelPlaybackState {
    var isPlaying: Bool = false
    var currentStep: Int = 0
    var currentCycle: Int = 0
    var sweepSteps: CGFloat = 0
    var beatPulseProgress: CGFloat = 0
    var tappedStepIndex: Int? = nil
    var tapPulseProgress: CGFloat = 0
    var previewCycleIndex: Int = 0

    @ObservationIgnored private var stepTask: Task<Void, Never>? = nil
    @ObservationIgnored private let audioEngine = StudioRhythmAudioEngine()
    @ObservationIgnored private var liveCycle1Steps: [Set<RhythmVoice>] = StrudelSignaturePattern.baseSteps
    @ObservationIgnored private var liveCycle2Steps: [Set<RhythmVoice>] = StrudelSignaturePattern.baseSteps
    @ObservationIgnored var bpm: Int = 116
    @ObservationIgnored var reduceMotion: Bool = false

    /// Active displayed cycle (`0` = C1, `1` = C2). Auto-switches during playback; user-selectable when paused.
    var activeCycleIndex: Int {
        isPlaying ? (currentCycle % 2) : previewCycleIndex
    }

    func syncPattern(cycle1: [Set<RhythmVoice>], cycle2: [Set<RhythmVoice>], bpm: Int, reduceMotion: Bool) {
        self.liveCycle1Steps = cycle1
        self.liveCycle2Steps = cycle2
        self.bpm = bpm
        self.reduceMotion = reduceMotion
    }

    func selectPreviewCycle(_ index: Int) {
        let clamped = index % 2 == 0 ? 0 : 1
        guard previewCycleIndex != clamped else { return }
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            previewCycleIndex = clamped
        }
    }

    func triggerTapPulse(stepIndex: Int) {
        tappedStepIndex = stepIndex
        guard !reduceMotion else { return }
        let nextPulse = floor(tapPulseProgress) + 1.0
        withAnimation(.easeOut(duration: 0.44)) {
            tapPulseProgress = nextPulse
        }
    }

    func start() {
        stop()
        audioEngine.prepareAndStartIfPossible()
        isPlaying = true
        currentStep = 0
        currentCycle = 0
        sweepSteps = 0

        stepTask = Task { @MainActor [weak self] in
            var totalSteps = 0
            while !Task.isCancelled {
                guard let self, self.isPlaying else { break }
                let step = totalSteps % 16
                let cycle = totalSteps / 16
                self.currentStep = step
                self.currentCycle = cycle

                let activeSteps = (cycle % 2 == 0) ? self.liveCycle1Steps : self.liveCycle2Steps
                let voices = activeSteps.indices.contains(step) ? activeSteps[step] : []
                self.audioEngine.trigger(voices)

                let stepSeconds = 60.0 / Double(max(self.bpm, 60)) / 4.0
                if !self.reduceMotion {
                    withAnimation(.linear(duration: stepSeconds)) {
                        self.sweepSteps = CGFloat(totalSteps + 1)
                    }
                    if !voices.isEmpty {
                        let nextBeat = floor(self.beatPulseProgress) + 1.0
                        withAnimation(.easeOut(duration: min(stepSeconds * 1.65, 0.26))) {
                            self.beatPulseProgress = nextBeat
                        }
                    }
                } else {
                    self.sweepSteps = CGFloat(totalSteps)
                }

                let sleepNanos = UInt64(stepSeconds * 1_000_000_000)
                try? await Task.sleep(nanoseconds: sleepNanos)
                guard !Task.isCancelled else { break }

                totalSteps += 1
            }
        }
    }

    func stop() {
        stepTask?.cancel()
        stepTask = nil
        isPlaying = false

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            sweepSteps = CGFloat(currentStep)
            beatPulseProgress = floor(beatPulseProgress)
        }
        audioEngine.stopAndRelease()
    }
}

public struct StrudelRhythmLabView: View {
    @Environment(AppStateStore.self) private var store
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.studioPlaygroundWidth) private var playgroundWidth
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var baseSteps: [Set<RhythmVoice>] = StrudelSignaturePattern.baseSteps
    @State private var selectedBrushVoice: RhythmVoice = .kick
    @State private var activeTransforms: [StrudelTransform] = [.every2Rev, .euclid5]
    @State private var bpm: Int = 116

    /// Strictly isolated from parent `body` reads: only leaf wheel/cycle/play controls observe `playback`.
    @State private var playback = StrudelPlaybackState()

    public init() {}

    private var isWideLandscape: Bool {
        playgroundWidth >= 900 && horizontalSizeClass != .compact
    }

    private var compactWheelDiameter: CGFloat {
        if playgroundWidth > 0 && playgroundWidth < 430 {
            return min(268, max(210, playgroundWidth - 64))
        }
        return 276
    }

    private var isPatternCustomized: Bool {
        baseSteps != StrudelSignaturePattern.baseSteps
    }

    private var cycle1Steps: [Set<RhythmVoice>] {
        evaluateCycle(index: 0)
    }

    private var cycle2Steps: [Set<RhythmVoice>] {
        evaluateCycle(index: 1)
    }

    private var formattedBasePattern: String {
        guard isPatternCustomized else {
            return StrudelSignaturePattern.tidalPattern
        }
        let allOddsEmpty = stride(from: 1, to: 16, by: 2).allSatisfy { baseSteps[$0].isEmpty }
        let indices = allOddsEmpty ? Array(stride(from: 0, to: 16, by: 2)) : Array(0..<16)
        return indices.map { idx in
            let cell = baseSteps[idx]
            if cell.isEmpty { return "~" }
            let sorted = cell.sorted { $0.rawValue < $1.rawValue }.map(\.codeLabel)
            if sorted.count == 1 { return sorted[0] }
            return "[\(sorted.joined(separator: ","))]"
        }.joined(separator: " ")
    }

    private var tidalExpression: String {
        let base = "sound \"\(formattedBasePattern)\""
        guard !activeTransforms.isEmpty else { return base }
        let chain = activeTransforms.reversed().map(\.haskellCode).joined(separator: " . ")
        return "\(chain) $ \(base)"
    }

    public var body: some View {
        let c1 = cycle1Steps
        let c2 = cycle2Steps
        let hasEvery2Rev = activeTransforms.contains(.every2Rev)

        Group {
            if isWideLandscape {
                HStack(alignment: .top, spacing: 26) {
                    wheelInstrumentColumn(
                        wheelDiameter: 304,
                        cycle1: c1,
                        cycle2: c2,
                        hasEvery2Rev: hasEvery2Rev
                    )
                    .frame(width: 368, alignment: .top)

                    Rectangle()
                        .fill(palette.hairline)
                        .frame(width: 0.5)

                    VStack(alignment: .leading, spacing: 18) {
                        transformCombinatorSection
                        HairlineDivider()
                        tidalExpressionSection(hasEvery2Rev: hasEvery2Rev)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    wheelInstrumentColumn(
                        wheelDiameter: compactWheelDiameter,
                        cycle1: c1,
                        cycle2: c2,
                        hasEvery2Rev: hasEvery2Rev
                    )
                    HairlineDivider()
                    transformCombinatorSection
                    HairlineDivider()
                    tidalExpressionSection(hasEvery2Rev: hasEvery2Rev)
                }
            }
        }
        .onAppear {
            syncPlaybackConfig()
        }
        .onChange(of: baseSteps) { _, _ in
            syncPlaybackConfig()
        }
        .onChange(of: activeTransforms) { _, _ in
            syncPlaybackConfig()
        }
        .onChange(of: bpm) { _, _ in
            syncPlaybackConfig()
        }
        .onChange(of: reduceMotion) { _, _ in
            syncPlaybackConfig()
        }
        .onDisappear {
            playback.stop()
        }
        .background(ReductionActiveModeAudioGuard { playback.stop() })
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { playback.stop() }
        }
        .onChange(of: store.reductionSubmode) { _, mode in
            if mode != .playgrounds { playback.stop() }
        }
        .onChange(of: store.selectedPlayground) { _, kind in
            if kind != .strudelRhythm { playback.stop() }
        }
    }

    // MARK: Left Column — Single Signature 16-Step Radial Rhythm Wheel + Hardware Transport

    private func wheelInstrumentColumn(
        wheelDiameter: CGFloat,
        cycle1: [Set<RhythmVoice>],
        cycle2: [Set<RhythmVoice>],
        hasEvery2Rev: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            wheelHeaderRow(hasEvery2Rev: hasEvery2Rev)

            // Isolated 120fps leaf wheel stage
            StrudelCycleWheelStage(
                playback: playback,
                cycle1Steps: cycle1,
                cycle2Steps: cycle2,
                selectedBrushVoice: selectedBrushVoice,
                wheelDiameter: wheelDiameter,
                onTapStep: { stepIndex in
                    toggleStepOnWheel(stepIndex)
                }
            )
            .frame(maxWidth: .infinity, alignment: .center)

            voiceBrushSelectorBar

            wheelTransportRow
        }
    }

    private func wheelHeaderRow(hasEvery2Rev: Bool) -> some View {
        HStack(spacing: 8) {
            Text("16 步周期环")
                .font(EditorialFonts.scaledCardTitle(fontScale))
                .foregroundStyle(palette.ink)
                .lineLimit(1)

            StrudelCycleIndicatorPill(
                playback: playback,
                hasCycleVariation: hasEvery2Rev
            )

            Spacer(minLength: 4)

            if isPatternCustomized {
                StudioResetButton(
                    title: "重置",
                    reduceMotion: reduceMotion,
                    accessibilityLabel: "重置为默认基础节拍"
                ) {
                    EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
                        baseSteps = StrudelSignaturePattern.baseSteps
                    }
                }
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: isPatternCustomized)
    }

    private var voiceBrushSelectorBar: some View {
        HStack(spacing: 6) {
            ForEach(RhythmVoice.wheelBrushes) { voice in
                let isSelected = selectedBrushVoice == voice
                Button {
                    StudioHaptics.selection()
                    selectedBrushVoice = voice
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(brushSwatchColor(for: voice))
                            .frame(width: 6, height: 6)
                        Text(voice.codeLabel)
                            .font(EditorialFonts.scaledCode(11.5, weight: .bold, scale: fontScale))
                            .lineLimit(1)
                        Text(voice.chineseName)
                            .font(EditorialFonts.scaled(11.5, weight: isSelected ? .bold : .medium, scale: fontScale))
                            .lineLimit(1)
                    }
                    .minimumScaleFactor(0.76)
                    .padding(.horizontal, 4)
                    .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.ink)
                    .frame(maxWidth: .infinity, minHeight: EditorialMetrics.minTapTarget)
                    .background(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .fill(isSelected ? palette.tintedSelectionFill : palette.elevatedSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: StudioRadius.sm, style: .continuous)
                            .strokeBorder(
                                isSelected ? palette.tintedSelectionBorder : palette.hairline,
                                lineWidth: isSelected ? 1.0 : 0.75
                            )
                    )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .accessibilityLabel("画笔音色 \(voice.chineseName) \(voice.codeLabel)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var wheelTransportRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                tempoStepper
                Spacer(minLength: 4)
                StrudelPlayToggleButton(playback: playback)
            }

            VStack(alignment: .leading, spacing: 10) {
                tempoStepper
                StrudelPlayToggleButton(playback: playback)
            }
        }
    }

    private func brushSwatchColor(for voice: RhythmVoice) -> Color {
        switch voice {
        case .kick: return palette.ink
        case .snare: return palette.accent
        case .rim: return palette.verified
        case .hat: return palette.secondaryInk
        }
    }

    private var tempoStepper: some View {
        HStack(spacing: 1) {
            ForEach([96, 116, 132], id: \.self) { value in
                let selected = bpm == value
                Button {
                    StudioHaptics.selection()
                    bpm = value
                } label: {
                    Text("\(value)")
                        .font(EditorialFonts.scaledCode(11.5, weight: selected ? .bold : .medium, scale: fontScale).monospacedDigit())
                        .foregroundStyle(selected ? palette.tintedSelectionInk : palette.secondaryInk)
                        .frame(minWidth: EditorialMetrics.minTapTarget, minHeight: EditorialMetrics.minTapTarget)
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
        .background(Capsule(style: .continuous).fill(palette.folio))
        .overlay(Capsule(style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.65))
    }

    // MARK: Right Column — Open Composable Pure Transforms Dock

    private var transformCombinatorSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("纯函数节奏变换器")
                    .font(EditorialFonts.scaledCardTitle(fontScale))
                    .foregroundStyle(palette.ink)

                Spacer()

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
                .disabled(activeTransforms.isEmpty)
            }

            EditorialFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(StrudelTransform.allCases) { transform in
                    let isActive = activeTransforms.contains(transform)

                    Button {
                        toggleTransform(transform)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "plus.circle")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.accent)

                            Text(transform.haskellCode)
                                .font(EditorialFonts.scaledCode(12.5, weight: isActive ? .bold : .semibold, scale: fontScale))
                                .foregroundStyle(isActive ? palette.tintedSelectionInk : palette.ink)

                            Text(transform.shortCaption)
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
                    .accessibilityLabel("切换纯函数变换 \(transform.haskellCode)")
                    .accessibilityAddTraits(isActive ? .isSelected : [])
                }
            }
        }
    }

    // MARK: Right Column — Live Tidal / Haskell Expression Well

    private func tidalExpressionSection(hasEvery2Rev: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Pattern ControlMap")
                .font(EditorialFonts.scaledCode(11.5, weight: .medium, scale: fontScale))
                .foregroundStyle(palette.mutedInk)

            Text(HaskellSyntaxHighlighter.highlight(tidalExpression, onDarkWell: true, bypassCache: true))
                .font(EditorialFonts.scaledCode(13.5, weight: .medium, scale: fontScale))
                .fixedSize(horizontal: false, vertical: true)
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

    // MARK: Pure Evaluation & Actions

    private func evaluateCycle(index: Int) -> [Set<RhythmVoice>] {
        var steps = baseSteps
        for transform in activeTransforms {
            steps = transform.apply(to: steps, cycleIndex: index)
        }
        return steps
    }

    private func syncPlaybackConfig() {
        playback.syncPattern(
            cycle1: cycle1Steps,
            cycle2: cycle2Steps,
            bpm: bpm,
            reduceMotion: reduceMotion
        )
    }

    private func toggleStepOnWheel(_ stepIndex: Int) {
        guard baseSteps.indices.contains(stepIndex) else { return }
        StudioHaptics.tap()

        if baseSteps[stepIndex].contains(selectedBrushVoice) {
            baseSteps[stepIndex].remove(selectedBrushVoice)
        } else {
            baseSteps[stepIndex].insert(selectedBrushVoice)
        }

        playback.triggerTapPulse(stepIndex: stepIndex)
    }

    private func toggleTransform(_ transform: StrudelTransform) {
        StudioHaptics.selection()
        EditorialMotion.perform(EditorialMotion.snappy, reduceMotion: reduceMotion) {
            if let existing = activeTransforms.firstIndex(of: transform) {
                activeTransforms.remove(at: existing)
            } else {
                activeTransforms.append(transform)
            }
        }
    }
}

/// Tiny inline `C1 / C2` cycle indicator pill isolated to observe ONLY `StrudelPlaybackState`.
/// Auto-switches to C2 during playback (highlighting `every 2 rev`) and is tappable when paused to preview C2 on the same wheel.
private struct StrudelCycleIndicatorPill: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let playback: StrudelPlaybackState
    let hasCycleVariation: Bool

    var body: some View {
        let activeCycle = playback.activeCycleIndex
        let isPlaying = playback.isPlaying

        HStack(spacing: 2) {
            cycleChip(label: "C1", index: 0, isSelected: activeCycle == 0, isPlaying: isPlaying)
            cycleChip(label: "C2", index: 1, isSelected: activeCycle == 1, isPlaying: isPlaying)
        }
        .padding(2)
        .background(
            Capsule(style: .continuous)
                .fill(palette.linen)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    (activeCycle == 1 && hasCycleVariation) ? palette.accent.opacity(0.45) : palette.hairline,
                    lineWidth: 0.7
                )
        )
        .animation(EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion), value: activeCycle)
    }

    private func cycleChip(label: String, index: Int, isSelected: Bool, isPlaying: Bool) -> some View {
        Button {
            guard !isPlaying else { return }
            StudioHaptics.selection()
            playback.selectPreviewCycle(index)
        } label: {
            HStack(spacing: 3) {
                if index == 1 && hasCycleVariation && isSelected {
                    Circle()
                        .fill(palette.tintedSelectionInk)
                        .frame(width: 4, height: 4)
                }
                Text(label)
                    .font(EditorialFonts.scaledCode(10.5, weight: isSelected ? .bold : .medium, scale: fontScale))
            }
            .foregroundStyle(isSelected ? palette.tintedSelectionInk : palette.secondaryInk)
            .padding(.horizontal, 8)
            .frame(minHeight: 24)
            .background(
                Capsule(style: .continuous)
                    .fill(isSelected ? palette.tintedSelectionFill : Color.clear)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(isSelected ? palette.tintedSelectionBorder : Color.clear, lineWidth: 1.0)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isPlaying)
        .accessibilityLabel(index == 0 ? "预览周期 1" : "预览周期 2")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Isolated play/stop button leaf view observing ONLY `playback.isPlaying`.
private struct StrudelPlayToggleButton: View {
    @Environment(\.studioFontScale) private var fontScale

    let playback: StrudelPlaybackState

    var body: some View {
        let isPlaying = playback.isPlaying
        Button {
            if isPlaying {
                StudioHaptics.tap()
                playback.stop()
            } else {
                StudioHaptics.impact()
                playback.start()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.caption.weight(.bold))
                Text(isPlaying ? "停止" : "试听")
                    .font(EditorialFonts.scaled(13, weight: .semibold, scale: fontScale))
            }
        }
        .buttonStyle(EditorialPrimaryButtonStyle(compact: true))
        .accessibilityLabel(isPlaying ? "停止节拍试听" : "开始试听节拍")
    }
}

/// Shared geometric metrics for `StrudelCycleWheelCanvas` and `SpatialTapGesture` hit-testing.
/// Guarantees >=16pt outer margin so `01`, `05`, `09`, `13` cardinal numerals are never clipped.
private struct StrudelWheelMetrics {
    let center: CGPoint
    let half: CGFloat
    let labelRadius: CGFloat
    let compassRadius: CGFloat
    let outerSpokeRadius: CGFloat
    let innerSpokeRadius: CGFloat
    let hatDotRadius: CGFloat

    init(size: CGSize) {
        let half = min(size.width, size.height) * 0.5
        self.center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        self.half = half
        self.labelRadius = max(24, half - 16.0)
        self.compassRadius = max(20, self.labelRadius - 15.0)
        self.hatDotRadius = self.compassRadius - 4.0
        self.outerSpokeRadius = self.compassRadius - 9.0
        self.innerSpokeRadius = self.compassRadius * 0.52
    }

    func spokeRadius(t: CGFloat) -> CGFloat {
        innerSpokeRadius + (outerSpokeRadius - innerSpokeRadius) * t
    }
}

/// Isolated 120fps radial rhythm wheel leaf view observing `StrudelPlaybackState`.
private struct StrudelCycleWheelStage: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.studioFontScale) private var fontScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let playback: StrudelPlaybackState
    let cycle1Steps: [Set<RhythmVoice>]
    let cycle2Steps: [Set<RhythmVoice>]
    let selectedBrushVoice: RhythmVoice
    let wheelDiameter: CGFloat
    let onTapStep: (Int) -> Void

    var body: some View {
        let activeCycleIndex = playback.activeCycleIndex
        let displayedSteps = activeCycleIndex == 0 ? cycle1Steps : cycle2Steps
        let currentStep = playback.currentStep
        let isPlaying = playback.isPlaying

        ZStack {
            StrudelCycleWheelCanvas(
                steps: displayedSteps,
                activeStep: currentStep,
                sweepSteps: playback.sweepSteps,
                isPlaying: isPlaying,
                tappedStep: playback.tappedStepIndex,
                tapPulseProgress: playback.tapPulseProgress,
                beatPulseProgress: playback.beatPulseProgress,
                brushVoice: selectedBrushVoice,
                palette: palette
            )
            .frame(width: wheelDiameter, height: wheelDiameter)
            .contentShape(Circle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        handleWheelTap(at: value.location)
                    }
            )
            .accessibilityLabel("16 步周期环，轻点任意辐条切换节奏重音")

            // Clean open architectural center readout (ZERO concentric bullseyes)
            VStack(spacing: 2) {
                Text(String(format: "%02d", currentStep + 1))
                    .font(EditorialFonts.scaledCode(28, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(isPlaying ? palette.accent : palette.ink)
                    .contentTransition(.numericText(value: Double(currentStep + 1)))
                    .animation(
                        EditorialMotion.resolve(EditorialMotion.snappy, reduceMotion: reduceMotion),
                        value: currentStep
                    )

                Text("CYCLE \(activeCycleIndex + 1)")
                    .font(EditorialFonts.scaledCode(10, weight: .semibold, scale: fontScale).monospacedDigit())
                    .foregroundStyle(activeCycleIndex == 1 ? palette.accent : palette.mutedInk)
                    .contentTransition(.numericText(value: Double(activeCycleIndex + 1)))
            }
            .allowsHitTesting(false)
        }
    }

    private func handleWheelTap(at location: CGPoint) {
        let metrics = StrudelWheelMetrics(size: CGSize(width: wheelDiameter, height: wheelDiameter))
        let dx = location.x - metrics.center.x
        let dy = location.y - metrics.center.y
        let distance = hypot(dx, dy)

        // Ignore accidental taps inside the open center readout or outside the dial
        guard distance >= metrics.innerSpokeRadius * 0.72 && distance <= metrics.half else {
            return
        }

        var theta = atan2(Double(dy), Double(dx)) + (.pi * 0.5)
        if theta < 0 {
            theta += 2.0 * .pi
        }
        let stepIndex = Int((theta / (2.0 * .pi) * 16.0).rounded()) % 16
        onTapStep(stepIndex)
    }
}

/// Museum-grade Braun / Teenage Engineering 16-step radial percussion canvas.
/// Features ONE precision outer hairline compass ring with unclipped `01`/`05`/`09`/`13` cardinal numerals,
/// multi-layer voice-coded radial capsules (`bd`, `sn`, `rm`, `hh` dots), smooth glowing sweep arm with
/// trailing angular comet arc while playing, and crisp spring ripple halos on tap & beat strike.
/// Strictly ZERO concentric bullseye rings and ZERO idle CPU when stopped.
private struct StrudelCycleWheelCanvas: View, Animatable {
    let steps: [Set<RhythmVoice>]
    let activeStep: Int
    var sweepSteps: CGFloat
    let isPlaying: Bool
    let tappedStep: Int?
    var tapPulseProgress: CGFloat
    var beatPulseProgress: CGFloat
    let brushVoice: RhythmVoice
    let palette: EditorialPalette

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(sweepSteps, AnimatablePair(tapPulseProgress, beatPulseProgress)) }
        set {
            sweepSteps = newValue.first
            tapPulseProgress = newValue.second.first
            beatPulseProgress = newValue.second.second
        }
    }

    var body: some View {
        Canvas { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 40, size.height > 40 else { return }

            let m = StrudelWheelMetrics(size: size)
            let center = m.center

            // Single delicate outer precision compass ring (ZERO concentric bullseye rings)
            let compassRect = CGRect(
                x: center.x - m.compassRadius,
                y: center.y - m.compassRadius,
                width: m.compassRadius * 2,
                height: m.compassRadius * 2
            )
            context.stroke(
                Path(ellipseIn: compassRect),
                with: .color(palette.hairline),
                style: StrokeStyle(lineWidth: 0.9)
            )

            // Smooth rotating glowing sweep comet arc + sweep arm (ONLY while playing; zero idle motion)
            let handAngle = (Double(isPlaying ? sweepSteps : CGFloat(activeStep)) / 16.0) * 2.0 * .pi - (.pi * 0.5)
            if isPlaying {
                drawSweepCometTrail(in: &context, metrics: m, handAngle: handAngle)
            }

            let tapFrac = tapPulseProgress - floor(tapPulseProgress)
            let hasTapPulse = tapFrac > 0.002 && tapFrac < 0.998

            let beatFrac = beatPulseProgress - floor(beatPulseProgress)
            let hasBeatPulse = isPlaying && beatFrac > 0.002 && beatFrac < 0.998

            // 16 discrete interactive radial spokes + multi-layer voice capsules
            for i in 0..<16 {
                drawStepSpoke(
                    in: &context,
                    index: i,
                    metrics: m,
                    hasBeatPulse: hasBeatPulse,
                    beatFrac: beatFrac,
                    hasTapPulse: hasTapPulse,
                    tapFrac: tapFrac
                )
            }

            drawSweepNeedle(in: &context, metrics: m, handAngle: handAngle)
        }
    }

    private func drawSweepCometTrail(
        in context: inout GraphicsContext,
        metrics m: StrudelWheelMetrics,
        handAngle: Double
    ) {
        let center = m.center
        let trailArcRadians = (2.0 * .pi) / 16.0 * 1.85
        let wedgeSegments = 18
        for s in 0..<wedgeSegments {
            let f0 = Double(s) / Double(wedgeSegments)
            let f1 = Double(s + 1) / Double(wedgeSegments)
            let a0 = handAngle - trailArcRadians * (1.0 - f0)
            let a1 = handAngle - trailArcRadians * (1.0 - f1)

            var slice = Path()
            let innerStart = m.innerSpokeRadius - 2
            let outerEnd = m.compassRadius - 0.5
            slice.move(to: CGPoint(x: center.x + CGFloat(cos(a0)) * innerStart, y: center.y + CGFloat(sin(a0)) * innerStart))
            slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a0)) * outerEnd, y: center.y + CGFloat(sin(a0)) * outerEnd))
            slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * outerEnd, y: center.y + CGFloat(sin(a1)) * outerEnd))
            slice.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * innerStart, y: center.y + CGFloat(sin(a1)) * innerStart))
            slice.closeSubpath()

            let alpha = 0.16 * (f1 * f1)
            context.fill(slice, with: .color(palette.accent.opacity(alpha)))
        }

        // Luminous trailing comet rim along the outer compass perimeter
        let rimSteps = 12
        for s in 0..<rimSteps {
            let f0 = Double(s) / Double(rimSteps)
            let f1 = Double(s + 1) / Double(rimSteps)
            let a0 = handAngle - trailArcRadians * (1.0 - f0)
            let a1 = handAngle - trailArcRadians * (1.0 - f1)
            var arcSeg = Path()
            arcSeg.move(to: CGPoint(x: center.x + CGFloat(cos(a0)) * m.compassRadius, y: center.y + CGFloat(sin(a0)) * m.compassRadius))
            arcSeg.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * m.compassRadius, y: center.y + CGFloat(sin(a1)) * m.compassRadius))
            context.stroke(
                arcSeg,
                with: .color(palette.accent.opacity(0.68 * f1 * f1)),
                style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
            )
        }
    }

    private func drawStepSpoke(
        in context: inout GraphicsContext,
        index i: Int,
        metrics m: StrudelWheelMetrics,
        hasBeatPulse: Bool,
        beatFrac: CGFloat,
        hasTapPulse: Bool,
        tapFrac: CGFloat
    ) {
        let center = m.center
        let angle = (Double(i) / 16.0) * 2.0 * .pi - (.pi * 0.5)
        let cosA = CGFloat(cos(angle))
        let sinA = CGFloat(sin(angle))
        let isQuarter = (i % 4 == 0)
        let isCurrent = isPlaying && (i == activeStep)
        let voices: Set<RhythmVoice> = steps.indices.contains(i) ? steps[i] : []

        // 1. Soft architectural guide hairline spoke
        let guideInner = m.innerSpokeRadius + (isQuarter ? -2.0 : 2.0)
        let guideOuter = m.outerSpokeRadius
        var guidePath = Path()
        guidePath.move(to: CGPoint(x: center.x + cosA * guideInner, y: center.y + sinA * guideInner))
        guidePath.addLine(to: CGPoint(x: center.x + cosA * guideOuter, y: center.y + sinA * guideOuter))
        context.stroke(
            guidePath,
            with: .color(
                isCurrent
                    ? palette.accent.opacity(0.45)
                    : (isQuarter ? palette.structuralRule.opacity(0.42) : palette.hairline.opacity(0.85))
            ),
            style: StrokeStyle(lineWidth: isCurrent ? 1.4 : (isQuarter ? 1.05 : 0.7), lineCap: .round)
        )

        // 2. Precision outer compass tick notch
        let tickIn = m.compassRadius - (isQuarter ? 3.2 : 2.0)
        let tickOut = m.compassRadius + (isQuarter ? 4.2 : 2.2)
        var notch = Path()
        notch.move(to: CGPoint(x: center.x + cosA * tickIn, y: center.y + sinA * tickIn))
        notch.addLine(to: CGPoint(x: center.x + cosA * tickOut, y: center.y + sinA * tickOut))
        context.stroke(
            notch,
            with: .color(
                isCurrent
                    ? palette.accent
                    : (!voices.isEmpty ? palette.structuralRule.opacity(0.75) : palette.hairline)
            ),
            style: StrokeStyle(lineWidth: isCurrent ? 2.0 : (isQuarter ? 1.35 : 0.85), lineCap: .round)
        )

        // 3. Sculpted voice-coded radial capsules (bd / sn / rm) + subtle hh perimeter accent dot
        let strikeExpand: CGFloat = (isCurrent && hasBeatPulse) ? (1.0 - beatFrac) * 1.4 : 0
        let hasKick = voices.contains(.kick)
        let hasSnare = voices.contains(.snare)
        let hasRim = voices.contains(.rim)
        let hasHat = voices.contains(.hat)

        if hasKick {
            let r0 = m.spokeRadius(t: 0.04)
            let r1 = m.spokeRadius(t: hasSnare ? 0.43 : 0.56)
            drawRadialCapsule(
                in: &context,
                center: center,
                cosA: cosA,
                sinA: sinA,
                r0: r0,
                r1: r1,
                width: (isCurrent ? 6.0 : 5.0) + strikeExpand,
                color: isCurrent ? palette.accent : palette.ink
            )
        }

        if hasSnare {
            let r0 = m.spokeRadius(t: hasKick ? 0.53 : 0.28)
            let r1 = m.spokeRadius(t: hasRim ? 0.77 : 0.86)
            drawRadialCapsule(
                in: &context,
                center: center,
                cosA: cosA,
                sinA: sinA,
                r0: r0,
                r1: r1,
                width: (isCurrent ? 5.2 : 4.2) + strikeExpand,
                color: palette.accent
            )
        }

        if hasRim {
            let r0 = m.spokeRadius(t: hasSnare ? 0.84 : 0.68)
            let r1 = m.spokeRadius(t: 0.99)
            drawRadialCapsule(
                in: &context,
                center: center,
                cosA: cosA,
                sinA: sinA,
                r0: r0,
                r1: r1,
                width: (isCurrent ? 4.6 : 3.7) + strikeExpand * 0.8,
                color: palette.verified
            )
        }

        if hasHat {
            let dotPos = CGPoint(x: center.x + cosA * m.hatDotRadius, y: center.y + sinA * m.hatDotRadius)
            let dotR: CGFloat = (isCurrent ? 3.0 : 2.15) + strikeExpand * 0.45
            context.fill(
                Path(ellipseIn: CGRect(x: dotPos.x - dotR, y: dotPos.y - dotR, width: dotR * 2, height: dotR * 2)),
                with: .color(isCurrent ? palette.accent : palette.secondaryInk.opacity(0.82))
            )
        }

        // 4. Beat-fire ripple halo on struck active spoke during playback
        if isCurrent && hasBeatPulse && !voices.isEmpty {
            let anchorR = m.compassRadius
            let anchor = CGPoint(x: center.x + cosA * anchorR, y: center.y + sinA * anchorR)
            let rippleR = 4.0 + 10.5 * beatFrac
            let fade = Double(1.0 - beatFrac)
            let beatColor: Color = hasRim && !hasKick && !hasSnare ? palette.verified : palette.accent
            context.stroke(
                Path(ellipseIn: CGRect(x: anchor.x - rippleR, y: anchor.y - rippleR, width: rippleR * 2, height: rippleR * 2)),
                with: .color(beatColor.opacity(0.55 * fade)),
                style: StrokeStyle(lineWidth: 1.5 * CGFloat(fade) + 0.4)
            )
        }

        // 5. Crisp one-shot spring ripple halo on tapped spoke
        if hasTapPulse, let tapped = tappedStep, tapped == i {
            let pulseColor: Color = {
                switch brushVoice {
                case .kick: return palette.ink
                case .snare: return palette.accent
                case .rim: return palette.verified
                case .hat: return palette.secondaryInk
                }
            }()
            let midR = m.spokeRadius(t: 0.55)
            let tapAnchor = CGPoint(x: center.x + cosA * midR, y: center.y + sinA * midR)
            let eased = 1.0 - pow(1.0 - Double(tapFrac), 2.2)
            let pulseR = 6.0 + 15.0 * CGFloat(eased)
            let fade = Double(1.0 - tapFrac)
            context.stroke(
                Path(ellipseIn: CGRect(x: tapAnchor.x - pulseR, y: tapAnchor.y - pulseR, width: pulseR * 2, height: pulseR * 2)),
                with: .color(pulseColor.opacity(0.58 * fade)),
                style: StrokeStyle(lineWidth: 1.8 * CGFloat(fade) + 0.45)
            )
        }

        // 6. Unclipped cardinal numerals (01, 05, 09, 13) with >=16pt outer margin
        if isQuarter {
            let labelPos = CGPoint(x: center.x + cosA * m.labelRadius, y: center.y + sinA * m.labelRadius)
            let labelText = Text(String(format: "%02d", i + 1))
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced).monospacedDigit())
                .foregroundStyle(isCurrent ? palette.accent : palette.mutedInk)
            context.draw(labelText, at: labelPos, anchor: .center)
        }
    }

    private func drawSweepNeedle(
        in context: inout GraphicsContext,
        metrics m: StrudelWheelMetrics,
        handAngle: Double
    ) {
        let center = m.center
        let handCos = CGFloat(cos(handAngle))
        let handSin = CGFloat(sin(handAngle))
        let needleStart = CGPoint(
            x: center.x + handCos * (m.innerSpokeRadius - 5.0),
            y: center.y + handSin * (m.innerSpokeRadius - 5.0)
        )
        let needleEnd = CGPoint(
            x: center.x + handCos * (isPlaying ? (m.compassRadius + 2.5) : (m.innerSpokeRadius + 10.0)),
            y: center.y + handSin * (isPlaying ? (m.compassRadius + 2.5) : (m.innerSpokeRadius + 10.0))
        )
        var needle = Path()
        needle.move(to: needleStart)
        needle.addLine(to: needleEnd)
        context.stroke(
            needle,
            with: .color(isPlaying ? palette.accent : palette.mutedInk.opacity(0.55)),
            style: StrokeStyle(lineWidth: isPlaying ? 2.25 : 1.75, lineCap: .round)
        )

        if isPlaying {
            let haloR: CGFloat = 6.4
            context.fill(
                Path(ellipseIn: CGRect(x: needleEnd.x - haloR, y: needleEnd.y - haloR, width: haloR * 2, height: haloR * 2)),
                with: .color(palette.accent.opacity(0.22))
            )

            let tipR: CGFloat = 3.2
            context.fill(
                Path(ellipseIn: CGRect(x: needleEnd.x - tipR, y: needleEnd.y - tipR, width: tipR * 2, height: tipR * 2)),
                with: .color(palette.accent)
            )

            let coreR: CGFloat = 1.25
            context.fill(
                Path(ellipseIn: CGRect(x: needleEnd.x - coreR, y: needleEnd.y - coreR, width: coreR * 2, height: coreR * 2)),
                with: .color(palette.accentForeground.opacity(0.92))
            )
        }
    }

    private func drawRadialCapsule(
        in context: inout GraphicsContext,
        center: CGPoint,
        cosA: CGFloat,
        sinA: CGFloat,
        r0: CGFloat,
        r1: CGFloat,
        width: CGFloat,
        color: Color
    ) {
        var capsulePath = Path()
        capsulePath.move(to: CGPoint(x: center.x + cosA * r0, y: center.y + sinA * r0))
        capsulePath.addLine(to: CGPoint(x: center.x + cosA * r1, y: center.y + sinA * r1))
        context.stroke(
            capsulePath,
            with: .color(color),
            style: StrokeStyle(lineWidth: width, lineCap: .round)
        )
    }
}

