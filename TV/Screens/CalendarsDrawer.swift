import Core
import SwiftUI

struct CalendarsDrawer: View {
    let calendars: [SharedCalendar]
    let close: () -> Void
    @Environment(\.calendarSwitch) private var calendarSwitch
    @FocusState private var focused: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button("Close", action: close)
                .buttonStyle(PillButtonStyle(height: 56, color: .paper.opacity(0.16)))
                .focused($focused, equals: "close")
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()
            Text("Calendars").font(.text(54, .medium)).tracking(-1.6).padding(.top, 34)
            Text(calendarSwitch.isAway ? "Your Mac is away, so this cannot be changed now" : "For this screen and for Home").opacity(0.64).padding(.top, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(calendars.byAccount, id: \.account) { account, calendars in
                        Text(account).lineLimit(1).opacity(0.64).padding(.top, 24)
                        ForEach(calendars) { calendar in
                            Button { if !calendarSwitch.isAway { calendarSwitch.set(calendar.id, !calendar.isOn) } } label: { row(calendar) }
                                .buttonStyle(RowButtonStyle())
                                .focused($focused, equals: calendar.id)
                                .accessibilityLabel("\(calendar.name), \(account), \(calendar.isOn ? "on" : "off")")
                        }
                    }
                }
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
            .padding(.top, 10)
        }
        .drawer(close: close)
        .task { focused = calendarSwitch.isAway ? "close" : calendars.first?.id ?? "close" }
    }

    private func row(_ calendar: SharedCalendar) -> some View {
        HStack(spacing: 20) {
            Circle().fill(Color(rgb: calendar.color)).frame(width: 22, height: 22)
            Text(calendar.name).font(.text(31, .medium)).lineLimit(1)
            Spacer()
            Text(calendar.isOn ? "On" : "Off").opacity(calendar.isOn ? 1 : 0.64)
        }
        .opacity(calendarSwitch.isAway ? 0.5 : 1)
    }
}

private struct RowButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 26)
            .frame(height: 78)
            .background(isFocused ? Color.paper : .paper.opacity(0.06), in: .rect(cornerRadius: 16))
            .foregroundStyle(isFocused ? Color.ink : .paper)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

extension View {
    /// A panel at the right edge. Back closes it.
    func drawer(close: @escaping () -> Void) -> some View {
        padding(EdgeInsets(top: 60, leading: 50, bottom: 0, trailing: 80))
            .frame(width: 860, height: 1080, alignment: .topLeading)
            .background(Color.ink)
            .foregroundStyle(Color.paper)
            .compositingGroup()
            .shadow(color: .black.opacity(0.6), radius: 60)
            .onExitCommand(perform: close)
            .transition(.move(edge: .trailing))
    }
}
