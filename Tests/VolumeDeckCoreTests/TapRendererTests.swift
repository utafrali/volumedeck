import CoreAudio
import XCTest
@testable import VolumeDeckCore

/// Builds test buffers and frees them at the end of the test.
private final class BufferListFixture {
    let list: UnsafeMutableAudioBufferListPointer
    private var storages: [UnsafeMutablePointer<Float>] = []

    /// Each item is a buffer: channel count, frame count and a fill function (frame, channel) → value.
    init(_ buffers: [(channels: Int, frames: Int, fill: (Int, Int) -> Float)]) {
        // allocate(maximumBuffers:) needs at least 1; for an empty list mNumberBuffers is set to 0.
        list = AudioBufferList.allocate(maximumBuffers: max(buffers.count, 1))
        list.count = buffers.count
        for (index, spec) in buffers.enumerated() {
            let count = spec.channels * spec.frames
            let storage = UnsafeMutablePointer<Float>.allocate(capacity: max(count, 1))
            for frame in 0..<spec.frames {
                for channel in 0..<spec.channels {
                    storage[frame * spec.channels + channel] = spec.fill(frame, channel)
                }
            }
            storages.append(storage)
            list[index] = AudioBuffer(mNumberChannels: UInt32(spec.channels),
                                      mDataByteSize: UInt32(count * MemoryLayout<Float>.size),
                                      mData: UnsafeMutableRawPointer(storage))
        }
    }

    /// The (frame, channel) values of buffer `index`, in frame order.
    func frames(_ index: Int) -> [[Float]] {
        let buffer = list[index]
        let channels = Int(buffer.mNumberChannels)
        let frames = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * channels)
        let data = storages[index]
        return (0..<frames).map { frame in (0..<channels).map { data[frame * channels + $0] } }
    }

    deinit {
        storages.forEach { $0.deallocate() }
        free(list.unsafeMutablePointer)
    }
}

/// 4 frames of interleaved stereo tap: L = 1.0, R = 0.5.
private func stereoTap(frames: Int = 4) -> (channels: Int, frames: Int, fill: (Int, Int) -> Float) {
    (2, frames, { _, channel in channel == 0 ? 1.0 : 0.5 })
}

private func silent(channels: Int, frames: Int = 4, fill: Float = 0) -> (channels: Int, frames: Int, fill: (Int, Int) -> Float) {
    (channels, frames, { _, _ in fill })
}

final class TapRendererTests: XCTestCase {
    private func render(_ input: BufferListFixture, tapBufferCount: Int = 1, _ output: BufferListFixture,
                        start: Float = 1, end: Float = 1) -> Float {
        TapRenderer.render(input: input.list, tapBufferCount: tapBufferCount, output: output.list,
                           startGain: start, endGain: end)
    }

    func test_stereoToStereo() {
        let input = BufferListFixture([stereoTap()])
        let output = BufferListFixture([silent(channels: 2)])
        let peak = render(input, output)
        XCTAssertEqual(output.frames(0), Array(repeating: [1.0, 0.5], count: 4))
        XCTAssertEqual(peak, 1.0)
    }

    func test_gainApplied() {
        let input = BufferListFixture([stereoTap()])
        let output = BufferListFixture([silent(channels: 2)])
        _ = render(input, output, start: 0.5, end: 0.5)
        XCTAssertEqual(output.frames(0), Array(repeating: [0.5, 0.25], count: 4))
    }

    func test_gainRampEndpoints() {
        let input = BufferListFixture([stereoTap()])
        let output = BufferListFixture([silent(channels: 2)])
        _ = render(input, output, start: 0, end: 1)
        let left = output.frames(0).map { $0[0] }
        XCTAssertLessThanOrEqual(left[0], 0.26)
        XCTAssertGreaterThan(left[3], left[0])
        for i in 1..<left.count { XCTAssertGreaterThan(left[i], left[i - 1]) }
    }

    func test_monoOutputAverages() {
        let input = BufferListFixture([stereoTap()])
        let output = BufferListFixture([silent(channels: 1)])
        _ = render(input, output)
        XCTAssertEqual(output.frames(0), Array(repeating: [0.75], count: 4))
    }

    func test_extraOutputChannelsSilent() {
        let input = BufferListFixture([stereoTap()])
        let output = BufferListFixture([silent(channels: 4, fill: 9)])
        _ = render(input, output)
        XCTAssertEqual(output.frames(0), Array(repeating: [1.0, 0.5, 0, 0], count: 4))
    }

    func test_twoMonoOutputBuffers() {
        let input = BufferListFixture([stereoTap()])
        let output = BufferListFixture([silent(channels: 1), silent(channels: 1)])
        _ = render(input, output)
        XCTAssertEqual(output.frames(0), Array(repeating: [1.0], count: 4))
        XCTAssertEqual(output.frames(1), Array(repeating: [0.5], count: 4))
    }

    func test_deviceInputBuffersIgnored() {
        let input = BufferListFixture([silent(channels: 2, fill: 9), stereoTap()])
        let output = BufferListFixture([silent(channels: 2)])
        let peak = render(input, tapBufferCount: 1, output)
        XCTAssertEqual(output.frames(0), Array(repeating: [1.0, 0.5], count: 4))
        XCTAssertEqual(peak, 1.0)
    }

    func test_nonInterleavedTap() {
        let input = BufferListFixture([silent(channels: 1, fill: 1.0), silent(channels: 1, fill: 0.5)])
        let output = BufferListFixture([silent(channels: 2)])
        _ = render(input, tapBufferCount: 2, output)
        XCTAssertEqual(output.frames(0), Array(repeating: [1.0, 0.5], count: 4))
    }

    func test_noInputZeroesOutput() {
        let input = BufferListFixture([])
        let output = BufferListFixture([silent(channels: 2, fill: 9)])
        let peak = render(input, output)
        XCTAssertEqual(output.frames(0), Array(repeating: [0, 0], count: 4))
        XCTAssertEqual(peak, 0)
    }

    func test_fewerOutputFramesThanInput() {
        let input = BufferListFixture([stereoTap(frames: 4)])
        let output = BufferListFixture([silent(channels: 2, frames: 2)])
        _ = render(input, output)
        XCTAssertEqual(output.frames(0), Array(repeating: [1.0, 0.5], count: 2))
    }
}
