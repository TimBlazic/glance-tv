import Core
import SwiftUI

struct BackgroundView: View {
    let firstName: String?
    let own: Photo?
    let now: Date
    @AppStorage(Background.key) private var used = Background.standard
    @State private var preview: Background = .landscape(.standard)
    @FocusState private var focused: String?
    @Environment(\.pictureURL) private var pictureURL

    private var ownURL: URL? { own.flatMap(pictureURL.url) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Backdrop(url: url).frame(width: 1920, height: 1080)
            LinearGradient(stops: [
                .init(color: .ink.opacity(0.6), location: 0), .init(color: .ink.opacity(0.15), location: 0.35),
                .init(color: .ink.opacity(0.9), location: 0.62), .init(color: .ink, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            Clock(now: now)
            Group {
                if let name = firstName?.uppercased() { PixelText("WELCOME,", "\(name).", size: 130, lineHeight: 0.94, glows: true) } else { PixelText("WELCOME.", size: 130, glows: true) }
            }
            .placed(x: 80, y: 190)
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.text(54, .medium)).tracking(-1.6)
                    Text(hint)
                }
                Spacer()
                if preview != .own || ownURL != nil {
                    Button(preview == used ? "In use" : "Use this one") { used = preview }
                        .buttonStyle(PillButtonStyle.large())
                        .focused($focused, equals: "use")
                }
            }
            .frame(width: 1760, height: 110)
            .focusSection()
            .placed(x: 80, y: 540)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(280), spacing: 16), count: 6), alignment: .leading, spacing: 16) {
                ForEach(Landscape.allCases) { landscape in thumbnail(.landscape(landscape), landscape.url, landscape.name) }
                if let ownURL { thumbnail(.own, ownURL, "Your own photo") } else { ownTile }
            }
            .frame(width: 1760, alignment: .leading)
            .focusSection()
            .placed(x: 80, y: 688)
            HStack(spacing: 28) {
                BackButton()
                Text("Background")
            }
            .acrossTheScreen()
            .placed(x: 80, y: 46)
        }
        .screen(hasGrid: preview == .own)
        .onAppear { preview = used == .standard ? .landscape(.standard) : used }
        .defaultFocus($focused, used == .standard ? Landscape.standard.rawValue : used.rawValue, priority: .userInitiated)
        .onChange(of: focused) { if let focused, focused != "use" { preview = Background(rawValue: focused) } }
    }

    private var url: URL? {
        switch preview {
        case .landscape(let landscape): landscape.url
        case .own: ownURL
        case .standard: Landscape.standard.url
        }
    }

    private var title: String {
        if case .landscape(let landscape) = preview { landscape.name } else { "Your own photo" }
    }

    private var hint: String {
        if preview == .own && ownURL == nil { return "Open \(Bundle.main.appName) on your Mac and choose a background there." }
        return preview == used ? "On your home screen now" : "Preview"
    }

    private func thumbnail(_ background: Background, _ url: URL?, _ name: String) -> some View {
        Button { used = background } label: { Backdrop(url: url, side: 480).frame(width: 280, height: 158) }
            .buttonStyle(CardButtonStyle(corners: .all(12)))
            .focused($focused, equals: background.rawValue)
            .zIndex(focused == background.rawValue ? 1 : 0)
            .accessibilityLabel(name)
    }

    private var ownTile: some View {
        Button {} label: {
            VStack(alignment: .leading, spacing: 0) {
                Text("Your own photo").font(.text(31, .medium))
                Text("Send it from your Mac")
            }
            .padding(.horizontal, 34)
            .frame(width: 576, height: 158, alignment: .leading)
            .background(Color.blue)
        }
        .buttonStyle(CardButtonStyle(corners: .all(12)))
        .focused($focused, equals: Background.own.rawValue)
        .frame(width: 280, alignment: .leading)
    }
}
