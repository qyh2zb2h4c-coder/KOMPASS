import Foundation
import SwiftUI
import UserNotifications

struct CoachStep: Identifiable, Codable {
    var id: UUID = UUID()
    var text: String
    var done: Bool = false
    var waitMinutes: Int? = nil
    var waitsForStepID: UUID? = nil
    var manuallyReleased: Bool = false
    var waitStartedAt: Date? = nil

    enum CodingKeys: String, CodingKey { case id, text, done, waitMinutes, waitsForStepID, manuallyReleased, waitStartedAt }
    init(id: UUID = UUID(), text: String, done: Bool = false, waitMinutes: Int? = nil) {
        self.id = id; self.text = text; self.done = done; self.waitMinutes = waitMinutes
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        text = try c.decode(String.self, forKey: .text)
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        waitMinutes = try c.decodeIfPresent(Int.self, forKey: .waitMinutes)
        waitsForStepID = try c.decodeIfPresent(UUID.self, forKey: .waitsForStepID)
        manuallyReleased = try c.decodeIfPresent(Bool.self, forKey: .manuallyReleased) ?? false
        waitStartedAt = try c.decodeIfPresent(Date.self, forKey: .waitStartedAt)
    }
}

// K1-F02/F04: Einwirkzeit ist kein Erledigungszustand. Die Regel gilt identisch
// für Fokus und Heute; ein abgebrochener Timer sperrt bis zum ausdrücklichen
// manuellen Freigeben oder einem neu vollständig abgelaufenen Timer.
enum KStepWaitAvailability {
    static func isWaiting(_ step: CoachStep, among steps: [CoachStep], at now: Date = Date()) -> Bool {
        guard let sourceID = step.waitsForStepID, !step.manuallyReleased,
              let source = steps.first(where: { $0.id == sourceID }),
              let minutes = source.waitMinutes, minutes > 0 else { return false }
        if let started = source.waitStartedAt {
            return started.addingTimeInterval(TimeInterval(minutes * 60)) > now
        }
        if let timer = KTimerStore.record("step." + source.id.uuidString) {
            return timer.endsAt > now
        }
        return true
    }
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

// Antworten und Rückfragen bleiben bei ihrem Journaleintrag und sind damit
// Teil des bestehenden A1/A2-Journalbackups – kein separater ungesicherter Store.
struct JournalAdviceTurn: Identifiable, Codable {
    var id: UUID = UUID()
    var date: Date = Date()
    var user: Bool
    var text: String
    var provider: String? = nil
}

struct JournalEntry: Identifiable, Codable {
    var id: UUID = UUID()
    var date: Date = Date()
    var mood: Int?
    var title: String
    var body: String
    // J2: Nur eine lokale Referenz, keine Kopie des Journaltextes im Termin.
    var markedForDoctor: Bool = false
    var linkedAppointmentID: UUID? = nil
    var adviceMessages: [JournalAdviceTurn] = []

    enum CodingKeys: String, CodingKey {
        case id, date, mood, title, body, markedForDoctor, linkedAppointmentID, adviceMessages
    }
    init(id: UUID = UUID(), date: Date = Date(), mood: Int? = nil, title: String, body: String,
         markedForDoctor: Bool = false, linkedAppointmentID: UUID? = nil,
         adviceMessages: [JournalAdviceTurn] = []) {
        self.id = id; self.date = date; self.mood = mood
        self.title = title; self.body = body
        self.markedForDoctor = markedForDoctor; self.linkedAppointmentID = linkedAppointmentID
        self.adviceMessages = adviceMessages
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        date = try c.decode(Date.self, forKey: .date)
        mood = try c.decodeIfPresent(Int.self, forKey: .mood)
        title = try c.decode(String.self, forKey: .title)
        body = try c.decode(String.self, forKey: .body)
        markedForDoctor = try c.decodeIfPresent(Bool.self, forKey: .markedForDoctor) ?? false
        linkedAppointmentID = try c.decodeIfPresent(UUID.self, forKey: .linkedAppointmentID)
        adviceMessages = try c.decodeIfPresent([JournalAdviceTurn].self, forKey: .adviceMessages) ?? []
    }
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
    @Published private(set) var backupRestoreRevision = 0
    @Published var tasks: [TaskItem] = [] { didSet { if !isRestoringBackup { save(); syncTaskReminders() } } }
    @Published var journal: [JournalEntry] = [] { didSet { if !isRestoringBackup { save() } } }
    @Published var settings: SettingsData = .init() { didSet { if !isRestoringBackup { save() } } }

    // A2.1: Die gespeicherten KI-Nachrichten haben dieselbe JSON-Form wie
    // AIService.Message. So muss der funktionierende KI-Begleiter nicht verändert werden.
    struct BackupAIMessage: Codable, Identifiable {
        var id: UUID
        var user: Bool
        var text: String
    }

    // nil = der betreffende Speicher-Key existiert nicht. [] = bewusst leer.
    // Auch der alte lokale Key wird separat und verlustfrei aufgenommen.
    struct BackupAIChats: Codable {
        var groq: [BackupAIMessage]?
        var gemini: [BackupAIMessage]?
        var lokal: [BackupAIMessage]?
        var legacyLokal: [BackupAIMessage]?
    }

    struct BackupDisplayPreferences: Codable {
        var energy: String
        var energyDay: String
        var manualFocus: Bool
        var focusIDs: String
        var homeMode: String
        var liveWorlds: Bool
        var calm: Bool
        var rewardsEnabled: Bool
        var rewardHaptics: Bool
    }

    struct Snapshot: Codable {
        var tasks: [TaskItem]
        var journal: [JournalEntry]
        var settings: SettingsData
        var thoughts: [CapturedThought]?
        var appointments: [AppointmentRecord]?
        var calendarEntries: [KAppointment]?
        var medicalSpecialties: [MedicalSpecialty]? = nil
        var medicalTopics: [MedicalTopic]? = nil
        var medicalVisitObservations: [MedicalVisitObservation]? = nil
        // Zusätzliche optionale Felder: bestehende A1-Backups bleiben lesbar.
        var backupFormatVersion: Int? = nil
        var aiChats: BackupAIChats? = nil
        var aiProvider: String? = nil
        var displayPreferences: BackupDisplayPreferences? = nil
    }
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
            // Ein neuer Routinedurchlauf darf keine Timer/Freigaben vom alten
            // Durchlauf erben; Schritttexte und Einwirkdauern bleiben unverändert.
            task.steps.forEach { KTimerStore.stop(id: "step." + $0.id.uuidString) }
            task.steps = task.steps.map { step in
                var reset = step
                reset.done = false
                reset.waitStartedAt = nil
                reset.manuallyReleased = false
                return reset
            }
            tasks[index] = task
        } else {
            let wasDone = tasks[index].done
            if !wasDone {
                // Kein verwaister Timer nach Abschluss einer einmaligen Aufgabe.
                tasks[index].steps.forEach { KTimerStore.stop(id: "step." + $0.id.uuidString) }
            }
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
        task.steps.forEach { KTimerStore.stop(id: "step." + $0.id.uuidString) }
        task.steps = task.steps.map { step in
            var copy = step
            copy.done = false
            copy.waitStartedAt = nil
            copy.manuallyReleased = false
            return copy
        }
        tasks[index] = task
        return true
    }

    // A2.2: Import von A1 und A2 mit verifizierter Rückfallkopie.
    // API-Schlüssel bleiben im Schlüsselbund und werden niemals exportiert.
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
        let groqBefore: Int
        let groqAfter: Int?
        let geminiBefore: Int
        let geminiAfter: Int?
        let lokalBefore: Int
        let lokalAfter: Int?
        let legacyLokalBefore: Int
        let legacyLokalAfter: Int?
        let providerBefore: String
        let providerAfter: String?
        let displayPreferencesPresent: Bool
        let restoreAvailable: Bool
        let warnings: [String]
    }

    enum BackupImportError: LocalizedError {
        case emptyFile
        case fileTooLarge
        case missingRequiredField(String)
        case invalidData(String)
        case restoreRequiresA22
        case noSafetyCopy

        var errorDescription: String? {
            switch self {
            case .emptyFile: return "Die ausgewählte Datei ist leer. Es wurde nichts verändert."
            case .fileTooLarge: return "Das Backup überschreitet 25 MB. Es wurde nichts verändert und es wurden keine Daten gekürzt."
            case .missingRequiredField(let field):
                return "Der notwendige Bereich ‚\(field)‘ fehlt. Es wurde nichts verändert."
            case .invalidData(let detail): return "Backup nicht plausibel: \(detail). Es wurde nichts verändert."
            case .restoreRequiresA22:
                return "Dieses erweiterte A2-Backup kann erst nach A2.2 wiederhergestellt werden. Es wurde nichts verändert."
            case .noSafetyCopy: return "Es ist noch keine interne Rückfallkopie vorhanden."
            }
        }
    }

    // Speicherkennungen aus LocalCompanion.swift. Hier nur lesen, niemals schreiben.
    private func readAIThread(_ key: String) throws -> [BackupAIMessage]? {
        let defaults = UserDefaults.standard
        guard let raw = defaults.object(forKey: key) else { return nil }
        guard let data = raw as? Data else {
            throw BackupImportError.invalidData("Der gespeicherte KI-Chat \(key) hat kein gültiges Datenformat")
        }
        do {
            let messages = try JSONDecoder().decode([BackupAIMessage].self, from: data)
            guard Set(messages.map(\.id)).count == messages.count else {
                throw BackupImportError.invalidData("Doppelte Nachrichten-IDs im gespeicherten Chat \(key)")
            }
            return messages
        } catch let error as BackupImportError {
            throw error
        } catch {
            // Niemals unlesbare Chatdaten still als leere Sicherung ausgeben.
            throw BackupImportError.invalidData("Der gespeicherte KI-Chat \(key) ist nicht lesbar")
        }
    }

    private func currentAIChats() throws -> BackupAIChats {
        try BackupAIChats(
            groq: readAIThread("kompass.companion.messages.v2.Groq"),
            gemini: readAIThread("kompass.companion.messages.v2.Gemini"),
            lokal: readAIThread("kompass.companion.messages.v2.Lokal"),
            legacyLokal: readAIThread("kompass.companion.messages.v1")
        )
    }

    private func savedString(_ key: String, default fallback: String) throws -> String {
        guard let raw = UserDefaults.standard.object(forKey: key) else { return fallback }
        guard let value = raw as? String else {
            throw BackupImportError.invalidData("Ungültige lokale Einstellung \(key)")
        }
        return value
    }

    private func savedBool(_ key: String, default fallback: Bool) throws -> Bool {
        guard let raw = UserDefaults.standard.object(forKey: key) else { return fallback }
        guard let value = raw as? Bool else {
            throw BackupImportError.invalidData("Ungültige lokale Einstellung \(key)")
        }
        return value
    }

    private func currentAIProvider() throws -> String {
        let provider = try savedString("kompass.companion.provider.v2", default: "Groq")
        guard ["Groq", "Gemini", "Lokal"].contains(provider) else {
            throw BackupImportError.invalidData("Unbekannter gespeicherter KI-Anbieter")
        }
        return provider
    }

    private func currentDisplayPreferences() throws -> BackupDisplayPreferences {
        let values = try BackupDisplayPreferences(
            energy: savedString("kompass.today.energy.v1", default: "normal"),
            energyDay: savedString("kompass.today.energyDay.v1", default: ""),
            manualFocus: savedBool("kompass.today.manualFocus.v1", default: false),
            focusIDs: savedString("kompass.today.focusIDs.v1", default: ""),
            homeMode: savedString("kompass.today.homeMode.v1", default: "focus"),
            liveWorlds: savedBool("kompass.visuals.liveWorlds.v1", default: true),
            calm: savedBool("kompass.visuals.calm.v1", default: false),
            rewardsEnabled: savedBool("kompass.rewards.enabled.v1", default: true),
            rewardHaptics: savedBool("kompass.rewards.haptics.v1", default: true)
        )
        try validatePreferences(values)
        return values
    }

    private func validatePreferences(_ value: BackupDisplayPreferences) throws {
        guard ["low", "normal", "high"].contains(value.energy),
              ["focus", "overview"].contains(value.homeMode) else {
            throw BackupImportError.invalidData("Ungültige Energie- oder Startseiten-Einstellung")
        }
        let focusIDs = value.focusIDs.split(separator: ",", omittingEmptySubsequences: true)
        guard focusIDs.allSatisfy({ UUID(uuidString: String($0)) != nil }) else {
            throw BackupImportError.invalidData("Ungültige Fokus-ID in den Anzeigeeinstellungen")
        }
    }

    func exportBackup() throws -> Data {
        let snapshot = try Snapshot(
            tasks: tasks, journal: journal, settings: settings,
            thoughts: ThoughtsStore.shared.entries,
            appointments: AppointmentHistory.shared.records,
            calendarEntries: CalendarStore.shared.entries,
            medicalSpecialties: MedicalSpecialtyStore.shared.specialties,
            medicalTopics: MedicalSpecialtyStore.shared.topics,
            medicalVisitObservations: MedicalVisitObservationStore.shared.entries,
            backupFormatVersion: 2,
            aiChats: currentAIChats(),
            aiProvider: currentAIProvider(),
            displayPreferences: currentDisplayPreferences()
        )
        let data = try JSONEncoder().encode(snapshot)
        // A2.1 hebt das A1-Importlimit noch nicht an und kürzt niemals Chats.
        guard data.count <= 25 * 1024 * 1024 else { throw BackupImportError.fileTooLarge }
        return data
    }

    // Übergangsphase A2.1: Ein zusätzlich exportierbares, sofort wiederherstellbares
    // A1-Backup bleibt möglich, solange das erweiterte A2-Format nur exportiert wird.
    func exportA1Backup() throws -> Data {
        let data = try JSONEncoder().encode(Snapshot(
            tasks: tasks, journal: journal, settings: settings,
            thoughts: ThoughtsStore.shared.entries,
            appointments: AppointmentHistory.shared.records,
            calendarEntries: CalendarStore.shared.entries
        ))
        guard data.count <= 25 * 1024 * 1024 else { throw BackupImportError.fileTooLarge }
        return data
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
        // Zusätzliche A2-Struktur ist optional, aber wenn vorhanden niemals still ignorieren.
        if let version = root["backupFormatVersion"] {
            guard let n = version as? Int, n == 2 else {
                throw BackupImportError.invalidData("Unbekannte Backup-Formatversion")
            }
        }
        if let chats = root["aiChats"] {
            guard let chatObject = chats as? [String: Any] else {
                throw BackupImportError.invalidData("KI-Chatbereich ist kein Objekt")
            }
            for field in ["groq", "gemini", "lokal", "legacyLokal"] where chatObject[field] is NSNull {
                throw BackupImportError.invalidData("Nullwert im KI-Chat \(field)")
            }
        }
        if let provider = root["aiProvider"], provider is NSNull {
            throw BackupImportError.invalidData("KI-Anbieter ist ungültig")
        }
        if let preferences = root["displayPreferences"], preferences is NSNull {
            throw BackupImportError.invalidData("Anzeigeeinstellungen sind ungültig")
        }
        let value = try JSONDecoder().decode(Snapshot.self, from: data)
        if let provider = value.aiProvider, !["Groq", "Gemini", "Lokal"].contains(provider) {
            throw BackupImportError.invalidData("Unbekannter KI-Anbieter im Backup")
        }
        if let preferences = value.displayPreferences { try validatePreferences(preferences) }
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
        if let entries = value.medicalSpecialties { try unique(entries, name: "Fachrichtungen") }
        if let entries = value.medicalTopics { try unique(entries, name: "Arztgesprächspunkte") }
        if let entries = value.medicalVisitObservations { try unique(entries, name: "Arzt-Beobachtungen") }
        if let specialties = value.medicalSpecialties, let topics = value.medicalTopics {
            let ids = Set(specialties.map(\.id))
            guard topics.allSatisfy({ ids.contains($0.specialtyID) }) else {
                throw BackupImportError.invalidData("Gesprächspunkt ohne Fachrichtung")
            }
        }
        if let chats = value.aiChats {
            if let entries = chats.groq { try unique(entries, name: "Groq-Nachrichten") }
            if let entries = chats.gemini { try unique(entries, name: "Gemini-Nachrichten") }
            if let entries = chats.lokal { try unique(entries, name: "Lokale KI-Nachrichten") }
            if let entries = chats.legacyLokal { try unique(entries, name: "Alte lokale KI-Nachrichten") }
        }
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
        let currentChats = try currentAIChats()
        let existingProvider = try currentAIProvider()
        let isExtended = value.backupFormatVersion != nil || value.aiChats != nil ||
                         value.aiProvider != nil || value.displayPreferences != nil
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
        if isExtended {
            warnings.append("A2-Import: Vorhandene Chatbereiche und Einstellungen werden ersetzt. Fehlende Chatbereiche bleiben unverändert. Vorher wird eine vollständige interne Rückfallkopie angelegt.")
            warnings.append("Die JSON-Datei enthält persönliche Chattexte im Klartext. Bewahre sie geschützt auf.")
        } else {
            warnings.append("Altes A1-Backup: KI-Chats, Anbieterwahl und weitere Anzeigeeinstellungen fehlen. Ein Import lässt diese Bereiche unverändert.")
        }
        warnings.append("API-Schlüssel sind nicht im Backup enthalten und bleiben im iPhone-Schlüsselbund.")
        return BackupPreview(
            tasksBefore: tasks.count, tasksAfter: value.tasks.count,
            journalBefore: journal.count, journalAfter: value.journal.count,
            thoughtsBefore: ThoughtsStore.shared.entries.count, thoughtsAfter: value.thoughts?.count,
            historyBefore: AppointmentHistory.shared.records.count, historyAfter: value.appointments?.count,
            calendarBefore: CalendarStore.shared.entries.count, calendarAfter: value.calendarEntries?.count,
            groqBefore: currentChats.groq?.count ?? 0, groqAfter: value.aiChats?.groq?.count,
            geminiBefore: currentChats.gemini?.count ?? 0, geminiAfter: value.aiChats?.gemini?.count,
            lokalBefore: currentChats.lokal?.count ?? 0, lokalAfter: value.aiChats?.lokal?.count,
            legacyLokalBefore: currentChats.legacyLokal?.count ?? 0,
            legacyLokalAfter: value.aiChats?.legacyLokal?.count,
            providerBefore: existingProvider, providerAfter: value.aiProvider,
            displayPreferencesPresent: value.displayPreferences != nil,
            restoreAvailable: true,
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
        // Immer ein vollständiges A2-Backup, auch vor dem Import eines alten A1-Backups.
        // Dadurch ist eine Rückfallkopie unabhängig vom gewählten Importformat vollständig.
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

    private func applyAIChats(_ chats: BackupAIChats?) throws {
        guard let chats else { return }
        for (key, messages) in [
            ("kompass.companion.messages.v2.Groq", chats.groq),
            ("kompass.companion.messages.v2.Gemini", chats.gemini),
            ("kompass.companion.messages.v2.Lokal", chats.lokal),
            ("kompass.companion.messages.v1", chats.legacyLokal)
        ] {
            if let messages {
                UserDefaults.standard.set(try JSONEncoder().encode(messages), forKey: key)
            }
        }
    }

    private func applyDisplayPreferences(_ prefs: BackupDisplayPreferences?) {
        guard let prefs else { return }
        let defaults = UserDefaults.standard
        defaults.set(prefs.energy, forKey: "kompass.today.energy.v1")
        defaults.set(prefs.energyDay, forKey: "kompass.today.energyDay.v1")
        defaults.set(prefs.manualFocus, forKey: "kompass.today.manualFocus.v1")
        defaults.set(prefs.focusIDs, forKey: "kompass.today.focusIDs.v1")
        defaults.set(prefs.homeMode, forKey: "kompass.today.homeMode.v1")
        defaults.set(prefs.liveWorlds, forKey: "kompass.visuals.liveWorlds.v1")
        defaults.set(prefs.calm, forKey: "kompass.visuals.calm.v1")
        defaults.set(prefs.rewardsEnabled, forKey: "kompass.rewards.enabled.v1")
        defaults.set(prefs.rewardHaptics, forKey: "kompass.rewards.haptics.v1")
    }

    private func applySnapshot(_ value: Snapshot) throws {
        isRestoringBackup = true
        defer { isRestoringBackup = false }
        tasks = value.tasks
        journal = value.journal
        settings = value.settings
        if let thoughts = value.thoughts { ThoughtsStore.shared.restore(thoughts) }
        if let appointments = value.appointments { AppointmentHistory.shared.restore(appointments) }
        if let specialties = value.medicalSpecialties, let topics = value.medicalTopics {
            MedicalSpecialtyStore.shared.restore(specialties: specialties, topics: topics)
        }
        if let calendarEntries = value.calendarEntries {
            CalendarStore.shared.restore(calendarEntries, syncReminders: false)
        }
        if let observations = value.medicalVisitObservations {
            MedicalVisitObservationStore.shared.restore(observations)
        }
        try applyAIChats(value.aiChats)
        if let provider = value.aiProvider {
            UserDefaults.standard.set(provider, forKey: "kompass.companion.provider.v2")
        }
        applyDisplayPreferences(value.displayPreferences)
        save()
    }

    private func verifySnapshot(_ value: Snapshot) throws {
        // Prüft die Persistenz der Pflichtbereiche sowie der zusätzlich importierten Daten.
        guard let stored = UserDefaults.standard.data(forKey: key),
              let core = try? JSONDecoder().decode(Snapshot.self, from: stored),
              try JSONEncoder().encode(core.tasks) == JSONEncoder().encode(value.tasks),
              try JSONEncoder().encode(core.journal) == JSONEncoder().encode(value.journal),
              try JSONEncoder().encode(core.settings) == JSONEncoder().encode(value.settings) else {
            throw BackupImportError.invalidData("Gespeicherte Hauptdaten konnten nicht verifiziert werden")
        }
        if let entries = value.thoughts,
           try JSONEncoder().encode(ThoughtsStore.shared.entries) != JSONEncoder().encode(entries) {
            throw BackupImportError.invalidData("Gedanken nach Import abweichend")
        }
        if let entries = value.appointments,
           try JSONEncoder().encode(AppointmentHistory.shared.records) != JSONEncoder().encode(entries) {
            throw BackupImportError.invalidData("Arztgespräche nach Import abweichend")
        }
        if let entries = value.medicalSpecialties,
           try JSONEncoder().encode(MedicalSpecialtyStore.shared.specialties) != JSONEncoder().encode(entries) {
            throw BackupImportError.invalidData("Fachrichtungen nach Import abweichend")
        }
        if let entries = value.medicalTopics,
           try JSONEncoder().encode(MedicalSpecialtyStore.shared.topics) != JSONEncoder().encode(entries) {
            throw BackupImportError.invalidData("Arztgesprächspunkte nach Import abweichend")
        }
        if let entries = value.medicalVisitObservations,
           try JSONEncoder().encode(MedicalVisitObservationStore.shared.entries) != JSONEncoder().encode(entries) {
            throw BackupImportError.invalidData("Arzt-Beobachtungen nach Import abweichend")
        }
        if let entries = value.calendarEntries,
           try JSONEncoder().encode(CalendarStore.shared.entries) != JSONEncoder().encode(entries) {
            throw BackupImportError.invalidData("Termine nach Import abweichend")
        }
        if let chats = value.aiChats {
            let actual = try currentAIChats()
            for (expected, found) in [(chats.groq, actual.groq), (chats.gemini, actual.gemini),
                                      (chats.lokal, actual.lokal), (chats.legacyLokal, actual.legacyLokal)] {
                if let expected {
                    guard let found, try JSONEncoder().encode(expected) == JSONEncoder().encode(found) else {
                        throw BackupImportError.invalidData("KI-Chat nach Import abweichend")
                    }
                }
            }
        }
        if let provider = value.aiProvider, try currentAIProvider() != provider {
            throw BackupImportError.invalidData("KI-Anbieter nach Import abweichend")
        }
        if let prefs = value.displayPreferences,
           try JSONEncoder().encode(currentDisplayPreferences()) != JSONEncoder().encode(prefs) {
            throw BackupImportError.invalidData("Anzeigeeinstellungen nach Import abweichend")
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
        // Vorab sämtliche vorhandenen Bereiche kodieren, bevor etwas geschrieben wird.
        _ = try JSONEncoder().encode(value)
        let previousData = try exportBackup()
        let previous = try validatedSnapshot(previousData)
        try saveSafetyCopy()
        do {
            try applySnapshot(value)
            try verifySnapshot(value)
        } catch {
            // Best effort: UserDefaults und andere Stores bilden keine atomare Transaktion.
            do {
                try applySnapshot(previous)
                try verifySnapshot(previous)
            } catch {
                throw BackupImportError.invalidData("Import und Rücksetzung fehlgeschlagen. Bitte interne Rückfallkopie sichern und keine weiteren Importe ausführen")
            }
            backupRestoreRevision += 1
            throw BackupImportError.invalidData("Import fehlgeschlagen; der vorherige Datenstand wurde überprüft wiederhergestellt")
        }
        backupRestoreRevision += 1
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
