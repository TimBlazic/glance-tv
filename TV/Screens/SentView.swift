import Core
import MusicKit
import SwiftUI

struct SentView: View {
    /// What was just sent, or nil when the person came here on their own.
    let latest: SentLink?
    let links: [SentLink]
    let now: Date
    let player: MusicPlayer
    let opened: (SentLink) -> Void
    @State private var chosen: SentLink?

    var body: some View {
        let shown = chosen ?? latest ?? links.first
        Group {
            if let shown, shown.target.isMusic {
                MusicView(link: shown, now: now, player: player, opened: opened)
            } else if let shown {
                VideoView(link: shown, later: links.filter { $0.id != shown.id && $0.opened == nil }, now: now, opened: opened) { chosen = $0 }
            } else {
                ZStack(alignment: .topLeading) {
                    Message(title: "Nothing sent yet", detail: "Open \(Bundle.main.appName) on your Mac and paste a YouTube or Apple Music link.").placed(x: 80, y: 190)
                    Clock(now: now)
                    BackButton().placed(x: 80, y: 46)
                }
                .screen()
            }
        }
        .onChange(of: latest?.id) { chosen = nil }
    }
}

struct VideoView: View {
    let link: SentLink
    let later: [SentLink]
    let now: Date
    let opened: (SentLink) -> Void
    let choose: (SentLink) -> Void
    @State private var problem: String?
    @FocusState private var isOnWatch: Bool
    @Environment(\.openURL) private var openURL
    @Environment(\.goBack) private var goBack
    @Environment(\.pictureURL) private var pictureURL

    var body: some View {
        ZStack(alignment: .topLeading) {
            Backdrop(url: link.picture.flatMap(pictureURL.url) ?? Landscape.coast.url).frame(width: 1920, height: 1080)
            LinearGradient(stops: [
                .init(color: .ink.opacity(0.5), location: 0), .init(color: .ink.opacity(0), location: 0.25),
                .init(color: .ink.opacity(0), location: 0.4), .init(color: .ink.opacity(0.9), location: 0.9),
            ], startPoint: .top, endPoint: .bottom)
            LinearGradient(stops: [
                .init(color: .ink.opacity(0.85), location: 0), .init(color: .ink.opacity(0.7), location: 0.3), .init(color: .ink.opacity(0.15), location: 0.6), .init(color: .ink.opacity(later.isEmpty ? 0.2 : 0.9), location: 0.72),
            ], startPoint: .leading, endPoint: .trailing)
            Clock(now: now)
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                Text(problem ?? link.detail).font(.text(31))
                Text(link.title).font(.text(80, .medium)).tracking(-2.8).lineLimit(3).minimumScaleFactor(0.6).padding(.top, 16)
                HStack(spacing: 40) {
                    Button("Watch in YouTube", action: watch).buttonStyle(PillButtonStyle.large(width: 420)).focused($isOnWatch)
                    Button("Keep for later") { goBack() }.buttonStyle(PillButtonStyle.large(width: 300))
                }
                .padding(.top, 48)
            }
            .frame(width: 1080, height: 860, alignment: .leading)
            .focusSection()
            .placed(x: 80, y: 160)
            if !later.isEmpty { list }
            HStack(spacing: 28) {
                BackButton()
                Text("Sent from your \(link.sender)")
            }
            .acrossTheScreen()
            .placed(x: 80, y: 46)
        }
        .screen()
        .defaultFocus($isOnWatch, true, priority: .userInitiated)
        .task(id: link.id) { isOnWatch = true }
        .onChange(of: link.id) { problem = nil }
    }

    private func watch() {
        openURL(URL(string: "youtube://watch/\(link.target.id)")!) { didOpen in
            if didOpen { opened(link) } else { problem = "Install the YouTube app on this Apple TV first." }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Kept for later").font(.text(27, .medium))
            ForEach(later.prefix(4)) { item in
                Button { choose(item) } label: {
                    HStack(spacing: 24) {
                        Backdrop(url: item.picture.flatMap(pictureURL.url) ?? Landscape.meadow.url, side: 480).frame(width: 200, height: 112).clipShape(.rect(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.title).font(.text(27, .medium)).lineLimit(2).multilineTextAlignment(.leading)
                            Text("From your \(item.sender)").opacity(0.64)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .frame(width: 540)
                }
                .buttonStyle(CardButtonStyle())
            }
        }
        .frame(height: 660, alignment: .top)
        .focusSection()
        .placed(x: 1300, y: 360)
    }
}

struct MusicView: View {
    let link: SentLink
    let now: Date
    let player: MusicPlayer
    let opened: (SentLink) -> Void
    @ObservedObject private var state = ApplicationMusicPlayer.shared.state
    @ObservedObject private var queue = ApplicationMusicPlayer.shared.queue
    @FocusState private var isOnPlay: Bool
    @Environment(\.pictureURL) private var pictureURL

    private var isMine: Bool { player.current == link.id && player.state == .ready }
    private var isPlaying: Bool { isMine && state.playbackStatus == .playing }

    var body: some View {
        let entry = isMine ? queue.currentEntry : nil
        ZStack(alignment: .topLeading) {
            Color.flame
            Clock(now: now)
            Group {
                if let artwork = entry?.artwork { ArtworkImage(artwork, width: 850, height: 850) } else { Backdrop(url: link.picture.flatMap(pictureURL.url) ?? Landscape.mountBaker.url).frame(width: 850, height: 850) }
            }
            .clipShape(.rect(cornerRadius: 16))
            .placed(x: 80, y: 170)
            VStack(alignment: .leading, spacing: 0) {
                Text(headline).font(.text(31)).lineLimit(2)
                title(entry?.title ?? link.title).padding(.top, 34)
                Text(entry?.subtitle ?? link.detail).font(.text(54, .medium)).tracking(-1.6).lineLimit(2).padding(.top, 36)
                if isMine { progress(entry).padding(.top, 44) }
                HStack(spacing: 24) {
                    if isMine { Button("Previous") { Task { await player.previous() } }.buttonStyle(PillButtonStyle.large(width: 260)) }
                    Button(isMine ? (isPlaying ? "Pause" : "Play") : "Play") { play() }.buttonStyle(PillButtonStyle.large(width: 260)).focused($isOnPlay)
                    if isMine { Button("Next") { Task { await player.next() } }.buttonStyle(PillButtonStyle.large(width: 260)) }
                }
                .padding(.top, 36)
            }
            .frame(width: 830, alignment: .leading)
            .acrossTheScreen(alignment: .trailing)
            .placed(x: 80, y: 170)
            HStack(spacing: 28) {
                BackButton(isOnLight: true)
                Text("Sent from your \(link.sender)")
            }
            .acrossTheScreen()
            .placed(x: 80, y: 46)
        }
        .foregroundStyle(Color.ink)
        .screen()
        .defaultFocus($isOnPlay, true, priority: .userInitiated)
        .task(id: link.id) { isOnPlay = true }
        .task(id: link.id) { if player.isAllowed, player.current != link.id, link.opened == nil { await start() } }
    }

    private var headline: String {
        if player.current == link.id {
            switch player.state {
            case .loading: return "Opening Apple Music"
            case .failed(let problem): return problem
            case .idle, .ready: break
            }
        }
        return isPlaying ? "Playing from Apple Music" : "From Apple Music"
    }

    private func title(_ text: String) -> some View {
        let words = text.uppercased().split(separator: " ").map(String.init)
        // Two lines of about the same length read best at this size.
        let split = words.count < 2 ? words.count : (1..<words.count).min {
            func longest(_ at: Int) -> Int { max(words[..<at].joined(separator: " ").count, words[at...].joined(separator: " ").count) }
            return longest($0) < longest($1)
        }!
        let first = words[..<split].joined(separator: " "), second = words[split...].joined(separator: " ")
        return Group {
            if second.isEmpty { PixelText(first, size: 180, lineHeight: 0.91) } else { PixelText(first, second, size: 180, lineHeight: 0.91) }
        }
    }

    private func progress(_ entry: ApplicationMusicPlayer.Queue.Entry?) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let time = ApplicationMusicPlayer.shared.playbackTime
            let length: TimeInterval? = if case .song(let song) = entry?.item { song.duration } else { nil }
            VStack(spacing: 12) {
                Segments(filled: length.map { Int(time / max($0, 1) * 30) } ?? 0, count: 30)
                HStack {
                    Text(Duration.seconds(time).formatted(.time(pattern: .minuteSecond)))
                    Spacer()
                    if let length { Text(Duration.seconds(length).formatted(.time(pattern: .minuteSecond))) }
                }
            }
        }
    }

    private func play() { Task { if isMine { await player.toggle() } else { await start() } } }

    private func start() async {
        await player.play(link)
        if isMine { opened(link) }
    }
}
