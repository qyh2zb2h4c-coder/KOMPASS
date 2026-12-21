import Foundation
import AppIntents
import UserNotifications

// 4.3 Fusion Phase 4: Napper aus Tagwerk.
// Ein Kurzbefehl holt den Schlafstatus aus Napper und gibt ihn an die App-Aktion „Schlafstatus melden“.
// Name und Werte sind dieselben wie in Tagwerk, damit nur die App in der Automation umgestellt werden muss.
// Der Name des Kindes steht nur in den Einstellungen (TWPrefs.kidName), nie im Code.

struct TWKidSleep: Codable, Hashable {
    var start: Date
    var end: Date? = nil
}

/// Letzter Stand aus Napper. Napper bleibt die Quelle, Anchor merkt sich nur das Nötigste.
struct TWKidData: Codable, Hashable {
    var state: String? = nil
    var asleep: Bool? = nil
    var since: Date? = nil
    var nextSleep: Date? = nil
    var fetched: Date? = nil
    /// „Since“ des Aufwachens, für das schon gemeldet wurde
    var notifiedSince: Date? = nil
    var sleeps: [TWKidSleep]? = nil
    var nextInfo: String? = nil
    var nextPlanMinutes: Int? = nil
}

@MainActor
final class TWKidStore: ObservableObject {
    static let shared = TWKidStore()
    static let key = "kompass.n.tw.kid.v1"

    @Published var data: TWKidData { didSet { save() } }
    @Published var now = Date()

    private init() {
        if let raw = UserDefaults.standard.data(forKey: Self.key),
           let d = try? Self.decoder.decode(TWKidData.self, from: raw) {
            data = d
        } else {
            data = TWKidData()
        }
    }

    private static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()
    private static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()

    private func save() {
        if let raw = try? Self.encoder.encode(data) { UserDefaults.standard.set(raw, forKey: Self.key) }
    }

    var prefs: TWPrefs { TWStore.shared.setup.prefs }
    var napperOn: Bool { prefs.napperOn ?? false }
    var kidLabel: String { (prefs.kidName?.isEmpty == false) ? prefs.kidName! : "Kind" }

    static func isAsleep(_ raw: String) -> Bool {
        let s = raw.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
        if s.contains("wach") || s.contains("awake") { return false }
        return ["schlaf", "sleep", "nap", "nicker", "ruht"].contains { s.contains($0) }
    }

    /// Nimmt einen neuen Stand aus Napper entgegen und erkennt Schläft → Wach.
    func report(state raw: String, since rawSince: Date?, next: Date?, nextInfo: String? = nil) {
        let nowDate = Date()
        now = nowDate
        let asleep = Self.isAsleep(raw)
        // Eine reine Uhrzeit landet manchmal auf heute, obwohl sie gestern war
        var since = rawSince
        if let s = since, s > nowDate.addingTimeInterval(120) { since = s.addingTimeInterval(-86400) }

        var d = data
        let prevAsleep = d.asleep
        let prevSince = d.since
        var sleeps = d.sleeps ?? []
        let at = since ?? nowDate
        if asleep {
            if let i = sleeps.lastIndex(where: { $0.end == nil }) {
                if abs(sleeps[i].start.timeIntervalSince(at)) > 120 {
                    sleeps[i].end = max(sleeps[i].start, at)
                    sleeps.append(TWKidSleep(start: at))
                }
            } else if !sleeps.contains(where: { abs($0.start.timeIntervalSince(at)) < 120 }) {
                sleeps.append(TWKidSleep(start: at))
            }
        } else if let i = sleeps.lastIndex(where: { $0.end == nil }) {
            sleeps[i].end = max(sleeps[i].start, at)
        }
        let cutoff = nowDate.addingTimeInterval(-21 * 86400)
        sleeps.removeAll { $0.start < cutoff }

        let woke: Bool = {
            guard !asleep else { return false }
            if let s = since, nowDate.timeIntervalSince(s) > 60 * 60 { return false }
            if prevAsleep == true { return true }
            guard let s = since, nowDate.timeIntervalSince(s) < 20 * 60 else { return false }
            if let p = prevSince, abs(p.timeIntervalSince(s)) < 60 { return false }
            return true
        }()
        let key = since ?? nowDate
        let already = d.notifiedSince.map { abs($0.timeIntervalSince(key)) < 120 } ?? false

        d.state = raw
        d.asleep = asleep
        d.since = since
        d.nextSleep = next
        d.fetched = nowDate
        d.sleeps = sleeps
        d.nextInfo = nextInfo
        d.nextPlanMinutes = nextInfo.flatMap { Self.planMinutes($0) }
        if woke && !already && napperOn { d.notifiedSince = key }
        data = d
        if woke && !already && napperOn { woken() }
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }

    static let changed = Notification.Name("kompass.n.tw.kidChanged")

    // MARK: Aufgaben, die auf das Aufwachen warten

    /// Aufgaben mit „Wenn das Kind wach ist“, heute, noch ohne Uhrzeit
    func waiting(_ tasks: [TaskItem]) -> [TaskItem] {
        let cal = Calendar.current
        return tasks.filter { t in
            t.afterNap == true && !t.done && t.plannedMinute == nil
                && (t.plannedDay.map { cal.isDateInToday($0) } ?? true)
                && (t.nextDueDate.map { $0 <= Date().addingTimeInterval(86_400) } ?? true)
        }
    }

    /// Fertigmachen + Weg + Puffer bis zum Ziel
    func lead(_ t: TaskItem) -> (lead: Int, travel: Int) {
        let prep = TWStore.shared.setup.learned.prepMinutes
        var travel = 0
        if let info = Self.tripInfo(t, arrive: TWTime.minuteOfDay(Date())),
           let p = TWTripMath.plan(info, day: Calendar.twGerman.startOfDay(for: Date()), cache: TWStore.shared.travelCache) {
            travel = p.firstDrive + p.early + p.kidBuffer
        }
        return (5 + prep + travel, travel)
    }

    static func tripInfo(_ t: TaskItem, arrive: Int?) -> TWTripInfo? {
        guard let stops = t.tripStops, !stops.isEmpty else { return nil }
        return TWTripInfo(id: t.id, title: t.title, arrive: arrive, stops: stops, withKid: t.withKid ?? false,
                          kidRide: t.kidRide, isErrand: t.kindHint == "besorgung")
    }

    var isWorkToday: Bool {
        TWStore.shared.anchors(on: Date()).contains { $0.source == .work && !$0.hidden }
    }

    private func woken() {
        let state = KWidgetRuntimeState.current
        var timed: [(TaskItem, Int)] = []
        let nowMinute = TWTime.minuteOfDay(Date())
        if let state {
            for t in waiting(state.tasks) {
                guard let i = state.tasks.firstIndex(where: { $0.id == t.id }) else { continue }
                let (lead, travel) = lead(t)
                let arrive = ((nowMinute + lead + 4) / 5) * 5
                state.tasks[i].plannedDay = Calendar.current.startOfDay(for: Date())
                state.tasks[i].plannedMinute = arrive
                timed.append((state.tasks[i], arrive - travel))
            }
        }
        let hour = Calendar.current.component(.hour, from: Date())
        if hour >= 19 || hour < 6 { return }
        let mode = prefs.napperAlert ?? .immer
        if mode == .nie { return }
        if (prefs.napperQuietWork ?? true) && isWorkToday && timed.isEmpty { return }
        let next = TWStore.shared.anchors(on: Date()).first { !$0.optional && !$0.hidden && $0.minute > nowMinute && $0.minute - nowMinute <= 150 }
        if mode == .termin && timed.isEmpty && next == nil { return }

        let body: String
        if let first = timed.first {
            body = first.0.isTrip
                ? "Mach dich fertig, damit ihr rechtzeitig zu \(first.0.title) kommt. Los um \(TWTime.hm(first.1))."
                : "Mach dich fertig für \(first.0.title). Bereit um \(TWTime.hm(first.1))."
        } else if let a = next {
            body = "Als Nächstes: \(a.title) um \(TWTime.hm(a.minute)). Du hast jetzt etwas Zeit zum Fertigmachen."
        } else {
            body = "Du hast jetzt wieder etwas Planungsspielraum."
        }
        Self.notifyNow(id: "kompass.n.tw.kidwake", title: "\(kidLabel) ist wach!", body: body)
    }

    static func notifyNow(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["url": "\(KWidgetConstants.scheme)://now"]
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
        NNotify.add(UNNotificationRequest(identifier: id, content: content,
                                          trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)),
                    priority: .critical)
    }

    // MARK: Schlaf-Rechnung

    /// Liest eine Dauer („1 Std 30 Min“, „90 min“, „1h 30m“) oder ein Ende („7:43 – 9:13“) aus Nappers Text
    static func planMinutes(_ text: String) -> Int? {
        let t = text.lowercased()
        func num(_ pattern: String) -> Int? {
            guard let r = try? NSRegularExpression(pattern: pattern),
                  let m = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
                  let g = Range(m.range(at: 1), in: t) else { return nil }
            return Int(t[g])
        }
        let h = num(#"(\d+)\s*(?:std|stunde|stunden|h\b|hr|hour)"#)
        let mi = num(#"(\d+)\s*(?:min|minute|minuten|m\b)"#)
        if h != nil || mi != nil {
            let total = (h ?? 0) * 60 + (mi ?? 0)
            return (10...300).contains(total) ? total : nil
        }
        if let r = try? NSRegularExpression(pattern: #"(\d{1,2}):(\d{2})"#) {
            let ms = r.matches(in: t, range: NSRange(t.startIndex..., in: t))
            if ms.count >= 2 {
                func minute(_ m: NSTextCheckingResult) -> Int? {
                    guard let a = Range(m.range(at: 1), in: t), let b = Range(m.range(at: 2), in: t),
                          let hh = Int(t[a]), let mm = Int(t[b]) else { return nil }
                    return hh * 60 + mm
                }
                if let a = minute(ms[0]), let b = minute(ms[1]) {
                    let d = (b - a + 1440) % 1440
                    return (10...300).contains(d) ? d : nil
                }
            }
        }
        return nil
    }

    var nextNapMinutes: Int { data.nextPlanMinutes ?? typicalNapMinutes }

    var typicalNapMinutes: Int {
        let cal = Calendar.twGerman
        let from = now.addingTimeInterval(-14 * 86400)
        let lens = (data.sleeps ?? []).compactMap { s -> Int? in
            guard let e = s.end, s.start > from else { return nil }
            let h = cal.component(.hour, from: s.start)
            guard h >= 7 && h < 18 else { return nil }
            let m = Int(e.timeIntervalSince(s.start) / 60)
            return (20...240).contains(m) ? m : nil
        }.sorted()
        guard lens.count >= 2 else { return 90 }
        return lens[lens.count / 2]
    }

    static func isNight(_ start: Date) -> Bool {
        let h = Calendar.twGerman.component(.hour, from: start)
        return h >= 18 || h < 4
    }

    var nightSleep: Bool {
        guard data.asleep == true, let s = data.since else { return false }
        return Self.isNight(s)
    }

    var typicalMorningWake: Int? {
        let from = now.addingTimeInterval(-14 * 86400)
        let ends = (data.sleeps ?? []).compactMap { s -> Int? in
            guard let e = s.end, s.start > from, Self.isNight(s.start) else { return nil }
            let m = TWTime.minuteOfDay(e)
            return (4 * 60...10 * 60).contains(m) ? m : nil
        }.sorted()
        guard !ends.isEmpty else { return nil }
        return ends[ends.count / 2]
    }

    var expectedWake: Date? {
        guard data.asleep == true, let s = data.since else { return nil }
        if Self.isNight(s) {
            let m = typicalMorningWake ?? (6 * 60 + 30)
            let cal = Calendar.twGerman
            var day = cal.startOfDay(for: s)
            if cal.component(.hour, from: s) >= 18 { day = cal.date(byAdding: .day, value: 1, to: day) ?? day }
            return cal.date(byAdding: .minute, value: m, to: day)
        }
        return s.addingTimeInterval(Double(typicalNapMinutes) * 60)
    }

    func sleepsLong(_ tasks: [TaskItem]) -> Bool {
        guard napperOn, let w = expectedWake, !waiting(tasks).isEmpty else { return false }
        return now > w.addingTimeInterval(20 * 60)
    }

    var isStale: Bool {
        guard let f = data.fetched else { return true }
        return now.timeIntervalSince(f) > 40 * 60
    }
}

// MARK: - Kurzbefehle-Aktion (gleicher Name und gleiche Werte wie in Tagwerk)

#if !FREUNDE
struct NKidStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Schlafstatus melden"
    static var description = IntentDescription("Gibt Anchor den aktuellen Schlafstatus aus Napper. Anchor erkennt daraus, wann dein Kind aufwacht, und plant den Tag danach.")
    static var openAppWhenRun = false

    @Parameter(title: "Status", description: "Napper › Schlafstatus › State")
    var state: String

    @Parameter(title: "Seit", description: "Napper › Schlafstatus › Since")
    var since: Date?

    @Parameter(title: "Nächster Schlaf", description: "Napper › Schlafstatus › Next sleep at")
    var nextSleep: Date?

    @Parameter(title: "Nächster Schlaf (Details)", description: "Napper › Schlafstatus › Next sleep")
    var nextInfo: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Schlafstatus \(\.$state) seit \(\.$since) melden") {
            \.$nextSleep
            \.$nextInfo
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        TWKidStore.shared.report(state: state, since: since, next: nextSleep, nextInfo: nextInfo)
        return .result()
    }
}
#endif
