import Core
import SwiftUI

/// What opens from the menu bar.
struct SendView: View {
    let dashboard: Dashboard
    @State private var text = ""
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                PixelText("SEND TO TV", size: 54, glows: true)
                Spacer()
                MoreMenu(dashboard: dashboard)
            }
            Text("Paste a link to a YouTube video or to Apple Music.").padding(.top, 20)
            Field(label: "YouTube or Apple Music link", text: $text).padding(.top, 11).onSubmit { send(plays: true) }
            HStack(spacing: 12) {
                Button(dashboard.isSending ? "Sending" : "Play on the TV") { send(plays: true) }.buttonStyle(Pill(isMain: true))
                Button("Keep for later") { send(plays: false) }.buttonStyle(Pill())
            }
            .disabled(text.isEmpty || dashboard.isSending)
            .padding(.top, 14)
            Text(message ?? status).opacity(0.64).padding(.top, 14)
            VStack(spacing: 0) {
                ForEach(dashboard.choices.sent.prefix(4)) { link in SentRow(dashboard: dashboard, link: link) { message = $0 } }
            }
            .padding(.top, 14)
            ShareRow(dashboard: dashboard)
        }
        .padding(EdgeInsets(top: 26, leading: 29, bottom: 22, trailing: 29))
        .frame(width: 504)
        .background(Color.panel)
        .foregroundStyle(Color.paper)
        .font(.text(16))
        .preferredColorScheme(.dark)
    }

    private var status: String {
        let session = dashboard.session
        return session.isConnected ? "Connected to your Apple TV." : session.isPaired ? "Your Apple TV is away." : "No Apple TV yet. Pair one from the settings above."
    }

    private func send(plays: Bool) {
        guard !text.isEmpty, !dashboard.isSending else { return }
        Task {
            message = nil
            let sent = SentLink.Target(text) != nil
            message = await dashboard.send(text, plays: plays) ?? "It is on the TV now."
            if sent { text = "" }
        }
    }
}

private struct ShareRow: View {
    let dashboard: Dashboard

    var body: some View {
        let share = dashboard.share
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(share.isSharing ? "A window is on the TV" : "Show a window").font(.text(16, .medium))
                Text(share.problem ?? (share.isSharing ? "Without sound. Nothing is recorded." : "You pick one window each time.")).opacity(0.64)
            }
            Spacer()
            if share.isSharing {
                Button("Stop") { share.stop() }.buttonStyle(Pill(isMain: true, height: 34))
            } else {
                Button("Pick a window") { share.pick() }.buttonStyle(Pill(height: 34)).disabled(!dashboard.session.isConnected || share.isPicking)
            }
        }
        .lineLimit(1)
        .padding(.top, 14)
        .overlay(alignment: .top) { Color.paper.opacity(0.15).frame(height: 1) }
    }
}

private struct SentRow: View {
    let dashboard: Dashboard
    let link: SentLink
    let say: (String?) -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 13) {
            Picture(url: dashboard.url(link.picture), size: CGSize(width: 77, height: 48), radius: 5)
            VStack(alignment: .leading, spacing: 0) {
                Text(link.title).font(.text(16, .medium))
                Text(link.target.isMusic ? "Apple Music" : "YouTube video").opacity(0.64)
            }
            Spacer()
            if isHovered {
                Button("Play") { Task { say(await dashboard.play(link) ?? "It is on the TV now.") } }.buttonStyle(Pill(isMain: true, height: 30))
                Button("Remove", systemImage: "xmark") { dashboard.remove(link) }.labelStyle(.iconOnly).buttonStyle(.plain)
            } else {
                Text(link.opened.map { "Opened at \($0.formatted(date: .omitted, time: .shortened))" } ?? "Kept for later").opacity(0.64)
            }
        }
        .lineLimit(1)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Color.paper.opacity(0.15).frame(height: 1) }
        .contentShape(.rect)
        .onHover { isHovered = $0 }
    }
}
