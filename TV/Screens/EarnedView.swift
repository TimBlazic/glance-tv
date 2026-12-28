import Core
import SwiftUI

struct EarnedView: View {
    let source: Source<Earnings>
    let now: Date
    @State var isChoosing = false
    @AppStorage("earnedPeriod") private var kind = Earnings.Period.Kind.month
    @FocusState private var focused: Earnings.Period.Kind?
    @FocusState private var isOnPicker: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.blue
            Clock(now: now, note: source.note(now: now))
            if let earnings = source.value {
                if let period = earnings[kind] { totals(period) }
                summary(earnings)
            } else {
                Message(title: source.problem ?? "Not connected", detail: "Open \(Bundle.main.appName) on your Mac to connect Stripe.").placed(x: 80, y: 190)
            }
            HStack(spacing: 28) {
                BackButton()
                Text("Earned")
                if source.value != nil { picker }
            }
            .acrossTheScreen()
            .placed(x: 80, y: 46)
            .disabled(isChoosing)
            if isChoosing { menu }
        }
        .screen()
        .defaultFocus($isOnPicker, true, priority: .userInitiated)
    }

    private var picker: some View {
        Button { isChoosing = true } label: {
            HStack(spacing: 14) {
                Text(kind.label)
                Chevron.down.drawn
            }
            .padding(.trailing, -8)
        }
        .buttonStyle(PillButtonStyle(color: .ink.opacity(0.25)))
        .focused($isOnPicker)
    }

    private var menu: some View {
        VStack(spacing: 6) {
            ForEach(Earnings.Period.Kind.allCases, id: \.self) { option in
                Button {
                    kind = option
                    close()
                } label: {
                    Text(option.label).font(.text(29, .medium))
                        .padding(.horizontal, 26)
                        .frame(width: 372, height: 76, alignment: .leading)
                        .background(focused == option ? Color.paper : .clear, in: .rect(cornerRadius: 16))
                        .foregroundStyle(focused == option ? Color.ink : .paper)
                }
                .buttonStyle(PlainCardStyle())
                .focused($focused, equals: option)
            }
        }
        .padding(14)
        .background(Color.ink, in: .rect(cornerRadius: 26))
        .shadow(color: .ink.opacity(0.5), radius: 35, y: 24)
        .placed(x: 380, y: 126)
        .defaultFocus($focused, kind)
        .onAppear { focused = kind }
        .onExitCommand { close() }
    }

    private func close() {
        isChoosing = false
        isOnPicker = true
    }

    @ViewBuilder private func totals(_ period: Earnings.Period) -> some View {
        PixelText(period.total.main, size: 280, glows: true).placed(x: 80, y: 146, width: 1500)
        VStack(alignment: .leading, spacing: 0) {
            if let others = period.total.others { Text(others) }
            if let comparison = period.comparison(now: now) { Text(comparison) }
        }
        .placed(x: 80, y: 414)

        let bars = period.shownBars(now: now), currency = period.total.first?.currency ?? "EUR"
        if bars.contains(where: { $0 > 0 }) {
            let block = Self.block(for: bars.max() ?? 0, currency: currency)
            let width = min(122, (1048 - CGFloat(bars.count - 1) * 16) / CGFloat(bars.count))
            HStack(alignment: .bottom, spacing: 16) {
                ForEach(Array(bars.enumerated()), id: \.offset) { _, value in
                    VStack(spacing: 4) {
                        if value > 0 {
                            ForEach(0..<Int((Double(value) / Double(block)).rounded(.up)), id: \.self) { _ in Color.paper.frame(height: 22) }
                        } else {
                            Color.paper.opacity(0.4).frame(height: 4)
                        }
                    }
                    .frame(width: width)
                }
            }
            .frame(width: 1048, height: 334, alignment: .bottomLeading)
            .placed(x: 80, y: 610)
            .accessibilityHidden(true)
            HStack {
                Text(period.kind == .year ? "January" : period.start.dayAndMonth)
                Spacer()
                Text("one block is \(Money(minorUnits: block, currency: currency).formatted())")
                Spacer()
                Text(period.kind == .year ? "December" : "today")
            }
            .placed(x: 80, y: 978, width: 1048)
        } else {
            Text("Nothing earned in this time yet").opacity(0.64).placed(x: 80, y: 905)
        }
    }

    /// A round amount that keeps the tallest bar within thirteen blocks.
    static func block(for highest: Int, currency: String) -> Int {
        let unit = Int(pow(10, Double(Money.digits(of: currency))))
        var scale = unit
        while true {
            for step in [2, 3, 4, 5, 8, 10, 15] where Double(highest) / Double(step * scale / 2) <= 13 { return step * scale / 2 }
            scale *= 10
        }
    }

    private func summary(_ earnings: Earnings) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("MRR").opacity(0.64)
                    PixelText(earnings.recurring.main, size: 80)
                    if let others = earnings.recurring.others { Text(others).lineLimit(1) }
                }
                Spacer()
                VStack(alignment: .leading, spacing: 14) {
                    Text("Subscribers").opacity(0.64)
                    PixelText(earnings.subscribers.formatted(.number.locale(.app)), size: 80)
                }
            }
            Text("Latest payments").font(.text(27, .medium)).padding(.top, 40)
            ForEach(earnings.latest.prefix(5)) { payment in
                HStack {
                    Text("\(payment.date.recentDay(now: now)), \(payment.date.clock)")
                    Spacer()
                    Text(payment.amount.formatted())
                }
                .lineLimit(1)
                .padding(EdgeInsets(top: 11, leading: 0, bottom: 12, trailing: 0))
                .overlay(alignment: .bottom) { Color.paper.opacity(0.2).frame(height: 1) }
            }
            if earnings.latest.isEmpty { Text("None yet").opacity(0.64).padding(.top, 11) }
        }
        .padding(EdgeInsets(top: 34, leading: 38, bottom: 34, trailing: 38))
        .frame(width: 620, height: 628, alignment: .topLeading)
        .background(Color.ink, in: .rect(cornerRadius: 16))
        .placed(x: 1220, y: 392)
    }
}

struct PlainCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.7 : 1) }
}

private extension Earnings.Period.Kind {
    var label: String {
        switch self {
        case .week: "Last 7 days"
        case .month: "This month"
        case .quarter: "Last 3 months"
        case .year: "This year"
        }
    }
}

private extension Earnings.Period {
    func comparison(now: Date) -> String? {
        guard let total = total.first ?? before.first.map({ Money(minorUnits: 0, currency: $0.currency) }),
              let before = before.first(where: { $0.currency == total.currency }) else { return nil }
        let difference = total.minorUnits - before.minorUnits
        let then = switch kind {
        case .week: "the 7 days before"
        case .month: "at this point in \(Calendar.current.date(byAdding: .month, value: -1, to: start)!.formatted(.dateTime.month(.wide).locale(.app)))"
        case .quarter: "the 3 months before"
        case .year: "at this point last year"
        }
        if difference == 0 { return "The same as \(then)" }
        return "\(Money(minorUnits: abs(difference), currency: total.currency).formatted()) \(difference > 0 ? "more" : "less") than \(then)"
    }

    func shownBars(now: Date) -> [Int] {
        kind == .month ? Array(bars.prefix(Calendar.current.component(.day, from: now))) : bars
    }
}
