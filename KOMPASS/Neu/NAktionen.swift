import SwiftUI
import UIKit
import UserNotifications

// 2.3: Regeln und Wege, die ueberall gleich gelten: Abschluss, "Heute nicht", Wuerfeln,
// Tageszeit, Diamanten und Truhen, Wochenlog, Knoepfe in Mitteilungen, Schnellaktionen.
// Gespeichert wird nur in kleinen Zusatzwerten unter "kompass.n.*".

// MARK: - Abschluss: alle Schritte erledigt heisst Aufgabe erledigt

enum NTaskRules {
    static func allStepsDone(_ task: TaskItem) -> Bool { !task.steps.isEmpty && task.steps.allSatisfy(\.done) }
    static func isOpen(_ task: TaskItem) -> Bool { (task.repeatEveryDays ?? 0) > 0 ? task.isAvailable : !task.done }
    static func finishedButOpen(_ tasks: [TaskItem]) -> Set<UUID> {
        Set(tasks.filter { allStepsDone($0) && isOpen($0) }.map(\.id))
    }
    static func doneCounts(_ tasks: [TaskItem]) -> [UUID: Int] {
        Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0.steps.filter(\.done).count) })
    }
    /// 2.3.1: Nur abschliessen, wenn gerade ein Schritt NEU abgehakt wurde.
    /// Wieder-Oeffnen einer Aufgabe (Schritte bleiben abgehakt) loest nichts aus.
    static func justFinished(_ tasks: [TaskItem], before: [UUID: Int]) -> Set<UUID> {
        Set(tasks.filter { t in
            guard allStepsDone(t), isOpen(t), let old = before[t.id] else { return false }
            return t.steps.filter(\.done).count > old
        }.map(\.id))
    }

    /// Einmal nach dem Update: Aufgaben, die mit allen Schritten haengen geblieben sind, abschliessen.
    @MainActor static func repairOnce(_ state: AppState) {
        let key = "kompass.n.repair23.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        for id in finishedButOpen(state.tasks) { state.completeTask(id: id) }
    }

    /// Abschliessen, was gerade neu fertig geworden ist (egal wo der letzte Schritt abgehakt wurde).
    @MainActor static func closeIfFinished(_ state: AppState, ids: Set<UUID>) {
        for id in ids {
            guard let task = state.tasks.first(where: { $0.id == id }), allStepsDone(task), isOpen(task) else { continue }
            state.completeTask(id: id)
        }
    }
}

// MARK: - Heute nicht, Doch heute, gewaehlte Aufgabe

enum NTaskActions {
    static let laterKey = "kompass.n.later.v1"        // id -> Tag
    static let laterOriginKey = "kompass.n.laterOrigin.v1" // id -> alte Faelligkeit (0 = keine)
    static let pickKey = "kompass.n.pick.v1"          // "id|Tag"

    static func dayKey(_ date: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    private static func dict<T>(_ key: String) -> [String: T] { UserDefaults.standard.dictionary(forKey: key) as? [String: T] ?? [:] }

    @MainActor static func later(_ state: AppState, _ id: UUID) {
        guard let i = state.tasks.firstIndex(where: { $0.id == id }) else { return }
        let today = Calendar.current.startOfDay(for: Date())
        guard let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) else { return }
        var origin: [String: Double] = dict(laterOriginKey)
        origin[id.uuidString] = state.tasks[i].nextDueDate?.timeIntervalSince1970 ?? 0
        UserDefaults.standard.set(origin, forKey: laterOriginKey)
        if (state.tasks[i].repeatEveryDays ?? 0) > 0 {
            if !state.postponeRoutine(id: id, to: tomorrow) { state.tasks[i].nextDueDate = tomorrow }
        } else {
            state.tasks[i].nextDueDate = tomorrow
        }
        var later: [String: String] = dict(laterKey)
        later[id.uuidString] = dayKey()
        UserDefaults.standard.set(later, forKey: laterKey)
        if pickedID() == id { clearPick() }
        NStuck.bump(id)   // 3.4: zaehlt als Wegschieben (hoechstens einmal pro Tag)
    }

    @MainActor static func backToday(_ state: AppState, _ id: UUID) {
        guard let i = state.tasks.firstIndex(where: { $0.id == id }) else { return }
        var origin: [String: Double] = dict(laterOriginKey)
        let old = origin.removeValue(forKey: id.uuidString) ?? 0
        UserDefaults.standard.set(origin, forKey: laterOriginKey)
        let today = Calendar.current.startOfDay(for: Date())
        if (state.tasks[i].repeatEveryDays ?? 0) > 0 {
            state.tasks[i].nextDueDate = old > 0 ? min(Date(timeIntervalSince1970: old), today) : today
        } else {
            state.tasks[i].nextDueDate = old > 0 ? min(Date(timeIntervalSince1970: old), today) : nil
        }
        var later: [String: String] = dict(laterKey)
        later.removeValue(forKey: id.uuidString)
        UserDefaults.standard.set(later, forKey: laterKey)
    }

    /// Heute mit "Heute nicht" verschoben.
    static func laterToday() -> Set<UUID> {
        let today = dayKey()
        let later: [String: String] = dict(laterKey)
        return Set(later.filter { $0.value == today }.compactMap { UUID(uuidString: $0.key) })
    }

    static func pick(_ id: UUID) { UserDefaults.standard.set(id.uuidString + "|" + dayKey(), forKey: pickKey) }
    static func clearPick() { UserDefaults.standard.removeObject(forKey: pickKey) }
    static func pickedID() -> UUID? {
        guard let raw = UserDefaults.standard.string(forKey: pickKey) else { return nil }
        let parts = raw.split(separator: "|").map(String.init)
        guard parts.count == 2, parts[1] == dayKey() else { return nil }
        return UUID(uuidString: parts[0])
    }

    /// Wuerfeln: eine andere offene Aufgabe, an sanften Tagen eher eine kleine.
    static func roll(_ open: [TaskItem], current: UUID?, energy: String) -> TaskItem? {
        let others = open.filter { $0.id != current }
        guard !others.isEmpty else { return nil }
        if energy == "low" {
            let small = others.sorted { NToday.size($0) < NToday.size($1) }.prefix(max(1, others.count / 2))
            return small.randomElement()
        }
        return others.randomElement()
    }
}

// MARK: - Tageszeit fuer Routinen

enum NDayPart: String, CaseIterable, Identifiable {
    case morgens, mittags, abends
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    static let key = "kompass.n.daypart.v1"

    static func current(_ date: Date = Date()) -> NDayPart {
        let h = Calendar.current.component(.hour, from: date)
        return h < 11 ? .morgens : (h < 17 ? .mittags : .abends)
    }
    static func of(_ id: UUID) -> NDayPart? {
        let map = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        return map[id.uuidString].flatMap(NDayPart.init(rawValue:))
    }
    static func set(_ id: UUID, _ part: NDayPart?) {
        var map = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        map[id.uuidString] = part?.rawValue
        UserDefaults.standard.set(map, forKey: key)
    }
    /// 0 = passt jetzt, 1 = ohne Tageszeit, 2 = spaeter am Tag, 3 = schon vorbei
    static func rank(_ id: UUID, now: Date = Date()) -> Int {
        guard let part = of(id) else { return 1 }
        let cur = current(now)
        if part == cur { return 0 }
        let order: [NDayPart] = [.morgens, .mittags, .abends]
        return (order.firstIndex(of: part) ?? 0) > (order.firstIndex(of: cur) ?? 0) ? 2 : 3
    }
}

// MARK: - Stufen (2.3.1): Erfahrung sammeln, Stufen aufsteigen, Welten und Moves freischalten.
// Erfahrung geht nie verloren. Keine Serien, keine Strafen, nichts zu kaufen.

struct NUnlock: Identifiable, Hashable {
    enum Kind { case move, world }
    let stufe: Int
    let id: String
    let name: String
    let kind: Kind
    let info: String
}

enum NStufe {
    static let xpKey = "kompass.n.xp.v1"
    static let rewardedKey = "kompass.n.xpRewarded.v1"   // "id|Tag" -> schon belohnt
    static let migratedKey = "kompass.n.xpMigrated.v1"

    static let unlocks: [NUnlock] = [
        NUnlock(stufe: 2, id: "salto", name: "Salto", kind: .move, info: "Die Figur springt Saltos über Kisten und Lücken."),
        NUnlock(stufe: 3, id: "hecht", name: "Hechtsprung", kind: .move, info: "Hecht über hohe Stapel."),
        NUnlock(stufe: 4, id: "strand", name: "Welt: Strand", kind: .world, info: "Palmen, Meer und Sonnenuntergang."),
        NUnlock(stufe: 5, id: "rolle", name: "Abrollen", kind: .move, info: "Nach tiefen Sprüngen eine Rolle."),
        NUnlock(stufe: 6, id: "rad", name: "Rad", kind: .move, info: "Ab und zu ein Rad auf freier Strecke."),
        NUnlock(stufe: 7, id: "schraube", name: "Schraube", kind: .move, info: "Salto mit Drehung."),
        NUnlock(stufe: 8, id: "neon", name: "Welt: Neon-Stadt", kind: .world, info: "Leuchtreklame und Nachtstadt."),
        NUnlock(stufe: 10, id: "doppel", name: "Doppelsalto", kind: .move, info: "Zwei Umdrehungen über breite Lücken."),
    ]

    static var xp: Int {
        get { UserDefaults.standard.integer(forKey: xpKey) }
        set { UserDefaults.standard.set(max(0, newValue), forKey: xpKey) }
    }

    /// Erfahrung, die man fuer den Schritt von Stufe n auf n+1 braucht.
    static func need(_ n: Int) -> Int { 40 + 15 * (n - 1) }

    /// Stufe und Fortschritt (geschafft, noetig) innerhalb der Stufe.
    static func level(_ value: Int = xp) -> (stufe: Int, into: Int, need: Int) {
        var n = 1, rest = value
        while rest >= need(n) { rest -= need(n); n += 1 }
        return (n, rest, need(n))
    }

    static var stufe: Int { level().stufe }
    static func unlocked(_ id: String, stufe: Int = stufe) -> Bool {
        guard let u = unlocks.first(where: { $0.id == id }) else { return true }
        return stufe >= u.stufe
    }

    /// Einmal: Diamanten und Gekauftes aus 2.3 in Erfahrung umrechnen. Ausstattung zuruecksetzen.
    static func migrate() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: migratedKey) else { return }
        d.set(true, forKey: migratedKey)
        let prices = ["scarf.tuerkis": 20, "scarf.gold": 30, "scarf.lila": 40, "scarf.regenbogen": 90, "cap.orange": 25,
                      "cap.gruen": 35, "cap.pink": 45, "cap.schwarz": 60, "world.strand": 80, "world.neon": 120]
        let spent = (d.stringArray(forKey: "kompass.n.owned.v1") ?? []).compactMap { prices[$0] }.reduce(0, +)
        let gems = d.integer(forKey: "kompass.n.gems.v1")
        let completions = d.integer(forKey: "kompass.n.completions.v1")
        xp += max(gems + spent, completions * 12)
        for key in ["kompass.n.gems.v1", "kompass.n.owned.v1", "kompass.n.scarf.v1", "kompass.n.cap.v1", "kompass.n.chests.v1"] {
            d.removeObject(forKey: key)
        }
    }

    /// Welten und Moves an die Spielgrafik geben.
    static func applyLook() {
        let s = stufe
        KJumpSprites.capColor = nil
        NGameEngine.scarfColors = (0xFF3B5C, 0xC8264A)
        NGameEngine.moves = Set(unlocks.filter { $0.kind == .move && s >= $0.stufe }.map(\.id))
        var rotation: [KJumpTheme] = []
        let month = Calendar.current.component(.month, from: Date())
        if month == 12 || month == 1 { rotation.append(KJumpTheme.snow) }
        rotation.append(contentsOf: KJumpTheme.levels)
        if unlocked("strand", stufe: s) { rotation.insert(KJumpTheme.beach, at: min(2, rotation.count)) }
        if unlocked("neon", stufe: s) { rotation.insert(KJumpTheme.neon, at: min(4, rotation.count)) }
        KJumpTheme.rotation = rotation
    }

    struct Reward { let xp: Int; let from: Int; let to: Int; let new: [NUnlock] }

    /// Nach einer erledigten Aufgabe. Dieselbe Aufgabe gibt am selben Tag nur einmal Erfahrung
    /// (Wieder-Oeffnen und erneut Abhaken zaehlt nicht doppelt).
    static func reward(taskID: UUID, steps: Int, now: Date = Date()) -> Reward {
        let before = stufe
        let key = taskID.uuidString + "|" + NTaskActions.dayKey(now)
        var done = Set(UserDefaults.standard.stringArray(forKey: rewardedKey) ?? [])
        guard !done.contains(key) else { return Reward(xp: 0, from: before, to: before, new: []) }
        done.insert(key)
        let today = "|" + NTaskActions.dayKey(now)
        UserDefaults.standard.set(Array(done.filter { $0.hasSuffix(today) }), forKey: rewardedKey)
        let earned = 10 + 3 * min(steps, 10)
        xp += earned
        let after = stufe
        if after != before { applyLook() }
        return Reward(xp: earned, from: before, to: after, new: unlocks.filter { $0.stufe > before && $0.stufe <= after })
    }
}

// MARK: - Wochenlog fuer den Rueckblick

struct NLogEntry: Codable {
    var date: Double
    var title: String
    var minutes: Int?
    var estimate: Int?
    var gems: Int   // 2.3.1: Erfahrung (Name bleibt fuer gespeicherte Daten)
}

enum NWeekLog {
    static let key = "kompass.n.log.v1"
    static let bossKey = "kompass.n.bossDays.v1"
    static let shownKey = "kompass.n.reviewShown.v1"

    static func all() -> [NLogEntry] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([NLogEntry].self, from: data)) ?? []
    }
    static func add(_ entry: NLogEntry) {
        var list = all()
        list.append(entry)
        let cutoff = Date().addingTimeInterval(-60 * 86400).timeIntervalSince1970
        list.removeAll { $0.date < cutoff }
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }
    static func bossDay(_ date: Date = Date()) {
        var days = Set(UserDefaults.standard.stringArray(forKey: bossKey) ?? [])
        days.insert(NTaskActions.dayKey(date))
        UserDefaults.standard.set(Array(days), forKey: bossKey)
    }

    struct Summary {
        let start: Date
        let end: Date
        let entries: [NLogEntry]
        let bosses: Int
        var levels: Int { entries.count }
        var minutes: Int { entries.compactMap(\.minutes).reduce(0, +) }
        var gems: Int { entries.map(\.gems).reduce(0, +) }
        /// Aufgaben je Wochentag, Montag zuerst.
        var perDay: [Int] {
            var out = Array(repeating: 0, count: 7)
            let cal = Calendar.current
            for e in entries {
                let wd = cal.component(.weekday, from: Date(timeIntervalSince1970: e.date)) // 1 = Sonntag
                out[(wd + 5) % 7] += 1
            }
            return out
        }
        var best: NLogEntry? {
            entries.filter { $0.minutes != nil && $0.estimate != nil }.max { ($0.estimate! - $0.minutes!) < ($1.estimate! - $1.minutes!) }
        }
    }

    /// Die Woche (Montag bis Sonntag), in der `date` liegt.
    static func summary(for date: Date = Date()) -> Summary {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        let start = cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
        let end = cal.date(byAdding: .day, value: 7, to: start) ?? date
        let entries = all().filter { $0.date >= start.timeIntervalSince1970 && $0.date < end.timeIntervalSince1970 }
        let bossDays = (UserDefaults.standard.stringArray(forKey: bossKey) ?? []).filter { key in
            (0..<7).contains { cal.date(byAdding: .day, value: $0, to: start).map(NTaskActions.dayKey) == key }
        }
        return Summary(start: start, end: end, entries: entries, bosses: bossDays.count)
    }

    /// Sonntag ab 16 Uhr oder Montag: der Rueckblick der (letzten) Woche, einmal.
    static func dueReview(_ now: Date = Date()) -> Date? {
        let cal = Calendar.current
        let wd = cal.component(.weekday, from: now), h = cal.component(.hour, from: now)
        let weekDate: Date
        if wd == 1 && h >= 16 { weekDate = now }
        else if wd == 2 { weekDate = now.addingTimeInterval(-86400) }
        else { return nil }
        let key = NTaskActions.dayKey(summary(for: weekDate).start)
        guard UserDefaults.standard.string(forKey: shownKey) != key, summary(for: weekDate).levels > 0 else { return nil }
        return weekDate
    }
    static func markShown(_ weekDate: Date) {
        UserDefaults.standard.set(NTaskActions.dayKey(summary(for: weekDate).start), forKey: shownKey)
    }
}

// MARK: - Knoepfe in Aufgaben-Mitteilungen

enum KTaskNotificationAction {
    static let category = "kompass.task.actions.v1"
    static let done = "kompass.task.action.done"
    static let snooze = "kompass.task.action.snooze"
    static let later = "kompass.task.action.later"

    static func register() {
        let center = UNUserNotificationCenter.current()
        let category = UNNotificationCategory(identifier: category, actions: [
            UNNotificationAction(identifier: done, title: "Erledigt", options: []),
            UNNotificationAction(identifier: snooze, title: "In 1 Std.", options: []),
            UNNotificationAction(identifier: later, title: "Heute nicht", options: []),
        ], intentIdentifiers: [], options: [])
        center.getNotificationCategories { existing in
            var all = existing.filter { $0.identifier != category.identifier }
            all.insert(category)
            center.setNotificationCategories(all)
        }
    }

    static func isTaskRequest(_ identifier: String) -> Bool {
        identifier.hasPrefix("kompass.task.") || identifier.hasPrefix("kompass.routine.")
    }

    static func taskID(from identifier: String) -> UUID? {
        let parts = identifier.split(separator: ".")
        guard parts.count >= 3 else { return nil }
        return UUID(uuidString: String(parts[2]))
    }

    @MainActor static func handle(_ action: String, id: UUID) {
        let state = KWidgetRuntimeState.current ?? AppState()
        guard let i = state.tasks.firstIndex(where: { $0.id == id }) else { return }
        switch action {
        case done:
            if NTaskRules.isOpen(state.tasks[i]) { state.completeTask(id: id) }
        case snooze:
            state.tasks[i].snoozedReminderAt = Date().addingTimeInterval(3600)
        case later:
            NTaskActions.later(state, id)
        default:
            break
        }
        KWidgetBridge.publish(tasks: state.tasks, settings: state.settings, appointments: CalendarStore.shared.entries)
    }
}

// MARK: - Schnellaktionen am App-Icon

enum KQuickAction {
    static var pending: URL?
    static let note = Notification.Name("kompass.quickAction")

    static func url(for type: String) -> URL? {
        switch type {
        case "de.kompass.capture": return URL(string: "\(KWidgetConstants.scheme)://capture")
        case "de.kompass.next": return URL(string: "\(KWidgetConstants.scheme)://now")
        case "de.kompass.timers": return URL(string: "\(KWidgetConstants.scheme)://timers")
        case "de.kompass.medication": return URL(string: "\(KWidgetConstants.scheme)://medication")
        default: return nil
        }
    }

    static func fire(_ item: UIApplicationShortcutItem) {
        guard let url = url(for: item.type) else { return }
        pending = url
        NotificationCenter.default.post(name: note, object: url)
    }

    static func take() -> URL? { defer { pending = nil }; return pending }
}

final class KSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let item = connectionOptions.shortcutItem { KQuickAction.fire(item) }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        KQuickAction.fire(shortcutItem)
        completionHandler(true)
    }
}

// MARK: - "Erledigt" aus dem Widget

enum NWidgetSteps {
    @MainActor static func complete(_ idString: String) {
        guard let id = UUID(uuidString: idString) else { return }
        let state = KWidgetRuntimeState.current ?? AppState()
        guard let task = state.tasks.first(where: { $0.id == id }), NTaskRules.isOpen(task) else { return }
        _ = NStepActions.completeNext(state, taskID: id)
        NTaskRules.closeIfFinished(state, ids: [id])
        KWidgetBridge.publish(tasks: state.tasks, settings: state.settings, appointments: CalendarStore.shared.entries)
    }
}
