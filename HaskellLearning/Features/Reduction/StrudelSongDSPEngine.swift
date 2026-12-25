import AVFoundation
import Foundation
import os

// MARK: - Pure-Swift Real-Time Polyphonic Multi-Instrument DSP Engine

/// Thread-safe, zero-allocation steady-state DSP voice mixer invoked on the CoreAudio render thread.
final class StudioSongDSPState: @unchecked Sendable {
    private static let maxPendingEvents = 128

    private struct PendingQueue {
        var events: [StudioSynthTriggerEvent] = []
        var clearRequested: Bool = false

        init() {
            events.reserveCapacity(StudioSongDSPState.maxPendingEvents)
        }
    }

    private let sampleRate: Double
    let invSampleRate: Double
    let decayFactors: DecayFactors
    private let queueLock = OSAllocatedUnfairLock(initialState: PendingQueue())

    // Audio-thread exclusive fixed buffers (zero allocation during render)
    var voices: [VoiceSlot]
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

    func selectVoiceSlotIndex() -> Int {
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
final class StudioSongSynthEngine {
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
