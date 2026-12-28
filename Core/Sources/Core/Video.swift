import AVFoundation
import Synchronization
import VideoToolbox

/// One compressed picture of a shared window.
struct VideoFrame: Codable, Sendable {
    enum Codec: String, Codable, Sendable { case hevc, h264 }

    var codec: Codec
    /// What a decoder needs before the first picture. Only key frames carry it.
    var parameters: [Data]?
    var time: Double
    var contents: Data
}

public enum VideoError: Error { case noEncoder, badFrame }

extension VideoFrame {
    init?(_ sample: CMSampleBuffer, codec: Codec) {
        guard let format = sample.formatDescription, let contents = try? sample.dataBuffer?.dataBytes() else { return nil }
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]]
        let isKey = attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool != true
        self.codec = codec
        self.contents = contents
        time = sample.presentationTimeStamp.seconds
        parameters = isKey ? Self.parameters(of: format, codec) : nil
        if isKey, parameters == nil { return nil }
    }

    private static func parameters(of format: CMFormatDescription, _ codec: Codec) -> [Data]? {
        func read(_ index: Int, _ bytes: UnsafeMutablePointer<UnsafePointer<UInt8>?>?, _ size: UnsafeMutablePointer<Int>?, _ count: UnsafeMutablePointer<Int>?) -> OSStatus {
            switch codec {
            case .hevc: CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(format, parameterSetIndex: index, parameterSetPointerOut: bytes, parameterSetSizeOut: size, parameterSetCountOut: count, nalUnitHeaderLengthOut: nil)
            case .h264: CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format, parameterSetIndex: index, parameterSetPointerOut: bytes, parameterSetSizeOut: size, parameterSetCountOut: count, nalUnitHeaderLengthOut: nil)
            }
        }
        var count = 0
        guard read(0, nil, nil, &count) == noErr else { return nil }
        var sets: [Data] = []
        for index in 0..<count {
            var bytes: UnsafePointer<UInt8>?, size = 0
            guard read(index, &bytes, &size, nil) == noErr, let bytes else { return nil }
            sets.append(Data(bytes: bytes, count: size))
        }
        return sets
    }

    func format() throws -> CMVideoFormatDescription? {
        guard let parameters else { return nil }
        // Decoders ask for two or three of these. The rest of the frame is checked by the decoder itself.
        guard (2...8).contains(parameters.count), parameters.allSatisfy({ (1...4_096).contains($0.count) }) else { throw VideoError.badFrame }
        let sets = parameters.map { $0 as NSData }
        let pointers = sets.map { $0.bytes.assumingMemoryBound(to: UInt8.self) }, sizes = sets.map(\.length)
        var format: CMVideoFormatDescription?
        let status = withExtendedLifetime(sets) {
            switch codec {
            case .hevc: CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: nil, parameterSetCount: sets.count, parameterSetPointers: pointers, parameterSetSizes: sizes, nalUnitHeaderLength: 4, extensions: nil, formatDescriptionOut: &format)
            case .h264: CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator: nil, parameterSetCount: sets.count, parameterSetPointers: pointers, parameterSetSizes: sizes, nalUnitHeaderLength: 4, formatDescriptionOut: &format)
            }
        }
        guard status == noErr, let format else { throw VideoError.badFrame }
        return format
    }

    /// Ready to be shown as soon as it arrives.
    func sample(_ format: CMVideoFormatDescription) throws -> CMSampleBuffer {
        guard !contents.isEmpty, time.isFinite else { throw VideoError.badFrame }
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: contents.count, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: contents.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr, let block,
              contents.withUnsafeBytes({ CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: contents.count) }) == noErr
        else { throw VideoError.badFrame }
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMTime(seconds: time, preferredTimescale: 90_000), decodeTimeStamp: .invalid)
        var size = contents.count, sample: CMSampleBuffer?
        guard CMSampleBufferCreateReady(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample) == noErr, let sample
        else { throw VideoError.badFrame }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as? [NSMutableDictionary] {
            attachments.first?[kCMSampleAttachmentKey_DisplayImmediately] = true
            attachments.first?[kCMSampleAttachmentKey_NotSync] = parameters == nil
        }
        return sample
    }
}

/// Compresses pictures on the video hardware: HEVC, or H.264 where there is no HEVC. Used from one queue.
final class VideoEncoder {
    static let bitRate = 12_000_000

    private var session: VTCompressionSession?
    private var codec = VideoFrame.Codec.hevc
    private var size = CMVideoDimensions(width: 0, height: 0)

    deinit { if let session { VTCompressionSessionInvalidate(session) } }

    /// Calls back once for each picture, with nil when it could not be compressed.
    func encode(_ picture: CVPixelBuffer, time: CMTime, done: @escaping @Sendable (VideoFrame?) -> Void) throws {
        let new = CMVideoDimensions(width: Int32(CVPixelBufferGetWidth(picture)), height: Int32(CVPixelBufferGetHeight(picture)))
        if session == nil || new.width != size.width || new.height != size.height { try start(new) }
        guard let session else { throw VideoError.noEncoder }
        let codec = codec
        let status = VTCompressionSessionEncodeFrame(session, imageBuffer: picture, presentationTimeStamp: time, duration: .invalid, frameProperties: nil, infoFlagsOut: nil) { _, _, sample in
            done(sample.flatMap { VideoFrame($0, codec: codec) })
        }
        guard status == noErr else { throw VideoError.noEncoder }
    }

    private func start(_ size: CMVideoDimensions) throws {
        if let session { VTCompressionSessionInvalidate(session) }
        session = nil
        for (codec, type, profile) in [
            (VideoFrame.Codec.hevc, kCMVideoCodecType_HEVC, kVTProfileLevel_HEVC_Main_AutoLevel), (.h264, kCMVideoCodecType_H264, kVTProfileLevel_H264_High_AutoLevel),
        ] {
            var made: VTCompressionSession?
            let hardware = [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true] as CFDictionary
            guard VTCompressionSessionCreate(allocator: nil, width: size.width, height: size.height, codecType: type, encoderSpecification: hardware, imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &made) == noErr, let made else { continue }
            VTSessionSetProperties(made, propertyDictionary: [
                kVTCompressionPropertyKey_RealTime: true, kVTCompressionPropertyKey_AllowFrameReordering: false, kVTCompressionPropertyKey_ProfileLevel: profile,
                kVTCompressionPropertyKey_AverageBitRate: Self.bitRate, kVTCompressionPropertyKey_ExpectedFrameRate: 30, kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration: 4,
            ] as CFDictionary)
            session = made
            self.codec = codec
            self.size = size
            return
        }
        throw VideoError.noEncoder
    }
}

/// The Mac's end of a shared window. Pictures go in, and what the network cannot take in time is left out.
public final class OutgoingVideo: Sendable {
    /// Pictures being compressed or sent. More would only add delay.
    static let mostWaiting = 3

    let id = UUID()
    let frames: AsyncStream<VideoFrame>
    private let queue = DispatchQueue(label: "video", qos: .userInteractive)
    private let output: AsyncStream<VideoFrame>.Continuation
    private let waiting = Mutex(0)
    private nonisolated(unsafe) let encoder = VideoEncoder()

    init() { (frames, output) = AsyncStream.makeStream() }

    /// False when the picture was left out.
    @discardableResult public func add(_ picture: CVPixelBuffer, time: CMTime) throws -> Bool {
        guard waiting.withLock({ if $0 >= Self.mostWaiting { return false }; $0 += 1; return true }) else { return false }
        nonisolated(unsafe) let picture = picture
        do {
            try queue.sync {
                try encoder.encode(picture, time: time) { [self] frame in
                    guard let frame, case .enqueued = output.yield(frame) else { return sentOne() }
                }
            }
        } catch {
            sentOne()
            throw error
        }
        return true
    }

    func sentOne() { waiting.withLock { $0 -= 1 } }
    func finish() { output.finish() }
}

/// The TV's end of a shared window.
@MainActor public final class IncomingVideo: Identifiable {
    public nonisolated let id: UUID
    public let layer = AVSampleBufferDisplayLayer()
    private(set) var framesShown = 0
    private var format: CMVideoFormatDescription?

    init(id: UUID) { self.id = id }

    func show(_ frame: VideoFrame) {
        let renderer = layer.sampleBufferRenderer
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding {
            renderer.flush()
            format = nil
        }
        // After a gap only a key frame can start the picture again.
        if let new = try? frame.format() { format = new }
        guard let format, let sample = try? frame.sample(format) else { return }
        renderer.enqueue(sample)
        framesShown += 1
    }
}
