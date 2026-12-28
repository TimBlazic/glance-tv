import SwiftUI

/// The pictures that come with the app. CREDITS.md says where each one is from.
enum Landscape: String, CaseIterable, Identifiable {
    case general, proserpina, rider, fortuna, herakles, ugolino, victory, globe, laurel, nydia

    static let standard = Landscape.general

    var id: String { rawValue }
    var url: URL? { Bundle.main.url(forResource: rawValue, withExtension: "jpg") }
    var name: String { rawValue.capitalized }
}

/// What the person chose for the home screen.
enum Background: RawRepresentable, Equatable {
    static let key = "background"
    case standard, own, landscape(Landscape)

    init(rawValue: String) {
        self = rawValue == "own" ? .own : Landscape(rawValue: rawValue).map(Background.landscape) ?? .standard
    }

    var rawValue: String {
        switch self {
        case .standard: ""
        case .own: "own"
        case .landscape(let landscape): landscape.rawValue
        }
    }
}

struct Backdrop: View {
    let url: URL?
    var side: CGFloat = 1920

    /// In all its detail, because the dots of these pictures blur when they are made smaller.
    init(_ landscape: Landscape, side: CGFloat = 3840) { self.init(url: landscape.url, side: side) }

    init(url: URL?, side: CGFloat = 1920) {
        self.url = url
        self.side = side
    }

    var body: some View {
        if let picture = Image(file: url, side: side) {
            picture.resizable().scaledToFill()
        } else {
            LinearGradient(colors: [.ink, .blue, .dusk], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// Darkens a picture that comes with the app where the texts are, because the statues are bright.
struct Shade: View {
    /// Two lines of large text at the top left can reach the statue.
    var hasGreeting = false

    var body: some View {
        ZStack {
            if hasGreeting {
                LinearGradient(stops: [
                    .init(color: .ink.opacity(0.3), location: 0), .init(color: .ink.opacity(0.4), location: 0.38),
                    .init(color: .ink.opacity(0.66), location: 0.5), .init(color: .ink.opacity(0.66), location: 0.62), .init(color: .ink.opacity(0), location: 0.74),
                ], startPoint: .leading, endPoint: .trailing)
                    .mask {
                        LinearGradient(stops: [.init(color: .black, location: 0.3), .init(color: .clear, location: 0.42)], startPoint: .top, endPoint: .bottom)
                    }
            }
            LinearGradient(stops: [
                .init(color: .ink.opacity(0.35), location: 0), .init(color: .ink.opacity(0.1), location: 0.3),
                .init(color: .ink.opacity(0.6), location: 0.55), .init(color: .ink.opacity(0.84), location: 0.66), .init(color: .ink.opacity(0.84), location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
        .frame(width: 1920, height: 1080)
    }
}

/// A strip of a picture across the top that fades into the screen. Below the title it is dark enough for a list.
struct PhotoHeader: View {
    let landscape: Landscape
    let top: CGFloat
    let height: CGFloat

    var body: some View {
        Backdrop(landscape)
            .frame(width: 1920, height: 1080)
            .offset(y: -top)
            .frame(width: 1920, height: height, alignment: .top)
            .overlay {
                LinearGradient(stops: [
                    .init(color: .ink.opacity(0.45), location: 0), .init(color: .ink.opacity(0.3), location: 100 / height), .init(color: .ink.opacity(0.8), location: 210 / height),
                    .init(color: .ink, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
            .clipped()
    }
}
