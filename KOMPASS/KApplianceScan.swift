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

// 3.3: Im Anchor-Look (Tinte, Ring, Pillen) statt 8-Bit.
struct KApplianceScanView: View {
    let scan: KApplianceScan
    var onClose: () -> Void

    @State private var revision = 0
    @State private var showEdit = false
    @State private var starting = false
    private let ink = AWInk(dark: true)

    var body: some View {
        let _ = revision
        let record = KTimerStore.record("appliance." + scan.device)
        ZStack {
            AW.ink.ignoresSafeArea()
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
        let progress = running ? 1 - Double(seconds) / Double(max(1, (record?.minutes ?? 1) * 60)) : (finished ? 1 : 0)
        VStack(spacing: 18) {
            ZStack {
                Circle().stroke(ink.track, lineWidth: 10)
                Circle().trim(from: 0, to: max(0.001, progress))
                    .stroke(finished ? AnyShapeStyle(AW.green) : AnyShapeStyle(AW.orange), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.9), value: progress)
                VStack(spacing: 8) {
                    Image(systemName: finished ? "checkmark" : AW.symbol(device: scan.device))
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(finished ? AW.green : .white)
                    if record != nil, running || finished {
                        Text(running ? KPixelClock.text(seconds) : "Fertig")
                            .font(.system(size: 40, weight: .bold)).monospacedDigit()
                            .foregroundStyle(.white)
                            .accessibilityLabel(running ? "Verbleibende Zeit" : "Abgelaufen")
                    }
                }
            }
            .frame(width: 230, height: 230)
            VStack(spacing: 6) {
                Text(scan.device + (running ? " läuft" : (finished ? " ist fertig" : "")))
                    .font(.system(size: 24, weight: .bold)).tracking(-0.4).foregroundStyle(.white)
                if let record, running {
                    Text("Fertig um " + record.endsAt.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 15)).foregroundStyle(ink.sub)
                } else if finished {
                    Text("Du kannst jetzt weitermachen.").font(.system(size: 15)).foregroundStyle(ink.sub)
                } else {
                    Text("Kein Timer aktiv · Standard \(KTimerStore.defaultMinutes(scan.device)) Minuten")
                        .font(.system(size: 15)).foregroundStyle(ink.sub)
                }
            }
            if !scan.notificationsAllowed {
                Text("Mitteilungen sind für Anchor aus. Am Ende kommt kein Hinweis. Das lässt sich in den iOS-Einstellungen ändern.")
                    .font(.system(size: 12)).foregroundStyle(AW.orangeA)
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
                    AWPill(title: "Starten · \(KTimerStore.defaultMinutes(scan.device)) Min.", symbol: "play.fill", ink: ink, height: 54)
                }
                .buttonStyle(.plain).disabled(starting)
            }
            Button(action: onClose) {
                AWPill(title: running ? "Läuft, danke" : "Schließen", symbol: "checkmark", ink: ink, height: 54, filled: running)
            }
            .buttonStyle(.plain)
            HStack(spacing: 10) {
                Button { showEdit = true } label: {
                    AWPill(title: "Laufzeit", symbol: "slider.horizontal.3", ink: ink, height: 46, filled: false)
                }.buttonStyle(.plain)
                if running {
                    Button {
                        KTimerStore.stop(id: "appliance." + scan.device)
                        revision += 1
                    } label: {
                        AWPill(title: "Beenden", symbol: "xmark", ink: ink, height: 46, filled: false)
                    }.buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: 360)
    }
}
