import Foundation
import Combine

// 4.1 Fusion: Speicher für Anker, Arbeit, Übergangsphase und Gelerntes aus Tagwerk.
// Jeder Teil liegt unter einem eigenen kompass.n.tw.*-Schlüssel. Die automatische Sicherung
// (NAutoBackup.extraValues) nimmt alle kompass.n.*-Schlüssel von selbst mit.

@MainActor
final class TWStore: ObservableObject {
    static let shared = TWStore()

    enum Key {
        static let anchors = "kompass.n.tw.anchors.v1"
        static let quotas = "kompass.n.tw.quotas.v1"
        static let bookings = "kompass.n.tw.bookings.v1"
        static let phase = "kompass.n.tw.phase.v1"
        static let overrides = "kompass.n.tw.overrides.v1"
        static let prefs = "kompass.n.tw.prefs.v1"
        static let learned = "kompass.n.tw.learned.v1"
        static let travel = "kompass.n.tw.travel.v1"
        static let importedAt = "kompass.n.tw.importedAt.v1"
        static let all = [anchors, quotas, bookings, phase, overrides, prefs, learned, travel, importedAt]
    }

    @Published var setup: TWSetup { didSet { if !loading { save(old: oldValue) } } }
    /// Live-Fahrzeit pro Anker und Tag (Schlüssel wie overrides)
    @Published var travelCache: [String: Int] { didSet { if !loading { put(travelCache, Key.travel) } } }
    @Published private(set) var importedAt: Date? = nil

    private var loading = true

    private init() {
        var s = TWSetup()
        s.anchors = TWStore.get([TWAnchor].self, Key.anchors) ?? []
        s.quotas = TWStore.get([TWQuota].self, Key.quotas) ?? []
        s.bookings = TWStore.get([TWBooking].self, Key.bookings) ?? []
        s.phase = TWStore.get(TWPhase.self, Key.phase)
        s.overrides = TWStore.get([String: TWOverride].self, Key.overrides) ?? [:]
        s.prefs = TWStore.get(TWPrefs.self, Key.prefs) ?? TWPrefs()
        s.learned = TWStore.get(TWLearned.self, Key.learned) ?? TWLearned()
        setup = s
        travelCache = TWStore.get([String: Int].self, Key.travel) ?? [:]
        let t = UserDefaults.standard.double(forKey: Key.importedAt)
        importedAt = t > 0 ? Date(timeIntervalSince1970: t) : nil
        loading = false
        pruneOld()
    }

    var today: Date { Calendar.twGerman.startOfDay(for: Date()) }

    // MARK: Lesen und Schreiben

    private static func coder() -> (JSONEncoder, JSONDecoder) {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys]
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return (e, d)
    }

    private static func get<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? coder().1.decode(T.self, from: data)
    }

    private func put<T: Encodable>(_ value: T?, _ key: String) {
        guard let value, let data = try? TWStore.coder().0.encode(value) else {
            UserDefaults.standard.removeObject(forKey: key)
            return
        }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func save(old: TWSetup) {
        let s = setup
        if s.anchors != old.anchors { put(s.anchors, Key.anchors) }
        if s.quotas != old.quotas { put(s.quotas, Key.quotas) }
        if s.bookings != old.bookings { put(s.bookings, Key.bookings) }
        if s.phase != old.phase { put(s.phase, Key.phase) }
        if s.overrides != old.overrides { put(s.overrides, Key.overrides) }
        if s.prefs != old.prefs { put(s.prefs, Key.prefs) }
        if s.learned != old.learned { put(s.learned, Key.learned) }
    }

    /// Alte Tageskorrekturen, Fahrzeiten und Buchungen (älter als 14 Tage) aufräumen.
    private func pruneOld() {
        guard let limit = Calendar.twGerman.date(byAdding: .day, value: -14, to: today) else { return }
        let keep: (String) -> Bool = { key in
            guard let last = key.split(separator: "|").last, let d = TWTime.day(fromKey: String(last)) else { return true }
            return d >= limit
        }
        let o = setup.overrides.filter { keep($0.key) }
        let b = setup.bookings.filter { $0.day >= limit }
        if o.count != setup.overrides.count || b.count != setup.bookings.count {
            var s = setup
            s.overrides = o
            s.bookings = b
            setup = s
        }
        // 4.4: Live-Fahrzeiten alter Schichten mit wegräumen
        let jobs = Set(b.map { "job|\($0.id)" })
        let t = travelCache.filter { keep($0.key) && (!$0.key.hasPrefix("job|") || jobs.contains($0.key)) }
        if t.count != travelCache.count { travelCache = t }
    }

    // MARK: Abfragen

    func anchors(on day: Date, includeHidden: Bool = false) -> [TWDayAnchor] {
        setup.anchors(on: day, travelCache: travelCache, includeHidden: includeHidden)
    }

    var overlaps: [TWSetup.Overlap] { setup.overlaps(from: today) }

    // MARK: Ändern

    func upsert(_ a: TWAnchor) {
        if let i = setup.anchors.firstIndex(where: { $0.id == a.id }) { setup.anchors[i] = a } else { setup.anchors.append(a) }
    }

    func delete(anchor id: UUID) {
        setup.anchors.removeAll { $0.id == id }
        setup.overrides = setup.overrides.filter { !$0.key.hasPrefix("routine|\(id)|") }
    }

    func upsert(_ q: TWQuota) {
        if let i = setup.quotas.firstIndex(where: { $0.id == q.id }) { setup.quotas[i] = q } else { setup.quotas.append(q) }
    }

    func delete(quota id: UUID) {
        setup.quotas.removeAll { $0.id == id }
        setup.bookings.removeAll { $0.quotaID == id }
    }

    func setBooking(_ q: TWQuota, day: Date, minute: Int, minutes: Int) {
        let d = Calendar.twGerman.startOfDay(for: day)
        setup.bookings.removeAll { $0.quotaID == q.id && Calendar.twGerman.isDate($0.day, inSameDayAs: d) && $0.clockiID == nil }
        if minutes > 0 { setup.bookings.append(TWBooking(quotaID: q.id, day: d, minute: minute, minutes: minutes)) }
    }

    func setTakeOver(_ on: Bool, anchor id: UUID, day: Date) {
        setup.setTakeOver(on, anchor: id, day: day)
    }

    // MARK: Umzug

    func markImported() {
        let now = Date()
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Key.importedAt)
        importedAt = now
    }
}
