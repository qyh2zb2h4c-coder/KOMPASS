import SwiftUI
import UserNotifications

// 2.4: Hilfen gegen Zeitblindheit.
// Countdown bis zum naechsten Termin, Wegzeit pro Termin ("Losgehen um"),
// und zwei leise Vorwarnungen, aber nur fuer Termine mit eingetragener Wegzeit.

enum NTravel {
    private static let key = "kompass.n.travel.v1"   // [Termin-ID: Minuten]
    static let choices = [0, 5, 10, 15, 20, 30, 45, 60, 90]

    static func manual(_ id: UUID) -> Int {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: Int])?[id.uuidString] ?? 0
    }

    /// Von Hand gesetzt hat Vorrang, sonst die Wegzeit aus Apple Karten.
    @MainActor static func minutes(_ id: UUID) -> Int {
        let m = manual(id)
        return m > 0 ? m : (NTravelAuto.minutes(id) ?? 0)
    }

    @MainActor static func isAuto(_ id: UUID) -> Bool { manual(id) == 0 && (NTravelAuto.minutes(id) ?? 0) > 0 }

    @MainActor static func set(_ id: UUID, _ minutes: Int, appointment: KAppointment?) {
        var all = (UserDefaults.standard.dictionary(forKey: key) as? [String: Int]) ?? [:]
        all[id.uuidString] = minutes > 0 ? minutes : nil
        UserDefaults.standard.set(all, forKey: key)
        if let appointment { Task { await schedule(appointment) } }
    }

    @MainActor static func leaveAt(_ item: KAppointment) -> Date? {
        let m = minutes(item.id)
        return m > 0 ? item.displayedStart.addingTimeInterval(Double(-m * 60)) : nil
    }

    private static func ids(_ id: UUID) -> [String] { ["kompass.n.transition.\(id.uuidString).a", "kompass.n.transition.\(id.uuidString).b"] }

    /// Vorwarnung 15 Minuten vor dem Losgehen und beim Losgehen. Allgemeiner Text, wie die anderen Erinnerungen.
    static func schedule(_ item: KAppointment) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids(item.id))
        guard let leave = await leaveAt(item), leave > Date() else { return }
        // 4.4: Schon angekommen? Dann keine Los-Meldungen mehr
        guard !NTWArrival.isArrived("cal-" + item.id.uuidString) else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let plan: [(String, Date, String, String)] = [
            (ids(item.id)[0], leave.addingTimeInterval(-15 * 60), "Anchor · Gleich losgehen", "In 15 Minuten musst du los. Langsam abschließen."),
            (ids(item.id)[1], leave, "Anchor · Jetzt losgehen", "Zeit zum Aufbrechen. Schlüssel, Handy, los."),
        ]
        for (id, date, title, body) in plan where date > Date() {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            content.categoryIdentifier = NTWArrival.leaveCategory
            content.userInfo = ["anchor": "cal-" + item.id.uuidString]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            await NNotify.makeRoom(for: .critical, except: id)
            try? await center.add(UNNotificationRequest(identifier: id, content: content,
                                                         trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    @MainActor static func scheduleAll() {
        let soon = NCalendarMerge.entries.filter { !$0.isAnnualBirthday && !NCalendarMerge.isAllDay($0) && $0.start > Date() && $0.start < Date().addingTimeInterval(3 * 86400) }
        Task { for item in soon { await schedule(item) } }
    }
}

/// Karte auf Jetzt: Wie viel Zeit bleibt bis zum naechsten Termin? Wird mit der Zeit dringlicher.
struct NTimeCard: View {
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    let item: KAppointment
    var capture: () -> Void
    @State private var travelRevision = 0
    @State private var autoRevision = 0
    private var place: String { NAppleCalendar.shared.event(item.id)?.location ?? "" }

    var body: some View {
        let _ = travelRevision
        let _ = autoRevision
        TimelineView(.periodic(from: .now, by: 15)) { ctx in
            let now = ctx.date
            let leave = NTravel.leaveAt(item)
            let target = leave ?? item.displayedStart
            let left = target.timeIntervalSince(now)
            let phase = left <= 0 ? 3 : (left < 15 * 60 ? 2 : (left < 60 * 60 ? 1 : 0))
            let tint = [p.accent, p.warm, nColor(0xFF7A1A), nColor(0xFF3B5C)][phase]
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: leave == nil ? "clock.fill" : "figure.walk.motion")
                        .font(.title3).foregroundStyle(tint)
                        .symbolEffect(.pulse, isActive: phase >= 2 && motion.any)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(headline(left: left, leave: leave)).font(.system(size: 17, weight: .heavy)).foregroundStyle(p.ink)
                            .contentTransition(.numericText(countsDown: true))
                        Text(item.title + ", " + NFormat.time(item.displayedStart) + (place.isEmpty ? "" : ", " + place)).font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(p.sub).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                bar(left: left, tint: tint)
                HStack(spacing: 8) {
                    Text(hint(phase)).font(.system(size: 13)).foregroundStyle(p.sub).lineLimit(2)
                    Spacer(minLength: 4)
                    Menu {
                        ForEach(NTravel.choices, id: \.self) { m in
                            Button(m == 0 ? (place.isEmpty ? "Keine Wegzeit" : "Automatisch (Apple Karten)") : "\(m) Min. Weg") {
                                NTravel.set(item.id, m, appointment: item); travelRevision += 1; NHaptic.tap()
                            }
                        }
                    } label: { chip(leave == nil ? "Wegzeit" : "\(NTravel.minutes(item.id)) Min. Weg" + (NTravel.isAuto(item.id) ? " · Karten" : ""), NTravelAuto.mode == "walk" ? "figure.walk" : (NTravelAuto.mode == "transit" ? "tram.fill" : "car.fill")) }
                    Button(action: capture) { chip("Notieren", "square.and.pencil") }
                }
            }
            .nCard()
            .animation(.easeInOut(duration: 0.4), value: phase)
        }
        .onReceive(NotificationCenter.default.publisher(for: NTravelAuto.changed)) { _ in autoRevision += 1 }
    }

    private func headline(left: TimeInterval, leave: Date?) -> String {
        if left <= 0 { return leave == nil ? "Termin läuft" : "Jetzt losgehen" }
        let m = Int((left / 60).rounded(.up))
        let rest = m >= 60 ? "\(m / 60) Std. \(m % 60) Min." : "\(m) Min."
        return leave.map { "Losgehen in \(rest), um \(NFormat.time($0))" } ?? "Noch \(rest) bis zum Termin"
    }

    private func hint(_ phase: Int) -> String {
        switch phase {
        case 0: return "Genug Zeit für eine Aufgabe."
        case 1: return "Nichts Großes mehr anfangen."
        case 2: return "Langsam abschließen. Was brauchst du mit?"
        default: return "Schlüssel, Handy, los."
        }
    }

    /// Balken schrumpft ueber die letzten drei Stunden.
    private func bar(left: TimeInterval, tint: Color) -> some View {
        let f = max(0, min(1, left / (3 * 3600)))
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(p.chip)
                Capsule().fill(tint).frame(width: max(6, geo.size.width * f))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    private func chip(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.system(size: 12, weight: .bold))
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(p.chip, in: Capsule()).foregroundStyle(p.ink)
    }
}
