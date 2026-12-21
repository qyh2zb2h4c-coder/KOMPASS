import Foundation

// 4.1 Fusion: Umzug aus Tagwerk. Liest die Datei "Tagwerk-Einrichtung-JJJJ-MM-TT.json"
// (Format "tagwerk-setup", Version 1) und bereitet eine Vorschau vor. Übernommen wird erst nach
// deiner Bestätigung, und vorher legt Anchor automatisch eine Sicherung an.
//
// Regeln beim Umzug:
// - Schätzverhältnisse (ratios) kommen nicht mit, der Puffer wird in Anchor neu gelernt.
// - Korrekturen an Ankern und Terminen nur ab heute.
// - Besorgungen und Ausflüge nur ab heute (oder ohne Tag), jede einzeln an- und abwählbar.
// - Krippe oder Kita kommt pausiert an. „Homeoffice“ bekommt keinen Weg und keine Kartensuche.
// - Google-Schlüssel, Clocki-Anmeldung und Napper-Kurzbefehl sind nie in der Datei.

/// Offene Besorgung oder Ausflug, wie Tagwerk sie exportiert.
struct TWImportTrip: Decodable, Identifiable, Hashable {
    var id: UUID
    var title: String
    var kind: String?
    var minutes: Int?
    var day: Date?
    var time: Int?
    var stops: [TWTripStop]?
    var withKid: Bool?
    var kidRide: TWKidRide?
    var packed: [String]?
    var isPick: Bool?

    enum CodingKeys: String, CodingKey { case id, title, kind, minutes, day, time, stops, withKid, kidRide, packed, isPick }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Besorgung"
        kind = try c.decodeIfPresent(String.self, forKey: .kind)
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes)
        day = try c.decodeIfPresent(Date.self, forKey: .day)
        time = try c.decodeIfPresent(Int.self, forKey: .time)
        stops = try? c.decodeIfPresent([TWTripStop].self, forKey: .stops)
        withKid = try c.decodeIfPresent(Bool.self, forKey: .withKid)
        kidRide = try? c.decodeIfPresent(TWKidRide.self, forKey: .kidRide)
        packed = try c.decodeIfPresent([String].self, forKey: .packed)
        isPick = try c.decodeIfPresent(Bool.self, forKey: .isPick)
    }

    var label: String { (withKid ?? false) ? "Ausflug" : "Besorgung" }
}

struct TWImportFile: Decodable {
    var format: String
    var version: Int
    var appVersion: String?
    var exportedAt: Date?
    var anchors: [TWAnchor]
    var quotas: [TWQuota]
    var bookings: [TWBooking]
    var phase: TWPhase?
    var prepSamples: [Int]
    var companions: [String: TWCompanion]
    var packMemory: [String: [String]]
    var overrides: [String: TWOverride]
    var settings: TWPrefs
    var trips: [TWImportTrip]

    enum CodingKeys: String, CodingKey {
        case format, version, appVersion, exportedAt, anchors, quotas, bookings, phase, prepSamples, companions, packMemory, overrides, settings, trips
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decodeIfPresent(String.self, forKey: .format) ?? ""
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 0
        appVersion = try c.decodeIfPresent(String.self, forKey: .appVersion)
        exportedAt = try c.decodeIfPresent(Date.self, forKey: .exportedAt)
        anchors = try c.decodeIfPresent([TWAnchor].self, forKey: .anchors) ?? []
        quotas = try c.decodeIfPresent([TWQuota].self, forKey: .quotas) ?? []
        bookings = (try? c.decodeIfPresent([TWBooking].self, forKey: .bookings)) ?? []
        phase = try? c.decodeIfPresent(TWPhase.self, forKey: .phase)
        prepSamples = (try? c.decodeIfPresent([Int].self, forKey: .prepSamples)) ?? []
        companions = (try? c.decodeIfPresent([String: TWCompanion].self, forKey: .companions)) ?? [:]
        packMemory = (try? c.decodeIfPresent([String: [String]].self, forKey: .packMemory)) ?? [:]
        overrides = (try? c.decodeIfPresent([String: TWOverride].self, forKey: .overrides)) ?? [:]
        settings = (try? c.decodeIfPresent(TWPrefs.self, forKey: .settings)) ?? TWPrefs()
        trips = (try? c.decodeIfPresent([TWImportTrip].self, forKey: .trips)) ?? []
    }
}

enum TWImportError: LocalizedError {
    case unreadable, wrongFormat, newerVersion(Int)
    var errorDescription: String? {
        switch self {
        case .unreadable: return "Die Datei ließ sich nicht lesen."
        case .wrongFormat: return "Das ist keine Einrichtungsdatei aus Tagwerk. Erstelle sie in Tagwerk unter Ich › Umzug zu Anchor."
        case .newerVersion(let v): return "Die Datei stammt aus einer neueren Tagwerk-Version (Format \(v)). Bitte Anchor aktualisieren."
        }
    }
}

/// Was beim Umzug mitkommen kann, in Gruppen zum An- und Abwählen.
struct TWImportPlan {
    enum Group: String, CaseIterable, Identifiable {
        case anchors, krippe, work, phase, learned, prefs, overrides
        var id: String { rawValue }
    }

    var file: TWImportFile
    var fileName: String
    var anchors: [TWAnchor] = []
    var krippe: [TWAnchor] = []
    var work: [TWAnchor] = []
    var quotas: [TWQuota] = []
    var bookings: [TWBooking] = []
    var overrides: [String: TWOverride] = [:]
    var droppedOverrides = 0
    var trips: [TWImportTrip] = []
    var droppedTrips = 0

    static func read(_ data: Data, fileName: String, today: Date = Date()) throws -> TWImportPlan {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let file: TWImportFile
        do { file = try dec.decode(TWImportFile.self, from: data) } catch { throw TWImportError.unreadable }
        guard file.format == "tagwerk-setup" else { throw TWImportError.wrongFormat }
        guard file.version <= 1 else { throw TWImportError.newerVersion(file.version) }
        return TWImportPlan(file: file, fileName: fileName, today: today)
    }

    init(file: TWImportFile, fileName: String, today now: Date = Date()) {
        self.file = file
        self.fileName = fileName
        let cal = Calendar.twGerman
        let today = cal.startOfDay(for: now)

        for var a in file.anchors {
            let low = (a.title + " " + (a.address ?? "")).lowercased()
            // Homeoffice oder ohne Weg und Adresse: zu Hause, keine Kartensuche.
            if low.contains("homeoffice") || low.contains("home office") || low.contains("home-office") || (a.travel == 0 && (a.address ?? "").isEmpty) {
                a.atHome = true
                a.travel = 0
                a.address = nil
            }
            if a.isWork == true {
                a.holidayRule = a.holidayRule ?? .frei
                work.append(a)
            } else if low.contains("krippe") || low.contains("kita") {
                a.paused = true
                a.holidayRule = a.holidayRule ?? .frei
                krippe.append(a)
            } else {
                anchors.append(a)
            }
        }
        quotas = file.quotas
        // Buchungen ab Wochenbeginn, damit die Reststunden dieser Woche stimmen.
        let week = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        bookings = file.bookings.filter { b in b.day >= week && file.quotas.contains { q in q.id == b.quotaID } }

        // Korrekturen nur ab heute. "job|<id>" gehört zur Buchung und zählt mit deren Tag.
        for (key, value) in file.overrides {
            let parts = key.split(separator: "|").map(String.init)
            var day: Date?
            if parts.first == "job", parts.count == 2, let id = UUID(uuidString: parts[1]) {
                day = file.bookings.first { $0.id == id }?.day
            } else if let last = parts.last {
                day = TWTime.day(fromKey: last)
            }
            if let day, cal.startOfDay(for: day) >= today {
                overrides[key] = value
            } else {
                droppedOverrides += 1
            }
        }

        for t in file.trips {
            if let d = t.day, cal.startOfDay(for: d) < today {
                droppedTrips += 1
            } else {
                trips.append(t)
            }
        }
        trips.sort { ($0.day ?? .distantFuture, $0.time ?? 0) < ($1.day ?? .distantFuture, $1.time ?? 0) }
    }

    // MARK: Texte für die Vorschau

    func isEmpty(_ g: Group) -> Bool {
        switch g {
        case .anchors: return anchors.isEmpty
        case .krippe: return krippe.isEmpty
        case .work: return work.isEmpty && quotas.isEmpty
        case .phase: return file.phase.map { $0.end < Calendar.twGerman.startOfDay(for: Date()) } ?? true
        case .learned: return file.prepSamples.isEmpty && file.companions.isEmpty && file.packMemory.isEmpty
        case .prefs: return false
        case .overrides: return overrides.isEmpty && droppedOverrides == 0
        }
    }

    func title(_ g: Group) -> String {
        switch g {
        case .anchors: return anchors.contains { $0.address != nil } ? "Feste Anker mit Adresse" : "Feste Anker"
        case .krippe: return krippe.count == 1 ? krippe[0].title : "Krippe bringen und abholen"
        case .work: return quotas.isEmpty ? "Arbeit" : (work.isEmpty ? "Nebenjob" : "Arbeit und Nebenjob")
        case .phase: return "Übergangsphase"
        case .learned: return "Gelernte Zeiten und Packlisten"
        case .prefs: return "Kind, Wetter, Napper und Planungszeiten"
        case .overrides: return "Korrekturen an Ankern und Terminen"
        }
    }

    func detail(_ g: Group) -> String {
        switch g {
        case .anchors:
            let names = anchors.prefix(4).map(\.title).joined(separator: ", ")
            let early = anchors.compactMap(\.earlyMinutes).first.map { " · \($0) Min früher da" } ?? ""
            return names + (anchors.count > 4 ? " und \(anchors.count - 4) weitere" : "") + early
        case .krippe:
            var parts = ["kommt pausiert an, du startest sie selbst"]
            if krippe.contains(where: { $0.byOther == true }) { parts.append("teils macht das jemand anderes") }
            return parts.joined(separator: " · ")
        case .work:
            var parts: [String] = []
            let byTime = Dictionary(grouping: work) { "\($0.minute)-\($0.duration)" }
            for list in byTime.values.sorted(by: { ($0.first?.minute ?? 0) < ($1.first?.minute ?? 0) }) {
                guard let a = list.first else { continue }
                let days = Array(Set(list.flatMap(\.weekdays)))
                parts.append("\(TWTime.weekdaysText(days)) \(TWTime.duration(a.duration))")
            }
            for q in quotas { parts.append("\(q.title) \(TWTime.duration(q.weeklyMinutes)) pro Woche") }
            return parts.joined(separator: ", ")
        case .phase:
            guard let p = file.phase else { return "" }
            return "\(p.title), \(TWTime.shortDate(p.start)) bis \(TWTime.shortDate(p.end)) · \(p.miniRoutines.count) Mini-Routinen"
        case .learned:
            var l = TWLearned()
            l.prepSamples = file.prepSamples
            var parts: [String] = []
            if !file.prepSamples.isEmpty { parts.append("Fertigmachen ca. \(l.prepMinutes) Min") }
            parts.append("Schätz-Puffer wird neu gelernt")
            if !file.packMemory.isEmpty { parts.append(file.packMemory.count == 1 ? "1 Packliste" : "\(file.packMemory.count) Packlisten") }
            return parts.joined(separator: " · ")
        case .prefs:
            let s = file.settings
            var parts: [String] = []
            if s.kidBirth != nil { parts.append("Geburtsdatum") }
            if let r = s.kidRide { parts.append(r.label) }
            if s.coldHands == true { parts.append("kalte Hände") }
            if s.napperOn == true { parts.append("Napper-Optionen") }
            if s.homeAddress?.isEmpty == false { parts.append("Zuhause-Adresse") }
            parts.append("Planung \(s.morningHour ?? 7) und \(s.eveningHour ?? 19) Uhr")
            return parts.joined(separator: ", ")
        case .overrides:
            var text = overrides.isEmpty ? "keine ab heute" : "\(overrides.count) ab heute"
            if droppedOverrides > 0 { text += " · \(droppedOverrides) ältere weggelassen" }
            return text
        }
    }

    func tripDetail(_ t: TWImportTrip) -> String {
        var parts: [String] = []
        if let d = t.day {
            let cal = Calendar.twGerman
            var day = cal.isDateInToday(d) ? "heute" : (cal.isDateInTomorrow(d) ? "morgen" : TWTime.shortDate(d))
            if let m = t.time { day += " \(TWTime.hm(m))" }
            parts.append(day)
        } else {
            parts.append("noch ohne Tag")
        }
        let stops = (t.stops ?? []).map(\.displayName)
        if !stops.isEmpty { parts.append(stops.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }

    // MARK: Übernehmen

    /// Setup nach dem Umzug, mit den gewählten Gruppen. Bestehendes bleibt, gleiche IDs werden ersetzt.
    func merged(into base: TWSetup, groups: Set<Group>) -> TWSetup {
        var s = base
        func put(_ list: [TWAnchor]) {
            for a in list {
                if let i = s.anchors.firstIndex(where: { $0.id == a.id }) { s.anchors[i] = a } else { s.anchors.append(a) }
            }
        }
        if groups.contains(.anchors) { put(anchors) }
        if groups.contains(.krippe) { put(krippe) }
        if groups.contains(.work) {
            put(work)
            for q in quotas {
                if let i = s.quotas.firstIndex(where: { $0.id == q.id }) { s.quotas[i] = q } else { s.quotas.append(q) }
            }
            for b in bookings {
                if let i = s.bookings.firstIndex(where: { $0.id == b.id }) { s.bookings[i] = b } else { s.bookings.append(b) }
            }
        }
        if groups.contains(.phase), !isEmpty(.phase) { s.phase = file.phase }
        if groups.contains(.learned) {
            s.learned.prepSamples = Array((s.learned.prepSamples + file.prepSamples).suffix(30))
            s.learned.companions.merge(file.companions) { mine, _ in mine }
            s.learned.packMemory.merge(file.packMemory) { mine, theirs in Array(Set(mine + theirs)).sorted() }
        }
        if groups.contains(.prefs) { s.prefs = TWImportPlan.merge(s.prefs, file.settings) }
        if groups.contains(.overrides) { s.overrides.merge(overrides) { _, new in new } }
        return s
    }

    /// Übernimmt nur Werte, die in der Datei stehen. Was in Anchor schon eingestellt ist und in der Datei fehlt, bleibt.
    static func merge(_ a: TWPrefs, _ b: TWPrefs) -> TWPrefs {
        var r = a
        r.name = b.name ?? a.name
        r.morningHour = b.morningHour ?? a.morningHour
        r.eveningHour = b.eveningHour ?? a.eveningHour
        r.dayStartHour = b.dayStartHour ?? a.dayStartHour
        r.dayEndHour = b.dayEndHour ?? a.dayEndHour
        r.stallMinutes = b.stallMinutes ?? a.stallMinutes
        r.excludedCalendars = b.excludedCalendars ?? a.excludedCalendars
        r.optionalCalendars = b.optionalCalendars ?? a.optionalCalendars
        r.homeAddress = b.homeAddress ?? a.homeAddress
        r.useLocation = b.useLocation ?? a.useLocation
        r.offUntil = b.offUntil ?? a.offUntil
        r.offReason = b.offReason ?? a.offReason
        r.clockiURL = b.clockiURL ?? a.clockiURL
        // Clocki-Anmeldung wird in Anchor neu eingerichtet, also erst einmal aus.
        r.clockiEnabled = a.clockiEnabled
        r.twitchChannel = b.twitchChannel ?? a.twitchChannel
        r.morningReminder = b.morningReminder ?? a.morningReminder
        r.eveningReminder = b.eveningReminder ?? a.eveningReminder
        r.leaveWarnings = b.leaveWarnings ?? a.leaveWarnings
        r.kidName = b.kidName ?? a.kidName
        r.kidBirth = b.kidBirth ?? a.kidBirth
        r.kidRide = b.kidRide ?? a.kidRide
        r.coldHands = b.coldHands ?? a.coldHands
        // Napper-Kurzbefehl wird neu eingerichtet: Optionen ja, Verbindung erst einmal aus.
        r.napperOn = a.napperOn
        r.napperAlert = b.napperAlert ?? a.napperAlert
        r.napperQuietWork = b.napperQuietWork ?? a.napperQuietWork
        return r
    }
}
