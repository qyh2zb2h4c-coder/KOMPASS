import Foundation

// 4.1 Fusion: Alles, was Anchor aus Tagwerk für Anker und Arbeit kennt, mit den Regeln dazu.
// Reine Rechnung ohne Oberfläche. Gespeichert wird über TWStore unter kompass.n.tw.*,
// damit die automatische Sicherung alles von selbst mitnimmt.

struct TWSetup: Codable, Hashable {
    var anchors: [TWAnchor] = []
    var quotas: [TWQuota] = []
    var bookings: [TWBooking] = []
    var phase: TWPhase? = nil
    /// Korrekturen je Tag, Schlüssel wie in Tagwerk: "routine|<id>|<Tag>", "job|<id>", Kalender "<id>|<Tag>"
    var overrides: [String: TWOverride] = [:]
    var prefs = TWPrefs()
    var learned = TWLearned()

    // MARK: Tage

    static func routineKey(_ id: UUID, _ day: Date) -> String { "routine|\(id)|\(TWTime.dayKey(day))" }

    func isOff(on day: Date) -> Bool {
        guard let u = prefs.offUntil else { return false }
        return day <= Calendar.twGerman.startOfDay(for: u)
    }

    func phaseCovers(_ day: Date) -> Bool { phase?.covers(day) ?? false }

    /// Warum ein Anker an diesem Tag nicht gilt. nil = er gilt.
    func skipReason(_ a: TWAnchor, _ day0: Date) -> String? {
        let cal = Calendar.twGerman
        let day = cal.startOfDay(for: day0)
        guard a.weekdays.contains(cal.component(.weekday, from: day)) else { return "anderer Wochentag" }
        if a.paused == true { return "pausiert" }
        if a.onlyInPhase && !phaseCovers(day) { return "nur in der Übergangsphase" }
        if let f = a.validFrom, day < cal.startOfDay(for: f) { return "erst ab \(TWTime.shortDate(f))" }
        if let u = a.validUntil, day > cal.startOfDay(for: u) { return "nur bis \(TWTime.shortDate(u))" }
        if a.isWork == true && isOff(on: day) { return prefs.offReason ?? "krank oder Urlaub" }
        if let r = (a.closedRanges ?? []).first(where: { $0.contains(day) }) { return "geschlossen \(r.text)" }
        if a.effectiveHolidayRule == .frei, let h = TWHolidays.name(day) { return h }
        return nil
    }

    func applies(_ a: TWAnchor, _ day: Date) -> Bool { skipReason(a, day) == nil }

    // MARK: Nebenjob

    func weekStart(_ day: Date) -> Date {
        Calendar.twGerman.dateInterval(of: .weekOfYear, for: day)?.start ?? Calendar.twGerman.startOfDay(for: day)
    }

    func bookedMinutes(_ q: TWQuota, week day: Date) -> Int {
        let s = weekStart(day)
        let e = Calendar.twGerman.date(byAdding: .day, value: 7, to: s) ?? s
        return bookings.filter { $0.quotaID == q.id && $0.day >= s && $0.day < e }.reduce(0) { $0 + $1.minutes }
    }

    func restMinutes(_ q: TWQuota, week day: Date) -> Int { max(0, q.weeklyMinutes - bookedMinutes(q, week: day)) }

    func activeQuotas(on day: Date) -> [TWQuota] {
        quotas.filter { q in q.validUntil.map { day <= Calendar.twGerman.startOfDay(for: $0) } ?? true }
    }

    // MARK: Anker eines Tages

    /// Feste Punkte eines Tages aus Ankern und gebuchter Arbeit.
    /// Ohne includeHidden fehlen entfallene Anker. Anker, die jemand anderes übernimmt, bleiben als Info drin
    /// (hidden = true, byOther = true), außer „Heute mache ich das“ ist gesetzt.
    func anchors(on day0: Date, travelCache: [String: Int] = [:], includeHidden: Bool = false) -> [TWDayAnchor] {
        let day = Calendar.twGerman.startOfDay(for: day0)
        var out: [TWDayAnchor] = []
        for a in anchors where applies(a, day) {
            let key = TWSetup.routineKey(a.id, day)
            let o = overrides[key]
            let liveDrive = (a.isHome || a.address == nil) ? nil : travelCache[key]
            let drive = a.isHome ? 0 : (liveDrive ?? a.travel)
            let early = drive > 0 ? (a.earlyMinutes ?? 5) : 0
            var d = TWDayAnchor(id: a.id.uuidString, title: a.title, minute: o?.minute ?? a.minute(on: day),
                                travel: drive + early, duration: a.duration, source: a.isWork == true ? .work : .routine)
            d.drive = drive
            d.early = early
            d.live = liveDrive != nil
            d.key = key
            d.templateID = a.id
            d.important = o?.important ?? false
            d.optional = o?.optional ?? false
            let other = a.byOther == true
            d.byOther = other && o?.mine != true
            // Jemand anderes: nur Info. „Heute mache ich das“ (mine = true) holt ihn zurück.
            d.hidden = other ? (o?.mine != true) : (o?.mine == false)
            out.append(d)
        }
        // Nebenjob gilt immer, auch an Feiertagen und Schließtagen. Nur krank oder Urlaub nimmt ihn raus.
        for b in bookings where Calendar.twGerman.isDate(b.day, inSameDayAs: day) && !isOff(on: day) {
            guard let q = quotas.first(where: { $0.id == b.quotaID }) else { continue }
            let key = "job|\(b.id)"
            let o = overrides[key]
            let liveDrive = q.address == nil ? nil : travelCache[key]
            let drive = liveDrive ?? q.travel
            var d = TWDayAnchor(id: b.id.uuidString, title: q.title, minute: o?.minute ?? b.minute,
                                travel: drive + (drive > 0 ? 5 : 0), duration: b.minutes, source: .work)
            d.drive = drive
            d.early = drive > 0 ? 5 : 0
            d.live = liveDrive != nil
            d.key = key
            d.important = o?.important ?? false
            d.hidden = o?.mine == false
            out.append(d)
        }
        if !includeHidden { out = out.filter { !$0.hidden || $0.byOther } }
        return out.sorted { $0.minute < $1.minute }
    }

    func status(of a: TWDayAnchor) -> TWAnchorStatus {
        if a.hidden { return .info }
        return a.optional ? .optional : .fix
    }

    /// Fix / Optional / Nur Info für einen Tag setzen.
    mutating func setStatus(_ s: TWAnchorStatus, for a: TWDayAnchor) {
        var o = overrides[a.key] ?? TWOverride()
        o.mine = s != .info
        o.optional = s == .optional
        overrides[a.key] = o
    }

    /// „Heute mache ich das“ für einen Anker, den sonst jemand anderes übernimmt.
    mutating func setTakeOver(_ on: Bool, anchor id: UUID, day: Date) {
        let key = TWSetup.routineKey(id, Calendar.twGerman.startOfDay(for: day))
        var o = overrides[key] ?? TWOverride()
        o.mine = on ? true : nil
        overrides[key] = o
    }

    func takesOver(anchor id: UUID, day: Date) -> Bool {
        overrides[TWSetup.routineKey(id, Calendar.twGerman.startOfDay(for: day))]?.mine == true
    }

    /// Neue Uhrzeit ab einem Datum. Ältere Änderungen ab demselben oder einem späteren Tag werden ersetzt.
    mutating func changeMinute(anchor id: UUID, to minute: Int, from day: Date) {
        guard let i = anchors.firstIndex(where: { $0.id == id }) else { return }
        let start = Calendar.twGerman.startOfDay(for: day)
        var list = (anchors[i].minuteChanges ?? []).filter { Calendar.twGerman.startOfDay(for: $0.from) < start }
        list.append(TWMinuteChange(from: start, minute: minute))
        anchors[i].minuteChanges = list.sorted { $0.from < $1.from }
    }

    // MARK: Überschneidungen

    struct Overlap: Identifiable, Hashable {
        var id: String { "\(weekday)|\(first.title)|\(second.title)" }
        var day: Date
        var weekday: Int
        var first: TWDayAnchor
        var second: TWDayAnchor
        /// Einer der beiden wird von jemand anderem übernommen: passt dann.
        var resolved: Bool { first.byOther || second.byOther }
        var text: String {
            let wd = TWTime.short[weekday] ?? ""
            let a = "\(first.title) \(TWTime.hm(first.minute))"
            let b = "\(second.title) ab \(TWTime.hm(second.minute))"
            return "\(a) und \(b) am \(wd)."
        }
    }

    /// Überschneidungen fester Anker in den nächsten `days` Tagen, je Wochentag und Paar nur einmal.
    /// Gezählt wird mit Weg: wer losfahren muss, ist ab dem Aufbruch belegt.
    func overlaps(from start: Date, days: Int = 14) -> [Overlap] {
        let cal = Calendar.twGerman
        var seen = Set<String>()
        var out: [Overlap] = []
        for i in 0..<days {
            guard let day = cal.date(byAdding: .day, value: i, to: cal.startOfDay(for: start)) else { continue }
            let list = anchors(on: day).filter { !$0.optional }
            for x in list.indices {
                for y in list.indices where y > x {
                    let a = list[x], b = list[y]
                    let (p, q) = a.minute <= b.minute ? (a, b) : (b, a)
                    // Belegt von Aufbruch bis Ende. Der spätere Anker beginnt mit seinem Aufbruch.
                    let pEnd = p.end
                    let qStart = q.minute - q.travel
                    guard qStart < pEnd else { continue }
                    let o = Overlap(day: day, weekday: cal.component(.weekday, from: day), first: p, second: q)
                    if seen.insert(o.id).inserted { out.append(o) }
                }
            }
        }
        return out
    }

    // MARK: Planen

    func plan(_ day: Date, tasks: [TWPlanItem], travelCache: [String: Int] = [:], now: Date? = nil) -> TWDayPlan {
        let nowMinute = now.map { TWTime.minuteOfDay($0) }
        let startMin = nowMinute.map { max(prefs.dayStart, $0) } ?? prefs.dayStart
        return TWDayPlanner.plan(anchors: anchors(on: day, travelCache: travelCache),
                                 fixed: tasks.filter { $0.minute != nil },
                                 flexible: tasks.filter { $0.minute == nil },
                                 buffer: learned.bufferFactor, prep: learned.prepMinutes,
                                 from: startMin, to: prefs.dayEnd, now: nowMinute)
    }
}
