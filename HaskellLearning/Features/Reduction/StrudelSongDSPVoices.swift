import Foundation

// MARK: - DSP Voice Trigger Event, Envelopes & Per-Sample Synthesis

struct StudioSynthTriggerEvent: Sendable {
    let instrument: StudioInstrument
    let frequency: Double          // Hz for melodic voices
    let drumVoice: StudioDrumVoice // Used when instrument == .drums
    let velocity: Float            // 0.0 ... 1.0
    let pan: Float                 // -1.0 (L) ... +1.0 (R)
    let durationScale: Double      // 1.0 normal, ~1.45 in halfTime
    let delaySamples: Int          // Sample-accurate micro-roll for arp chords
}

extension StudioSongDSPState {
    /// Precomputed per-sample multiplicative exponential decay factors (computed ONCE at init).
    struct DecayFactors {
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

    struct VoiceSlot {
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

    func resolveVoiceDuration(for event: StudioSynthTriggerEvent) -> Double {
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

    func spawnVoice(from event: StudioSynthTriggerEvent) {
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

    @inline(__always)
    static func renderMelodicSample(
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
    static func renderDrumSample(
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
}
