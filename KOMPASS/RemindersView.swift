import SwiftUI
import UserNotifications

// R-01: Maximal drei reguläre Erinnerungen je Eintrag plus eine freiwillige
// Nach-Erinnerung. Die bisherigen Notification-IDs bleiben für die erste
// Erinnerung unverändert; Medikamenten- und Timer-IDs werden nie angerührt.
enum KOMPASSReminders {
    static func appointmentID(_ id: UUID) -> String { "kompass.appointment.\(id.uuidString)" }
    static func taskID(_ id: UUID) -> String { "kompass.task.\(id.uuidString)" }
    static func routineID(_ id: UUID) -> String { "kompass.routine.\(id.uuidString)" }

    private static func ids(for base: String) -> [String] {
        [base, base + ".extra.1", base + ".extra.2", base + ".snooze"]
    }
    static func cancelAppointment(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids(for: appointmentID(id)))
    }
    static func cancelTask(_ id: UUID) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids(for: taskID(id)) + ids(for: routineID(id)))
    }

    static func permissionStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
    private static func authorized() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional || settings.authorizationStatus == .ephemeral { return true }
        if settings.authorizationStatus == .denied { return false }
        return (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) == true
    }

    private static func add(_ identifier: String, title: String, body: String, at date: Date) async {
        guard date > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        // 2.3: Aufgaben bekommen Knoepfe (Erledigt, In 1 Std., Heute nicht).
        if KTaskNotificationAction.isTaskRequest(identifier) { content.categoryIdentifier = KTaskNotificationAction.category }
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }
    static func syncAppointment(_ item: KAppointment) async {
        let base = appointmentID(item.id)
        cancelAppointment(item.id)
        if item.isAnnualBirthday {
            guard item.birthdayNotificationEnabled, await authorized() else { return }
            let parts = Calendar.current.dateComponents([.month, .day], from: item.start)
            guard let month = parts.month, let day = parts.day else { return }
            let content = UNMutableNotificationContent()
            content.title = "KOMPASS · Geburtstag 🎂"
            content.body = "Heute ist ein Geburtstag. Öffne KOMPASS für Details."
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(month: month, day: day, hour: 9, minute: 0), repeats: true)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: base, content: content, trigger: trigger))
            return
        }
        let offsets = Array(Set(([item.reminderMinutesBefore].compactMap { $0 }) + item.additionalReminderMinutesBefore).filter { $0 >= 0 }.sorted(by: >).prefix(3))
        let snooze = item.snoozedReminderAt
        guard !offsets.isEmpty || (snooze != nil && snooze! > Date()) else { return }
        guard await authorized() else { return }
        for (index, offset) in offsets.enumerated() {
            guard let date = Calendar.current.date(byAdding: .minute, value: -offset, to: item.start) else { continue }
            let identifier = index == 0 ? base : base + ".extra.\(index)"
            await add(identifier, title: "KOMPASS · Termin", body: "Ein geplanter Termin steht an. Öffne KOMPASS für Details.", at: date)
        }
        if let snooze {
            await add(base + ".snooze", title: "KOMPASS · Nochmal erinnern", body: "Du wolltest noch einmal an einen Termin erinnert werden.", at: snooze)
        }
    }

    static func syncTask(_ item: TaskItem) async {
        cancelTask(item.id)
        guard !item.done else { return }
        let isRoutine = (item.repeatEveryDays ?? 0) > 0
        guard !isRoutine || !item.routinePaused else { return }
        let snooze = item.snoozedReminderAt
        if isRoutine {
            let mainMinute: Int? = item.routineReminderHour.map { $0 * 60 + (item.routineReminderMinute ?? 0) }
            let clocks = Array(Set(([mainMinute].compactMap { $0 }) + item.routineAdditionalReminderMinutes).filter { (0..<1440).contains($0) }.sorted().prefix(3))
            guard !clocks.isEmpty || (snooze != nil && snooze! > Date()) else { return }
            guard await authorized() else { return }
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            var day = calendar.startOfDay(for: item.nextDueDate ?? today)
            if day < today { day = today }
            for (index, minute) in clocks.enumerated() {
                guard var when = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day) else { continue }
                if when <= Date() {
                    guard let interval = item.repeatEveryDays,
                          let nextDay = calendar.date(byAdding: .day, value: interval, to: day),
                          let nextWhen = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: nextDay) else { continue }
                    when = nextWhen
                }
                let base = routineID(item.id)
                let identifier = index == 0 ? base : base + ".extra.\(index)"
                await add(identifier, title: "KOMPASS · Routine", body: "Deine Routine steht an. Öffne KOMPASS, wenn es für dich passt.", at: when)
            }
            if let snooze {
                await add(routineID(item.id) + ".snooze", title: "KOMPASS · Nochmal erinnern", body: "Du wolltest noch einmal an deine Routine erinnert werden.", at: snooze)
            }
        } else {
            let dates = Array(Set(([item.reminderAt].compactMap { $0 }) + item.additionalReminderDates).filter { $0 > Date() }.sorted().prefix(3))
            guard !dates.isEmpty || (snooze != nil && snooze! > Date()) else { return }
            guard await authorized() else { return }
            let base = taskID(item.id)
            for (index, date) in dates.enumerated() {
                let identifier = index == 0 ? base : base + ".extra.\(index)"
                await add(identifier, title: "KOMPASS · Erinnerung", body: "Eine Aufgabe wartet auf dich. Schau in KOMPASS, wenn du bereit bist.", at: date)
            }
            if let snooze {
                await add(base + ".snooze", title: "KOMPASS · Nochmal erinnern", body: "Du wolltest noch einmal an eine Aufgabe erinnert werden.", at: snooze)
            }
        }
    }

    static func syncAllAppointments(_ items: [KAppointment]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { $0.hasPrefix("kompass.appointment.") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for item in items where item.reminderMinutesBefore != nil || !item.additionalReminderMinutesBefore.isEmpty || item.birthdayNotificationEnabled || item.snoozedReminderAt != nil {
            await syncAppointment(item)
        }
    }
    static func syncAllTasks(_ items: [TaskItem]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { $0.hasPrefix("kompass.task.") || $0.hasPrefix("kompass.routine.") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for item in items where item.reminderAt != nil || !item.additionalReminderDates.isEmpty || item.routineReminderHour != nil || !item.routineAdditionalReminderMinutes.isEmpty || item.snoozedReminderAt != nil {
            await syncTask(item)
        }
    }
}

struct TaskReminderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var state: AppState
    let taskID: UUID
    @State private var enabled = false
    @State private var selected = Date().addingTimeInterval(3600)
    @State private var routineTime = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var additionalDates: [Date] = []
    @State private var newDate = Date().addingTimeInterval(7200)
    @State private var additionalRoutineMinutes: [Int] = []
    @State private var newRoutineTime = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var isRoutine = false
    @State private var snoozeOption = -1
    @State private var existingSnoozeAt: Date? = nil
    @State private var permissionMessage = ""

    private var totalRegular: Int { (enabled ? 1 : 0) + (isRoutine ? additionalRoutineMinutes.count : additionalDates.count) }
    private var canAdd: Bool { enabled && totalRegular < 3 }
    private var taskIsDone: Bool { state.tasks.first(where: { $0.id == taskID })?.done ?? true }
    private var newMinute: Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: newRoutineTime)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Reguläre Erinnerungen") {
                    Toggle(isRoutine ? "An diese Routine erinnern" : "An diese Aufgabe erinnern", isOn: $enabled)
                    if enabled {
                        if isRoutine {
                            DatePicker("Haupt-Uhrzeit", selection: $routineTime, displayedComponents: .hourAndMinute)
                            ForEach(additionalRoutineMinutes, id: \.self) { minute in
                                HStack {
                                    Text(String(format: "%02d:%02d Uhr", minute / 60, minute % 60))
                                    Spacer()
                                    Button { additionalRoutineMinutes.removeAll { $0 == minute } } label: { Image(systemName: "minus.circle") }
                                        .accessibilityLabel("Weitere Uhrzeit entfernen")
                                }
                            }
                            if canAdd {
                                DatePicker("Weitere Uhrzeit", selection: $newRoutineTime, displayedComponents: .hourAndMinute)
                                Button("Uhrzeit hinzufügen") {
                                    let main = Calendar.current.dateComponents([.hour, .minute], from: routineTime)
                                    let mainMinute = (main.hour ?? 0) * 60 + (main.minute ?? 0)
                                    if newMinute != mainMinute && !additionalRoutineMinutes.contains(newMinute) {
                                        additionalRoutineMinutes.append(newMinute)
                                        additionalRoutineMinutes.sort()
                                    }
                                }
                            }
                            Text("Die Uhrzeiten gelten für den jeweils nächsten Routinedurchlauf. KOMPASS aktualisiert sie beim Abschließen, Verschieben oder Öffnen.")
                                .font(.footnote).foregroundStyle(.secondary)
                        } else {
                            DatePicker("Haupt-Zeitpunkt", selection: $selected, displayedComponents: [.date, .hourAndMinute])
                            ForEach(additionalDates, id: \.self) { date in
                                HStack {
                                    Text(date.formatted(date: .abbreviated, time: .shortened))
                                    Spacer()
                                    Button { additionalDates.removeAll { $0 == date } } label: { Image(systemName: "minus.circle") }
                                        .accessibilityLabel("Weiteren Zeitpunkt entfernen")
                                }
                            }
                            if canAdd {
                                DatePicker("Weiterer Zeitpunkt", selection: $newDate, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                                Button("Zeitpunkt hinzufügen") {
                                    let calendar = Calendar.current
                                    if newDate > Date() && !calendar.isDate(newDate, equalTo: selected, toGranularity: .minute)
                                        && !additionalDates.contains(where: { calendar.isDate($0, equalTo: newDate, toGranularity: .minute) }) {
                                        additionalDates.append(newDate)
                                        additionalDates.sort()
                                    }
                                }
                            }
                        }
                    }
                    Text("Bis zu drei reguläre Erinnerungen, freiwillig und nur auf deinem iPhone. Vergangene Zeitpunkte werden nicht erneut eingeplant.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if !taskIsDone {
                    Section("Später erinnern") {
                        if let date = existingSnoozeAt, date > Date() {
                            Text("Zusätzlich geplant: \(date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.footnote)
                            Button("Zusätzliche Erinnerung entfernen") { existingSnoozeAt = nil }
                        }
                        Picker("Nochmal erinnern", selection: $snoozeOption) {
                            Text("Nicht ändern").tag(-1)
                            Text("In 15 Minuten").tag(15)
                            Text("In 1 Stunde").tag(60)
                            Text("Morgen um diese Zeit").tag(1440)
                        }
                        Text("Wird beim Speichern zusätzlich eingerichtet. Die bisherigen Erinnerungen bleiben bestehen.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section {
                    Button("Mitteilungsberechtigung prüfen") {
                        Task {
                            let status = await KOMPASSReminders.permissionStatus()
                            switch status {
                            case .authorized, .provisional, .ephemeral: permissionMessage = "Benachrichtigungen sind erlaubt."
                            case .denied: permissionMessage = "Benachrichtigungen sind ausgeschaltet. Aktiviere sie unter iPhone-Einstellungen → Mitteilungen → KOMPASS."
                            case .notDetermined: permissionMessage = "iOS fragt beim ersten Einrichten einer Erinnerung nach Erlaubnis."
                            @unknown default: permissionMessage = "Der Berechtigungsstatus ist unbekannt."
                            }
                        }
                    }
                    if !permissionMessage.isEmpty { Text(permissionMessage).font(.footnote).foregroundStyle(.secondary) }
                } footer: {
                    Text("iOS begrenzt die Zahl gleichzeitig geplanter lokaler Mitteilungen. Bei sehr vielen Erinnerungen können einzelne fehlen.")
                }
            }
            .navigationTitle("Erinnerungen")
            .kompassCanvas()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        guard let index = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
                        var task = state.tasks[index]
                        if isRoutine {
                            let parts = Calendar.current.dateComponents([.hour, .minute], from: routineTime)
                            task.routineReminderHour = enabled ? parts.hour : nil
                            task.routineReminderMinute = enabled ? parts.minute : nil
                            let main = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                            task.routineAdditionalReminderMinutes = enabled ? Array(Set(additionalRoutineMinutes.filter { $0 != main }).sorted().prefix(2)) : []
                        } else {
                            task.reminderAt = enabled ? selected : nil
                            let calendar = Calendar.current
                            task.additionalReminderDates = enabled ? Array(additionalDates.filter { !calendar.isDate($0, equalTo: selected, toGranularity: .minute) }.sorted().prefix(2)) : []
                        }
                        if snoozeOption >= 0 {
                            task.snoozedReminderAt = snoozeOption == 1440
                                ? Calendar.current.date(byAdding: .day, value: 1, to: Date())
                                : Date().addingTimeInterval(TimeInterval(snoozeOption * 60))
                        }
                        else { task.snoozedReminderAt = existingSnoozeAt }
                        state.tasks[index] = task
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard let task = state.tasks.first(where: { $0.id == taskID }) else { return }
                isRoutine = (task.repeatEveryDays ?? 0) > 0
                existingSnoozeAt = task.snoozedReminderAt
                if isRoutine {
                    additionalRoutineMinutes = task.routineAdditionalReminderMinutes
                    if let hour = task.routineReminderHour {
                        enabled = true
                        routineTime = Calendar.current.date(bySettingHour: hour, minute: task.routineReminderMinute ?? 0, second: 0, of: Date()) ?? Date()
                    }
                } else {
                    additionalDates = task.additionalReminderDates
                    if let date = task.reminderAt {
                        enabled = true
                        selected = date
                    }
                }
            }
        }
        .kompassKeyboardDone()
    }
}
