import Core
import SwiftUI

struct SetupView: View {
    let session: MacSession
    @State private var isOnCode = false

    var body: some View {
        Group {
            if session.isPaired {
                ConnectedStep(session: session)
            } else if isOnCode {
                CodeStep(session: session) { isOnCode = false }
            } else {
                SourcesStep { isOnCode = true }
            }
        }
        .frame(width: 744, height: 564)
        .background(Color.panel)
        .foregroundStyle(Color.paper)
        .font(.text(16))
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }
}

private struct Step<Content: View, Footer: View>: View {
    let number: Int
    let title: String
    let text: String
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(Bundle.main.appName)
                Spacer()
                Text("\(number) of 3").opacity(0.64)
            }
            PixelText(title, size: 66, glows: true).padding(.top, 18)
            Text(text).font(.text(19)).padding(.top, 19)
            content
            Spacer(minLength: 0)
            HStack { footer }
        }
        .padding(EdgeInsets(top: 32, leading: 38, bottom: 29, trailing: 38))
    }
}

private struct SourcesStep: View {
    let next: () -> Void

    private let sources = [
        ("Claude", "Agents and usage"), ("Stripe", "MRR and earnings"), ("Calendar", "This week"),
        ("X", "Followers and posts"), ("Grok Bot", "Agents and usage"),
    ]

    var body: some View {
        Step(number: 1, title: "CONNECT", text: "What you will be able to see on the TV.") {
            VStack(spacing: 0) {
                ForEach(sources, id: \.0) { name, detail in
                    Divider().overlay(Color.paper.opacity(0.15))
                    HStack {
                        VStack(alignment: .leading) {
                            Text(name).font(.text(16, .medium))
                            Text(detail).opacity(0.64)
                        }
                        Spacer()
                        Text("Not available yet").opacity(0.64)
                    }
                    .frame(height: 57)
                }
            }
            .padding(.top, 18)
        } footer: {
            Text("Your keys stay on this Mac.").opacity(0.64)
            Spacer()
            Button("Continue", action: next).buttonStyle(Pill(isMain: true)).keyboardShortcut(.defaultAction)
        }
    }
}

private struct CodeStep: View {
    let session: MacSession
    let back: () -> Void
    @State private var digits = ""
    @State private var chosen: FoundTV.ID?
    @FocusState private var isTyping: Bool

    var body: some View {
        Step(number: 2, title: "YOUR TV", text: "Type the code you see on the TV.") {
            HStack(spacing: 12) {
                ForEach(0..<PairingCode.length, id: \.self) { index in
                    box(index).padding(.leading, index == PairingCode.length / 2 ? 17 : 0)
                }
            }
            .background {
                TextField("Code", text: $digits)
                    .textFieldStyle(.plain)
                    .focused($isTyping)
                    .opacity(0.01)
                    .onSubmit(connect)
                    .onChange(of: digits) { digits = String(digits.filter { "0"..."9" ~= $0 }.prefix(PairingCode.length)) }
            }
            .contentShape(.rect)
            .onTapGesture { isTyping = true }
            .onAppear { isTyping = true }
            .padding(.top, 40)

            if session.waitingTVs.count > 1 {
                Picker("Apple TV", selection: $chosen) {
                    ForEach(session.waitingTVs) { Text($0.name).tag($0.id as FoundTV.ID?) }
                }
                .fixedSize()
                .padding(.top, 16)
                .onAppear { chosen = chosen ?? session.waitingTVs.first?.id }
            }
            Text(message).opacity(0.64).padding(.top, 24)
        } footer: {
            Button("Back", action: back).buttonStyle(Pill())
            Spacer()
            Button(session.isPairing ? "Connecting" : "Connect", action: connect)
                .buttonStyle(Pill(isMain: true))
                .disabled(digits.count < PairingCode.length || session.isPairing)
                .keyboardShortcut(.defaultAction)
        }
    }

    private func box(_ index: Int) -> some View {
        let typed = Array(digits)
        return RoundedRectangle(cornerRadius: 10)
            .fill(Color.raised)
            .strokeBorder(Color.paper, lineWidth: isTyping && index == typed.count ? 2.5 : 0)
            .frame(width: 82, height: 106)
            .overlay { if index < typed.count { PixelText(String(typed[index]), size: 90) } }
    }

    private var message: String {
        switch session.problem {
        case .wrongCode: "That was not the code. The TV shows a new one now."
        case .usedCode: "You already tried that code. Type the new one from the TV."
        case .noTV: "No Apple TV found. Check that the app is open there and that both are on the same Wi-Fi."
        case .noConnection: "The connection was lost. Try the code on the TV once more."
        case .keychain: "The key could not be saved to your Keychain. Try again."
        case nil: "No code? Open \(Bundle.main.appName) on your Apple TV and check that it is on the same Wi-Fi."
        }
    }

    private func connect() {
        guard let code = PairingCode(digits) else { return }
        Task {
            await session.pair(with: session.waitingTVs.first { $0.id == chosen }, code: code)
            if !session.isPaired { digits = "" }
        }
    }
}

private struct ConnectedStep: View {
    let session: MacSession
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        Step(number: 3, title: session.isConnected ? "CONNECTED" : "PAIRED", text: session.isConnected ? "Your Apple TV is connected." : "Waiting for your Apple TV.") {
            Text("This app stays in the menu bar.").opacity(0.64).padding(.top, 12)
        } footer: {
            Spacer()
            Button("Done") { dismissWindow(id: "setup") }.buttonStyle(Pill(isMain: true)).keyboardShortcut(.defaultAction)
        }
    }
}

private struct Pill: ButtonStyle {
    var isMain = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.text(16, .medium))
            .padding(.horizontal, 24)
            .frame(height: 50)
            .background(isMain ? Color.paper : .raised, in: .capsule)
            .foregroundStyle(isMain ? Color.ink : .paper)
            .opacity(configuration.isPressed ? 0.8 : isEnabled ? 1 : 0.4)
    }
}
