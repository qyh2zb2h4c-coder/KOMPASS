import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// B222: Popup nach dem Scannen eines NFC-Stickers oder beim Antippen des Geraete-Widgets.
// Zeigt nur den Timer. Es werden keine Aufgaben oder Daten veraendert.
struct KApplianceScan: Identifiable, Equatable {
    let id = UUID()
    let device: String
    var notificationsAllowed = true

    private static let pendingKey = "kompass.b222.scan.pending"

    /// Wird vom NFC-Kurzbefehl aufgerufen, direkt nachdem der Timer gestartet wurde.
    static func remember(device: String, notificationsAllowed: Bool) {
        UserDefaults.standard.set(["device": device, "at": Date().timeIntervalSince1970,
                                   "ok": notificationsAllowed] as [String: Any], forKey: pendingKey)
    }

    /// Holt einen frischen Scan genau einmal ab.
    static func takePending() -> KApplianceScan? {
        guard let value = UserDefaults.standard.dictionary(forKey: pendingKey) else { return nil }
        UserDefaults.standard.removeObject(forKey: pendingKey)
        guard let device = value["device"] as? String,
              KTimerStore.appliances.contains(device),
              let at = value["at"] as? Double,
              Date().timeIntervalSince1970 - at < 180 else { return nil }
        return KApplianceScan(device: device, notificationsAllowed: value["ok"] as? Bool ?? true)
    }
}

struct KApplianceScanView: View {
    let scan: KApplianceScan
    var onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revision = 0
    @State private var showEdit = false
    @State private var starting = false

    var body: some View {
        let _ = revision
        let record = KTimerStore.record("appliance." + scan.device)
        ZStack {
            LinearGradient(colors: [KPal.night2, KPal.night], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer(minLength: 8)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    content(record: record, now: context.date)
                }
                Spacer(minLength: 8)
                buttons(record: record)
            }
            .padding(22)
        }
        .overlay(
            KPixelFrame(notch: 8).stroke(KPal.blue.opacity(0.5), lineWidth: 3)
                .padding(10).ignoresSafeArea().allowsHitTesting(false)
        )
        .onReceive(NotificationCenter.default.publisher(for: KTimerStore.didChange)) { _ in revision += 1 }
        .onAppear {
            #if canImport(UIKit)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
        }
        .sheet(isPresented: $showEdit, onDismiss: { revision += 1 }) { NHaushaltView().nSkin() }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private func content(record: KTimerRecord?, now: Date) -> some View {
        let running = record.map { $0.endsAt > now } ?? false
        let finished = record.map { $0.endsAt <= now } ?? false
        let seconds = record.map { max(0, Int(ceil($0.endsAt.timeIntervalSince(now)))) } ?? 0
        let frame = reduceMotion || !running ? 0 : Int(now.timeIntervalSince1970)
        VStack(spacing: 16) {
            KPixelSprite(kind: KPixelKind(device: scan.device), frame: frame)
                .frame(width: 176, height: 176)
                .offset(x: running && !reduceMotion && frame % 2 == 1 ? 2 : 0)
            Text(KPixelClock.short(scan.device) + (running ? " LÄUFT" : (finished ? " FERTIG" : " FREI")))
                .font(.system(size: 15, weight: .heavy, design: .monospaced))
                .foregroundStyle(running ? KPal.orange : (finished ? KPal.green : KPal.muted))
            if let record, running || finished {
                Text(KPixelClock.text(seconds))
                    .font(.system(size: 52, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.white).monospacedDigit()
                    .accessibilityLabel(running ? "Verbleibende Zeit" : "Abgelaufen")
                KPixelBar(progress: running ? 1 - Double(seconds) / Double(max(1, record.minutes * 60)) : 1,
                          segments: 16, tint: finished ? KPal.green : KPal.orange)
                    .frame(maxWidth: 260)
                Text(running
                     ? "Fertig um " + record.endsAt.formatted(date: .omitted, time: .shortened)
                     : "Du kannst jetzt weitermachen.")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(KPal.muted)
            } else {
                Text("Kein Timer aktiv")
                    .font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                Text("Standard: \(KTimerStore.defaultMinutes(scan.device)) Minuten")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(KPal.muted)
            }
            if !scan.notificationsAllowed {
                Text("Mitteilungen sind für KOMPASS aus. Am Ende kommt kein Hinweis. Das lässt sich in den iOS-Einstellungen ändern.")
                    .font(.system(size: 12)).foregroundStyle(KPal.yellow)
                    .multilineTextAlignment(.center).frame(maxWidth: 300)
            }
        }
    }

    @ViewBuilder private func buttons(record: KTimerRecord?) -> some View {
        let running = record.map { $0.endsAt > Date() } ?? false
        VStack(spacing: 10) {
            if record == nil || !running {
                Button {
                    guard !starting else { return }
                    starting = true
                    Task {
                        _ = await KTimerStore.start(id: "appliance." + scan.device, title: scan.device,
                                                    minutes: KTimerStore.defaultMinutes(scan.device))
                        starting = false
                        revision += 1
                    }
                } label: {
                    KPixelButton(title: "STARTEN · \(KTimerStore.defaultMinutes(scan.device)) MIN", icon: "play.fill")
                }
                .buttonStyle(.plain).disabled(starting)
            }
            Button(action: onClose) {
                KPixelButton(title: running ? "LÄUFT, DANKE" : "SCHLIESSEN", icon: "checkmark", filled: !(record == nil || !running))
            }
            .buttonStyle(.plain)
            HStack(spacing: 10) {
                Button { showEdit = true } label: {
                    KPixelButton(title: "LAUFZEIT", icon: "slider.horizontal.3", filled: false)
                }.buttonStyle(.plain)
                if running {
                    Button {
                        KTimerStore.stop(id: "appliance." + scan.device)
                        revision += 1
                    } label: {
                        KPixelButton(title: "BEENDEN", icon: "xmark", filled: false)
                    }.buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: 340)
    }
}
