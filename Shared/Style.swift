import SwiftUI

extension Color {
    static let ink = Color(red: 8 / 255, green: 9 / 255, blue: 14 / 255)
    static let paper = Color(red: 237 / 255, green: 239 / 255, blue: 241 / 255)
    static let panel = Color(red: 14 / 255, green: 16 / 255, blue: 26 / 255)
    static let raised = Color(red: 27 / 255, green: 30 / 255, blue: 46 / 255)
    static let blue = Color(red: 70 / 255, green: 92 / 255, blue: 214 / 255)
    static let peach = Color(red: 255 / 255, green: 205 / 255, blue: 168 / 255)
    static let flame = Color(red: 250 / 255, green: 84 / 255, blue: 48 / 255)
    static let night = Color(red: 16 / 255, green: 22 / 255, blue: 74 / 255)
    static let dusk = Color(red: 26 / 255, green: 16 / 255, blue: 48 / 255)

    init(rgb: Int) { self.init(red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255) }
}

extension Font {
    enum TextWeight: String { case regular = "RedHatDisplay-Regular", medium = "RedHatDisplay-Regular_Medium" }

    static func text(_ size: CGFloat, _ weight: TextWeight = .regular) -> Font {
        .custom(weight.rawValue, fixedSize: size)
    }
}

struct PixelText: View {
    var lines: [String]
    var size: CGFloat
    var lineHeight: CGFloat = 0.8
    var glows = false

    init(_ lines: String..., size: CGFloat, lineHeight: CGFloat = 0.8, glows: Bool = false) {
        self.lines = lines
        self.size = size
        self.lineHeight = lineHeight
        self.glows = glows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: size * (lineHeight - 1)) {
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.custom("GlancePixel-Regular", fixedSize: size))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .frame(height: size)
            }
        }
        .padding(.vertical, size * (lineHeight - 1) / 2)
        .shadow(color: .paper.opacity(glows ? 0.45 : 0), radius: 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.joined(separator: " "))
    }
}

extension Bundle {
    var appName: String { object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "" }
    var serviceName: String { object(forInfoDictionaryKey: "ServiceName") as? String ?? "" }
}

extension Image {
    private static nonisolated(unsafe) let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 30
        return cache
    }()

    /// Reads the picture no larger than it is shown, and keeps it for the next time.
    init?(file url: URL?, side: CGFloat = 1920) {
        guard let url else { return nil }
        let key = "\(url.path) \(side)" as NSString
        if let image = Self.cache.object(forKey: key) {
            self.init(decorative: image, scale: 1)
            return
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side, kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        Self.cache.setObject(image, forKey: key)
        self.init(decorative: image, scale: 1)
    }
}
