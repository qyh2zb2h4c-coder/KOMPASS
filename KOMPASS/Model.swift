import Foundation
import SwiftUI
import UserNotifications

struct TaskItem: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String
    var done: Bool = false
    var created: Date = Date()
    var firstStep: String?
    var ifCue: String?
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
    @Published var tasks: [TaskItem] = [] { didSet { save() } }
    @Published var journal: [JournalEntry] = [] { didSet { save() } }
    @Published var settings: SettingsData = .init() { didSet { save() } }

    private struct Snapshot: Codable { var tasks: [TaskItem]; var journal: [JournalEntry]; var settings: SettingsData }
    private let key = "kompass.v1.localdata"
    init() {
        if let data = UserDefaults.standard.data(forKey: key), let value = try? JSONDecoder().decode(Snapshot.self, from: data) {
            tasks = value.tasks; journal = value.journal; settings = value.settings
        }
    }
    func save() {
        let snapshot = Snapshot(tasks: tasks, journal: journal, settings: settings)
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
