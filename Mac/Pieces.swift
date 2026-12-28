import SwiftUI

struct Page<Content: View, Footer: View>: View {
    var number: Int?
    let title: String
    let text: String
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(Bundle.main.appName)
                Spacer()
                if let number { Text("\(number) of 3").opacity(0.64) }
            }
            PixelText(title, size: 66, glows: true).padding(.top, 18)
            Text(text).font(.text(19)).fixedSize(horizontal: false, vertical: true).padding(.top, 19)
            content
            Spacer(minLength: 0)
            HStack { footer }
        }
        .padding(EdgeInsets(top: 32, leading: 38, bottom: 29, trailing: 38))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Pill: ButtonStyle {
    var isMain = false
    var height: CGFloat = 50
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.text(height < 40 ? 14 : 16, .medium))
            .padding(.horizontal, height < 40 ? 16 : 24)
            .frame(height: height)
            .background(isMain ? Color.paper : .raised, in: .capsule)
            .foregroundStyle(isMain ? Color.ink : .paper)
            .opacity(configuration.isPressed ? 0.8 : isEnabled ? 1 : 0.4)
            .contentShape(.capsule)
    }
}

struct Field: View {
    let label: String
    @Binding var text: String
    var isSecret = false
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if isSecret { SecureField(label, text: $text) } else { TextField(label, text: $text) }
        }
        .textFieldStyle(.plain)
        .focused($isFocused)
        .padding(.horizontal, 17)
        .frame(height: 50)
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.paper.opacity(isFocused ? 1 : 0.3), lineWidth: isFocused ? 2 : 1) }
    }
}

struct SmallField: View {
    let label: String
    @Binding var text: String
    @FocusState private var isFocused: Bool
    @State private var isHovered = false

    var body: some View {
        TextField(label, text: $text)
            .textFieldStyle(.plain)
            .focused($isFocused)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Color.raised, in: .rect(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.paper.opacity(isFocused ? 1 : isHovered ? 0.6 : 0.3)) }
            .onHover { isHovered = $0 }
    }
}

/// Takes a dropped or chosen picture.
struct PictureWell<Label: View>: View {
    let take: (Data) -> Void
    @ViewBuilder var label: Label
    @State private var isChoosing = false
    @State private var isTargeted = false

    var body: some View {
        Button { isChoosing = true } label: { label.opacity(isTargeted ? 0.6 : 1).contentShape(.rect) }
            .buttonStyle(.plain)
            .dropDestination(for: Data.self) { items, _ in
                items.forEach(take)
                return !items.isEmpty
            } isTargeted: { isTargeted = $0 }
            .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
                for url in (try? result.get()) ?? [] {
                    let isScoped = url.startAccessingSecurityScopedResource()
                    defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url) { take(data) }
                }
            }
    }
}

struct Picture: View {
    let url: URL?
    let size: CGSize
    var radius: CGFloat = 7

    var body: some View {
        Group {
            if let image = Image(file: url, side: max(size.width, size.height) * 2) { image.resizable().scaledToFill() } else { Color.raised }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(.rect(cornerRadius: radius))
    }
}
