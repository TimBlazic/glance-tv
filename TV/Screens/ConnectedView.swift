import SwiftUI

struct ConnectedView: View {
    let open: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            Backdrop(.herakles).frame(width: 1920, height: 1080)
            LinearGradient(colors: [.ink.opacity(0.75), .ink.opacity(0.4)], startPoint: .leading, endPoint: .trailing)
            PixelText("CONNECTED.", size: 130, glows: true).placed(x: 80, y: 64)
            Text("2 of 2").frame(width: 300, alignment: .trailing).placed(x: 1540, y: 60)
            VStack(alignment: .leading, spacing: 32) {
                Text("Send things here from your Mac").font(.text(72, .medium)).tracking(-2.5)
                Text("Click \(Bundle.main.appName) in the menu bar, paste a link from YouTube or Apple Music and choose Play on the TV.").font(.text(31))
            }
            .placed(x: 80, y: 400, width: 900)
            Button("Open the dashboard", action: open).buttonStyle(PillButtonStyle.large()).focused($isFocused).placed(x: 80, y: 916)
        }
        .screen(hasGrid: false)
        .task { isFocused = true }
    }
}
