import Core
@preconcurrency import ScreenCaptureKit

/// Shows one window on the TV. The person picks it in the picker of macOS every time, and nothing is kept.
@MainActor @Observable
final class WindowShare {
    private(set) var isPicking = false
    private(set) var isSharing = false
    private(set) var problem: String?

    @ObservationIgnored private let session: MacSession
    @ObservationIgnored private var stream: SCStream?
    @ObservationIgnored private var output: Output?
    @ObservationIgnored private lazy var watcher = Watcher(self)

    init(_ session: MacSession) {
        self.session = session
        session.onVideoEnded = { [weak self] in self?.stop() }
    }

    func pick() {
        guard !isSharing else { return }
        problem = nil
        let picker = SCContentSharingPicker.shared
        var choices = SCContentSharingPickerConfiguration()
        choices.allowedPickerModes = .singleWindow
        choices.allowsChangingSelectedContent = false
        picker.defaultConfiguration = choices
        picker.add(watcher)
        picker.isActive = true
        isPicking = true
        picker.present(using: .window)
    }

    func stop(_ problem: String? = nil) {
        closePicker()
        isSharing = false
        if let problem { self.problem = problem }
        output = nil
        session.stopVideo()
        guard let stream else { return }
        self.stream = nil
        Task { try? await stream.stopCapture() }
    }

    private func closePicker() {
        guard isPicking else { return }
        isPicking = false
        SCContentSharingPicker.shared.remove(watcher)
        SCContentSharingPicker.shared.isActive = false
    }

    private func start(_ filter: SCContentFilter) async {
        guard isPicking else { return }
        closePicker()
        guard let video = session.startVideo() else { return problem = "Your Apple TV is away." }
        let output = Output(video) { [weak self] in Task { @MainActor in self?.stop("This Mac could not compress the picture.") } }
        let stream = SCStream(filter: filter, configuration: Self.configuration(filter), delegate: watcher)
        self.output = output
        self.stream = stream
        isSharing = true
        do {
            try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: output.queue)
            try await stream.startCapture()
            // Stopped while it was still starting.
            if self.stream !== stream { try? await stream.stopCapture() }
        } catch {
            if self.stream === stream { stop("The window could not be shared.") }
        }
    }

    private static func configuration(_ filter: SCContentFilter) -> SCStreamConfiguration {
        let scale = CGFloat(filter.pointPixelScale), size = filter.contentRect.size
        let width = max(size.width * scale, 2), height = max(size.height * scale, 2)
        let fit = min(1, 1920 / width, 1080 / height)
        let configuration = SCStreamConfiguration()
        // Video needs even sizes.
        configuration.width = max(Int(width * fit) / 2 * 2, 64)
        configuration.height = max(Int(height * fit) / 2 * 2, 64)
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        configuration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        configuration.queueDepth = 5
        configuration.capturesAudio = false
        return configuration
    }

    private final class Output: NSObject, SCStreamOutput {
        let queue = DispatchQueue(label: "window", qos: .userInteractive)
        private let video: OutgoingVideo
        private let failed: @Sendable () -> Void

        init(_ video: OutgoingVideo, failed: @escaping @Sendable () -> Void) {
            self.video = video
            self.failed = failed
        }

        func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
            guard type == .screen, let picture = sample.imageBuffer,
                  let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
                  info[.status] as? Int == SCFrameStatus.complete.rawValue else { return }
            do { try video.add(picture, time: sample.presentationTimeStamp) } catch { failed() }
        }
    }

    private final class Watcher: NSObject, SCContentSharingPickerObserver, SCStreamDelegate, @unchecked Sendable {
        @MainActor private weak var share: WindowShare?

        @MainActor init(_ share: WindowShare) { self.share = share }

        nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
            Task { @MainActor in await share?.start(filter) }
        }

        nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
            Task { @MainActor in share?.closePicker() }
        }

        nonisolated func contentSharingPickerStartDidFailWithError(_ error: any Error) {
            Task { @MainActor in share?.stop("macOS could not show the list of windows.") }
        }

        nonisolated func stream(_ stream: SCStream, didStopWithError error: any Error) {
            Task { @MainActor in if share?.stream === stream { share?.stop() } }
        }
    }
}
