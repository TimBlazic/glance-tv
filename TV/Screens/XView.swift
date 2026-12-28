import Core
import SwiftUI

struct XView: View {
    let source: Source<XStats>
    let now: Date
    @State var showsProfile = false
    @State private var showsBest = false
    @FocusState private var focused: Control?
    private enum Control { case profile, close }
    @Environment(\.refresh) private var refresh

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.peach
            Group {
                Clock(now: now, note: source.note(now: now, freshFor: 36 * 3_600)).foregroundStyle(Color.ink)
                if let stats = source.value {
                    followers(stats).foregroundStyle(Color.ink)
                    posts(stats)
                } else {
                    Message(title: source.problem ?? "Not connected", detail: "Open \(Bundle.main.appName) on your Mac to connect X.")
                        .foregroundStyle(Color.ink).placed(x: 80, y: 190)
                }
                if source.value != nil {
                    refreshRow.frame(width: 620, alignment: .leading).acrossTheScreen(alignment: .trailing).placed(x: 80, y: 312)
                } else if source.problem != nil {
                    refreshRow.acrossTheScreen().placed(x: 80, y: 340)
                }
                HStack(spacing: 28) {
                    BackButton(isOnLight: true)
                    Text("Followers on X").foregroundStyle(Color.ink)
                    if source.value != nil {
                        Button("Open my X") { showsProfile = true }
                            .buttonStyle(PillButtonStyle(color: .ink.opacity(0.1), text: .ink, focusedColor: .ink, focusedText: .paper))
                            .focused($focused, equals: .profile)
                    }
                }
                .acrossTheScreen()
                .placed(x: 80, y: 46)
            }
            .disabled(showsProfile)
            if showsProfile, let stats = source.value { profile(stats) }
        }
        .screen()
        .defaultFocus($focused, .profile, priority: .userInitiated)
        .animation(.easeOut(duration: 0.25), value: showsProfile)
    }

    private var refreshRow: some View {
        HStack(spacing: 24) {
            RefreshButton(part: .x)
                .buttonStyle(PillButtonStyle(height: 56, color: .ink.opacity(0.1), text: .ink, focusedColor: .ink, focusedText: .paper))
            // What just happened, what is wrong, or when it was read.
            if let text = refresh.isRunning ? "Asking X" : refresh.result.flatMap({ $0 == "Updated" ? nil : $0 }) ?? (source.value == nil ? nil : source.problem) ?? source.updated.map({ "Updated \(Calendar.current.isDate($0, inSameDayAs: now) ? "" : "\($0.recentDay(now: now)) ")\($0.clock)" }) {
                Text(text).foregroundStyle(Color.ink).lineLimit(2).minimumScaleFactor(0.8)
            }
        }
    }

    private func newThisWeek(_ stats: XStats) -> String? {
        stats.newThisWeek(now: now).map { $0 < 0 ? "\(-$0) fewer this week" : "\($0) new this week" }
    }

    @ViewBuilder private func followers(_ stats: XStats) -> some View {
        PixelText(stats.followers.formatted(.number.locale(.app)), size: 280).placed(x: 80, y: 146, width: 1100)
        if let new = newThisWeek(stats) { Text(new).placed(x: 80, y: 414) }
        let days = stats.changes.suffix(28)
        if let first = days.first {
            let step = max(1, Int((Double(days.map(\.new).max() ?? 0) / 12).rounded(.up)))
            Canvas { context, size in
                for (column, day) in days.enumerated() {
                    let x = CGFloat(column) * 38, count = Int((Double(max(0, day.new)) / Double(step)).rounded(.up))
                    for row in 0..<count {
                        context.fill(Path(CGRect(x: x, y: size.height - 26 * CGFloat(row + 1), width: 22, height: 22)), with: .color(.ink))
                    }
                    if count == 0 { context.fill(Path(CGRect(x: x, y: size.height - 8, width: 22, height: 4)), with: .color(.ink.opacity(0.4))) }
                }
            }
            .frame(width: 1050, height: 312)
            .placed(x: 80, y: 630)
            .accessibilityLabel("New followers by day")
            HStack {
                Text(first.date.dayAndMonth)
                Spacer()
                Text(step == 1 ? "one square is one new follower" : "one square is \(step) new followers")
                Spacer()
                Text("today")
            }
            .placed(x: 80, y: 978, width: 1048)
        } else {
            Text("Your Mac saves one count a day, so the chart starts tomorrow.").placed(x: 80, y: 978)
        }
    }

    private func posts(_ stats: XStats) -> some View {
        let calendar = Calendar.current
        let week = stats.posts.filter { $0.date > now - 7 * 86_400 }
        let best = stats.bestPosts(since: calendar.dateInterval(of: .month, for: now)!.start)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 20) {
                number("Views, posts this week", week.reduce(0) { $0 + $1.views })
                Spacer()
                number("Replies", week.reduce(0) { $0 + $1.replies })
            }
            HStack(spacing: 8) {
                tab("Latest", isOn: !showsBest) { showsBest = false }
                tab("Best this month", isOn: showsBest) { showsBest = true }
            }
            .padding(EdgeInsets(top: 34, leading: 0, bottom: 18, trailing: 0))
            let shown = (showsBest ? best : stats.latestPosts).prefix(3)
            ForEach(shown) { PostRow(post: $0, size: 27, lines: 1).padding(.vertical, 14).overlay(alignment: .top) { Color.paper.opacity(0.15).frame(height: 1) } }
            if shown.isEmpty { Text(showsBest ? "No posts this month yet" : "No posts yet").opacity(0.64) }
        }
        .padding(EdgeInsets(top: 34, leading: 38, bottom: 0, trailing: 38))
        .frame(width: 620, height: 628, alignment: .topLeading)
        .background(Color.ink, in: .rect(cornerRadius: 16))
        .acrossTheScreen(alignment: .trailing)
        .placed(x: 80, y: 392)
    }

    private func number(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(label).lineLimit(1).opacity(0.64)
            PixelText(value.formatted(.number.locale(.app)), size: 80)
        }
    }

    private func tab(_ label: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .buttonStyle(PillButtonStyle(height: 56, color: isOn ? .paper.opacity(0.28) : .clear))
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func profile(_ stats: XStats) -> some View {
        ZStack(alignment: .topLeading) {
            Color.ink.opacity(0.55)
            ZStack(alignment: .topLeading) {
                Color.ink
                Backdrop(.pyrenees, side: 960).frame(width: 800, height: 250).clipped()
                PixelText(String(stats.name.prefix(1)).uppercased(), size: 80)
                    .frame(width: 132, height: 132).background(Color.blue, in: .circle)
                    .padding(8).background(Color.ink, in: .circle)
                    .placed(x: 60, y: 176)
                VStack(alignment: .leading, spacing: 4) {
                    Text(stats.name).font(.text(44, .medium))
                    Text("@\(stats.handle)").opacity(0.64)
                    HStack(spacing: 36) {
                        Text("\(stats.followers.formatted(.number.locale(.app))) followers")
                        if let new = newThisWeek(stats) { Text(new) }
                    }
                    .padding(.top, 18)
                }
                .lineLimit(1)
                .placed(x: 60, y: 346, width: 660)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(stats.latestPosts.prefix(3)) {
                        PostRow(post: $0, size: 31, lines: 2).padding(.vertical, 22).overlay(alignment: .top) { Color.paper.opacity(0.2).frame(height: 1) }
                    }
                }
                .placed(x: 60, y: 552, width: 660)
                Button("Close") { close() }
                    .buttonStyle(PillButtonStyle())
                    .focused($focused, equals: .close)
                    .frame(width: 720, alignment: .trailing)
                    .placed(x: 0, y: 46)
            }
            .frame(width: 800, height: 1080, alignment: .topLeading)
            .clipped()
            .placed(x: 1120, y: 0)
        }
        .onAppear { focused = .close }
        .onExitCommand { close() }
    }

    private func close() {
        showsProfile = false
        focused = .profile
    }
}

private struct PostRow: View {
    let post: XStats.Post
    let size: CGFloat
    let lines: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(post.text).font(.text(size, .medium)).lineLimit(lines)
            HStack {
                Text("\(post.views.formatted(.number.locale(.app))) views")
                Spacer()
                Text("\(post.likes.formatted(.number.locale(.app))) likes")
                Spacer()
                Text("\(post.replies.formatted(.number.locale(.app))) replies")
            }
            .opacity(0.64)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
