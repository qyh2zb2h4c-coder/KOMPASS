import SwiftUI
import UserNotifications

// 4.2 Fusion Phase 3: das Herz aus Tagwerk auf "Jetzt".
// Ring mit Restzeit bis zum naechsten Anker, Planungskarte, "Dein Tag" aus dem Tagesplaner,
// Plan geplatzt, Morgen- und Abendplanung. Anker kommen aus Ich > Anker und Arbeit und aus dem Kalender.

// MARK: - Tageslog (Planung erledigt, wichtige Dinge, Startrampe)

struct NTWDayLog: Codable, Hashable {
    var morning = false
    var evening = false
    var important: [UUID] = []
    var rampe = ""
}

enum NTWLog {
    static let key = "kompass.n.tw.daylog.v1"

    private static var all: [String: NTWDayLog] {
        get {
            guard let data = UserDefaults.standard.data(forKey: key),
                  let value = try? JSONDecoder().decode([String: NTWDayLog].self, from: data) else { return [:] }
            return value
        }
        set {
            // Nur die letzten 14 Tage behalten
            let limit = TWTime.dayKey(Date().addingTimeInterval(-14 * 86_400))
            let kept = newValue.filter { $0.key >= limit }
            if let data = try? JSONEncoder().encode(kept) { UserDefaults.standard.set(data, forKey: key) }
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    static let changed = Notification.Name("kompass.n.tw.daylogChanged")

    static func get(_ day: Date = Date()) -> NTWDayLog { all[TWTime.dayKey(day)] ?? NTWDayLog() }
    static func update(_ day: Date = Date(), _ change: (inout NTWDayLog) -> Void) {
        var map = all
        var log = map[TWTime.dayKey(day)] ?? NTWDayLog()
        change(&log)
        map[TWTime.dayKey(day)] = log
        all = map
    }
}

// MARK: - Heute: Anker, Aufgaben, Plan

struct NTWNext {
    let anchor: TWDayAnchor
    /// Losfahren (Minute des Tages), nil wenn kein Weg
    let leave: Int?
    /// Fertigmachen ab (Minute des Tages), nil wenn kein Weg
    let prepFrom: Int?
    /// Beginn der Zeitspanne fuer den Ring
    let from: Int
}

@MainActor
enum NTWToday {
    static var setup: TWSetup { TWStore.shared.setup }
    static var tomorrow: Date { Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date())) ?? Date() }

    static func calendarKey(_ item: KAppointment, _ day: Date) -> String { "cal|\(item.id.uuidString)|\(TWTime.dayKey(day))" }

    /// Termine des Tages als Anker (Apple-Kalender und Anchor-Termine, ohne Geburtstage und ganztaegige).
    static func calendarAnchors(on day: Date) -> [TWDayAnchor] {
        let cal = Calendar.current
        let s = setup
        let optionalCals = Set(s.prefs.optionalCalendars ?? [])
        return NCalendarMerge.entries.compactMap { item -> TWDayAnchor? in
            guard !item.isAnnualBirthday, !NCalendarMerge.isAllDay(item), cal.isDate(item.displayedStart, inSameDayAs: day) else { return nil }
            let event = NAppleCalendar.shared.event(item.id)
            let duration = event.map { max(5, Int($0.end.timeIntervalSince($0.start) / 60)) } ?? 60
            let travel = NTravel.minutes(item.id)
            let key = calendarKey(item, day)
            let o = s.overrides[key]
            var a = TWDayAnchor(id: "cal-" + item.id.uuidString, title: item.title,
                                minute: o?.minute ?? TWTime.minuteOfDay(item.displayedStart),
                                travel: travel, duration: duration, source: .calendar, calendarName: event?.calendarTitle)
            a.key = key
            a.drive = travel
            a.optional = o?.optional ?? optionalCals.contains(event?.calendarTitle ?? "")
            a.hidden = o?.mine == false
            a.important = o?.important ?? false
            return a
        }
    }

    /// Alle Anker des Tages: Routinen, Arbeit und Kalender.
    static func anchors(on day: Date, includeHidden: Bool = false) -> [TWDayAnchor] {
        let own = TWStore.shared.anchors(on: day, includeHidden: includeHidden)
        let cal = calendarAnchors(on: day).filter { includeHidden || !$0.hidden }
        // 4.3: Ausfluege und Besorgungen mit fester Ankunft
        return (own + cal + TWUnterwegs.tripAnchors(on: day)).sorted { $0.minute < $1.minute }
    }

    static func isOff(_ day: Date = Date()) -> Bool { setup.isOff(on: day) }

    /// Aufgaben fuer den Tag als Planer-Eintraege.
    static func items(_ tasks: [TaskItem], day: Date, log: NTWDayLog) -> [TWPlanItem] {
        let cal = Calendar.current
        // Ausfluege mit fester Ankunft sind schon Anker
        return tasks.filter { !($0.isTrip && $0.plannedMinute != nil) }.map { t in
            let fixed = t.plannedDay.map { cal.isDate($0, inSameDayAs: day) } == true ? t.plannedMinute : nil
            return TWPlanItem(id: t.id, title: t.title, minutes: NToday.size(t), minute: fixed, important: log.important.contains(t.id))
        }
    }

    static func plan(_ tasks: [TaskItem], day: Date = Date(), now: Date? = Date()) -> TWDayPlan {
        let s = setup
        let list = items(tasks, day: day, log: NTWLog.get(day))
        let nowMinute = now.map { TWTime.minuteOfDay($0) }
        let start = nowMinute.map { max(s.prefs.dayStart, $0) } ?? s.prefs.dayStart
        return TWDayPlanner.plan(anchors: anchors(on: day), fixed: list.filter { $0.minute != nil },
                                 flexible: list.filter { $0.minute == nil },
                                 buffer: s.learned.bufferFactor, prep: s.learned.prepMinutes,
                                 from: start, to: max(start, s.prefs.dayEnd), now: nowMinute)
    }

    /// Aufgaben, die fuer morgen geplant sind (aus der Abendplanung).
    static func plannedTomorrow(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.filter { t in !t.done && (t.plannedDay.map { Calendar.current.isDate($0, inSameDayAs: tomorrow) } ?? false) }
    }

    /// Der naechste feste Anker mit Losfahr-Zeit.
    static func next(_ now: Date = Date()) -> NTWNext? {
        let list = anchors(on: now).filter { !$0.optional && !$0.hidden }
        let nowMinute = TWTime.minuteOfDay(now)
        let prep = setup.learned.prepMinutes
        let chains = TWDayPlanner.chains(list, prep: prep)
        // 4.4: Wo du schon angekommen bist, kommt kein Aufbruch mehr
        for a in list where a.minute > nowMinute && !NTWArrival.isArrived(a.id) {
            var leave: Int? = nil
            var prepFrom: Int? = nil
            if a.travel > 0 {
                if let prev = chains[a.id] {
                    leave = max(prev.end, a.minute - a.travel)
                } else {
                    leave = a.minute - a.travel
                    prepFrom = a.minute - a.travel - prep
                }
            }
            let before = list.filter { $0.end <= (prepFrom ?? leave ?? a.minute) && $0.id != a.id }.map(\.end).max()
            let from = min(nowMinute, before ?? setup.prefs.dayStart)
            return NTWNext(anchor: a, leave: leave, prepFrom: prepFrom, from: from)
        }
        return nil
    }

    static func date(_ minute: Int, on day: Date = Date()) -> Date {
        Calendar.current.startOfDay(for: day).addingTimeInterval(TimeInterval(minute * 60))
    }

    static var morningHour: Int { setup.prefs.morningHour ?? 7 }
    static var eveningHour: Int { setup.prefs.eveningHour ?? 19 }

    static func morningDue(_ now: Date = Date()) -> Bool {
        let h = Calendar.current.component(.hour, from: now)
        return !isOff(now) && h >= morningHour && h < max(morningHour + 1, eveningHour) && !NTWLog.get(now).morning
    }

    static func eveningDue(_ now: Date = Date()) -> Bool {
        let h = Calendar.current.component(.hour, from: now)
        return h >= eveningHour && !NTWLog.get(now).evening
    }

    // MARK: Mitteilungen fuer Planung und Aufbruch

    static func syncNotes(_ tasks: [TaskItem]) {
        let center = UNUserNotificationCenter.current()
        let s = setup
        // Planung: taeglich zur eingestellten Stunde
        let plans: [(String, Int, Bool, String, String, String)] = [
            ("kompass.n.plan.morning", morningHour, s.prefs.morningReminder ?? true, "Morgenplanung", "Zwei Minuten: Was passt heute rein?", "morgenplanung"),
            ("kompass.n.plan.evening", eveningHour, s.prefs.eveningReminder ?? true, "Abendplanung", "Kurz zurückschauen, dann drei Dinge für morgen.", "abendplanung")
        ]
        for (id, hour, on, title, body, host) in plans {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            guard on, !NVariante.freunde else { continue }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.userInfo = ["url": "\(KWidgetConstants.scheme)://\(host)"]
            var parts = DateComponents(); parts.hour = hour; parts.minute = 0
            NNotify.add(UNNotificationRequest(identifier: id, content: content,
                                              trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)))
        }
        // Aufbruch fuer eigene Anker heute (Kalendertermine plant NTravel schon)
        let now = Date()
        let prep = s.learned.prepMinutes
        let own = TWStore.shared.anchors(on: now).filter { !$0.optional && !$0.hidden && $0.travel > 0 && !NTWArrival.isArrived($0.id) }
        let chains = TWDayPlanner.chains(anchors(on: now).filter { !$0.optional && !$0.hidden }, prep: prep)
        center.getPendingNotificationRequests { pending in
            let old = pending.map(\.identifier).filter { $0.hasPrefix("kompass.n.tw.leave.") }
            center.removePendingNotificationRequests(withIdentifiers: old)
            Task { @MainActor in
                guard s.prefs.leaveWarnings ?? true else { return }
                for a in own {
                    let chained = chains[a.id] != nil
                    let leave = chained ? max(chains[a.id]!.end, a.minute - a.travel) : a.minute - a.travel
                    var marks: [(String, Int, String, String)] = [
                        ("go", leave, "Jetzt los: \(a.title)", "Beginn \(TWTime.hm(a.minute)). Schlüssel, Handy, los.")
                    ]
                    if !chained {
                        marks.append(("prep", leave - prep, "Aufhören: \(a.title)", "In \(prep) Min los. Langsam abschließen und fertig machen."))
                    }
                    for (suffix, minute, title, body) in marks {
                        let when = date(minute)
                        guard when > now else { continue }
                        let content = UNMutableNotificationContent()
                        content.title = title
                        content.body = body
                        content.sound = .default
                        content.interruptionLevel = .timeSensitive
                        content.userInfo = ["url": "\(KWidgetConstants.scheme)://aufbruch", "anchor": a.id]
                        content.categoryIdentifier = NTWArrival.leaveCategory
                        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: when)
                        NNotify.add(UNNotificationRequest(identifier: "kompass.n.tw.leave.\(a.id).\(suffix)", content: content,
                                                          trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)),
                                    priority: .critical)
                    }
                }
            }
        }
    }
}

// MARK: - Ring mit Restzeit

struct NTWRingCard: View {
    @Environment(\.nPalette) private var p
    @ObservedObject private var store = TWStore.shared
    @ObservedObject private var apple = NAppleCalendar.shared
    var shotDate: Date? = nil
    let openLeave: () -> Void
    let openPlan: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(shotDate ?? context.date)
        }
    }

    @ViewBuilder private func content(_ now: Date) -> some View {
        let nowMinute = TWTime.minuteOfDay(now)
        if let n = NTWToday.next(now) {
            let left = max(0, n.anchor.minute - nowMinute)
            let span = max(1, n.anchor.minute - n.from)
            Button(action: n.leave != nil ? openLeave : openPlan) {
                HStack(spacing: 16) {
                    ring(Double(left) / Double(span))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(NFormat.dayLine(now) + " · " + NFormat.time(now))
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(Self.clock(left)).font(.system(size: 34, weight: .bold)).monospacedDigit()
                                .foregroundStyle(p.ink).contentTransition(.numericText())
                            Text("bis \(n.anchor.title)").font(.system(size: 16, weight: .semibold)).foregroundStyle(p.sub)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        Text(subline(n, nowMinute: nowMinute)).font(.system(size: 13)).foregroundStyle(subColor(n, nowMinute))
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .nCard(radius: 24, padding: 16)
            }
            .buttonStyle(NPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint(n.leave != nil ? "Öffnet den Aufbruch" : "Öffnet den Plan")
        } else {
            let end = NTWToday.setup.prefs.dayEnd
            HStack(spacing: 16) {
                ring(1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(NFormat.dayLine(now) + " · " + NFormat.time(now))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                    Text(NTWToday.isOff(now) ? "Freizeit" : "Kein Anker mehr").font(.system(size: 26, weight: .bold)).foregroundStyle(p.ink)
                    Text(nowMinute < end ? "Frei bis \(TWTime.hm(end)). Die Zeit gehört dir." : "Feierabend. Gut gemacht.")
                        .font(.system(size: 13)).foregroundStyle(p.sub)
                }
                Spacer(minLength: 0)
            }
            .nCard(radius: 24, padding: 16)
        }
    }

    private func ring(_ fraction: Double) -> some View {
        ZStack {
            Circle().stroke(p.line, lineWidth: 7)
            Circle().trim(from: 0, to: max(0.001, min(1, fraction)))
                .stroke(p.accent2, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.6), value: fraction)
        }
        .frame(width: 66, height: 66)
    }

    private func subline(_ n: NTWNext, nowMinute: Int) -> String {
        guard let leave = n.leave else { return "Beginn \(TWTime.hm(n.anchor.minute)), Dauer \(TWTime.duration(n.anchor.duration))" }
        if nowMinute >= leave { return "Jetzt los! Beginn \(TWTime.hm(n.anchor.minute))" }
        if let prep = n.prepFrom, nowMinute >= prep { return "Fertigmachen. Losfahren \(TWTime.hm(leave))" }
        var parts = ["Losfahren \(TWTime.hm(leave))"]
        if n.anchor.drive > 0 { parts.append("Fahrt \(n.anchor.drive) Min") }
        if n.anchor.early > 0 { parts.append("\(n.anchor.early) Min früher da") }
        return parts.joined(separator: " · ")
    }

    private func subColor(_ n: NTWNext, _ nowMinute: Int) -> Color {
        if let leave = n.leave, nowMinute >= (n.prepFrom ?? leave) { return p.warm }
        return p.sub
    }

    static func clock(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) Min" : "\(minutes / 60):" + String(format: "%02d", minutes % 60)
    }
}

// MARK: - Planungskarte

struct NTWPlanCard: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    @State private var revision = 0
    let openMorning: () -> Void
    let openEvening: () -> Void

    var body: some View {
        let _ = revision
        let now = Date()
        Group {
            if NTWToday.morningDue(now) {
                darkCard("Morgenplanung", morningLine(now), button: "Planen", action: openMorning)
            } else if NTWToday.eveningDue(now) {
                darkCard("Abendplanung", "Erst kurz zurückschauen, dann drei Dinge für morgen.", button: "Los", action: openEvening)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NTWLog.changed)) { _ in revision += 1 }
        .onReceive(Timer.publish(every: 120, on: .main, in: .common).autoconnect()) { _ in revision += 1 }
    }

    private func morningLine(_ now: Date) -> String {
        let anchors = NTWToday.anchors(on: now).filter { !$0.optional }
        let tasks = NToday.available(state.tasks).count
        let next = NTWToday.next(now)
        var line = anchors.isEmpty ? "Heute keine festen Termine." : "\(anchors.count) \(anchors.count == 1 ? "Termin" : "Termine")"
        if tasks > 0 { line += anchors.isEmpty ? " \(tasks) Aufgaben warten." : ", \(tasks) Aufgaben" }
        if let next, tasks > 0 { line += " vor \(next.anchor.title)?" } else if !anchors.isEmpty { line += "." }
        return line + " Zwei Minuten."
    }

    private func darkCard(_ title: String, _ sub: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 17, weight: .bold))
                Text(sub).font(.system(size: 13)).opacity(0.75).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: action) {
                Text(button).font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 18).frame(height: 42)
                    .background(p.accent2, in: Capsule())
            }
            .buttonStyle(NPressStyle())
        }
        .foregroundStyle(p.paper ? p.ink : Color.white)
        .padding(16)
        .background(p.paper ? p.card : nColor(0x16181D), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(p.paper ? p.ink : Color.clear, lineWidth: 1.5))
    }
}

// MARK: - Dein Tag

struct NTWDayView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    @Environment(\.openURL) private var openURL
    @ObservedObject private var store = TWStore.shared
    @ObservedObject private var apple = NAppleCalendar.shared
    let openTask: (UUID) -> Void
    let reset: () -> Void
    @State private var dump = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let now = context.date
            let plan = NTWToday.plan(NToday.available(state.tasks, now: now), now: now)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Dein Tag").nHeadline(19).foregroundStyle(p.ink)
                    Spacer()
                    Button { openURL(URL(string: "\(KWidgetConstants.scheme)://plan")!) } label: {
                        Text("ganzer Plan").font(.system(size: 12, weight: .bold)).foregroundStyle(p.chipInk)
                            .padding(.horizontal, 10).frame(height: 28).background(p.chip, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 8)
                row(TWTime.hm(TWTime.minuteOfDay(now)), dot: p.accent2, text: nowLine(plan), bold: true)
                // 4.3.1: kurze Lücken nicht mitzählen, sonst fallen spätere Schichten aus der Liste
                ForEach(plan.rows.filter { r in
                    if case .window(let w) = r.kind { return w.length >= 15 }
                    return true
                }.prefix(10)) { r in rowView(r) }
                if !plan.unplaced.isEmpty {
                    Text("Passt heute nicht mehr: " + plan.unplaced.prefix(3).map(\.title).joined(separator: ", ") + (plan.unplaced.count > 3 ? " …" : ""))
                        .font(.system(size: 12)).foregroundStyle(p.sub).padding(.top, 8)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .nCard(radius: 22, padding: 16)
        }
        HStack(spacing: 10) {
            Button(action: reset) { Label("Plan geplatzt", systemImage: "arrow.triangle.2.circlepath") }
                .buttonStyle(NQuietButtonStyle(height: 48))
            // 4.3.1: Kopf leeren direkt hier öffnen (der Link in den Reiter tat nichts)
            Button { dump = true } label: { Label("Kopf leeren", systemImage: "brain") }
                .buttonStyle(NQuietButtonStyle(height: 48))
        }
        .font(.system(size: 14, weight: .bold))
        .sheet(isPresented: $dump) {
            NavigationStack {
                NBrainDumpView()
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dump = false } } }
            }
            .environment(\.nPalette, p)
            .nSkin()
        }
    }

    private func nowLine(_ plan: TWDayPlan) -> String {
        let count = NToday.available(state.tasks).count
        return count == 0 ? "Jetzt · nichts offen" : "Jetzt · \(count) \(count == 1 ? "Aufgabe" : "Aufgaben")"
    }

    @ViewBuilder private func rowView(_ r: TWTimelineRow) -> some View {
        switch r.kind {
        case .anchor(let a):
            row(TWTime.hm(a.minute), dot: a.byOther || a.hidden ? p.faint : p.ink,
                text: a.title + (a.byOther ? " · macht jemand anderes" : (a.duration > 0 ? " bis \(TWTime.hm(a.end))" : "")),
                bold: !a.byOther)
        case .leave(let a, let at, let chained):
            row(TWTime.hm(at), dot: p.warm, text: chained ? "Direkt weiter zu \(a.title)" : "Fertigmachen, dann los", bold: false)
        case .fixed(let t):
            Button { openTask(t.id) } label: { row(TWTime.hm(t.minute ?? 0), dot: p.accent, text: t.title, bold: false) }
                .buttonStyle(.plain)
        case .window(let w):
            if w.length >= 15 {
                row(TWTime.hm(w.start), dot: p.good,
                    text: w.tasks.isEmpty ? "Frei · \(TWTime.duration(w.length))" : "Frei · " + w.tasks.map(\.title).joined(separator: ", "),
                    bold: false, light: true)
            }
        }
    }

    private func row(_ time: String, dot: Color, text: String, bold: Bool, light: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(time).font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(p.sub)
                .frame(width: 44, alignment: .leading)
            Circle().fill(dot).frame(width: 8, height: 8).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            Text(text).font(.system(size: 15, weight: bold ? .semibold : .regular))
                .foregroundStyle(light ? p.sub : p.ink).lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Plan geplatzt

struct NTWResetSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @State private var reason = ""
    @State private var minutes = 90
    @State private var energy = "normal"
    @State private var keep: Set<UUID> = []
    @State private var touched = false

    private var candidates: [TaskItem] { NToday.available(state.tasks) }

    private var suggestion: [TaskItem] {
        let limit = energy == "low" ? 2 : 3
        let sorted = energy == "low" ? candidates.sorted { NToday.size($0) < NToday.size($1) } : candidates
        var used = 0
        var out: [TaskItem] = []
        for t in sorted where out.count < limit {
            let m = NToday.size(t)
            if used + m <= minutes || out.isEmpty { out.append(t); used += m }
        }
        return out
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Kein Problem. Drei kurze Fragen, dann ein kleiner neuer Plan.")
                        .font(.system(size: 15)).foregroundStyle(p.sub)
                    question("Was ist passiert?", hint: "überspringen geht") {
                        chips(["Kam was dazwischen", "Zu müde", "Zu viel geplant", "Keine Lust"], selection: $reason)
                    }
                    question("Wie viel Zeit ist noch da?", hint: nil) {
                        chips([("30 Min", 30), ("1 Std", 60), ("1:30", 90), ("2 Std", 120), ("mehr", 240)], selection: $minutes)
                    }
                    question("Wie viel Energie?", hint: nil) {
                        chips([("wenig", "low"), ("normal", "normal"), ("viel", "high")], selection: $energy)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Neuer Plan").font(.system(size: 13, weight: .bold)).foregroundStyle(p.sub)
                        if candidates.isEmpty {
                            Text("Gerade ist nichts offen. Mach eine Pause, du hast sie dir verdient.").font(.system(size: 15)).foregroundStyle(p.ink)
                        }
                        ForEach(candidates) { t in
                            let on = touched ? keep.contains(t.id) : suggestion.contains { $0.id == t.id }
                            Button {
                                if !touched { keep = Set(suggestion.map(\.id)); touched = true }
                                if keep.contains(t.id) { keep.remove(t.id) } else { keep.insert(t.id) }
                                NHaptic.tap()
                            } label: {
                                HStack {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? p.accent2 : p.faint)
                                    Text(t.title).foregroundStyle(p.ink).lineLimit(1)
                                    Spacer()
                                    Text("\(NToday.size(t)) Min").font(.system(size: 13)).foregroundStyle(p.sub)
                                }
                                .font(.system(size: 15))
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                        }
                        Text("Der Rest liegt ohne Wertung in der Später-Kiste.").font(.system(size: 13)).foregroundStyle(p.sub)
                    }
                    .nCard(radius: 20, padding: 14)
                }
                .padding(18)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Plan geplatzt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                Button("So machen wir es") { apply() }
                    .buttonStyle(NPrimaryButtonStyle(height: 54))
                    .padding(.horizontal, 18).padding(.bottom, 8)
                    .disabled(candidates.isEmpty)
            }
        }
        .onAppear {
            if let next = NTWToday.next() {
                let left = next.anchor.minute - TWTime.minuteOfDay(Date())
                minutes = [30, 60, 90, 120, 240].min { abs($0 - left) < abs($1 - left) } ?? 90
            }
        }
    }

    private func apply() {
        let chosen = touched ? keep : Set(suggestion.map(\.id))
        let rest = candidates.map(\.id).filter { !chosen.contains($0) }
        NLaterBox.put(rest)
        UserDefaults.standard.set(energy, forKey: "kompass.today.energy.v1")
        UserDefaults.standard.set(AppState.dayString(Date()), forKey: "kompass.today.energyDay.v1")
        if let first = candidates.first(where: { chosen.contains($0.id) }) { NTaskActions.pick(first.id) }
        NHaptic.success()
        dismiss()
    }

    private func question<C: View>(_ title: String, hint: String?, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(p.ink)
                if let hint { Text(hint).font(.system(size: 12)).foregroundStyle(p.faint) }
            }
            content()
        }
    }

    private func chips(_ items: [String], selection: Binding<String>) -> some View {
        chips(items.map { ($0, $0) }, selection: selection)
    }

    private func chips<V: Hashable>(_ items: [(String, V)], selection: Binding<V>) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    let on = selection.wrappedValue == item.1
                    Button { selection.wrappedValue = item.1; NHaptic.tap() } label: {
                        Text(item.0).font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(on ? p.selectedInk : p.chipInk)
                            .padding(.horizontal, 14).frame(height: 36)
                            .background(on ? p.selected : p.chip, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Morgen- und Abendplanung

enum NTWPlanKind: String, Identifiable { case morning, evening; var id: String { rawValue } }

struct NTWPlanningSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @ObservedObject private var store = TWStore.shared
    let kind: NTWPlanKind
    @State private var page = 0
    @State private var storyDone = false
    @State private var include: Set<UUID> = []
    @State private var important: Set<UUID> = []
    @State private var rampe = ""
    @State private var prepared = false

    private var today: Date { Date() }
    private var tomorrow: Date { NTWToday.tomorrow }
    private var pages: Int { kind == .morning ? 3 : 1 }
    private var due: [TaskItem] { NToday.available(state.tasks) }
    private var boxed: [TaskItem] { state.tasks.filter { !$0.done && NLaterBox.contains($0.id) } }

    var body: some View {
        if kind == .evening && !storyDone {
            NDayStory { withAnimation { storyDone = true } }
        } else {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if kind == .morning {
                            switch page {
                            case 0: calendarPage
                            case 1: tasksPage
                            default: fitPage
                            }
                        } else {
                            eveningPage
                        }
                    }
                    .padding(18)
                }
                .background(p.bg.ignoresSafeArea())
                .navigationTitle(kind == .morning ? "Morgenplanung · \(page + 1) von 3" : "Morgen vorbereiten")
                .navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .bottom) { buttons }
            }
            .onAppear(perform: prepare)
        }
    }

    private var buttons: some View {
        VStack(spacing: 8) {
            Button(page < pages - 1 ? "Weiter" : (kind == .morning ? "Passt" : "Fertig für heute")) {
                if page < pages - 1 {
                    if page == 1 { applyTasks() }
                    withAnimation { page += 1 }
                } else { finish() }
            }
            .buttonStyle(NPrimaryButtonStyle(height: 54))
            Button(kind == .morning ? "Später" : "Abbrechen") { dismiss() }
                .buttonStyle(NQuietButtonStyle(height: 44))
        }
        .padding(.horizontal, 18).padding(.bottom, 8)
        .background(p.bg.opacity(0.95))
    }

    // Seite 1: Stimmt der Kalender?
    private var calendarPage: some View {
        let list = NTWToday.anchors(on: today, includeHidden: true)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Stimmt der Kalender? Fix blockiert Zeit, optional nicht, nur Info zeigt es bloß an.")
                .font(.system(size: 15)).foregroundStyle(p.sub)
            if list.isEmpty {
                Text("Heute keine Termine und Anker. Der Tag ist frei planbar.").font(.system(size: 16)).foregroundStyle(p.ink)
                    .nCard(radius: 20, padding: 14)
            } else {
                VStack(spacing: 0) {
                    ForEach(list) { a in anchorRow(a) }
                }
                .nCard(radius: 20, padding: 14)
            }
        }
    }

    private func anchorRow(_ a: TWDayAnchor) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(TWTime.hm(a.minute)) \(a.title)").font(.system(size: 15, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                Spacer()
                Text(a.calendarName ?? (a.source == .work ? "Arbeit" : "Anker")).font(.system(size: 11)).foregroundStyle(p.faint)
            }
            if a.byOther, let template = a.templateID {
                Button("Heute mache ich das") { store.setTakeOver(true, anchor: template, day: today) }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(p.accent2)
            } else if !a.key.isEmpty {
                Picker("", selection: Binding(get: { store.setup.status(of: a) }, set: { s in
                    var setup = store.setup
                    setup.setStatus(s, for: a)
                    store.setup = setup
                })) {
                    ForEach(TWAnchorStatus.allCases) { s in Text(s.label).tag(s) }
                }
                .pickerStyle(.segmented)
            }
        }
        .padding(.vertical, 8)
    }

    // Seite 2: Was kommt heute rein?
    private var tasksPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Was kommt heute rein? Fälliges ist schon gewählt. Mit dem Stern markierst du höchstens drei wichtige Dinge.")
                .font(.system(size: 15)).foregroundStyle(p.sub)
            VStack(spacing: 0) {
                ForEach(due + boxed) { t in taskRow(t, fromBox: NLaterBox.contains(t.id)) }
                if due.isEmpty && boxed.isEmpty {
                    Text("Gerade ist nichts offen.").font(.system(size: 15)).foregroundStyle(p.sub).padding(.vertical, 8)
                }
            }
            .nCard(radius: 20, padding: 14)
        }
    }

    private func taskRow(_ t: TaskItem, fromBox: Bool) -> some View {
        let on = include.contains(t.id)
        let star = important.contains(t.id)
        return HStack(spacing: 10) {
            Button {
                if on { include.remove(t.id); important.remove(t.id) } else { include.insert(t.id) }
                NHaptic.tap()
            } label: {
                HStack {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? p.accent2 : p.faint)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.system(size: 15)).foregroundStyle(p.ink).lineLimit(1)
                        Text("\(NToday.size(t)) Min" + (fromBox ? " · aus Später" : "")).font(.system(size: 12)).foregroundStyle(p.sub)
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            Button {
                if star { important.remove(t.id) } else if important.count < 3 { important.insert(t.id); include.insert(t.id) }
                NHaptic.tap()
            } label: {
                Image(systemName: star ? "star.fill" : "star").foregroundStyle(star ? p.accent2 : p.faint)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(star ? "Wichtig, entfernen" : "Als wichtig markieren")
        }
        .padding(.vertical, 4)
    }

    // Seite 3: So passt es
    private var fitPage: some View {
        let chosen = state.tasks.filter { include.contains($0.id) && !$0.done }
        let plan = NTWToday.plan(chosen, now: Date())
        return VStack(alignment: .leading, spacing: 12) {
            Text("So passt es in die freien Fenster. Puffer und Wege sind schon eingerechnet.")
                .font(.system(size: 15)).foregroundStyle(p.sub)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(plan.rows) { r in
                    switch r.kind {
                    case .anchor(let a): line(TWTime.hm(a.minute), a.title, bold: true)
                    case .leave(let a, let at, _): line(TWTime.hm(at), "Fertigmachen für \(a.title)", bold: false)
                    case .fixed(let t): line(TWTime.hm(t.minute ?? 0), t.title, bold: false)
                    case .window(let w):
                        ForEach(w.tasks) { t in line(TWTime.hm(t.start), t.title, bold: false) }
                    }
                }
                if plan.rows.isEmpty { Text("Nichts zu planen.").foregroundStyle(p.sub) }
            }
            .nCard(radius: 20, padding: 14)
            if !plan.unplaced.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Passt heute nicht rein").font(.system(size: 13, weight: .bold)).foregroundStyle(p.sub)
                    ForEach(plan.unplaced) { t in
                        HStack {
                            Text(t.title).font(.system(size: 15)).foregroundStyle(p.ink)
                            Spacer()
                            Button("In Später") { include.remove(t.id); NLaterBox.put([t.id]); NHaptic.tap() }
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(p.accent2)
                        }
                    }
                }
                .nCard(radius: 20, padding: 14)
            } else {
                Text("Alles passt. Was nicht gewählt ist, wartet in Später.").font(.system(size: 13)).foregroundStyle(p.sub)
            }
        }
    }

    private func line(_ time: String, _ text: String, bold: Bool) -> some View {
        HStack(spacing: 10) {
            Text(time).font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(p.sub).frame(width: 44, alignment: .leading)
            Text(text).font(.system(size: 15, weight: bold ? .semibold : .regular)).foregroundStyle(p.ink).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5)
    }

    // Abend: Morgen vorbereiten
    private var eveningPage: some View {
        let anchors = NTWToday.anchors(on: tomorrow, includeHidden: true)
        let open = state.tasks.filter { !$0.done && !$0.routinePaused }
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Anker morgen").font(.system(size: 13, weight: .bold)).foregroundStyle(p.sub)
                if anchors.isEmpty { Text("Morgen ist nichts fest.").font(.system(size: 15)).foregroundStyle(p.ink) }
                ForEach(anchors) { a in
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(TWTime.hm(a.minute)) \(a.title)").font(.system(size: 15, weight: .semibold)).foregroundStyle(a.hidden ? p.sub : p.ink)
                        if a.byOther { Text("macht jemand anderes").font(.system(size: 12)).foregroundStyle(p.sub) }
                        else if a.travel > 0 { Text("Losfahren \(TWTime.hm(a.minute - a.travel))").font(.system(size: 12)).foregroundStyle(p.sub) }
                    }
                    .padding(.vertical, 3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .nCard(radius: 20, padding: 14)

            VStack(alignment: .leading, spacing: 6) {
                Text("Höchstens drei wichtige Dinge für morgen").font(.system(size: 13, weight: .bold)).foregroundStyle(p.sub)
                ForEach(open.prefix(30)) { t in
                    let on = important.contains(t.id)
                    Button {
                        if on { important.remove(t.id) } else if important.count < 3 { important.insert(t.id) }
                        NHaptic.tap()
                    } label: {
                        HStack {
                            Image(systemName: on ? "star.fill" : "star").foregroundStyle(on ? p.accent2 : p.faint)
                            Text(t.title).font(.system(size: 15)).foregroundStyle(p.ink).lineLimit(1)
                            Spacer()
                        }
                        .padding(.vertical, 5)
                    }
                    .buttonStyle(.plain)
                    .opacity(!on && important.count >= 3 ? 0.4 : 1)
                }
            }
            .nCard(radius: 20, padding: 14)

            VStack(alignment: .leading, spacing: 6) {
                Text("Startrampe: schon heute an die Tür").font(.system(size: 13, weight: .bold)).foregroundStyle(p.sub)
                TextField("z. B. Laptop, Schlüssel, Tasche", text: $rampe, axis: .vertical)
                    .font(.system(size: 15)).lineLimit(1...3)
            }
            .nCard(radius: 20, padding: 14)
        }
    }

    // MARK: Ablauf

    private func prepare() {
        guard !prepared else { return }
        prepared = true
        if kind == .morning {
            include = Set(due.map(\.id))
            important = Set(NTWLog.get(today).important)
        } else {
            let log = NTWLog.get(tomorrow)
            important = Set(log.important)
            rampe = log.rampe
        }
    }

    private func applyTasks() {
        let cal = Calendar.current
        for t in due where !include.contains(t.id) { NLaterBox.put([t.id]) }
        for t in boxed where include.contains(t.id) {
            NLaterBox.take(t.id)
            if let i = state.tasks.firstIndex(where: { $0.id == t.id }) {
                if state.tasks[i].nextDueDate.map({ $0 > Date() }) == true { state.tasks[i].nextDueDate = cal.startOfDay(for: Date()) }
            }
        }
        NTWLog.update(today) { $0.important = Array(important) }
    }

    private func finish() {
        if kind == .morning {
            applyTasks()
            NTWLog.update(today) { $0.morning = true }
        } else {
            let day = Calendar.current.startOfDay(for: tomorrow)
            for id in important {
                guard let i = state.tasks.firstIndex(where: { $0.id == id }) else { continue }
                state.tasks[i].plannedDay = day
                state.tasks[i].plannedSlot = nil
            }
            let ids = Array(important)
            let text = rampe.trimmingCharacters(in: .whitespacesAndNewlines)
            NTWLog.update(tomorrow) { $0.important = ids; $0.rampe = text }
            NTWLog.update(today) { $0.evening = true }
        }
        NHaptic.success()
        NSound.shared.play(.done)
        dismiss()
    }
}

// MARK: - Aufbruch

struct NTWLeaveSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @State private var checked: Set<String> = []
    @State private var arrived: (id: String, title: String, at: Date)?

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                ScrollView {
                    if let arrived { arrivedCard(arrived).padding(18) } else { content(context.date).padding(18) }
                }
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Aufbruch")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } } }
        }
        .onAppear(perform: startActivity)
    }

    @ViewBuilder private func content(_ now: Date) -> some View {
        if let n = NTWToday.next(now), let leave = n.leave {
            let nowMinute = TWTime.minuteOfDay(now)
            let prep = n.prepFrom ?? leave
            VStack(alignment: .leading, spacing: 14) {
                Text("Aufbruch zu \(n.anchor.title)").nHeadline(24).foregroundStyle(p.ink)
                VStack(alignment: .leading, spacing: 4) {
                    Text(nowMinute < prep ? "Aufhören in" : (nowMinute < leave ? "Losgehen in" : "Jetzt"))
                        .font(.system(size: 14, weight: .semibold)).opacity(0.75)
                    Text(nowMinute < prep ? NTWRingCard.clock(prep - nowMinute) : (nowMinute < leave ? NTWRingCard.clock(leave - nowMinute) : "los!"))
                        .font(.system(size: 54, weight: .bold)).monospacedDigit()
                    Text(detail(n, leave: leave, prep: prep)).font(.system(size: 13)).opacity(0.75)
                }
                .foregroundStyle(p.paper ? p.ink : Color.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(p.paper ? p.card : nColor(0x16181D), in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Habe ich alles?").font(.system(size: 13, weight: .bold)).foregroundStyle(p.sub)
                    ForEach(packList(n.anchor), id: \.self) { item in
                        Button {
                            if checked.contains(item) { checked.remove(item) } else { checked.insert(item) }
                            NHaptic.tap()
                        } label: {
                            HStack {
                                Image(systemName: checked.contains(item) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(checked.contains(item) ? p.good : p.faint)
                                Text(item).font(.system(size: 16)).foregroundStyle(p.ink)
                                Spacer()
                            }
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .nCard(radius: 20, padding: 14)

                Text("Und wenn ich denke, es geht auch später? Um \(TWTime.hm(leave + 15)) los heißt 15 Min zu spät.")
                    .font(.system(size: 14)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
                Text("Läuft auch als Live-Aktivität auf dem Sperrbildschirm und in der Dynamic Island.")
                    .font(.system(size: 13)).foregroundStyle(p.faint)

                Button("Ich gehe los") {
                    NHaptic.success()
                    NSound.shared.play(.go)
                    KLeaveLiveActivity.endAll()
                    dismiss()
                }
                .buttonStyle(NPrimaryButtonStyle(height: 56))
                // 4.4: Angekommen? Dann ist Ruhe für diesen Termin.
                Button {
                    NTWArrival.mark(n.anchor.id)
                    NHaptic.success()
                    withAnimation(.easeOut(duration: 0.2)) { arrived = (n.anchor.id, n.anchor.title, Date()) }
                } label: { Label("Bin da", systemImage: "mappin.and.ellipse") }
                .buttonStyle(NQuietButtonStyle(height: 52))
                .font(.system(size: 16, weight: .bold))
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Heute steht kein Aufbruch mehr an.").nHeadline(22).foregroundStyle(p.ink)
                Text("Anker mit Weg legst du unter Ich › Anker und Arbeit an. Termine mit Ort bekommen die Fahrzeit automatisch.")
                    .font(.system(size: 15)).foregroundStyle(p.sub)
            }
        }
    }

    private func arrivedCard(_ a: (id: String, title: String, at: Date)) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Label("Angekommen um \(NFormat.time(a.at))", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 18, weight: .bold)).foregroundStyle(p.good)
                Text("Keine Los-Meldungen mehr für \(a.title). Die Live-Aktivität ist beendet.")
                    .font(.system(size: 15)).foregroundStyle(p.ink).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .nCard(radius: 20, padding: 16)
            Button("Fertig") { dismiss() }.buttonStyle(NPrimaryButtonStyle(height: 52))
            Button("Doch nicht da (zurücknehmen)") {
                NTWArrival.undo(a.id)
                withAnimation(.easeOut(duration: 0.2)) { arrived = nil }
            }
            .buttonStyle(NQuietButtonStyle(height: 48))
        }
    }

    private func detail(_ n: NTWNext, leave: Int, prep: Int) -> String {
        var parts: [String] = []
        if prep < leave { parts.append("Fertigmachen \(leave - prep) Min") }
        if n.anchor.drive > 0 { parts.append("Fahrt \(n.anchor.drive) Min") }
        if n.anchor.early > 0 { parts.append("\(n.anchor.early) Min früher da") }
        parts.append("Beginn \(TWTime.hm(n.anchor.minute))")
        return parts.joined(separator: " · ")
    }

    private func packList(_ a: TWDayAnchor) -> [String] {
        var list = ["Schlüssel", "Handy", "Geldbeutel"]
        let learned = TWStore.shared.setup.learned.packMemory[a.title] ?? []
        list += learned.filter { !list.contains($0) }
        let rampe = NTWLog.get().rampe
        if !rampe.isEmpty {
            list += rampe.split(whereSeparator: { $0 == "," || $0 == "\n" })
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !list.contains($0) }
        }
        return list
    }

    private func startActivity() {
        guard let n = NTWToday.next(), let leave = n.leave else { return }
        KLeaveLiveActivity.start(anchorID: n.anchor.id, title: n.anchor.title,
                                 prepAt: NTWToday.date(n.prepFrom ?? leave), leaveAt: NTWToday.date(leave),
                                 startAt: NTWToday.date(n.anchor.minute), drive: n.anchor.drive)
    }
}
