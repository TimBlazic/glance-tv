import AVFoundation
import Core
import SwiftUI

/// Shows what just happened for a few seconds over any screen. It never takes focus.
private struct NewsBanner: ViewModifier {
    let item: News?
    let dismiss: (News) -> Void

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topTrailing) {
                ZStack {
                    if let item { card(item).id(item.id).transition(.move(edge: .top).combined(with: .opacity)) }
                }
                .frame(width: 640, alignment: .topTrailing)
                .padding(EdgeInsets(top: 60, leading: 0, bottom: 0, trailing: 80))
                .animation(.easeOut(duration: 0.4), value: item?.id)
                .allowsHitTesting(false)
            }
            .task(id: item?.id) {
                guard let item else { return }
                AccessibilityNotification.Announcement(item.spoken).post()
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled { dismiss(item) }
            }
    }

    private func card(_ item: News) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            switch item {
            case .question(let question):
                Text("\(question.project) needs you").lineLimit(1)
                Text(question.text).font(.text(31, .medium)).lineLimit(3)
            case .payment(let payment):
                Text("New payment")
                PixelText(payment.amount.formatted(), size: 90)
            }
        }
        .font(.text(27))
        .multilineTextAlignment(.leading)
        .padding(EdgeInsets(top: 30, leading: 38, bottom: 34, trailing: 38))
        .frame(width: 640, alignment: .leading)
        .background(item.color, in: .rect(cornerRadius: 26))
        .foregroundStyle(Color.ink)
        .shadow(color: .ink.opacity(0.5), radius: 40, y: 12)
        .accessibilityElement(children: .combine)
    }
}

private extension News {
    var color: Color {
        switch self {
        case .question: .paper
        case .payment: .peach
        }
    }

    var spoken: String {
        switch self {
        case .question(let question): "\(question.project) needs you. \(question.text)"
        case .payment(let payment): "New payment, \(payment.amount.formatted())"
        }
    }
}

extension View {
    func newsBanner(_ item: News?, dismiss: @escaping (News) -> Void) -> some View { modifier(NewsBanner(item: item, dismiss: dismiss)) }
}

/// Mixes with whatever plays.
@MainActor final class Chime {
    static let shared = Chime()
    private let player = Bundle.main.url(forResource: "chime", withExtension: "m4a").flatMap { try? AVAudioPlayer(contentsOf: $0) }

    func play() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        player?.currentTime = 0
        player?.play()
    }
}
