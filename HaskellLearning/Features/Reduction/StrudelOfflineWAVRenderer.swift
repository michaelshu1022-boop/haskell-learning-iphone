import Foundation

// MARK: - Pure-Swift Offline 44.1kHz 16-Bit Stereo PCM WAV Renderer & Export Payload

struct StudioExportedWAVItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
}

enum StrudelOfflineWAVRenderer {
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
