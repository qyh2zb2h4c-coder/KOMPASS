import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import UserNotifications

// 4.2 Fusion: Stillstand-Nachfrage aus Tagwerk (ersetzt Anchors Drift-Check).
// Fragt nach, wenn im Fokus so viele Minuten kein Schritt abgehakt wurde (5 bis 30, Standard 10).
// Ist Anchor im Hintergrund, kommt zur selben Zeit eine Mitteilung. Wer in eine andere App wechselt
// (Stream, Podcast), wird dafuer nicht gefragt: Es zaehlt nur, ob ein Haken gesetzt wurde.
// Antworten: "Laeuft, nicht mehr fragen", "Haenge fest: naechster Mini-Schritt", "In 5 Min nochmal".

enum NDrift {
    static let key = "kompass.n.stall.v1"          // Minuten
    static let noteID = "kompass.n.stall.note"
    static var minutes: Int {
        if let m = UserDefaults.standard.object(forKey: key) as? Int, m >= 5 { return min(30, m) }
        if let data = UserDefaults.standard.data(forKey: TWStore.Key.prefs),
           let prefs = try? { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }().decode(TWPrefs.self, from: data) {
            return min(30, max(5, prefs.stall))
        }
        return 10
    }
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
    /// Anzahl abgehakter Schritte: jede Aenderung setzt die Uhr zurueck.
    var progress: Int
    var paused: Bool
    var onStuck: () -> Void

    @State private var lastProgress = Date()
    @State private var silenced = false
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
            .onAppear { lastProgress = Date() }
            .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { now in check(now) }
            .onChange(of: phase) { _, value in
                if value == .background { scheduleNote() } else if value == .active { cancelNote(); check(Date()) }
            }
            .onChange(of: progress) { _, _ in
                lastProgress = Date()
                if ask != nil { withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { ask = nil } }
            }
            // Waehrend einer Einwirkzeit zaehlt die Uhr nicht.
            .onChange(of: paused) { _, _ in lastProgress = Date() }
            .onDisappear { cancelNote() }
    }

    private func card(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Wie läuft's?").font(.system(size: 24, weight: .bold)).tracking(-0.4)
            Text(text).font(.system(size: 15)).foregroundStyle(NAnchorColor.sub)
                .fixedSize(horizontal: false, vertical: true)
            Button { silenced = true; dismiss() } label: { Text("Läuft, nicht mehr fragen") }
                .buttonStyle(NPrimaryButtonStyle(height: 50))
            HStack(spacing: 8) {
                Button {
                    UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "kompass.n.driftCount.v1") + 1, forKey: "kompass.n.driftCount.v1")
                    dismiss()
                    onStuck()
                } label: { Text("Hänge fest") }
                .buttonStyle(NQuietButtonStyle(height: 46))
                Button {
                    // In 5 Minuten nochmal fragen
                    lastProgress = Date().addingTimeInterval(TimeInterval((5 - NDrift.minutes) * 60))
                    dismiss()
                } label: { Text("In 5 Min nochmal") }
                    .buttonStyle(NQuietButtonStyle(height: 46))
            }
        }
        .foregroundStyle(NAnchorColor.ink)
        .padding(20)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 24, y: 10)
    }

    private func check(_ now: Date) {
        guard !silenced, ask == nil, !paused, phase == .active else { return }
        let idle = Int(now.timeIntervalSince(lastProgress) / 60)
        guard idle >= NDrift.minutes else { return }
        NHaptic.tap()
        NSound.shared.play(.wait)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
            ask = "Seit \(idle) Minuten ist kein Schritt abgehakt. Alles gut, ich frag nur. Wenn du festhängst, zeig ich dir einen Mini-Schritt."
        }
    }

    private func scheduleNote() {
        guard !silenced, !paused, ask == nil else { return }
        let due = lastProgress.addingTimeInterval(TimeInterval(NDrift.minutes * 60))
        let wait = max(60, due.timeIntervalSinceNow)
        let content = UNMutableNotificationContent()
        content.title = "Wie läuft's?"
        content.body = title.isEmpty ? "Seit einer Weile kein Haken. Hängst du fest? Tippe für einen Mini-Schritt."
            : "Bei „\(title)“ seit einer Weile kein Haken. Hängst du fest? Tippe für einen Mini-Schritt."
        content.sound = .default
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)
        NNotify.add(UNNotificationRequest(identifier: NDrift.noteID, content: content, trigger: trigger), priority: .high)
    }

    private func dismiss() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { ask = nil }
    }

    private func cancelNote() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [NDrift.noteID])
    }
}

extension View {
    /// 4.2: Stillstand-Nachfrage fuer Fokus-Ansichten.
    func nDriftCheck(title: String, progress: Int, paused: Bool, onStuck: @escaping () -> Void) -> some View {
        modifier(NDriftCheck(title: title, progress: progress, paused: paused, onStuck: onStuck))
    }
}
