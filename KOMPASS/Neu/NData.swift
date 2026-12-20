import Foundation
import SwiftUI
import UserNotifications

// 2.0: Duenne Datenschicht ueber den bestehenden Speichern. Alle alten Schluessel
// (kompass.v1.localdata, kompass.thoughts.v1, kompass.calendar.v1, ...) bleiben,
// wie sie sind. Neu sind nur kleine Zusatzwerte unter "kompass.n.*".

// MARK: - Tagesrunden und naechste Aufgabe

enum NToday {
    /// Aufgaben, die heute erledigt wurden (einmalige und Routinen).
    static func lapsDone(_ tasks: [TaskItem], now: Date = Date()) -> Int {
        tasks.filter { $0.lastCompletedDate.map { Calendar.current.isDate($0, inSameDayAs: now) } ?? false }.count
    }

    static func available(_ tasks: [TaskItem], now: Date = Date()) -> [TaskItem] {
        let dayStart = Calendar.current.startOfDay(for: now)
        return tasks.filter { isOpen($0, now: now, dayStart: dayStart) }
            .sorted {
                let a = $0.nextDueDate ?? .distantFuture, b = $1.nextDueDate ?? .distantFuture
                if a != b { return a < b }
                return $0.created < $1.created
            }
    }

    private static func isOpen(_ t: TaskItem, now: Date, dayStart: Date) -> Bool {
        if t.done || t.routinePaused || NLaterBox.contains(t.id) { return false }
        if let due = t.nextDueDate, due > now { return false }
        // 4.2: In der Abendplanung fuer spaeter eingeplante Aufgaben erscheinen erst an ihrem Tag.
        if let planned = t.plannedDay, Calendar.current.startOfDay(for: planned) > dayStart { return false }
        return true
    }

    /// Die eine Aufgabe fuer "Jetzt". Eine im Fokus gewaehlte Aufgabe hat Vorrang;
    /// an sanften Tagen werden kleine Aufgaben bevorzugt.
    static func next(_ tasks: [TaskItem], energy: String, now: Date = Date()) -> TaskItem? {
        let open = available(tasks, now: now)
        // 2.3: gewuerfelte oder bewusst gewaehlte Aufgabe hat heute Vorrang.
        if let picked = NTaskActions.pickedID(), let chosen = open.first(where: { $0.id == picked }) { return chosen }
        if UserDefaults.standard.bool(forKey: "kompass.today.manualFocus.v1") {
            let ids = (UserDefaults.standard.string(forKey: "kompass.today.focusIDs.v1") ?? "")
                .split(separator: ",").compactMap { UUID(uuidString: String($0)) }
            if let chosen = ids.lazy.compactMap({ id in open.first { $0.id == id } }).first { return chosen }
        }
        // Angefangene Aufgaben zuerst: nicht neu anfangen muessen.
        if let started = open.first(where: { task in task.steps.contains(where: \.done) && task.steps.contains(where: { !$0.done }) }) {
            return started
        }
        // 2.3: Was zur Tageszeit passt, kommt zuerst (Morgen-, Mittags-, Abendroutine).
        let ranked = open.enumerated().sorted { a, b in
            let ra = NDayPart.rank(a.element.id, now: now), rb = NDayPart.rank(b.element.id, now: now)
            return ra != rb ? ra < rb : a.offset < b.offset
        }.map(\.element)
        if energy == "low" {
            return ranked.min { size($0) < size($1) }
        }
        return ranked.first
    }

    static func size(_ task: TaskItem) -> Int {
        if let estimate = NStats.estimate(task.id) { return estimate }
        return max(1, task.steps.filter { !$0.done }.count) * 5
    }

    static func nextStepText(_ task: TaskItem, now: Date = Date()) -> String {
        if let step = task.steps.first(where: { !$0.done && !KStepWaitAvailability.isWaiting($0, among: task.steps, at: now) }) {
            return step.text
        }
        if task.steps.contains(where: { !$0.done }) { return "Kurz warten: Einwirkzeit läuft" }
        return task.title
    }
}

// MARK: - Dauer schaetzen und vergleichen

enum NStats {
    private static let estimatesKey = "kompass.n.estimates.v1"
    private static let durationsKey = "kompass.n.durations.v1"
    private static let startedKey = "kompass.n.started.v1"

    private static func dict<T>(_ key: String) -> [String: T] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: T] ?? [:]
    }

    static func estimate(_ id: UUID) -> Int? {
        let value: [String: Int] = dict(estimatesKey)
        return value[id.uuidString]
    }
    static func setEstimate(_ id: UUID, minutes: Int?) {
        var value: [String: Int] = dict(estimatesKey)
        value[id.uuidString] = minutes
        UserDefaults.standard.set(value, forKey: estimatesKey)
    }

    /// Zuletzt gemessene Dauer in Minuten.
    static func lastDuration(_ id: UUID) -> Int? {
        let value: [String: Int] = dict(durationsKey)
        return value[id.uuidString]
    }

    static func markStarted(_ id: UUID, at date: Date = Date()) {
        var value: [String: Double] = dict(startedKey)
        if value[id.uuidString] == nil { value[id.uuidString] = date.timeIntervalSince1970 }
        UserDefaults.standard.set(value, forKey: startedKey)
    }

    /// Beim Abschluss: echte Dauer merken, wenn der Start heute war.
    @discardableResult
    static func finish(_ id: UUID, at date: Date = Date()) -> Int? {
        var started: [String: Double] = dict(startedKey)
        guard let begin = started.removeValue(forKey: id.uuidString) else { return nil }
        UserDefaults.standard.set(started, forKey: startedKey)
        let seconds = date.timeIntervalSince1970 - begin
        guard seconds > 30, seconds < 12 * 3600 else { return nil }
        let minutes = max(1, Int((seconds / 60).rounded()))
        var durations: [String: Int] = dict(durationsKey)
        durations[id.uuidString] = minutes
        UserDefaults.standard.set(durations, forKey: durationsKey)
        return minutes
    }
}

// MARK: - Mitteilungen mit Obergrenze und Ruhezeit (nur fuer neue 2.0-Hinweise)

enum NNotify {
    private static let countKey = "kompass.n.notifyCount.v1"

    // MARK: 4.2 Eine Stelle fuer alle Mitteilungen
    // iOS behaelt hoechstens 64 geplante Mitteilungen. Wird es eng, fliegen zuerst die unwichtigen
    // mit dem spaetesten Termin raus. Aufbruch und Medikation kommen immer zuerst.

    enum Priority: Int, Comparable {
        case low = 0, normal = 1, high = 2, critical = 3
        static func < (a: Priority, b: Priority) -> Bool { a.rawValue < b.rawValue }
    }

    static let limit = 60   // etwas Luft unter den 64 von iOS

    static func priority(of id: String) -> Priority {
        if id.hasPrefix("kompass.elvanse") || id.hasPrefix("kompass.n.leave") || id.hasPrefix("kompass.n.transition") || id.hasPrefix("kompass.n.tw.leave") { return .critical }
        if id.hasPrefix("kompass.b5.timer") || id.hasPrefix("kompass.n.stall") || id.hasPrefix("kompass.n.plan") { return .high }
        if id.hasPrefix("kompass.n.journal") || id.hasPrefix("kompass.n.drift") { return .low }
        return .normal
    }

    private static func fireDate(_ r: UNNotificationRequest) -> Date {
        (r.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            ?? (r.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
            ?? .distantFuture
    }

    /// Plant eine Mitteilung ueber die gemeinsame Stelle. Ist kein Platz, weicht die unwichtigste.
    static func add(_ request: UNNotificationRequest, priority: Priority? = nil) {
        Task {
            let center = UNUserNotificationCenter.current()
            await makeRoom(for: priority ?? self.priority(of: request.identifier), except: request.identifier)
            try? await center.add(request)
        }
    }

    /// Haelt die Zahl der geplanten Mitteilungen unter der Grenze.
    static func makeRoom(for incoming: Priority = .low, except: String? = nil) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().filter { $0.identifier != except }
        let overflow = pending.count + (except == nil ? 0 : 1) - limit
        guard overflow > 0 else { return }
        let sorted = pending.sorted {
            let pa = priority(of: $0.identifier), pb = priority(of: $1.identifier)
            if pa != pb { return pa < pb }
            return fireDate($0) > fireDate($1)
        }
        let drop = sorted.prefix(overflow).filter { priority(of: $0.identifier) <= incoming }.map(\.identifier)
        if !drop.isEmpty { center.removePendingNotificationRequests(withIdentifiers: drop) }
    }

    private static func dayKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static var cap: Int {
        let value = UserDefaults.standard.integer(forKey: NPrefs.notifyCap)
        return value > 0 ? value : 6
    }

    static func isQuiet(_ date: Date) -> Bool {
        let from = UserDefaults.standard.object(forKey: NPrefs.quietFrom) as? Int ?? 22
        let to = UserDefaults.standard.object(forKey: NPrefs.quietTo) as? Int ?? 7
        let hour = Calendar.current.component(.hour, from: date)
        return from > to ? (hour >= from || hour < to) : (hour >= from && hour < to)
    }

    /// Plant einen Hinweis, wenn Tagesgrenze und Ruhezeit es erlauben.
    static func schedule(id: String, title: String, body: String, at date: Date) async -> Bool {
        guard date > Date(), !isQuiet(date) else { return false }
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let day = dayKey(date)
        var counts = UserDefaults.standard.dictionary(forKey: countKey) as? [String: Int] ?? [:]
        let already = pending.contains(id)
        if !already && (counts[day] ?? 0) >= cap { return false }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return false }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let request = UNNotificationRequest(identifier: id, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        await makeRoom(for: priority(of: id), except: id)
        do { try await center.add(request) } catch { return false }
        if !already {
            counts[day] = (counts[day] ?? 0) + 1
            counts = counts.filter { $0.key >= dayKey(Date().addingTimeInterval(-86_400)) }
            UserDefaults.standard.set(counts, forKey: countKey)
        }
        return true
    }

    /// Uebergangs-Hinweis 10 Minuten vor jedem Termin der naechsten 24 Stunden.
    static func syncTransitions(_ appointments: [KAppointment]) async {
        guard NPrefs.bool(NPrefs.transitions, default: true) else { return }
        let now = Date()
        for item in appointments where !item.isAnnualBirthday {
            let start = item.displayedStart
            guard start > now.addingTimeInterval(11 * 60), start < now.addingTimeInterval(24 * 3600) else { continue }
            _ = await schedule(id: "kompass.n.transition." + item.id.uuidString,
                               title: "In 10 Minuten: \(item.title)",
                               body: "Kurz abschließen, was du gerade machst. Was brauchst du mit?",
                               at: start.addingTimeInterval(-10 * 60))
        }
    }
}

// MARK: - Medikation: Wirkkurve aus der selbst eingetragenen Wirkdauer

enum NMedication {
    static func takenAt() -> Date? {
        let raw = UserDefaults.standard.double(forKey: NPrefs.medTakenAt)
        guard raw > 0 else { return nil }
        let date = Date(timeIntervalSince1970: raw)
        return Calendar.current.isDateInToday(date) ? date : nil
    }
    static func recordTaken(_ date: Date = Date()) {
        UserDefaults.standard.set(date.timeIntervalSince1970, forKey: NPrefs.medTakenAt)
    }
    static var hours: Int { UserDefaults.standard.integer(forKey: NPrefs.medHours) }

    /// 0...1 Anteil der eingetragenen Wirkdauer, nil ohne Angaben.
    static func progress(now: Date = Date()) -> Double? {
        guard hours > 0, let taken = takenAt() else { return nil }
        return min(1, max(0, now.timeIntervalSince(taken) / Double(hours * 3600)))
    }
}

// MARK: - Schnellerfassung: was ist das?

struct NCaptureGuess: Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case termin = "Termin", aufgabe = "Aufgabe", gedanke = "Gedanke", arzt = "Arztthema", timer = "Timer"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .termin: return "calendar"
            case .aufgabe: return "checkmark.circle"
            case .gedanke: return "bubble.left"
            case .arzt: return "stethoscope"
            case .timer: return "washer"
            }
        }
    }
    var kind: Kind
    var title: String
    var date: Date?
    var hasTime: Bool
    var device: String?
}

enum NCaptureParser {
    private static let weekdays = ["sonntag": 1, "montag": 2, "dienstag": 3, "mittwoch": 4, "donnerstag": 5, "freitag": 6, "samstag": 7]
    private static let taskWords = ["muss", "kaufen", "anrufen", "erledigen", "bringen", "abholen", "putzen", "zahlen", "bezahlen",
                                    "schreiben", "besorgen", "bestellen", "aufräumen", "waschen", "zurückgeben", "kündigen",
                                    "beantragen", "einkaufen", "reparieren", "sortieren", "abgeben", "rausbringen", "machen", "ausfüllen"]
    private static let doctorWords = ["arzt", "ärztin", "doktor", "therapeut", "therapie", "beim arzt", "ansprechen", "psychiater", "hausarzt"]

    static func guess(_ text: String, now: Date = Date()) -> NCaptureGuess {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = clean.lowercased()
        let cal = Calendar.current

        for device in KTimerStore.appliances where lower.contains(device.lowercased()) {
            let words = lower.split(separator: " ").count
            if words <= 3 || lower.contains("start") || lower.contains("läuft") || lower.contains("an ") {
                return NCaptureGuess(kind: .timer, title: device, date: nil, hasTime: false, device: device)
            }
        }

        var day: Date?
        var removals: [String] = []
        if lower.contains("übermorgen") { day = cal.date(byAdding: .day, value: 2, to: now); removals.append("übermorgen") }
        else if lower.contains("morgen") && !lower.contains("guten morgen") { day = cal.date(byAdding: .day, value: 1, to: now); removals.append("morgen") }
        else if lower.contains("heute") { day = now; removals.append("heute") }
        if day == nil {
            for (name, weekday) in weekdays where lower.contains(name) {
                var comps = DateComponents(); comps.weekday = weekday
                day = cal.nextDate(after: now, matching: comps, matchingPolicy: .nextTime)
                removals.append("am " + name); removals.append(name)
                break
            }
        }
        if day == nil, let match = lower.range(of: #"\b(\d{1,2})\.(\d{1,2})\.(\d{2,4})?"#, options: .regularExpression) {
            let parts = lower[match].split(separator: ".").compactMap { Int($0) }
            if parts.count >= 2 {
                var comps = cal.dateComponents([.year], from: now)
                comps.day = parts[0]; comps.month = parts[1]
                if parts.count == 3 { comps.year = parts[2] < 100 ? 2000 + parts[2] : parts[2] }
                if let date = cal.date(from: comps) {
                    day = date < cal.startOfDay(for: now) && parts.count < 3 ? cal.date(byAdding: .year, value: 1, to: date) : date
                }
                removals.append(String(lower[match]))
            }
        }

        var hour: Int?, minute = 0
        if let match = lower.range(of: #"\b(\d{1,2})[:.](\d{2})\s*(uhr)?"#, options: .regularExpression) {
            let digits = lower[match].replacingOccurrences(of: "uhr", with: "").trimmingCharacters(in: .whitespaces)
            let parts = digits.split(whereSeparator: { $0 == ":" || $0 == "." }).compactMap { Int($0) }
            if parts.count == 2, parts[0] < 24, parts[1] < 60, day != nil || lower.contains("uhr") || lower.contains(":") {
                hour = parts[0]; minute = parts[1]; removals.append(String(lower[match]))
            }
        }
        if hour == nil, let match = lower.range(of: #"\b(um\s+)?(\d{1,2})\s*uhr"#, options: .regularExpression) {
            let digits = lower[match].filter(\.isNumber)
            if let value = Int(digits), value < 24 { hour = value; removals.append(String(lower[match])) }
        }
        if hour == nil, let match = lower.range(of: #"\bum\s+(\d{1,2})\b"#, options: .regularExpression) {
            let digits = lower[match].filter(\.isNumber)
            if let value = Int(digits), value < 24 { hour = value; removals.append(String(lower[match])) }
        }

        var title = clean
        for word in removals.sorted(by: { $0.count > $1.count }) {
            if let range = title.range(of: word, options: [.caseInsensitive]) { title.removeSubrange(range) }
        }
        title = title.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,.-:"))
        if title.lowercased().hasPrefix("um ") { title = String(title.dropFirst(3)) }
        if title.lowercased().hasPrefix("am ") { title = String(title.dropFirst(3)) }
        if let first = title.first { title = first.uppercased() + title.dropFirst() }
        if title.isEmpty { title = clean }

        if let hour {
            let base = day ?? (cal.date(bySettingHour: hour, minute: minute, second: 0, of: now).map { $0 > now ? now : cal.date(byAdding: .day, value: 1, to: now)! } ?? now)
            let date = cal.date(bySettingHour: hour, minute: minute, second: 0, of: base)
            return NCaptureGuess(kind: .termin, title: title, date: date, hasTime: true, device: nil)
        }
        if doctorWords.contains(where: { lower.contains($0) }) {
            return NCaptureGuess(kind: .arzt, title: clean, date: nil, hasTime: false, device: nil)
        }
        if let day {
            return NCaptureGuess(kind: .aufgabe, title: title, date: cal.startOfDay(for: day), hasTime: false, device: nil)
        }
        if taskWords.contains(where: { lower.contains($0) }) {
            return NCaptureGuess(kind: .aufgabe, title: clean, date: nil, hasTime: false, device: nil)
        }
        return NCaptureGuess(kind: .gedanke, title: clean, date: nil, hasTime: false, device: nil)
    }

    /// Speichert in den bestehenden Speichern. Gibt eine kurze Bestaetigung zurueck.
    @MainActor
    static func save(_ guess: NCaptureGuess, kind: NCaptureGuess.Kind, raw: String, state: AppState) -> (String, UUID?) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .termin:
            let start = guess.date ?? Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
            // 2.5: Mit Apple-Kalender direkt dort speichern
            if NAppleCalendar.shared.create(title: guess.kind == .termin ? guess.title : text, start: start) != nil {
                return ("Im Apple-Kalender: " + NFormat.relativeDay(start) + ", " + NFormat.time(start), nil)
            }
            var item = KAppointment(title: guess.kind == .termin ? guess.title : text, start: start)
            item.reminderMinutesBefore = 60
            CalendarStore.shared.save(item)
            return ("Als Termin gespeichert: " + NFormat.relativeDay(start) + ", " + NFormat.time(start), nil)
        case .aufgabe:
            var task = TaskItem(title: guess.kind == .aufgabe ? guess.title : text)
            if let date = guess.date, date > Date() { task.nextDueDate = date }
            state.tasks.append(task)
            return (guess.date.map { "Aufgabe für " + NFormat.relativeDay($0) } ?? "Als Aufgabe gespeichert", task.id)
        case .gedanke:
            ThoughtsStore.shared.add(text)
            return ("Im Eingang gelandet", nil)
        case .arzt:
            ThoughtsStore.shared.add(text, forAppointment: true)
            return ("Auf dem Arztzettel", nil)
        case .timer:
            let device = guess.device ?? KTimerStore.appliances.first(where: { text.lowercased().contains($0.lowercased()) }) ?? "Waschmaschine"
            let minutes = KTimerStore.defaultMinutes(device)
            Task { _ = await KTimerStore.start(id: "appliance." + device, title: device, minutes: minutes) }
            return ("\(device): \(minutes) Min. laufen", nil)
        }
    }
}
