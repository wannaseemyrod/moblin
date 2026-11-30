import AVFoundation
import CoreAudio
@testable import Moblin
import Testing

struct AudioEncoderRingBufferSuite {
    private let sampleRate: CMTimeScale = 48000

    private func makeInput(frameCount: Int) throws -> AVAudioPCMBuffer {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16,
                                                sampleRate: Double(sampleRate),
                                                channels: 1,
                                                interleaved: true))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(frameCount)))
        buffer.frameLength = UInt32(frameCount)
        return buffer
    }

    @Test(arguments: [1024, 960])
    func timestampsWithinInputUseSampleRate(blockSize: Int) throws {
        let input = try makeInput(frameCount: blockSize * 4)
        var description = input.format.streamDescription.pointee
        let ring = try #require(AudioEncoderRingBuffer(&description, numSamplesPerBuffer: blockSize))
        let start = CMTime(value: 100_123_456_789, timescale: 1_000_000_000)
        ring.setWorkingSampleBuffer(UnsafeMutableAudioBufferListPointer(input.mutableAudioBufferList), start)

        var positions: [CMTime] = []
        while let (_, position) = ring.createOutputBuffer() {
            positions.append(position)
        }

        #expect(positions.count == 4)
        for (index, position) in positions.enumerated() {
            let expected = Double(index * blockSize) / Double(sampleRate)
            #expect(abs((position - start).seconds - expected) < 0.000001)
        }
    }

    @Test(arguments: [1024, 960])
    func emptyReadDoesNotSetTimestampForNextInput(blockSize: Int) throws {
        let input = try makeInput(frameCount: blockSize)
        var description = input.format.streamDescription.pointee
        let ring = try #require(AudioEncoderRingBuffer(&description, numSamplesPerBuffer: blockSize))
        let buffers = UnsafeMutableAudioBufferListPointer(input.mutableAudioBufferList)

        ring.setWorkingSampleBuffer(buffers, .zero)
        #expect(ring.createOutputBuffer()?.1 == .zero)
        #expect(ring.createOutputBuffer() == nil)

        let next = CMTime(value: 6400, timescale: sampleRate)
        ring.setWorkingSampleBuffer(buffers, next)
        #expect(ring.createOutputBuffer()?.1 == next)
    }
}
