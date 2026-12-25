import Foundation
import Observation

// MARK: - Playback Snapshot & Isolated 120fps Song Playback Clock

/// Snapshot of current song composition synced into `SongPlaybackClock` without triggering view invalidations.
struct StudioPlaybackSnapshot: Sendable {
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
final class SongPlaybackClock {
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

    nonisolated static func collectEvents(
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
