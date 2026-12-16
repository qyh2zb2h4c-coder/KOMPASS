import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import UserNotifications

// Anchor 4.0 Drift-Check: Fragt im Fokus sanft nach, ob man noch dabei ist.
// 1. Anchor offen, aber das Handy wurde lange nicht beruehrt (ausser waehrend einer Einwirkzeit).
// 2. Waehrend des Fokus in eine andere App gewechselt: nach der eingestellten Zeit kommt eine leise
//    Mitteilung, und beim Zurueckkommen fragt Anchor nach.
// Hoechstens einmal pro Ablenkung, abschaltbar unter Ich -> Einstellungen.

enum NDrift {
    static let key = "kompass.n.drift.v1"          // Minuten, 0 = aus
    static let noteID = "kompass.n.drift.note"
    static var minutes: Int { UserDefaults.standard.object(forKey: key) as? Int ?? 5 }
}

/// Merkt sich die letzte Beruehrung irgendwo in der App, ohne Gesten zu stoeren.
final class NTouchSpy: UIGestureRecognizer {
    static var last = Date()
    private static var installed = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        NTouchSpy.last = Date()
        state = .failed
    }

    @MainActor static func install() {
        guard !installed else { return }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return }
        let spy = NTouchSpy(target: nil, action: nil)
        spy.cancelsTouchesInView = false
        spy.delaysTouchesBegan = false
        spy.delaysTouchesEnded = false
        window.addGestureRecognizer(spy)
        installed = true
    }
}

struct NDriftCheck: ViewModifier {
    @Environment(\.scenePhase) private var phase
    let title: String
    var paused: Bool
    var onPause: () -> Void

    @State private var leftAt: Date?
    @State private var asked: Date?
    @State private var ask: String?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let ask {
                    card(ask)
                        .padding(.horizontal, 14).padding(.bottom, 14)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .zIndex(20)
                }
            }
            .onAppear {
                NTouchSpy.install()
                NTouchSpy.last = Date()
            }
            .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { now in check(now) }
            .onChange(of: phase) { _, value in
                if value == .background { left() } else if value == .active { back() }
            }
            .onChange(of: paused) { _, _ in NTouchSpy.last = Date() }
            .onDisappear { cancelNote() }
    }

    private func card(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Bist du noch dabei?").font(.system(size: 24, weight: .bold)).tracking(-0.4)
            Text(text).font(.system(size: 15)).foregroundStyle(NAnchorColor.sub)
                .fixedSize(horizontal: false, vertical: true)
            Button { dismiss() } label: { Text("Ja, weiter") }
                .buttonStyle(NPrimaryButtonStyle(height: 50))
            HStack(spacing: 8) {
                Button {
                    UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "kompass.n.driftCount.v1") + 1, forKey: "kompass.n.driftCount.v1")
                    dismiss()
                } label: { Text("Kurz abgedriftet") }
                .buttonStyle(NQuietButtonStyle(height: 46))
                Button { dismiss(); onPause() } label: { Text("Pause machen") }
                    .buttonStyle(NQuietButtonStyle(height: 46))
            }
        }
        .foregroundStyle(NAnchorColor.ink)
        .padding(20)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 24, y: 10)
    }

    private func check(_ now: Date) {
        let limit = NDrift.minutes
        guard limit > 0, ask == nil, !paused, phase == .active else { return }
        let since = max(NTouchSpy.last, asked ?? .distantPast)
        let idle = Int(now.timeIntervalSince(since) / 60)
        guard idle >= limit else { return }
        show("Das Handy lag \(idle) Minuten still. Kein Problem, ich frag nur.")
    }

    private func left() {
        leftAt = Date()
        let limit = NDrift.minutes
        guard limit > 0, !paused else { return }
        let content = UNMutableNotificationContent()
        content.title = "Bist du noch dabei?"
        content.body = title.isEmpty ? "Tippe, um im Fokus weiterzumachen." : "Bei „\(title)“. Tippe, um weiterzumachen."
        content.sound = .default
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(limit * 60), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: NDrift.noteID, content: content, trigger: trigger))
    }

    private func back() {
        cancelNote()
        defer { leftAt = nil; NTouchSpy.last = Date() }
        guard let leftAt, NDrift.minutes > 0, !paused, ask == nil else { return }
        let away = Int(Date().timeIntervalSince(leftAt) / 60)
        guard away >= NDrift.minutes else { return }
        show("Du warst \(away) Minuten weg. Alles gut, ich frag nur.")
    }

    private func show(_ text: String) {
        asked = Date()
        NHaptic.tap()
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { ask = text }
    }

    private func dismiss() {
        NTouchSpy.last = Date()
        asked = Date()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { ask = nil }
    }

    private func cancelNote() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [NDrift.noteID])
    }
}

extension View {
    /// 4.0: sanfter Drift-Check fuer Fokus-Ansichten.
    func nDriftCheck(title: String, paused: Bool, onPause: @escaping () -> Void) -> some View {
        modifier(NDriftCheck(title: title, paused: paused, onPause: onPause))
    }
}
