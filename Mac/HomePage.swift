import Core
import SwiftUI

struct HomePage: View {
    @Bindable var dashboard: Dashboard
    @State private var selected: HomePart?
    @State private var hovered: HomePart?
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        Page(title: "HOME SCREEN", text: "Choose what your TV shows on its home screen. Drag to change the order.") {
            HStack(alignment: .top, spacing: 26) {
                HomePreview(dashboard: dashboard, marked: hovered)
                list
            }
            .padding(.top, 22)
        } footer: {
            Button("Back") { dashboard.page = .sources }.buttonStyle(Pill())
            Spacer()
            Button("Reset") { withAnimation { dashboard.home = .standard } }.buttonStyle(Pill()).disabled(dashboard.home == .standard)
            Button("Done") { dismissWindow(id: "setup") }.buttonStyle(Pill(isMain: true)).keyboardShortcut(.defaultAction)
        }
    }

    private var list: some View {
        List(selection: $selected) {
            ForEach(HomePart.Area.allCases, id: \.self) { area in
                Section {
                    let items = dashboard.home.items(in: area)
                    ForEach(items) { row($0, items) }
                        .onMove(perform: items.count < 2 ? nil : { from, to in
                            guard let from = from.first else { return }
                            dashboard.home.move(items[from].part, to: to > from ? to - 1 : to)
                        })
                } header: {
                    if area != HomePart.Area.allCases.first { Color.clear.frame(height: 4) }
                }
                .listSectionSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .environment(\.defaultMinListRowHeight, 30)
        .environment(\.defaultMinListHeaderHeight, 0)
        .frame(width: 270, height: 296)
        // For those who do not drag: the arrows choose a part, Option and an arrow move it, Space turns it on or off.
        .onKeyPress(keys: [.upArrow, .downArrow, .space]) { press in
            guard let selected else { return .ignored }
            if press.key == .space {
                dashboard.home.set(selected, isOn: !dashboard.home.shows(selected))
                return .handled
            }
            guard press.modifiers.contains(.option) else { return .ignored }
            move(selected, by: press.key == .upArrow ? -1 : 1)
            return .handled
        }
    }

    private func row(_ item: HomeLayout.Item, _ items: [HomeLayout.Item]) -> some View {
        let place = items.firstIndex(of: item) ?? 0
        return HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").font(.system(size: 12)).opacity(items.count > 1 ? 0.4 : 0)
            Text(item.part.name).font(.text(16, .medium)).lineLimit(1).opacity(item.isOn ? 1 : 0.5)
            Spacer()
            Toggle(item.part.name, isOn: Binding(get: { item.isOn }, set: { dashboard.home.set(item.part, isOn: $0) }))
                .labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
        .frame(height: 28)
        .contentShape(.rect)
        .onHover { hovered = $0 ? item.part : hovered == item.part ? nil : hovered }
        .contextMenu {
            if place > 0 { Button("Move Up") { move(item.part, by: -1) } }
            if place < items.count - 1 { Button("Move Down") { move(item.part, by: 1) } }
        }
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            if place > 0 { Button("Move up") { move(item.part, by: -1) } }
            if place < items.count - 1 { Button("Move down") { move(item.part, by: 1) } }
        }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 1, leading: 6, bottom: 1, trailing: 6))
    }

    private func move(_ part: HomePart, by step: Int) {
        guard let place = dashboard.home.items(in: part.area).firstIndex(where: { $0.part == part }) else { return }
        withAnimation { dashboard.home.move(part, to: place + step) }
    }
}

private extension HomePart {
    var name: String {
        switch self {
        case .agents: "Agents"
        case .earned: "Earned in 30 days"
        case .mrr: "MRR"
        case .followers: "Followers"
        case .views: "Views"
        case .week: "This week"
        case .usage: "AI usage"
        case .vision: "Vision board"
        }
    }

    var label: String {
        switch self {
        case .followers: "Followers on X"
        case .views: "Views on posts, last 30 days"
        default: name
        }
    }
}

/// The home screen drawn small, at the places where the TV puts everything.
private struct HomePreview: View {
    let dashboard: Dashboard
    let marked: HomePart?
    private static let width: CGFloat = 372

    var body: some View {
        let plan = HomePlan(dashboard.home), scale = Self.width / HomePlan.screen.width
        ZStack(alignment: .topLeading) {
            background(isOpen: plan.isOpen)
            PixelText("GOOD", "MORNING" + (dashboard.snapshot.firstName.map { ", \($0.uppercased())." } ?? "."), size: 130, lineHeight: 0.94)
                .frame(width: 1240, alignment: .leading).offset(x: 80, y: 64)
            HStack(spacing: 14) { ForEach([276, 270, 160], id: \.self) { Capsule().fill(Color.ink.opacity(0.5)).frame(width: $0, height: 64) } }.offset(x: 80, y: 340)
            VStack(alignment: .trailing, spacing: 14) {
                line(260)
                line(90)
            }
            .frame(width: 700, alignment: .trailing).offset(x: 1140, y: 68)
            ForEach(dashboard.home.shown, id: \.self) { part in
                if let place = plan.frames[part] {
                    drawing(part, plan, place.size)
                        .frame(width: place.width, height: place.height, alignment: .topLeading)
                        .opacity(marked == nil || marked == part ? 1 : 0.25)
                        .offset(x: place.minX, y: place.minY)
                        .transition(.opacity)
                }
            }
        }
        .frame(width: HomePlan.screen.width, height: HomePlan.screen.height, alignment: .topLeading)
        .font(.text(27))
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: Self.width, height: HomePlan.screen.height * scale, alignment: .topLeading)
        .clipShape(.rect(cornerRadius: 10))
        .animation(.easeInOut(duration: 0.25), value: dashboard.home)
        .animation(.easeOut(duration: 0.15), value: marked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dashboard.home.shown.isEmpty ? "Preview with no parts" : "Preview with \(dashboard.home.shown.map(\.name).formatted(.list(type: .and)))")
    }

    private func background(isOpen: Bool) -> some View {
        Group {
            if let image = Image(file: dashboard.url(dashboard.choices.background), side: 800) {
                image.resizable().scaledToFill().overlay(Color.ink.opacity(0.35))
            } else {
                LinearGradient(colors: [.night, .blue.opacity(0.7), .dusk], startPoint: .top, endPoint: .bottom).background(Color.ink)
            }
        }
        .frame(width: HomePlan.screen.width, height: HomePlan.screen.height)
        .clipped()
        .overlay(alignment: .bottom) { LinearGradient(colors: [.ink.opacity(0), .ink], startPoint: .top, endPoint: .bottom).frame(height: 560).opacity(isOpen ? 0 : 1) }
    }

    /// Stands for a line of text, which nobody could read this small.
    private func line(_ width: CGFloat, _ opacity: Double = 0.6) -> some View {
        Capsule().opacity(opacity).frame(width: width, height: 18)
    }

    @ViewBuilder private func drawing(_ part: HomePart, _ plan: HomePlan, _ size: CGSize) -> some View {
        let snapshot = dashboard.snapshot
        switch part {
        case .agents:
            VStack(alignment: .leading, spacing: 34) {
                Text(part.label)
                ForEach(0..<(size.height < 400 ? 1 : 2), id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 20) {
                        line(560, 0.9)
                        line(320, 0.4)
                    }
                }
            }
            .padding(38)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .foregroundStyle(Color.ink)
            .background(Color.paper, in: .rect(cornerRadius: 26))
        case .earned: number(part, plan, snapshot.earnings.value?.month.main)
        case .mrr: number(part, plan, snapshot.earnings.value?.recurring.main)
        case .followers: number(part, plan, snapshot.x.value?.followers.grouped)
        case .views: number(part, plan, snapshot.x.value?.recent(now: .now).flatMap { $0.posts > 0 ? $0.views.grouped : nil })
        case .week:
            VStack(alignment: .leading, spacing: 29) {
                Text(part.label)
                ForEach(0..<(size.height < 400 ? 4 : 7), id: \.self) { index in
                    HStack(spacing: 20) {
                        line(130, 0.4)
                        line([200, 130, 220, 150, 240, 180, 160][index], 0.8)
                    }
                }
            }
        case .usage:
            let isLarge = plan.isUsageLarge, side: CGFloat = isLarge ? 234 : 117
            VStack(alignment: .leading, spacing: 16) {
                Text(part.label)
                HStack(spacing: isLarge ? 62 : 29) {
                    ForEach([0.6, 0.5, 0.2], id: \.self) { share in
                        Rectangle().opacity(0.2).overlay(alignment: .bottom) { Rectangle().frame(height: side * share) }.frame(width: side, height: side)
                    }
                }
            }
        case .vision: vision(size)
        }
    }

    private func number(_ part: HomePart, _ plan: HomePlan, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(part.label).lineLimit(plan.labelLines(part)).frame(height: HomePlan.line * CGFloat(plan.labelLines(part)), alignment: .bottomLeading)
            PixelText(value ?? "-", size: plan.numberSize)
        }
    }

    private func vision(_ size: CGSize) -> some View {
        let pictures = dashboard.goals.prefix(4).map(\.picture)
        return VStack(spacing: 10) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(0..<2, id: \.self) { column in
                        let index = row * 2 + column
                        Picture(url: index < pictures.count ? dashboard.url(pictures[index]) : nil, size: CGSize(width: (size.width - 10) / 2, height: (size.height - 10) / 2), radius: 10)
                    }
                }
            }
        }
    }
}
