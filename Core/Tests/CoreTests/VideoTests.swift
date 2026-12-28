import CoreMedia
import Foundation
import Synchronization
import Testing
import VideoToolbox
@testable import Core

enum TestPicture {
    /// Grey, with a bright bar that moves.
    static func make(_ index: Int, width: Int = 1920, height: Int = 1080) throws -> CVPixelBuffer {
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &made)
        let picture = try #require(made)
        CVPixelBufferLockBaseAddress(picture, [])
        defer { CVPixelBufferUnlockBaseAddress(picture, []) }
        let base = try #require(CVPixelBufferGetBaseAddress(picture)), row = CVPixelBufferGetBytesPerRow(picture)
        memset(base, 60, row * height)
        let top = index * 16 % (height - 64)
        memset(base + top * row, 220, 64 * row)
        return picture
    }

    static func brightness(_ picture: CVPixelBuffer, y: Int) -> Int {
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        let base = CVPixelBufferGetBaseAddress(picture)!, row = CVPixelBufferGetBytesPerRow(picture)
        return Int(base.load(fromByteOffset: y * row + CVPixelBufferGetWidth(picture) / 2 * 4 + 1, as: UInt8.self))
    }
}

struct VideoTests {
    private func encode(_ count: Int, width: Int = 1920, height: Int = 1080) async throws -> [VideoFrame] {
        let video = OutgoingVideo()
        var frames = video.frames.makeAsyncIterator(), result: [VideoFrame] = []
        for index in 0..<count {
            #expect(try video.add(TestPicture.make(index, width: width, height: height), time: CMTime(value: CMTimeValue(index), timescale: 30)))
            result.append(try #require(await frames.next()))
            video.sentOne()
        }
        return result
    }

    @Test(.timeLimit(.minutes(1))) func whatComesOutIsWhatWentIn() async throws {
        let frames = try await encode(10).map { try JSONDecoder().decode(VideoFrame.self, from: JSONEncoder().encode($0)) }
        let format = try #require(try frames[0].format())
        #expect(CMVideoFormatDescriptionGetDimensions(format).width == 1920)
        #expect(frames.dropFirst().allSatisfy { $0.parameters == nil })

        var made: VTDecompressionSession?
        let attributes = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA] as CFDictionary
        #expect(VTDecompressionSessionCreate(allocator: nil, formatDescription: format, decoderSpecification: nil, imageBufferAttributes: attributes, outputCallback: nil, decompressionSessionOut: &made) == noErr)
        let decoder = try #require(made)
        defer { VTDecompressionSessionInvalidate(decoder) }
        for (index, frame) in frames.enumerated() {
            let seen = Mutex<(bar: Int, rest: Int)?>(nil)
            VTDecompressionSessionDecodeFrame(decoder, sampleBuffer: try frame.sample(format), flags: [], infoFlagsOut: nil) { _, _, picture, _, _ in
                guard let picture else { return }
                let values = (TestPicture.brightness(picture, y: index * 16 + 32), TestPicture.brightness(picture, y: 1_000))
                seen.withLock { $0 = values }
            }
            VTDecompressionSessionWaitForAsynchronousFrames(decoder)
            let values = try #require(seen.withLock { $0 })
            #expect(abs(values.bar - 220) < 20 && abs(values.rest - 60) < 20, "frame \(index): \(values)")
        }
    }

    @Test(.timeLimit(.minutes(1))) func leavesPicturesOutWhenTheNetworkIsSlow() async throws {
        let video = OutgoingVideo()
        var taken = 0
        for index in 0..<10 where try video.add(TestPicture.make(index), time: CMTime(value: CMTimeValue(index), timescale: 30)) { taken += 1 }
        #expect(taken == OutgoingVideo.mostWaiting)
        var frames = video.frames.makeAsyncIterator()
        _ = await frames.next()
        video.sentOne()
        #expect(try video.add(TestPicture.make(11), time: CMTime(value: 11, timescale: 30)))
    }

    @Test @MainActor func ignoresBrokenFrames() async throws {
        let incoming = IncomingVideo(id: UUID())
        incoming.show(VideoFrame(codec: .hevc, parameters: nil, time: 0, contents: Data([1])))
        incoming.show(VideoFrame(codec: .hevc, parameters: [], time: 0, contents: Data([1])))
        incoming.show(VideoFrame(codec: .h264, parameters: [Data([0]), Data([0])], time: 0, contents: Data([1])))
        incoming.show(VideoFrame(codec: .hevc, parameters: [Data(count: 5_000), Data(), Data()], time: .nan, contents: Data()))
        #expect(incoming.framesShown == 0)
    }
}
