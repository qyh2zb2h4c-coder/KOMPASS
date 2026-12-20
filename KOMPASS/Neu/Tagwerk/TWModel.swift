import Foundation

// 4.1 Fusion: Datenmodell aus Tagwerk 2.3.0, mit Präfix TW, damit nichts mit Anchor kollidiert.
// Feldnamen bleiben wie in Tagwerk, so liest Anchor die Exportdatei ("tagwerk-setup") direkt.
// Neue Felder gegenüber Tagwerk sind immer optional, damit alte Daten lesbar bleiben.

// MARK: - Zeit-Helfer

extension Calendar {
    /// Deutscher Kalender, Woche beginnt am Montag.
    static let twGerman: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "de_DE")
        c.firstWeekday = 2
        return c
    }()
}

enum TWTime {
    static func hm(_ minute: Int) -> String {
        let m = ((minute % 1440) + 1440) % 1440
        return "\(m / 60):" + String(format: "%02d", m % 60)
    }
    static func minuteOfDay(_ date: Date) -> Int {
        let c = Calendar.twGerman.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
    static func duration(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) Min" }
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "\(h) Std" : "\(h):\(String(format: "%02d", m)) Std"
    }
    static func dayKey(_ date: Date) -> String {
        let c = Calendar.twGerman.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    /// "2026-12-20" -> Tagesbeginn
    static func day(fromKey key: String) -> Date? {
        let raw = key.split(separator: "-", omittingEmptySubsequences: false)
        guard key.count == 10, raw.count == 3 else { return nil }
        let parts = raw.compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.twGerman.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
    static func date(_ day: Date, minute: Int) -> Date {
        Calendar.twGerman.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day) ?? day
    }
    /// Nächster Tag mit diesem Wochentag (1 = So … 7 = Sa), ab einschließlich date.
    static func next(weekday: Int, onOrAfter date: Date, cal: Calendar = .twGerman) -> Date {
        var d = cal.startOfDay(for: date)
        for _ in 0..<8 {
            if cal.component(.weekday, from: d) == weekday { return d }
            d = cal.date(byAdding: .day, value: 1, to: d) ?? d
        }
        return d
    }
    /// Erster Tag nach `date` (nicht einschließlich), der auf einen der Wochentage fällt.
    static func next(weekdays: [Int], after date: Date, cal: Calendar = .twGerman) -> Date? {
        guard !weekdays.isEmpty else { return nil }
        var d = cal.startOfDay(for: date)
        for _ in 0..<8 {
            d = cal.date(byAdding: .day, value: 1, to: d) ?? d
            if weekdays.contains(cal.component(.weekday, from: d)) { return d }
        }
        return nil
    }
    /// Kurzform der Wochentage, Montag zuerst: "Mo Di Do"
    static func weekdaysText(_ days: [Int]) -> String {
        let set = Set(days)
        if set.count == 7 { return "täglich" }
        if set == Set([2, 3, 4, 5, 6]) { return "Mo bis Fr" }
        if set == Set([1, 7]) { return "Sa So" }
        return order.filter { set.contains($0) }.map { short[$0] ?? "" }.joined(separator: " ")
    }
    /// Montag zuerst
    static let order = [2, 3, 4, 5, 6, 7, 1]
    static let short = [1: "So", 2: "Mo", 3: "Di", 4: "Mi", 5: "Do", 6: "Fr", 7: "Sa"]
    static func shortDate(_ date: Date) -> String {
        let c = Calendar.twGerman.dateComponents([.day, .month], from: date)
        return "\(c.day ?? 0).\(c.month ?? 0)."
    }
}

// MARK: - Begleitung

enum TWCompanion: String, Codable, CaseIterable, Identifiable {
    case twitch, youtube, podcast, musik, ruhe
    var id: String { rawValue }
    var label: String {
        switch self {
        case .twitch: return "Twitch-Stream"
        case .youtube: return "YouTube"
        case .podcast: return "Podcast"
        case .musik: return "Musik"
        case .ruhe: return "Ruhe"
        }
    }
    var icon: String {
        switch self {
        case .twitch: return "tv"
        case .youtube: return "play.rectangle.fill"
        case .podcast: return "headphones"
        case .musik: return "music.note"
        case .ruhe: return "moon.zzz"
        }
    }
}

// MARK: - Ausflug und Kind

enum TWKidRide: String, Codable, CaseIterable, Identifiable {
    case wagen, trage, laufen
    var id: String { rawValue }
    var label: String {
        switch self {
        case .wagen: return "Kinderwagen"
        case .trage: return "Trage"
        case .laufen: return "Läuft"
        }
    }
}

struct TWTripStop: Codable, Identifiable, Hashable {
    var id = UUID()
    /// Was du eingetippt oder gesagt hast, z. B. „IKEA Fürth“
    var place: String
    var address: String? = nil
    var lat: Double? = nil
    var lon: Double? = nil
    var mapName: String? = nil
    var resolvedFor: String? = nil
    var minutes: Int = 30
    var todo: String = ""

    var isResolved: Bool { lat != nil && lon != nil && resolvedFor == place }
    var query: String { (address?.isEmpty == false ? address! : place) }
    var displayName: String { place.isEmpty ? (mapName ?? "Halt") : place }

    enum CodingKeys: String, CodingKey { case id, place, address, lat, lon, mapName, resolvedFor, minutes, todo }
    init(place: String, minutes: Int = 30, todo: String = "") {
        self.place = place; self.minutes = minutes; self.todo = todo
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        place = try c.decodeIfPresent(String.self, forKey: .place) ?? ""
        address = try c.decodeIfPresent(String.self, forKey: .address)
        lat = try c.decodeIfPresent(Double.self, forKey: .lat)
        lon = try c.decodeIfPresent(Double.self, forKey: .lon)
        mapName = try c.decodeIfPresent(String.self, forKey: .mapName)
        resolvedFor = try c.decodeIfPresent(String.self, forKey: .resolvedFor)
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes) ?? 30
        todo = try c.decodeIfPresent(String.self, forKey: .todo) ?? ""
    }
}

// MARK: - Anker

/// Feiertagsregel je Anker.
enum TWHolidayRule: String, Codable, CaseIterable, Identifiable {
    /// Fällt an Feiertagen aus (Standard für Arbeit und Krippe)
    case frei
    /// Gilt auch an Feiertagen
    case gilt
    var id: String { rawValue }
    var label: String { self == .frei ? "An Feiertagen frei" : "Gilt auch an Feiertagen" }
}

/// Zeitraum, einschließlich beider Tage (z. B. Schließtage der Krippe).
struct TWDateRange: Codable, Hashable, Identifiable {
    var id = UUID()
    var from: Date
    var to: Date
    func contains(_ day: Date) -> Bool {
        let cal = Calendar.twGerman
        return day >= cal.startOfDay(for: from) && day <= cal.startOfDay(for: to)
    }
    var text: String {
        Calendar.twGerman.isDate(from, inSameDayAs: to) ? TWTime.shortDate(from) : "\(TWTime.shortDate(from)) bis \(TWTime.shortDate(to))"
    }
}

/// „Uhrzeit ab Datum ändern“: ab diesem Tag gilt eine neue Uhrzeit.
struct TWMinuteChange: Codable, Hashable, Identifiable {
    var id = UUID()
    var from: Date
    var minute: Int
}

struct TWAnchor: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    /// Minute des Tages
    var minute: Int
    /// Wochentage nach Calendar (1 = Sonntag … 7 = Samstag)
    var weekdays: [Int]
    /// Weg in Minuten (0 = zu Hause)
    var travel: Int = 0
    /// Wie lange das Anker-Ereignis selbst dauert
    var duration: Int = 15
    /// Gilt nur während der Übergangsphase
    var onlyInPhase = false
    /// Zieladresse für die Fahrzeit mit Verkehr
    var address: String? = nil
    /// So viele Minuten vor der Zeit ankommen
    var earlyMinutes: Int? = nil
    var validFrom: Date? = nil
    var validUntil: Date? = nil
    /// Arbeit: fällt bei „krank / Urlaub“ weg
    var isWork: Bool? = nil

    // Neu in Anchor
    /// „Wer macht das?“: true = jemand anderes, im Tag nur als Info
    var byOther: Bool? = nil
    /// Feiertagsregel. nil = Standard (Arbeit frei, sonst gilt)
    var holidayRule: TWHolidayRule? = nil
    /// Eigene Schließtage, z. B. der Krippe
    var closedRanges: [TWDateRange]? = nil
    /// Pausiert (z. B. Krippe noch nicht gestartet)
    var paused: Bool? = nil
    /// Zu Hause oder Homeoffice: kein Weg, keine Kartensuche
    var atHome: Bool? = nil
    /// Neue Uhrzeit ab einem Datum
    var minuteChanges: [TWMinuteChange]? = nil

    enum CodingKeys: String, CodingKey {
        case id, title, minute, weekdays, travel, duration, onlyInPhase, address, earlyMinutes, validFrom, validUntil, isWork
        case byOther, holidayRule, closedRanges, paused, atHome, minuteChanges
    }

    init(title: String, minute: Int, weekdays: [Int], travel: Int = 0, duration: Int = 15) {
        self.title = title; self.minute = minute; self.weekdays = weekdays; self.travel = travel; self.duration = duration
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Anker"
        minute = try c.decodeIfPresent(Int.self, forKey: .minute) ?? 8 * 60
        weekdays = try c.decodeIfPresent([Int].self, forKey: .weekdays) ?? []
        travel = try c.decodeIfPresent(Int.self, forKey: .travel) ?? 0
        duration = try c.decodeIfPresent(Int.self, forKey: .duration) ?? 15
        onlyInPhase = try c.decodeIfPresent(Bool.self, forKey: .onlyInPhase) ?? false
        address = try c.decodeIfPresent(String.self, forKey: .address)
        earlyMinutes = try c.decodeIfPresent(Int.self, forKey: .earlyMinutes)
        validFrom = try c.decodeIfPresent(Date.self, forKey: .validFrom)
        validUntil = try c.decodeIfPresent(Date.self, forKey: .validUntil)
        isWork = try c.decodeIfPresent(Bool.self, forKey: .isWork)
        byOther = try c.decodeIfPresent(Bool.self, forKey: .byOther)
        holidayRule = try c.decodeIfPresent(TWHolidayRule.self, forKey: .holidayRule)
        closedRanges = try c.decodeIfPresent([TWDateRange].self, forKey: .closedRanges)
        paused = try c.decodeIfPresent(Bool.self, forKey: .paused)
        atHome = try c.decodeIfPresent(Bool.self, forKey: .atHome)
        minuteChanges = try c.decodeIfPresent([TWMinuteChange].self, forKey: .minuteChanges)
    }

    var isHome: Bool { atHome == true }
    var effectiveHolidayRule: TWHolidayRule { holidayRule ?? (isWork == true ? .frei : .gilt) }

    /// Uhrzeit an einem Tag, mit „ab Datum ändern“.
    func minute(on day: Date) -> Int {
        let cal = Calendar.twGerman
        let latest = (minuteChanges ?? [])
            .filter { cal.startOfDay(for: $0.from) <= day }
            .max { $0.from < $1.from }
        return latest?.minute ?? minute
    }

    /// Weg ohne Live-Fahrzeit. Zu Hause oder Homeoffice: 0.
    var plainTravel: Int { isHome ? 0 : travel }
}

/// Wochenkontingent, z. B. Nebenjob 6 Std an freien Tagen. Gilt immer, auch an Feiertagen.
struct TWQuota: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var weeklyMinutes: Int
    var address: String? = nil
    var travel: Int = 15
    var validUntil: Date? = nil

    enum CodingKeys: String, CodingKey { case id, title, weeklyMinutes, address, travel, validUntil }
    init(title: String, weeklyMinutes: Int, travel: Int = 15) {
        self.title = title; self.weeklyMinutes = weeklyMinutes; self.travel = travel
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Nebenjob"
        weeklyMinutes = try c.decodeIfPresent(Int.self, forKey: .weeklyMinutes) ?? 0
        address = try c.decodeIfPresent(String.self, forKey: .address)
        travel = try c.decodeIfPresent(Int.self, forKey: .travel) ?? 15
        validUntil = try c.decodeIfPresent(Date.self, forKey: .validUntil)
    }
}

/// Gebuchter Einsatz eines Kontingents an einem Tag.
struct TWBooking: Codable, Identifiable, Hashable {
    var id = UUID()
    var quotaID: UUID
    var day: Date
    var minute: Int
    var minutes: Int
    /// Aus Clocki übernommen (Schicht-ID)
    var clockiID: String? = nil
}

// MARK: - Übergangsphase

struct TWMiniRoutine: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var steps: [String]
}

struct TWPhase: Codable, Hashable {
    var title: String
    var start: Date
    var end: Date
    var miniRoutines: [TWMiniRoutine]
    var weeklyGoal: Int = 10

    enum CodingKeys: String, CodingKey { case title, start, end, miniRoutines, weeklyGoal }
    init(title: String, start: Date, end: Date, miniRoutines: [TWMiniRoutine] = [], weeklyGoal: Int = 10) {
        self.title = title; self.start = start; self.end = end; self.miniRoutines = miniRoutines; self.weeklyGoal = weeklyGoal
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Übergangsphase"
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decode(Date.self, forKey: .end)
        miniRoutines = try c.decodeIfPresent([TWMiniRoutine].self, forKey: .miniRoutines) ?? []
        weeklyGoal = try c.decodeIfPresent(Int.self, forKey: .weeklyGoal) ?? 10
    }

    func covers(_ day: Date) -> Bool {
        let cal = Calendar.twGerman
        return day >= cal.startOfDay(for: start) && day <= cal.startOfDay(for: end)
    }
}

// MARK: - Korrekturen

/// Korrektur an einem Anker oder Kalendereintrag für einen Tag, nur in Anchor gespeichert.
struct TWOverride: Codable, Hashable {
    var minute: Int? = nil
    /// false = nur Info / entfällt, true = „Heute mache ich das“
    var mine: Bool? = nil
    var optional: Bool? = nil
    var important: Bool? = nil
}

enum TWNapperAlert: String, Codable, CaseIterable, Identifiable {
    case immer, termin, nie
    var id: String { rawValue }
    var label: String {
        switch self {
        case .immer: return "Immer"
        case .termin: return "Nur bei Termin"
        case .nie: return "Nie"
        }
    }
}

// MARK: - Planungs-Einstellungen

/// Was aus Tagwerks Einstellungen für die Planung zählt. Alles optional, damit Tagwerk-Dateien
/// jeder Version lesbar sind. Kein Google-Schlüssel: der liegt nur im Schlüsselbund.
struct TWPrefs: Codable, Hashable {
    var name: String? = nil
    var morningHour: Int? = nil
    var eveningHour: Int? = nil
    var dayStartHour: Int? = nil
    var dayEndHour: Int? = nil
    /// Stillstand-Nachfrage nach so vielen Minuten ohne Haken
    var stallMinutes: Int? = nil
    var excludedCalendars: [String]? = nil
    var optionalCalendars: [String]? = nil
    var homeAddress: String? = nil
    var useLocation: Bool? = nil
    var offUntil: Date? = nil
    var offReason: String? = nil
    var clockiURL: String? = nil
    var clockiEnabled: Bool? = nil
    var twitchChannel: String? = nil
    var morningReminder: Bool? = nil
    var eveningReminder: Bool? = nil
    var leaveWarnings: Bool? = nil
    var kidName: String? = nil
    var kidBirth: Date? = nil
    var kidRide: TWKidRide? = nil
    var coldHands: Bool? = nil
    var napperOn: Bool? = nil
    var napperAlert: TWNapperAlert? = nil
    var napperQuietWork: Bool? = nil

    var dayStart: Int { (dayStartHour ?? 7) * 60 }
    var dayEnd: Int { (dayEndHour ?? 21) * 60 }
    var stall: Int { stallMinutes ?? 10 }
}

/// Gelerntes: Fertigmach-Zeiten, Schätzverhältnis, Begleitungen und Packlisten.
struct TWLearned: Codable, Hashable {
    /// Gemessene Minuten fürs Fertigmachen bis ins Auto
    var prepSamples: [Int] = []
    /// Verhältnis echte Dauer / Schätzung, in Anchor neu gelernt
    var ratios: [Double] = []
    /// Gemerkte Begleitung pro Aufgabentitel
    var companions: [String: TWCompanion] = [:]
    /// Was du in „Habe ich alles?“ für einen Ort ergänzt hast
    var packMemory: [String: [String]] = [:]

    enum CodingKeys: String, CodingKey { case prepSamples, ratios, companions, packMemory }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        prepSamples = try c.decodeIfPresent([Int].self, forKey: .prepSamples) ?? []
        ratios = try c.decodeIfPresent([Double].self, forKey: .ratios) ?? []
        companions = try c.decodeIfPresent([String: TWCompanion].self, forKey: .companions) ?? [:]
        packMemory = try c.decodeIfPresent([String: [String]].self, forKey: .packMemory) ?? [:]
    }

    /// Median ohne Ausreißer: Werte außerhalb von Q1 - 1,5·IQR … Q3 + 1,5·IQR fallen weg.
    static func robustMedian(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let s = values.sorted()
        func q(_ p: Double) -> Double {
            let pos = p * Double(s.count - 1)
            let lo = Int(pos.rounded(.down)), hi = Int(pos.rounded(.up))
            return s[lo] + (s[hi] - s[lo]) * (pos - Double(lo))
        }
        var kept = s
        if s.count >= 4 {
            let q1 = q(0.25), q3 = q(0.75), iqr = q3 - q1
            kept = s.filter { $0 >= q1 - 1.5 * iqr && $0 <= q3 + 1.5 * iqr }
            if kept.isEmpty { kept = s }
        }
        let n = kept.count
        return n % 2 == 1 ? kept[n / 2] : (kept[n / 2 - 1] + kept[n / 2]) / 2
    }

    /// Puffer für Schätzungen: Median der letzten 20 Verhältnisse, 1,0 bis 1,8. Ohne Daten 1,2.
    var bufferFactor: Double {
        let recent = Array(ratios.suffix(20))
        guard recent.count >= 3, let m = TWLearned.robustMedian(recent) else { return 1.2 }
        return min(1.8, max(1.0, m))
    }

    /// Fertigmachen: Median der letzten 7 Messungen, ohne Ausreißer. Ohne Daten 12 Minuten.
    var prepMinutes: Int {
        let recent = Array(prepSamples.suffix(7)).map(Double.init)
        guard let m = TWLearned.robustMedian(recent) else { return 12 }
        return Int(m.rounded())
    }
}

// MARK: - Aufgelöster Anker eines Tages

enum TWAnchorSource: Hashable { case routine, work, calendar, termin }

enum TWAnchorStatus: String, CaseIterable, Identifiable {
    case fix, optional, info
    var id: String { rawValue }
    var label: String {
        switch self {
        case .fix: return "Fix"
        case .optional: return "Optional"
        case .info: return "Nur Info"
        }
    }
}

struct TWDayAnchor: Identifiable, Hashable {
    var id: String
    var title: String
    var minute: Int
    /// Weg inkl. früher da (travel = drive + early)
    var travel: Int
    var duration: Int
    var source: TWAnchorSource
    var calendarName: String? = nil
    /// Kann, muss nicht: blockiert keine Zeit
    var optional = false
    var important = false
    /// „Nur Info“ oder entfallen
    var hidden = false
    /// Jemand anderes macht das (bleibt als Info sichtbar)
    var byOther = false
    /// Schlüssel für Korrekturen
    var key: String = ""
    var calendarID: String? = nil
    var drive: Int = 0
    var early: Int = 0
    var live = false
    var tripID: UUID? = nil
    /// Vorlage, aus der der Anker stammt
    var templateID: UUID? = nil

    var end: Int { minute + duration }
}
