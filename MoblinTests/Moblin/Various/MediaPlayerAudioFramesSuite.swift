import AVFoundation
@testable import Moblin
import Testing

struct MediaPlayerAudioFramesSuite {
    private let sampleRate: CMTimeScale = 48000

    private func makeInput(start: Int, count: Int, channels: UInt32 = 2) throws -> CMSampleBuffer {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                                sampleRate: Double(sampleRate),
                                                channels: channels,
                                                interleaved: true))
        let pcm = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(count)))
        pcm.frameLength = UInt32(count)
        let samples = try #require(pcm.floatChannelData?[0])
        for index in 0 ..< count {
            let value = Float(start + index + 1)
            samples[index * Int(channels)] = value
            if channels == 2 {
                samples[index * 2 + 1] = -value
            }
        }
        return try #require(pcm.makeSampleBuffer(CMTime(value: Int64(start), timescale: sampleRate)))
    }

    @Test(arguments: [UInt32(1), 2])
    func unevenReaderBuffersPreserveSamplesAndPadOnlyTheTail(channels: UInt32) throws {
        let first = try makeInput(start: 0, count: 8192, channels: channels)
        let second = try makeInput(start: 8192, count: 1500, channels: channels)
        let player = try #require(MediaPlayerAudioFrames(sampleBuffer: first))
        var positions: [Int64] = []
        var samples: [Float] = []
        func collect(_ buffer: AVAudioPCMBuffer, _ time: CMTime) {
            #expect(buffer.frameLength == 1024)
            positions.append(time.value)
            samples += UnsafeBufferPointer(start: buffer.floatChannelData?[0],
                                           count: Int(buffer.frameLength * channels))
        }
        player.append(first, output: collect)
        player.append(second, output: collect)
        player.finish(output: collect)
        player.finish(output: collect)

        #expect(positions == Array(stride(from: 0, to: 10240, by: 1024)).map(Int64.init))
        let expected = (1 ... 9692).flatMap { value in
            channels == 2 ? [Float(value), -Float(value)] : [Float(value)]
        }
        #expect(samples.prefix(expected.count).elementsEqual(expected))
        #expect(samples.dropFirst(expected.count).allSatisfy { $0 == 0 })
        #expect(player.end.value == 10240)
    }

    @Test
    func shortGapFillsOnlyMissingSamplesAndOverlappingInputIsTrimmed() throws {
        let first = try makeInput(start: 0, count: 1040, channels: 1)
        let afterGap = try makeInput(start: 1050, count: 600, channels: 1)
        let overlap = try makeInput(start: 1645, count: 403, channels: 1)
        let player = try #require(MediaPlayerAudioFrames(sampleBuffer: first))
        var positions: [Int64] = []
        var samples: [Float] = []
        func collect(_ buffer: AVAudioPCMBuffer, _ time: CMTime) {
            positions.append(time.value)
            samples += UnsafeBufferPointer(start: buffer.floatChannelData?[0], count: Int(buffer.frameLength))
        }
        player.append(first, output: collect)
        player.append(afterGap, output: collect)
        player.append(overlap, output: collect)
        player.finish(output: collect)

        #expect(positions == [0, 1024])
        var expected = (1 ... 1040).map { Float($0) }
        expected += Array(repeating: 0, count: 10)
        expected += (1051 ... 2048).map { Float($0) }
        #expect(samples == expected)
    }

    @Test
    func longGapKeepsNextTimestamp() throws {
        let first = try makeInput(start: 0, count: 1040)
        let second = try makeInput(start: 6400, count: 2048)
        let player = try #require(MediaPlayerAudioFrames(sampleBuffer: first))
        var positions: [Int64] = []
        player.append(first) { _, time in positions.append(time.value) }
        player.append(second) { _, time in positions.append(time.value) }
        player.finish { _, time in positions.append(time.value) }
        #expect(positions == [0, 1024, 6400, 7424])
    }

    @Test
    func pausedStereoBufferIsSilent() throws {
        let first = try makeInput(start: 0, count: 1040)
        let player = try #require(MediaPlayerAudioFrames(sampleBuffer: first))
        let silence = try #require(player.silence(at: .zero))
        #expect(silence.numSamples == 1024)
        try silence.withAudioBufferList { buffers, _ in
            let data = try #require(buffers[0].mData)
            let samples = UnsafeRawBufferPointer(start: data, count: Int(buffers[0].mDataByteSize))
            #expect(samples.allSatisfy { $0 == 0 })
        }
    }
}
