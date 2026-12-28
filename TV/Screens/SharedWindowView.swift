import Core
import SwiftUI

struct SharedWindowView: View {
    let video: IncomingVideo
    let stop: () -> Void
    @State private var showsButton = true
    @State private var moves = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            VideoLayer(layer: video.layer)
            BackButton()
                .background(Color.ink.opacity(0.5), in: .capsule)
                .environment(\.goBack) { if showsButton { stop() } else { moves += 1 } }
                .placed(x: 80, y: 60)
                .opacity(showsButton ? 1 : 0)
        }
        .frame(width: 1920, height: 1080)
        .font(.text(27))
        .onMoveCommand { _ in moves += 1 }
        .onExitCommand(perform: stop)
        .animation(.easeOut(duration: 0.25), value: showsButton)
        .task(id: moves) {
            showsButton = true
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { showsButton = false }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

private struct VideoLayer: UIViewRepresentable {
    let layer: CALayer

    final class Host: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            layer.sublayers?.forEach { $0.frame = bounds }
        }
    }

    func makeUIView(context: Context) -> Host {
        let host = Host()
        host.isUserInteractionEnabled = false
        host.layer.addSublayer(layer)
        return host
    }

    func updateUIView(_ host: Host, context: Context) {}
}
