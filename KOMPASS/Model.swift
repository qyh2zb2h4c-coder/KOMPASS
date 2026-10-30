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
    // Während eines Imports keine Zwischensnapshots sichern und keine Zwischenstände erinnern.
    private var isRestoringBackup = false
    @Published var tasks: [TaskItem] = [] { didSet { if !isRestoringBackup { save(); syncTaskReminders() } } }
    @Published var journal: [JournalEntry] = [] { didSet { if !isRestoringBackup { save() } } }
    @Published var settings: SettingsData = .init() { didSet { if !isRestoringBackup { save() } } }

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

    // Die A1-Sicherung umfasst bewusst nur das bisherige JSON-Backupformat.
    // KI-Chats, weitere AppStorage-Einstellungen und Schlüsselbunddaten sind NICHT enthalten.
    struct BackupPreview {
        let tasksBefore: Int
        let tasksAfter: Int
        let journalBefore: Int
        let journalAfter: Int
        let thoughtsBefore: Int
        let thoughtsAfter: Int?
        let historyBefore: Int
        let historyAfter: Int?
        let calendarBefore: Int
        let calendarAfter: Int?
        let warnings: [String]
    }

    enum BackupImportError: LocalizedError {
        case emptyFile
        case fileTooLarge
        case missingRequiredField(String)
        case invalidData(String)
        case noSafetyCopy

        var errorDescription: String? {
            switch self {
            case .emptyFile: return "Die ausgewählte Datei ist leer. Es wurde nichts verändert."
            case .fileTooLarge: return "Die Sicherungsdatei ist größer als 25 MB. Es wurde nichts verändert."
            case .missingRequiredField(let field):
                return "Der notwendige Bereich ‚\(field)‘ fehlt. Es wurde nichts verändert."
            case .invalidData(let detail): return "Backup nicht plausibel: \(detail). Es wurde nichts verändert."
            case .noSafetyCopy: return "Es ist noch keine interne Rückfallkopie vorhanden."
            }
        }
    }

    func exportBackup() throws -> Data {
        try JSONEncoder().encode(Snapshot(tasks: tasks, journal: journal, settings: settings, thoughts: ThoughtsStore.shared.entries, appointments: AppointmentHistory.shared.records, calendarEntries: CalendarStore.shared.entries))
    }

    // Alle Kontrollen laufen vor der ersten Änderung am laufenden Datenbestand.
    private func validatedSnapshot(_ data: Data) throws -> Snapshot {
        guard !data.isEmpty else { throw BackupImportError.emptyFile }
        guard data.count <= 25 * 1024 * 1024 else { throw BackupImportError.fileTooLarge }
        let json = try JSONSerialization.jsonObject(with: data)
        guard let root = json as? [String: Any] else {
            throw BackupImportError.invalidData("Die Datei enthält kein JSON-Objekt")
        }
        for field in ["tasks", "journal", "settings"] where root[field] == nil || root[field] is NSNull {
            throw BackupImportError.missingRequiredField(field)
        }
        let value = try JSONDecoder().decode(Snapshot.self, from: data)
        func unique<T: Identifiable>(_ entries: [T], name: String) throws where T.ID == UUID {
            guard Set(entries.map(\.id)).count == entries.count else {
                throw BackupImportError.invalidData("Doppelte Kennungen in ‚\(name)‘")
            }
        }
        try unique(value.tasks, name: "Aufgaben")
        try unique(value.journal, name: "Journal")
        if let entries = value.thoughts { try unique(entries, name: "Gedanken") }
        if let entries = value.appointments { try unique(entries, name: "Arztgespräche") }
        if let entries = value.calendarEntries { try unique(entries, name: "Termine") }
        guard (0...23).contains(value.settings.reminderHour),
              (0...59).contains(value.settings.reminderMinute),
              value.settings.stock >= 0,
              value.settings.refillThreshold >= 0 else {
            throw BackupImportError.invalidData("Medikationseinstellungen außerhalb des gültigen Bereichs")
        }
        for task in value.tasks {
            if let days = task.repeatEveryDays, days <= 0 {
                throw BackupImportError.invalidData("Ungültige Wiederholung in einer Aufgabe")
            }
            if let hour = task.routineReminderHour, !(0...23).contains(hour) {
                throw BackupImportError.invalidData("Ungültige Stundenangabe in einer Routine")
            }
            if let minute = task.routineReminderMinute, !(0...59).contains(minute) {
                throw BackupImportError.invalidData("Ungültige Minutenangabe in einer Routine")
            }
            if task.completedCycles < 0 {
                throw BackupImportError.invalidData("Negative Wiederholungsstatistik")
            }
            try unique(task.steps, name: "Aufgabenschritte")
        }
        for appointment in value.calendarEntries ?? [] {
            if let minutes = appointment.reminderMinutesBefore, minutes < 0 {
                throw BackupImportError.invalidData("Ungültiger Erinnerungsvorlauf in einem Termin")
            }
        }
        return value
    }

    func previewBackup(_ data: Data) throws -> BackupPreview {
        let value = try validatedSnapshot(data)
        var warnings: [String] = []
        if !tasks.isEmpty && value.tasks.isEmpty {
            warnings.append("Dieses Backup enthält 0 Aufgaben. Alle derzeitigen Aufgaben und Routinen würden entfernt.")
        }
        if !journal.isEmpty && value.journal.isEmpty {
            warnings.append("Dieses Backup enthält 0 Journaleinträge. Vorhandene Journaleinträge würden entfernt.")
        }
        if !ThoughtsStore.shared.entries.isEmpty && value.thoughts?.isEmpty == true {
            warnings.append("Der Gedankenbereich ist im Backup leer. Vorhandene Gedanken würden entfernt.")
        }
        if !CalendarStore.shared.entries.isEmpty && value.calendarEntries?.isEmpty == true {
            warnings.append("Der Terminbereich ist im Backup leer. Vorhandene Termine würden entfernt.")
        }
        if !AppointmentHistory.shared.records.isEmpty && value.appointments?.isEmpty == true {
            warnings.append("Die Arztgesprächshistorie ist im Backup leer. Vorhandene Einträge würden entfernt.")
        }
        if value.thoughts == nil || value.appointments == nil || value.calendarEntries == nil {
            warnings.append("Manche Bereiche fehlen in der Datei. Sie werden beim Import nicht ersetzt und bleiben unverändert.")
        }
        warnings.append("KI-Chats, KI-Anbieterwahl und weitere individuelle App-Einstellungen werden von diesem Backupformat nicht gesichert oder wiederhergestellt.")
        return BackupPreview(
            tasksBefore: tasks.count, tasksAfter: value.tasks.count,
            journalBefore: journal.count, journalAfter: value.journal.count,
            thoughtsBefore: ThoughtsStore.shared.entries.count, thoughtsAfter: value.thoughts?.count,
            historyBefore: AppointmentHistory.shared.records.count, historyAfter: value.appointments?.count,
            calendarBefore: CalendarStore.shared.entries.count, calendarAfter: value.calendarEntries?.count,
            warnings: warnings
        )
    }

    private func safetyBackupDirectory() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory,
                                               in: .userDomainMask, appropriateFor: nil, create: true)
        let folder = base.appendingPathComponent("KOMPASS-Import-Rueckfallkopien", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func saveSafetyCopy() throws {
        // Vor dem Überschreiben eine eigenständige, app-interne JSON-Rückfallkopie ablegen.
        // Jede Kopie erhält einen eigenen Namen und überschreibt niemals ältere Kopien.
        let data = try exportBackup()
        let folder = try safetyBackupDirectory()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let filename = "KOMPASS-Vor-Import-\(formatter.string(from: Date()))-\(UUID().uuidString).json"
        let file = folder.appendingPathComponent(filename)
        try data.write(to: file, options: .atomic)
        guard try Data(contentsOf: file) == data else {
            throw BackupImportError.invalidData("Rückfallkopie konnte nicht verifiziert werden")
        }
    }

    private func latestSafetyCopyURL() throws -> URL {
        let folder = try safetyBackupDirectory()
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("KOMPASS-Vor-Import-") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        guard let latest = files.first else { throw BackupImportError.noSafetyCopy }
        return latest
    }

    var hasSafetyCopy: Bool { (try? latestSafetyCopyURL()) != nil }

    func latestSafetyCopyData() throws -> Data {
        let data = try Data(contentsOf: latestSafetyCopyURL())
        _ = try validatedSnapshot(data)
        return data
    }

    func importBackup(_ data: Data) throws {
        let value = try validatedSnapshot(data)
        // Erst sämtliche für die Wiederherstellung benötigten JSON-Bereiche kodieren.
        // Bei einem Kodierungsfehler beginnt der Import gar nicht erst.
        _ = try JSONEncoder().encode(Snapshot(tasks: value.tasks, journal: value.journal,
                                              settings: value.settings, thoughts: value.thoughts))
        if let entries = value.thoughts { _ = try JSONEncoder().encode(entries) }
        if let records = value.appointments { _ = try JSONEncoder().encode(records) }
        if let entries = value.calendarEntries { _ = try JSONEncoder().encode(entries) }

        // Bei fehlendem Platz / nicht beschreibbarem App-Speicher: ABBRUCH ohne Mutation.
        try saveSafetyCopy()

        // Eine vollständig transaktionssichere UserDefaults-Wiederherstellung ist damit
        // noch nicht garantiert. Die persistente Rückfallkopie bleibt deshalb erhalten.
        isRestoringBackup = true
        tasks = value.tasks
        journal = value.journal
        settings = value.settings
        if let thoughts = value.thoughts { ThoughtsStore.shared.restore(thoughts) }
        if let appointments = value.appointments { AppointmentHistory.shared.restore(appointments) }
        if let calendarEntries = value.calendarEntries {
            CalendarStore.shared.restore(calendarEntries, syncReminders: false)
        }
        save()
        isRestoringBackup = false

        // Nur nach vollständigem Import den Benachrichtigungsabgleich starten.
        let currentTasks = tasks
        let currentAppointments = CalendarStore.shared.entries
        let shouldRemindMedication = settings.reminderEnabled
        Task {
            await KOMPASSReminders.syncAllTasks(currentTasks)
            await KOMPASSReminders.syncAllAppointments(currentAppointments)
            if shouldRemindMedication { _ = await scheduleReminder() }
            else { disableReminder() }
        }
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
