import CoreAudio

/// Real-time safe: does not allocate, lock or log.
public enum TapRenderer {
    private static let sampleSize = MemoryLayout<Float>.size

    /// Pointer to a channel's first sample, stride between frames (in channels) and frame count.
    private typealias Channel = (base: UnsafeMutablePointer<Float>, stride: Int, frames: Int)

    /// The `index`-th channel when counting across the `range` buffers of `list`.
    /// Buffers with nil `mData` are counted but give no pointer; buffers with zero channels are skipped.
    private static func channel(_ index: Int, in list: UnsafeMutableAudioBufferListPointer,
                                buffers range: Range<Int>) -> Channel? {
        var remaining = index
        for b in range {
            let buffer = list[b]
            let channels = Int(buffer.mNumberChannels)
            guard channels > 0 else { continue }
            if remaining < channels {
                guard let data = buffer.mData else { return nil }
                let frames = Int(buffer.mDataByteSize) / (sampleSize * channels)
                return (data.assumingMemoryBound(to: Float.self) + remaining, channels, frames)
            }
            remaining -= channels
        }
        return nil
    }

    /// The LAST `tapBufferCount` input buffers are the tap (earlier ones are the device's own inputs and are ignored).
    /// Clears all output buffers first. Writes left and right to the first two output channels (counting across
    /// buffers), or (L+R)/2 if there is only one output channel. The gain moves linearly from
    /// startGain to endGain over the frames. Returns the absolute peak of the tap input.
    public static func render(input: UnsafeMutableAudioBufferListPointer, tapBufferCount: Int,
                              output: UnsafeMutableAudioBufferListPointer,
                              startGain: Float, endGain: Float) -> Float {
        // 1) Clear the output and count its channels.
        var outputChannels = 0
        for b in 0..<output.count {
            let buffer = output[b]
            outputChannels += Int(buffer.mNumberChannels)
            if let data = buffer.mData { data.initializeMemory(as: UInt8.self, repeating: 0, count: Int(buffer.mDataByteSize)) }
        }

        // 2) Tap buffers: the last `tapBufferCount` input buffers.
        guard tapBufferCount > 0, input.count > 0 else { return 0 }
        let tapBuffers = max(0, input.count - tapBufferCount)..<input.count

        // 3) Peak: every sample in the tap buffers.
        var peak: Float = 0
        for b in tapBuffers {
            let buffer = input[b]
            guard let data = buffer.mData else { continue }
            let samples = data.assumingMemoryBound(to: Float.self)
            for i in 0..<(Int(buffer.mDataByteSize) / sampleSize) {
                let magnitude = abs(samples[i])
                if magnitude > peak { peak = magnitude }
            }
        }

        // 4) Source: the tap's first two channels (a single channel goes to both sides).
        guard let left = channel(0, in: input, buffers: tapBuffers) else { return peak }
        let right = channel(1, in: input, buffers: tapBuffers) ?? left
        let sourceFrames = min(left.frames, right.frames)
        let allOutput = 0..<output.count

        if outputChannels == 1 {
            guard let out = channel(0, in: output, buffers: allOutput) else { return peak }
            let frames = min(sourceFrames, out.frames)
            for i in 0..<frames {
                let g = gain(at: i, of: frames, startGain, endGain)
                out.base[i * out.stride] = (left.base[i * left.stride] + right.base[i * right.stride]) * 0.5 * g
            }
        } else if outputChannels >= 2 {
            let outLeft = channel(0, in: output, buffers: allOutput)
            let outRight = channel(1, in: output, buffers: allOutput)
            let frames = min(sourceFrames, outLeft?.frames ?? Int.max, outRight?.frames ?? Int.max)
            guard frames != Int.max else { return peak }
            for i in 0..<frames {
                let g = gain(at: i, of: frames, startGain, endGain)
                if let outLeft { outLeft.base[i * outLeft.stride] = left.base[i * left.stride] * g }
                if let outRight { outRight.base[i * outRight.stride] = right.base[i * right.stride] * g }
            }
        }
        return peak
    }

    /// Gain at frame `i`; reaches exactly `end` on the last frame (the next buffer starts there).
    @inline(__always)
    private static func gain(at i: Int, of frames: Int, _ start: Float, _ end: Float) -> Float {
        start + (end - start) * Float(i + 1) / Float(frames)
    }
}
