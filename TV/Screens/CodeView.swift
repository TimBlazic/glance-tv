import SwiftUI

struct CodeView: View {
    /// Nil while the Mac finishes connecting.
    let code: String?
    let expires: Date?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Backdrop(.standard).frame(width: 1920, height: 1080)
            LinearGradient(stops: [.init(color: .ink.opacity(0.6), location: 0.8), .init(color: .ink.opacity(0.85), location: 0.9)], startPoint: .top, endPoint: .bottom)
            PixelText("HELLO.", size: 130, glows: true).placed(x: 80, y: 64)
            Text("1 of 2").frame(width: 300, alignment: .trailing).placed(x: 1540, y: 60)
            Text(code == nil ? "Connecting to your Mac" : "Type this code on your Mac")
                .font(.text(54, .medium)).placed(x: 80, y: 360)
            if let code {
                PixelText("\(code.prefix(3)) \(code.suffix(3))", size: 340, glows: true).placed(x: 80, y: 478)
                    .accessibilityLabel(code.map(String.init).joined(separator: " "))
            }
            HStack {
                Text("Open \(Bundle.main.appName) on your Mac. Both need to be on the same Wi-Fi.")
                Spacer()
                if let expires {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let minutes = max(1, Int((expires.timeIntervalSince(context.date) / 60).rounded(.up)))
                        Text("New code in \(minutes) \(minutes == 1 ? "minute" : "minutes")")
                    }
                }
            }
            .placed(x: 80, y: 980, width: 1760)
        }
        .screen(hasGrid: false)
        .onAppear { setIdle(disabled: true) }
        .onDisappear { setIdle(disabled: false) }
    }

    private func setIdle(disabled: Bool) {
        #if os(tvOS)
        UIApplication.shared.isIdleTimerDisabled = disabled
        #endif
    }
}
