import Foundation
import SwiftUI
import UserNotifications

struct CoachStep: Identifiable, Codable {
    var id: UUID = UUID()
    var text: String
    var done: Bool = false
}

struct TaskItem: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String
    var done: Bool = false
    var created: Date = Date()
    var firstStep: String?
    var ifCue: String?
    var steps: [CoachStep] = []
    var repeatEveryDays: Int? = nil
    var nextDueDate: Date? = nil
    var lastCompletedDate: Date? = nil
    var completedCycles: Int = 0
    var routinePaused: Bool = false
    var reminderAt: Date? = nil
    var routineReminderHour: Int? = nil
    var routineReminderMinute: Int? = nil

    var isAvailable: Bool {
        !done && !routinePaused && (nextDueDate.map { $0 <= Date() } ?? true)
    }

    enum CodingKeys: String, CodingKey { case id, title, done, created, firstStep, ifCue, steps, repeatEveryDays, nextDueDate, lastCompletedDate, completedCycles, routinePaused, reminderAt, routineReminderHour, routineReminderMinute }
    init(title: String) { self.title = title }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        firstStep = try c.decodeIfPresent(String.self, forKey: .firstStep)
        ifCue = try c.decodeIfPresent(String.self, forKey: .ifCue)
        steps = try c.decodeIfPresent([CoachStep].self, forKey: .steps) ?? []
        repeatEveryDays = try c.decodeIfPresent(Int.self, forKey: .repeatEveryDays)
        nextDueDate = try c.decodeIfPresent(Date.self, forKey: .nextDueDate)
        lastCompletedDate = try c.decodeIfPresent(Date.self, forKey: .lastCompletedDate)
        completedCycles = try c.decodeIfPresent(Int.self, forKey: .completedCycles) ?? 0
        routinePaused = try c.decodeIfPresent(Bool.self, forKey: .routinePaused) ?? false
        reminderAt = try c.decodeIfPresent(Date.self, forKey: .reminderAt)
        routineReminderHour = try c.decodeIfPresent(Int.self, forKey: .routineReminderHour)
        routineReminderMinute = try c.decodeIfPresent(Int.self, forKey: .routineReminderMinute)
        if steps.isEmpty, let old = firstStep, !old.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            steps = [CoachStep(text: old)]
        }
    }
}

struct JournalEntry: Identifiable, Codable {
    var id: UUID = UUID()
    var date: Date = Date()
    var mood: Int
    var title: String
    var body: String
}

struct SettingsData: Codable {
    var theme: String = "Mitternacht"
    var dailyDoseLabel: String = "Elvanse"
    var reminderHour: Int = 8
    var reminderMinute: Int = 0
    var stock: Int = 30
    var refillThreshold: Int = 7
    var reminderEnabled: Bool = false
    var lastTakenDay: String = ""
}

@MainActor final class AppState: ObservableObject {
    @Published var tasks: [TaskItem] = [] { didSet { save(); syncTaskReminders() } }
    @Published var journal: [JournalEntry] = [] { didSet { save() } }
    @Published var settings: SettingsData = .init() { didSet { save() } }

    struct Snapshot: Codable { var tasks: [TaskItem]; var journal: [JournalEntry]; var settings: SettingsData; var thoughts: [CapturedThought]?; var appointments: [AppointmentRecord]?; var calendarEntries: [KAppointment]? }
    private let key = "kompass.v1.localdata"
    init() {
        if let data = UserDefaults.standard.data(forKey: key), let value = try? JSONDecoder().decode(Snapshot.self, from: data) {
            tasks = value.tasks; journal = value.journal; settings = value.settings
        }
    }
    private func syncTaskReminders() {
        let items = tasks
        Task { await KOMPASSReminders.syncAllTasks(items) }
    }
    func completeTask(id: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        var task = tasks[index]
        if let interval = task.repeatEveryDays, interval > 0 {
            guard task.isAvailable else { return }
            let now = Date()
            task.lastCompletedDate = now
            task.completedCycles += 1
            // Wiederholung ab dem Tag der Erledigung. Kein Nachholen verpasster Durchgänge.
            task.nextDueDate = Calendar.current.date(byAdding: .day, value: interval, to: Calendar.current.startOfDay(for: now))
            task.steps = task.steps.map { step in
                var reset = step
                reset.done = false
                return reset
            }
            tasks[index] = task
        } else {
            let wasDone = tasks[index].done
            tasks[index].done.toggle()
            // Uses the pre-existing optional field; old backups remain readable.
            // Only actual completions count towards the new 'Heute geschafft' badge.
            tasks[index].lastCompletedDate = wasDone ? nil : Date()
            // Undo is not a new completion and should never trigger fireworks.
            guard !wasDone else { return }
        }
        NotificationCenter.default.post(name: .kompassTaskCompleted, object: nil, userInfo: ["taskTitle": task.title])
    }

    // Verschieben verändert keine Erledigungsstatistik und lässt Teilschritte bestehen.
    @discardableResult
    func postponeRoutine(id: UUID, to date: Date) -> Bool {
        guard let index = tasks.firstIndex(where: { $0.id == id }),
              let days = tasks[index].repeatEveryDays, days > 0,
              !tasks[index].routinePaused,
              Calendar.current.startOfDay(for: date) > Calendar.current.startOfDay(for: Date()) else { return false }
        tasks[index].nextDueDate = Calendar.current.startOfDay(for: date)
        return true
    }

    // Überspringen zählt nicht als erledigt und erzeugt keine verpassten Durchgänge.
    @discardableResult
    func skipRoutine(id: UUID) -> Bool {
        guard let index = tasks.firstIndex(where: { $0.id == id }),
              let days = tasks[index].repeatEveryDays, days > 0,
              tasks[index].isAvailable else { return false }
        var task = tasks[index]
        let today = Calendar.current.startOfDay(for: Date())
        task.nextDueDate = Calendar.current.date(byAdding: .day, value: days, to: today)
        task.steps = task.steps.map { step in
            var copy = step
            copy.done = false
            return copy
        }
        tasks[index] = task
        return true
    }

    func exportBackup() throws -> Data {
        try JSONEncoder().encode(Snapshot(tasks: tasks, journal: journal, settings: settings, thoughts: ThoughtsStore.shared.entries, appointments: AppointmentHistory.shared.records, calendarEntries: CalendarStore.shared.entries))
    }
    func importBackup(_ data: Data) throws {
        let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
        tasks = snapshot.tasks
        journal = snapshot.journal
        settings = snapshot.settings
        if let thoughts = snapshot.thoughts { ThoughtsStore.shared.restore(thoughts) }
        if let appointments = snapshot.appointments { AppointmentHistory.shared.restore(appointments) }
        if let calendarEntries = snapshot.calendarEntries { CalendarStore.shared.restore(calendarEntries) }
        save()
    }
    func save() {
        let snapshot = Snapshot(tasks: tasks, journal: journal, settings: settings, thoughts: ThoughtsStore.shared.entries)
        if let data = try? JSONEncoder().encode(snapshot) { UserDefaults.standard.set(data, forKey: key) }
    }
    var takenToday: Bool { settings.lastTakenDay == Self.dayString(Date()) }
    static func dayString(_ date: Date) -> String {
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"; return formatter.string(from: date)
    }
    func markTaken() {
        guard !takenToday else { return }
        settings.stock = max(0, settings.stock - 1)
        settings.lastTakenDay = Self.dayString(Date())
    }
    func undoTaken() {
        guard takenToday else { return }
        settings.stock += 1
        settings.lastTakenDay = ""
    }
    func scheduleReminder() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let allowed = try? await center.requestAuthorization(options: [.alert, .badge, .sound])
        guard allowed == true else { settings.reminderEnabled = false; return false }
        center.removePendingNotificationRequests(withIdentifiers: ["kompass.elvanse", "kompass.refill"])
        var time = DateComponents(); time.hour = settings.reminderHour; time.minute = settings.reminderMinute
        let content = UNMutableNotificationContent()
        content.title = "KOMPASS · Medikamentenerinnerung"
        content.body = "Zeit, an \(settings.dailyDoseLabel) zu denken. Bitte nur wie ärztlich verordnet einnehmen."
        content.sound = .default
        let request = UNNotificationRequest(identifier: "kompass.elvanse", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true))
        do { try await center.add(request); settings.reminderEnabled = true; return true }
        catch { settings.reminderEnabled = false; return false }
    }
    func disableReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["kompass.elvanse"])
        settings.reminderEnabled = false
    }
}

struct KTheme {
    let name: String
    var primary: Color {
        switch name {
        case "Salbei": return Color(red: 0.31, green: 0.59, blue: 0.49)
        case "Sonnenaufgang": return Color(red: 0.92, green: 0.51, blue: 0.32)
        default: return Color(red: 0.51, green: 0.46, blue: 0.88)
        }
    }
    var bg: Color { Color(uiColor: .systemGroupedBackground) }
}
