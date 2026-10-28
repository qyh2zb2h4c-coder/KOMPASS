import SwiftUI
import UserNotifications

// Keine Hintergrundserver: alle Erinnerungen werden direkt in iOS eingeplant.
// Eigene Präfixe verhindern Eingriffe in die bestehenden Medikamentenmitteilungen.
enum KOMPASSReminders {
    static func appointmentID(_ id: UUID) -> String { "kompass.appointment.\(id.uuidString)" }
    static func taskID(_ id: UUID) -> String { "kompass.task.\(id.uuidString)" }
    static func routineID(_ id: UUID) -> String { "kompass.routine.\(id.uuidString)" }

    static func cancelAppointment(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [appointmentID(id)])
    }
    static func cancelTask(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [taskID(id)])
    }

    static func permissionStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    private static func authorized() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional { return true }
        if settings.authorizationStatus == .denied { return false }
        return (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) == true
    }

    static func syncAppointment(_ item: KAppointment) async {
        let identifier = appointmentID(item.id)
        cancelAppointment(item.id)
        if item.isAnnualBirthday {
            guard item.birthdayNotificationEnabled, await authorized() else { return }
            let parts = Calendar.current.dateComponents([.month, .day], from: item.start)
            guard let month = parts.month, let day = parts.day else { return }
            let content = UNMutableNotificationContent()
            content.title = "KOMPASS · Geburtstag 🎂"
            content.body = "Heute ist ein Geburtstag. Öffne KOMPASS für Details."
            content.sound = .default
            // A repeating calendar trigger intentionally contains no year.
            let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(month: month, day: day, hour: 9, minute: 0), repeats: true)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
            return
        }
        guard let minutes = item.reminderMinutesBefore,
              let triggerDate = Calendar.current.date(byAdding: .minute, value: -minutes, to: item.start),
              triggerDate > Date(), await authorized() else { return }
        let content = UNMutableNotificationContent()
        content.title = "KOMPASS · Termin"
        content.body = "Ein geplanter Termin steht an. Öffne KOMPASS für Details."
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year,.month,.day,.hour,.minute], from: triggerDate), repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    static func syncTask(_ item: TaskItem) async {
        cancelTask(item.id)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [routineID(item.id)])

        if let days = item.repeatEveryDays, days > 0 {
            guard !item.done, !item.routinePaused,
                  let hour = item.routineReminderHour, (0...23).contains(hour),
                  let minute = item.routineReminderMinute, (0...59).contains(minute),
                  await authorized() else { return }
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            var day = calendar.startOfDay(for: item.nextDueDate ?? today)
            // Bei überfälligen Routinen einmal heute erinnern, sofern die Uhrzeit noch bevorsteht.
            if day < today { day = today }
            guard var when = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) else { return }
            if when <= Date() {
                guard let nextDay = calendar.date(byAdding: .day, value: days, to: day),
                      let nextTime = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: nextDay) else { return }
                when = nextTime
            }
            let content = UNMutableNotificationContent()
            content.title = "KOMPASS · Routine"
            content.body = "Deine Routine steht an. Öffne KOMPASS, wenn es für dich passt."
            content.sound = .default
            let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: when)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: routineID(item.id), content: content, trigger: trigger))
            return
        }
        guard !item.done, let when = item.reminderAt, when > Date(), await authorized() else { return }
        let content = UNMutableNotificationContent()
        content.title = "KOMPASS · Erinnerung"
        content.body = "Eine Aufgabe wartet auf dich. Schau in KOMPASS, wenn du bereit bist."
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year,.month,.day,.hour,.minute], from: when), repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: taskID(item.id), content: content, trigger: trigger))
    }

    static func syncAllAppointments(_ items: [KAppointment]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { $0.hasPrefix("kompass.appointment.") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for item in items where item.reminderMinutesBefore != nil || item.birthdayNotificationEnabled { await syncAppointment(item) }
    }
    static func syncAllTasks(_ items: [TaskItem]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { $0.hasPrefix("kompass.task.") || $0.hasPrefix("kompass.routine.") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for item in items where item.reminderAt != nil || item.routineReminderHour != nil { await syncTask(item) }
    }
}

struct TaskReminderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var state: AppState
    let taskID: UUID
    @State private var enabled = false
    @State private var selected = Date().addingTimeInterval(3600)
    @State private var routineTime = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var isRoutine = false
    @State private var permissionMessage = ""

    var body: some View {
        NavigationStack {
            Form {
                Toggle(isRoutine ? "An diese Routine erinnern" : "An diese Aufgabe erinnern", isOn: $enabled)
                if enabled {
                    if isRoutine {
                        DatePicker("Uhrzeit", selection: $routineTime, displayedComponents: .hourAndMinute)
                        Text("KOMPASS plant die nächste fällige Routine ein. Beim Abschließen, Verschieben, Überspringen oder Öffnen der App wird sie aktualisiert.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        DatePicker("Zeitpunkt", selection: $selected, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    }
                }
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
                Text("Erinnerungen sind freiwillig und bleiben auf deinem iPhone. Aktiviere Mitteilungen für KOMPASS in den iOS-Einstellungen.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Aufgaben-Erinnerung")
        .kompassCanvas()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        guard let index = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
                        if isRoutine {
                            let parts = Calendar.current.dateComponents([.hour, .minute], from: routineTime)
                            state.tasks[index].routineReminderHour = enabled ? parts.hour : nil
                            state.tasks[index].routineReminderMinute = enabled ? parts.minute : nil
                        } else {
                            state.tasks[index].reminderAt = enabled ? selected : nil
                        }
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let task = state.tasks.first(where: { $0.id == taskID }) {
                    isRoutine = (task.repeatEveryDays ?? 0) > 0
                    if isRoutine, let hour = task.routineReminderHour {
                        enabled = true
                        routineTime = Calendar.current.date(bySettingHour: hour, minute: task.routineReminderMinute ?? 0, second: 0, of: Date()) ?? Date()
                    } else if let date = task.reminderAt {
                        enabled = true; selected = max(date, Date().addingTimeInterval(60))
                    }
                }
            }
        }
        .kompassKeyboardDone()
    }
}
