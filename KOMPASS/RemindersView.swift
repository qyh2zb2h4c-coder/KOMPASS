import SwiftUI
import UserNotifications

// Keine Hintergrundserver: alle Erinnerungen werden direkt in iOS eingeplant.
// Eigene Präfixe verhindern Eingriffe in die bestehenden Medikamentenmitteilungen.
enum KOMPASSReminders {
    static func appointmentID(_ id: UUID) -> String { "kompass.appointment.\(id.uuidString)" }
    static func taskID(_ id: UUID) -> String { "kompass.task.\(id.uuidString)" }

    static func cancelAppointment(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [appointmentID(id)])
    }
    static func cancelTask(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [taskID(id)])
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
        let identifier = taskID(item.id)
        cancelTask(item.id)
        guard !item.done, item.repeatEveryDays == nil,
              let when = item.reminderAt, when > Date(), await authorized() else { return }
        let content = UNMutableNotificationContent()
        content.title = "KOMPASS · Erinnerung"
        content.body = "Eine Aufgabe wartet auf dich. Schau in KOMPASS, wenn du bereit bist."
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year,.month,.day,.hour,.minute], from: when), repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    static func syncAllAppointments(_ items: [KAppointment]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { $0.hasPrefix("kompass.appointment.") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for item in items where item.reminderMinutesBefore != nil { await syncAppointment(item) }
    }
    static func syncAllTasks(_ items: [TaskItem]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let old = pending.map(\.identifier).filter { $0.hasPrefix("kompass.task.") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for item in items where item.reminderAt != nil { await syncTask(item) }
    }
}

struct TaskReminderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var state: AppState
    let taskID: UUID
    @State private var enabled = false
    @State private var selected = Date().addingTimeInterval(3600)

    var body: some View {
        NavigationStack {
            Form {
                Toggle("An diese Aufgabe erinnern", isOn: $enabled)
                if enabled {
                    DatePicker("Zeitpunkt", selection: $selected, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    Text("Die Benachrichtigung erscheint einmalig. Wiederkehrende Routinen werden hier noch nicht eingeplant.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Text("Erinnerungen sind freiwillig und bleiben auf deinem iPhone. Aktiviere Mitteilungen für KOMPASS in den iOS-Einstellungen.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Aufgaben-Erinnerung")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        guard let index = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
                        state.tasks[index].reminderAt = enabled ? selected : nil
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let task = state.tasks.first(where: { $0.id == taskID }), let date = task.reminderAt {
                    enabled = true; selected = max(date, Date().addingTimeInterval(60))
                }
            }
        }
        .kompassKeyboardDone()
    }
}
