import SwiftUI

/// The photos that come with the app. CREDITS.md says where each one is from.
enum Landscape: String, CaseIterable, Identifiable {
    case alps, earth, atacama, coast
    case emeraldLake = "emerald-lake"
    case pyrenees
    case forestLake = "forest-lake"
    case mountBaker = "mount-baker"
    case meadow, scandinavia

    var id: String { rawValue }
    var url: URL? { Bundle.main.url(forResource: rawValue, withExtension: "jpg") }

    var name: String {
        switch self {
        case .alps: "Morning in the Alps"
        case .earth: "Above the Earth"
        case .atacama: "Atacama"
        case .coast: "Blue horizon"
        case .emeraldLake: "Emerald Lake"
        case .pyrenees: "Red peaks"
        case .forestLake: "Forest lake"
        case .mountBaker: "Mount Baker"
        case .meadow: "Flower meadow"
        case .scandinavia: "Scandinavia at night"
        }
    }
}

/// What the person chose for the home screens. Until then each home screen has its own photo.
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

    init(_ landscape: Landscape, side: CGFloat = 1920) { self.init(url: landscape.url, side: side) }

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

/// A strip of a photo across the top that fades into the screen.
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
                    .init(color: .night.opacity(0.7), location: 0), .init(color: .night.opacity(0.3), location: 0.45), .init(color: .ink, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
            .clipped()
    }
}
