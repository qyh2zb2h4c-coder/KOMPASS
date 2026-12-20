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

// K-05: Für jeden neuen Routinezyklus ausschließlich Laufzeitzustand
// zurücksetzen. UUIDs, Schrittfolge, Einwirkzeit und waitsForStepID behalten.
enum KRoutineCycleReset {
    static func stepsForNextCycle(_ steps: [CoachStep]) -> [CoachStep] {
        steps.map { original in
            var step = original
            step.done = false
            step.waitStartedAt = nil
            step.manuallyReleased = false
            return step
        }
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
    // F-02: Nur Anzeige-Puffer, kein Aufschub von Fälligkeit oder Erinnerungen.
    var routineBufferDays: Int = 0
    var reminderAt: Date? = nil
    var routineReminderHour: Int? = nil
    var routineReminderMinute: Int? = nil
    // R-01: Zusätzliche Erinnerungen und ein einzelnes "Später erinnern".
    // Bestandsfelder bleiben erhalten; fehlende Felder alter Backups -> leer.
    var additionalReminderDates: [Date] = []
    var routineAdditionalReminderMinutes: [Int] = []
    var snoozedReminderAt: Date? = nil
    // 4.1 Fusion mit Tagwerk: nur freiwillige Felder. Alte Daten und Sicherungen bleiben lesbar.
    /// Vom Planer oder dir gewählter Tag. Getrennt von nextDueDate: verschiebt nie die Fälligkeit einer Routine.
    var plannedDay: Date? = nil
    /// Feste Uhrzeit an diesem Tag (Minute des Tages)
    var plannedMinute: Int? = nil
    /// Vom Planer vorgeschlagene Startzeit (Minute des Tages)
    var plannedSlot: Int? = nil
    /// Begleitung beim Machen (TWCompanion.rawValue)
    var companion: String? = nil
    /// Halte einer Besorgung oder eines Ausflugs, in dieser Reihenfolge
    var tripStops: [TWTripStop]? = nil
    /// Kind kommt mit
    var withKid: Bool? = nil
    var kidRide: TWKidRide? = nil
    /// Abgehakt in „Habe ich alles?“
    var packed: [String]? = nil
    /// Startet, sobald das Kind aufwacht (Napper)
    var afterNap: Bool? = nil
    /// Art aus Tagwerk: "besorgung" oder "termin"
    var kindHint: String? = nil
    /// Routine an festen Wochentagen (1 = So … 7 = Sa). repeatEveryDays bleibt dann 7 als Merker.
    var routineWeekdays: [Int]? = nil

    var isTrip: Bool { !(tripStops ?? []).isEmpty }

    /// Nächste Fälligkeit einer Routine nach dem Tag `day`: an Wochentagen oder alle X Tage.
    func nextRoutineDate(after day: Date) -> Date? {
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        if let days = routineWeekdays, !days.isEmpty {
            return TWTime.next(weekdays: days, after: start, cal: cal)
        }
        guard let interval = repeatEveryDays, interval > 0 else { return nil }
        return cal.date(byAdding: .day, value: interval, to: start)
    }

    var isAvailable: Bool {
        !done && !routinePaused && (nextDueDate.map { $0 <= Date() } ?? true)
    }

    enum CodingKeys: String, CodingKey { case id, title, done, created, firstStep, ifCue, steps, repeatEveryDays, nextDueDate, lastCompletedDate, completedCycles, routinePaused, routineBufferDays, reminderAt, routineReminderHour, routineReminderMinute, additionalReminderDates, routineAdditionalReminderMinutes, snoozedReminderAt
        case plannedDay, plannedMinute, plannedSlot, companion, tripStops, withKid, kidRide, packed, afterNap, kindHint, routineWeekdays }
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
        routineBufferDays = try c.decodeIfPresent(Int.self, forKey: .routineBufferDays) ?? 0
        reminderAt = try c.decodeIfPresent(Date.self, forKey: .reminderAt)
        routineReminderHour = try c.decodeIfPresent(Int.self, forKey: .routineReminderHour)
        routineReminderMinute = try c.decodeIfPresent(Int.self, forKey: .routineReminderMinute)
        additionalReminderDates = try c.decodeIfPresent([Date].self, forKey: .additionalReminderDates) ?? []
        routineAdditionalReminderMinutes = try c.decodeIfPresent([Int].self, forKey: .routineAdditionalReminderMinutes) ?? []
        snoozedReminderAt = try c.decodeIfPresent(Date.self, forKey: .snoozedReminderAt)
        plannedDay = try c.decodeIfPresent(Date.self, forKey: .plannedDay)
        plannedMinute = try c.decodeIfPresent(Int.self, forKey: .plannedMinute)
        plannedSlot = try c.decodeIfPresent(Int.self, forKey: .plannedSlot)
        companion = try c.decodeIfPresent(String.self, forKey: .companion)
        tripStops = try? c.decodeIfPresent([TWTripStop].self, forKey: .tripStops)
        withKid = try c.decodeIfPresent(Bool.self, forKey: .withKid)
        kidRide = try? c.decodeIfPresent(TWKidRide.self, forKey: .kidRide)
        packed = try c.decodeIfPresent([String].self, forKey: .packed)
        afterNap = try c.decodeIfPresent(Bool.self, forKey: .afterNap)
        kindHint = try c.decodeIfPresent(String.self, forKey: .kindHint)
        routineWeekdays = try c.decodeIfPresent([Int].self, forKey: .routineWeekdays)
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
    var dailyDoseLabel: String = NVariante.freunde ? "" : "Elvanse"
    var reminderHour: Int = 8
    var reminderMinute: Int = 0
    var stock: Int = 30
    var refillThreshold: Int = 7
    var reminderEnabled: Bool = false
    var lastTakenDay: String = ""
    // R-01 Medikation: Zusätzliche tägliche Uhrzeiten, max. zwei neben der Hauptzeit.
    // Die alte Einzel-Erinnerung und alle bestehenden Speicher-Keys bleiben erhalten.
    var additionalMedicationReminderMinutes: [Int] = []
    var medicationSnoozedReminderAt: Date? = nil

    init() {}
    enum CodingKeys: String, CodingKey {
        case theme, dailyDoseLabel, reminderHour, reminderMinute, stock, refillThreshold,
             reminderEnabled, lastTakenDay, additionalMedicationReminderMinutes, medicationSnoozedReminderAt
    }
    // Auch alte lokale Snapshots und A1/A2-Backups ohne R-01-Felder einlesen.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(String.self, forKey: .theme) ?? "Mitternacht"
        dailyDoseLabel = try c.decodeIfPresent(String.self, forKey: .dailyDoseLabel) ?? (NVariante.freunde ? "" : "Elvanse")
        reminderHour = try c.decodeIfPresent(Int.self, forKey: .reminderHour) ?? 8
        reminderMinute = try c.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? 0
        stock = try c.decodeIfPresent(Int.self, forKey: .stock) ?? 30
        refillThreshold = try c.decodeIfPresent(Int.self, forKey: .refillThreshold) ?? 7
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? false
        lastTakenDay = try c.decodeIfPresent(String.self, forKey: .lastTakenDay) ?? ""
        additionalMedicationReminderMinutes = try c.decodeIfPresent([Int].self, forKey: .additionalMedicationReminderMinutes) ?? []
        medicationSnoozedReminderAt = try c.decodeIfPresent(Date.self, forKey: .medicationSnoozedReminderAt)
    }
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

    // K-04C: Separate, optional gespeicherte A2-Erweiterungen.
    // Fehlende Felder in älteren A1/A2-Sicherungen ändern bestehende lokale Werte nicht.
    struct BackupApplianceMinutes: Codable {
        var washer: Int
        var dishwasher: Int
        var dryer: Int
    }

    struct BackupVisualPreferences: Codable {
        var motion: String           // wow | lebendig | ruhig
        var appearance: String       // automatic | light | dark
        var favorites: String        // lokale historische Favoriten-IDs erhalten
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
        var applianceMinutes: BackupApplianceMinutes? = nil
        var visualPreferences: BackupVisualPreferences? = nil
        // Reine Export-Information, niemals als laufende Timer/Notifications importieren.
        var activeTimersAtExport: [KTimerRecord]? = nil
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
            task.snoozedReminderAt = nil // Nach-Erinnerung nicht in den nächsten Zyklus übernehmen.
            task.lastCompletedDate = now
            task.completedCycles += 1
            // Wiederholung ab dem Tag der Erledigung. Kein Nachholen verpasster Durchgänge.
            task.nextDueDate = task.nextRoutineDate(after: now) ?? Calendar.current.date(byAdding: .day, value: interval, to: Calendar.current.startOfDay(for: now))
            task.plannedDay = nil
            task.plannedSlot = nil
            // Ein neuer Routinedurchlauf darf keine Timer/Freigaben vom alten
            // Durchlauf erben; Schritttexte und Einwirkdauern bleiben unverändert.
            task.steps.forEach { KTimerStore.stop(id: "step." + $0.id.uuidString) }
            task.steps = KRoutineCycleReset.stepsForNextCycle(task.steps)
            tasks[index] = task
        } else {
            let wasDone = task.done
            if !wasDone {
                // Kein verwaister Timer nach Abschluss einer einmaligen Aufgabe.
                task.steps.forEach { KTimerStore.stop(id: "step." + $0.id.uuidString) }
            }
            task.done.toggle()
            // Only actual completions count towards the 'Heute geschafft' badge.
            task.lastCompletedDate = wasDone ? nil : Date()
            if !wasDone { task.snoozedReminderAt = nil }
            // Ein einziger Schreibvorgang vermeidet Zwischen-Synchronisierungen.
            tasks[index] = task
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
        var task = tasks[index]
        task.nextDueDate = Calendar.current.startOfDay(for: date)
        task.snoozedReminderAt = nil
        tasks[index] = task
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
        task.nextDueDate = task.nextRoutineDate(after: today) ?? Calendar.current.date(byAdding: .day, value: days, to: today)
        task.plannedDay = nil
        task.plannedSlot = nil
        task.snoozedReminderAt = nil
        task.steps.forEach { KTimerStore.stop(id: "step." + $0.id.uuidString) }
        task.steps = KRoutineCycleReset.stepsForNextCycle(task.steps)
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
        let applianceMinutesPresent: Bool
        let visualPreferencesPresent: Bool
        let timerInventoryCount: Int?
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

    // Geräteeinstellungen werden als effektive Werte erfasst; fehlende lokale
    // Standardwerte entsprechen damit den im Timer-UI angezeigten Werkseinstellungen.
    private func currentApplianceMinutes() throws -> BackupApplianceMinutes {
        let value = BackupApplianceMinutes(
            washer: KTimerStore.defaultMinutes("Waschmaschine"),
            dishwasher: KTimerStore.defaultMinutes("Spülmaschine"),
            dryer: KTimerStore.defaultMinutes("Trockner")
        )
        try validateApplianceMinutes(value)
        return value
    }

    private func validateApplianceMinutes(_ value: BackupApplianceMinutes) throws {
        guard (1...1440).contains(value.washer),
              (1...1440).contains(value.dishwasher),
              (1...1440).contains(value.dryer) else {
            throw BackupImportError.invalidData("Ungültige Haushaltsgeräte-Laufzeit (erlaubt: 1–1440 Minuten)")
        }
    }

    private func currentVisualPreferences() throws -> BackupVisualPreferences {
        let value = try BackupVisualPreferences(
            motion: savedString(KR1Motion.key, default: "lebendig"),
            appearance: savedString("kompass.k2.appearance.v1", default: "automatic"),
            favorites: savedString("kompass.k2.favorites.v1", default: "thoughts,household,wellbeing")
        )
        try validateVisualPreferences(value)
        return value
    }

    private func validateVisualPreferences(_ value: BackupVisualPreferences) throws {
        guard ["wow", "lebendig", "ruhig"].contains(value.motion),
              ["automatic", "light", "dark"].contains(value.appearance) else {
            throw BackupImportError.invalidData("Unbekannter Bewegungsmodus oder Hell-/Dunkelmodus")
        }
        // Historische Favoriten wie "ai" unverändert bewahren, nicht migrieren.
        let permitted = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789_- ,")
        guard value.favorites.count <= 1024,
              value.favorites.unicodeScalars.allSatisfy({ permitted.contains($0) }) else {
            throw BackupImportError.invalidData("Ungültige Favoriten-Einstellung")
        }
    }

    // Timer werden nur als Information im JSON protokolliert, nicht wieder gestartet.
    // Ein unlesbarer lokaler Timerstore darf nicht still als "keine Timer" gelten.
    private func currentTimerInventory() throws -> [KTimerRecord] {
        let key = "kompass.b5.timers.v1"
        guard let raw = UserDefaults.standard.object(forKey: key) else { return [] }
        guard let data = raw as? Data,
              let values = try? JSONDecoder().decode([KTimerRecord].self, from: data) else {
            throw BackupImportError.invalidData("Der lokale B5-Timerspeicher ist nicht lesbar")
        }
        try validateTimerInventory(values)
        return values.filter { $0.endsAt > Date() }
    }

    private func validateTimerInventory(_ timers: [KTimerRecord]) throws {
        guard timers.count <= 500,
              Set(timers.map(\.id)).count == timers.count,
              timers.allSatisfy({ !$0.id.isEmpty && $0.id.count <= 256 &&
                                  $0.title.count <= 512 &&
                                  (1...1440).contains($0.minutes) }) else {
            throw BackupImportError.invalidData("Ungültige oder doppelte B5-Timereinträge")
        }
    }

    private func applyBackupExtras(_ value: Snapshot) {
        if let minutes = value.applianceMinutes {
            KTimerStore.setDefault(minutes.washer, for: "Waschmaschine")
            KTimerStore.setDefault(minutes.dishwasher, for: "Spülmaschine")
            KTimerStore.setDefault(minutes.dryer, for: "Trockner")
        }
        if let visual = value.visualPreferences {
            UserDefaults.standard.set(visual.motion, forKey: KR1Motion.key)
            UserDefaults.standard.set(visual.appearance, forKey: "kompass.k2.appearance.v1")
            UserDefaults.standard.set(visual.favorites, forKey: "kompass.k2.favorites.v1")
        }
        // Der Design-Mirror ist ein rein abgeleiteter Wert, kein eigener Nutzerwunsch.
        // Er wird von der vorhandenen Theme-Einstellung abgeleitet.
        UserDefaults.standard.set(KDesignWorld.resolve(settings.theme).id,
                                  forKey: KDesignPalette.mirrorKey)
        // activeTimersAtExport wird absichtlich NICHT geschrieben oder gestartet.
        // Ebenso werden keine alten iOS-Timer-Benachrichtigungen neu angelegt.
    }

    // Keine schreibenden Aktionen: Die Diagnose zeigt nur Referenzen, deren
    // Ziel nach einem Import fehlen WÜRDE. Fehlt ein optionaler Backupbereich,
    // bleibt sein derzeitiger lokaler Bestand erhalten und dient als Zielmenge.
    private func referenceWarnings(_ value: Snapshot) -> [String] {
        let taskIDs = Set(value.tasks.map(\.id))
        let thoughtIDs = Set((value.thoughts ?? ThoughtsStore.shared.entries).map(\.id))
        let calendarIDs = Set((value.calendarEntries ?? CalendarStore.shared.entries).map(\.id))
        // Fachrichtungen und Legacy-Themen werden im bestehenden Import nur
        // gemeinsam ersetzt. Fehlt eines, bleiben beide alten Stores bestehen.
        let restoresMedicalCatalog = value.medicalSpecialties != nil && value.medicalTopics != nil
        let specialties = restoresMedicalCatalog ? (value.medicalSpecialties ?? []) : MedicalSpecialtyStore.shared.specialties
        let topics = restoresMedicalCatalog ? (value.medicalTopics ?? []) : MedicalSpecialtyStore.shared.topics
        let specialtyIDs = Set(specialties.map(\.id))
        let thoughts = value.thoughts ?? ThoughtsStore.shared.entries
        let appointments = value.appointments ?? AppointmentHistory.shared.records
        let calendar = value.calendarEntries ?? CalendarStore.shared.entries
        let observations = value.medicalVisitObservations ?? MedicalVisitObservationStore.shared.entries

        var counts: [String: Int] = [:]
        func missing(_ name: String, _ id: UUID?, in existing: Set<UUID>) {
            if let id, !existing.contains(id) { counts[name, default: 0] += 1 }
        }
        for entry in value.journal {
            missing("Journal → Kalendertermin", entry.linkedAppointmentID, in: calendarIDs)
        }
        for item in calendar {
            for id in item.taskIDs { missing("Kalender → Aufgabe", id, in: taskIDs) }
            for id in item.thoughtIDs { missing("Kalender → Gedanke", id, in: thoughtIDs) }
        }
        for thought in thoughts {
            missing("Gedanke → Aufgabe", thought.linkedTaskID, in: taskIDs)
            missing("Gedanke → Fachrichtung", thought.specialtyID, in: specialtyIDs)
            missing("Arztpunkt → Kalendertermin", thought.medicalAppointmentID, in: calendarIDs)
        }
        for visit in appointments {
            missing("Arztgespräch → Fachrichtung", visit.specialtyID, in: specialtyIDs)
            missing("Arztgespräch → Kalendertermin", visit.calendarAppointmentID, in: calendarIDs)
            for id in visit.pointIDs { missing("Arztgespräch → Gesprächspunkt", id, in: thoughtIDs) }
        }
        for observation in observations {
            missing("Arztbeobachtung → Kalendertermin", observation.appointmentID, in: calendarIDs)
            missing("Arztbeobachtung → Gesprächspunkt", observation.topicID, in: thoughtIDs)
        }
        for topic in topics { missing("Thema → Fachrichtung", topic.specialtyID, in: specialtyIDs) }
        for task in value.tasks {
            let stepIDs = Set(task.steps.map(\.id))
            for step in task.steps { missing("Routine → abhängiger Schritt", step.waitsForStepID, in: stepIDs) }
        }
        if let focus = value.displayPreferences {
            for part in focus.focusIDs.split(separator: ",", omittingEmptySubsequences: true) {
                missing("Fokus → Aufgabe", UUID(uuidString: String(part)), in: taskIDs)
            }
        }
        return counts.keys.sorted().compactMap { name in
            guard let count = counts[name], count > 0 else { return nil }
            return "Verknüpfungswarnung: \(count) Referenz(en) \(name) haben im resultierenden Datenstand kein Ziel. Bestehende IDs bleiben unverändert; bitte nach einem Import prüfen."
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
            displayPreferences: currentDisplayPreferences(),
            applianceMinutes: currentApplianceMinutes(),
            visualPreferences: currentVisualPreferences(),
            activeTimersAtExport: currentTimerInventory()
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
        // Optionale K-04C-Felder niemals bei ungültigen Typen still ignorieren.
        for field in ["applianceMinutes", "visualPreferences", "activeTimersAtExport"] {
            if let raw = root[field], raw is NSNull {
                throw BackupImportError.invalidData("Ungültiger Nullwert in \(field)")
            }
        }
        let value = try JSONDecoder().decode(Snapshot.self, from: data)
        if let provider = value.aiProvider, !["Groq", "Gemini", "Lokal"].contains(provider) {
            throw BackupImportError.invalidData("Unbekannter KI-Anbieter im Backup")
        }
        if let preferences = value.displayPreferences { try validatePreferences(preferences) }
        if let minutes = value.applianceMinutes { try validateApplianceMinutes(minutes) }
        if let visual = value.visualPreferences { try validateVisualPreferences(visual) }
        if let timers = value.activeTimersAtExport { try validateTimerInventory(timers) }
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
              value.settings.refillThreshold >= 0,
              value.settings.additionalMedicationReminderMinutes.count <= 2,
              value.settings.additionalMedicationReminderMinutes.allSatisfy({ (0..<1440).contains($0) }),
              Set(value.settings.additionalMedicationReminderMinutes).count == value.settings.additionalMedicationReminderMinutes.count,
              !value.settings.additionalMedicationReminderMinutes.contains(value.settings.reminderHour * 60 + value.settings.reminderMinute) else {
            throw BackupImportError.invalidData("Medikationseinstellungen außerhalb des gültigen Bereichs")
        }
        for task in value.tasks {
            if let days = task.repeatEveryDays, days <= 0 {
                throw BackupImportError.invalidData("Ungültige Wiederholung in einer Aufgabe")
            }
            if !KRoutineBufferPolicy.allowedDays.contains(task.routineBufferDays) {
                throw BackupImportError.invalidData("Ungültiger Routinepuffer")
            }
            if let hour = task.routineReminderHour, !(0...23).contains(hour) {
                throw BackupImportError.invalidData("Ungültige Stundenangabe in einer Routine")
            }
            if let minute = task.routineReminderMinute, !(0...59).contains(minute) {
                throw BackupImportError.invalidData("Ungültige Minutenangabe in einer Routine")
            }
            if task.routineAdditionalReminderMinutes.contains(where: { !(0..<1440).contains($0) }) {
                throw BackupImportError.invalidData("Ungültige zusätzliche Routine-Uhrzeit")
            }
            if task.completedCycles < 0 {
                throw BackupImportError.invalidData("Negative Wiederholungsstatistik")
            }
            try unique(task.steps, name: "Aufgabenschritte")
        }
        for appointment in value.calendarEntries ?? [] {
            if appointment.additionalReminderMinutesBefore.contains(where: { $0 < 0 }) {
                throw BackupImportError.invalidData("Ungültiger zusätzlicher Erinnerungsvorlauf")
            }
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
                         value.aiProvider != nil || value.displayPreferences != nil ||
                         value.applianceMinutes != nil || value.visualPreferences != nil ||
                         value.activeTimersAtExport != nil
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
        if value.applianceMinutes == nil || value.visualPreferences == nil {
            warnings.append("Älteres Backup: Fehlende K-04C-Laufzeiten oder Darstellungswerte bleiben auf diesem iPhone unverändert.")
        }
        if let count = value.activeTimersAtExport?.count, count > 0 {
            warnings.append("\(count) beim Export aktive B5-Timer stehen nur zur Information in der Datei. Sie werden NICHT neu gestartet; iOS-Timerbenachrichtigungen werden nicht wiederhergestellt.")
        } else {
            warnings.append("Laufende B5-Timer und ihre iOS-Benachrichtigungen werden aus Backups grundsätzlich nicht neu gestartet.")
        }
        warnings.append(contentsOf: referenceWarnings(value))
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
            applianceMinutesPresent: value.applianceMinutes != nil,
            visualPreferencesPresent: value.visualPreferences != nil,
            timerInventoryCount: value.activeTimersAtExport?.count,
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
        applyBackupExtras(value)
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
        if let expected = value.applianceMinutes,
           try JSONEncoder().encode(currentApplianceMinutes()) != JSONEncoder().encode(expected) {
            throw BackupImportError.invalidData("Haushaltstimer-Laufzeiten nach Import abweichend")
        }
        if let expected = value.visualPreferences,
           try JSONEncoder().encode(currentVisualPreferences()) != JSONEncoder().encode(expected) {
            throw BackupImportError.invalidData("Darstellungswerte nach Import abweichend")
        }
        // Kein Vergleich laufender Timer: sie werden nicht importiert.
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
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: key)
            KWidgetBridge.publish(tasks: tasks, settings: settings, appointments: CalendarStore.shared.entries)
        }
    }
    var takenToday: Bool { settings.lastTakenDay == Self.dayString(Date()) }
    static func dayString(_ date: Date) -> String {
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"; return formatter.string(from: date)
    }
    // K-06: Einnahme + Vorratsabzug werden als EIN gemeinsamer Settings-Stand
    // veröffentlicht und gespeichert. Keine automatische Einnahme und kein
    // Abzug bei 0 Bestand oder bereits bestätigtem Tag.
    @discardableResult
    func markTaken() -> Bool {
        guard !takenToday, settings.stock > 0 else { return false }
        var updated = settings
        updated.stock -= 1
        updated.lastTakenDay = Self.dayString(Date())
        // Nur eine heute fällige Nach-Erinnerung entfernen; eine bewusst für
        // morgen geplante Erinnerung bleibt erhalten. Tägliche Regel-Erinnerungen
        // laufen zuverlässig weiter und buchen nie selbst eine Einnahme.
        if let snooze = updated.medicationSnoozedReminderAt,
           Calendar.current.isDateInToday(snooze) {
            updated.medicationSnoozedReminderAt = nil
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["kompass.elvanse.snooze"])
        }
        settings = updated
        return true
    }
    @discardableResult
    func undoTaken() -> Bool {
        guard takenToday else { return false }
        var updated = settings
        updated.stock += 1
        updated.lastTakenDay = ""
        settings = updated
        return true
    }
    private var medicationNotificationIDs: [String] {
        ["kompass.elvanse", "kompass.elvanse.extra.1", "kompass.elvanse.extra.2", "kompass.elvanse.snooze"]
    }
    // W-02: Nur einmal nach Upgrade die bereits geplanten wiederkehrenden
    // Medikamentenmitteilungen mit der neuen Aktion ausstatten. Nach einem
    // erfolgreichen normalen Planen ist kein weiterer Refresh erforderlich.
    private static let medicationQuickSnoozeUpgradeKey = "kompass.medication.notification.quickSnooze.v1"
    private var medicationQuickSnoozeRefreshRunning = false

    func ensureMedicationQuickSnoozeAction() {
        guard settings.reminderEnabled,
              !UserDefaults.standard.bool(forKey: Self.medicationQuickSnoozeUpgradeKey),
              !medicationQuickSnoozeRefreshRunning else { return }
        medicationQuickSnoozeRefreshRunning = true
        Task { @MainActor in
            defer { medicationQuickSnoozeRefreshRunning = false }
            let center = UNUserNotificationCenter.current()
            // Bestehende Benachrichtigungen gezielt mit der Kategorie ersetzen:
            // gleicher Identifier und unveraenderter Trigger. Dadurch keine
            // ungefragte Loeschung aller taeglichen Medikations-Erinnerungen.
            let pending = await center.pendingNotificationRequests()
                .filter { KMedicationQuickSnoozePolicy.isMedicationRequest($0.identifier) }
            guard settings.reminderEnabled else { return }
            if pending.isEmpty {
                // Reminder sind eingeschaltet, aber iOS hat aktuell keinen
                // passenden Request: die vorhandene Planungsfunktion nutzen.
                _ = await scheduleReminder()
                return
            }
            for old in pending {
                guard settings.reminderEnabled,
                      let trigger = old.trigger,
                      let content = old.content.mutableCopy() as? UNMutableNotificationContent else { return }
                content.categoryIdentifier = KMedicationNotificationAction.categoryIdentifier
                do {
                    try await center.add(UNNotificationRequest(identifier: old.identifier,
                                                               content: content,
                                                               trigger: trigger))
                } catch { return }
            }
            UserDefaults.standard.set(true, forKey: Self.medicationQuickSnoozeUpgradeKey)
        }
    }

    func scheduleReminder() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let allowed = try? await center.requestAuthorization(options: [.alert, .badge, .sound])
        guard allowed == true else { return false }
        let mainMinute = settings.reminderHour * 60 + settings.reminderMinute
        let extras = Array(Set(settings.additionalMedicationReminderMinutes.filter { (0..<1440).contains($0) && $0 != mainMinute }).sorted().prefix(2))
        let times = [mainMinute] + extras
        // Bestehende Haupt-ID bleibt kompass.elvanse; andere Erinnerungsarten
        // (inkl. kompass.refill, Tasks, Termine und Timer) werden nicht entfernt.
        center.removePendingNotificationRequests(withIdentifiers: medicationNotificationIDs)
        for (index, minute) in times.enumerated() {
            var time = DateComponents()
            time.hour = minute / 60
            time.minute = minute % 60
            let content = UNMutableNotificationContent()
            content.title = "Anchor · Medikamentenerinnerung"
            content.body = "Falls noch nicht eingenommen: Denk an \(settings.dailyDoseLabel). Bitte nur wie ärztlich verordnet einnehmen."
            content.sound = .default
            content.categoryIdentifier = KMedicationNotificationAction.categoryIdentifier
            let id = index == 0 ? "kompass.elvanse" : "kompass.elvanse.extra.\(index)"
            let request = UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true))
            do { try await center.add(request) }
            catch { return false }
        }
        if let snooze = settings.medicationSnoozedReminderAt, snooze > Date(),
           !(takenToday && Calendar.current.isDateInToday(snooze)) {
            let content = UNMutableNotificationContent()
            content.title = "Anchor · Nochmal an Medikation denken"
            content.body = "Falls noch nicht eingenommen: Denk an \(settings.dailyDoseLabel). Nur wie ärztlich verordnet einnehmen."
            content.sound = .default
            content.categoryIdentifier = KMedicationNotificationAction.categoryIdentifier
            // Auch Sekunden erhalten: Bei "in 15 Minuten" nicht fast eine
            // Minute zu frueh ausloesen, wenn das System erneut einplant.
            let when = KMedicationQuickSnoozePolicy.notificationComponents(for: snooze)
            do { try await center.add(UNNotificationRequest(identifier: "kompass.elvanse.snooze", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))) }
            catch { return false }
        }
        if !settings.reminderEnabled { settings.reminderEnabled = true }
        UserDefaults.standard.set(true, forKey: Self.medicationQuickSnoozeUpgradeKey)
        return true
    }

    func scheduleMedicationSnooze(afterMinutes minutes: Int) async -> Bool {
        guard settings.reminderEnabled, [15, 60, 1440].contains(minutes),
              !(takenToday && minutes != 1440) else { return false }
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) == true else { return false }
        guard let when = KMedicationQuickSnoozePolicy.reminderDate(afterMinutes: minutes) else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Anchor · Nochmal an Medikation denken"
        content.body = "Falls noch nicht eingenommen: Denk an \(settings.dailyDoseLabel). Nur wie ärztlich verordnet einnehmen."
        content.sound = .default
        content.categoryIdentifier = KMedicationNotificationAction.categoryIdentifier
        let parts = KMedicationQuickSnoozePolicy.notificationComponents(for: when)
        do {
            try await center.add(UNNotificationRequest(identifier: "kompass.elvanse.snooze", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            settings.medicationSnoozedReminderAt = when
            return true
        } catch { return false }
    }

    func clearMedicationSnooze() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["kompass.elvanse.snooze"])
        settings.medicationSnoozedReminderAt = nil
    }

    func disableReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: medicationNotificationIDs)
        var updated = settings
        updated.reminderEnabled = false
        updated.medicationSnoozedReminderAt = nil
        settings = updated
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
