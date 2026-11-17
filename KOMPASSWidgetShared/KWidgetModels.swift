import Foundation
import ActivityKit

// W-01: Ausschliesslich Anzeige-Daten fuer Widgets. Bestehende AppState-/Kalender-
// und Backup-Modelle werden NICHT in die Extension gegeben oder veraendert.
enum KWidgetConstants {
    static let suite = "group.de.kompass.privat.app"
    static let snapshotKey = "kompass.widget.summary.v1"
    static let overviewKind = "KOMPASSOverview"
    static let lockKind = "KOMPASSLock"
}

struct KWidgetTask: Codable, Equatable, Identifiable {
    let id: UUID
    let title: String
    let nextStep: String?
    let dueDate: Date?
    let created: Date
}

struct KWidgetAppointment: Codable, Equatable, Identifiable {
    let id: UUID
    let title: String
    let date: Date
    let birthday: Bool
}

struct KWidgetSnapshot: Codable, Equatable {
    let generatedAt: Date
    let tasks: [KWidgetTask]
    let preferredTaskID: UUID?
    let appointments: [KWidgetAppointment]
    let lastTakenDay: String
    let medicationReminderEnabled: Bool
    let medicationStockAvailable: Bool
    let lockShowsTitles: Bool

    func nextTask(at date: Date) -> KWidgetTask? {
        let available = tasks.filter { ($0.dueDate ?? .distantPast) <= date }
        if let preferredTaskID, let selected = available.first(where: { $0.id == preferredTaskID }) {
            return selected
        }
        return available.sorted {
            let a = $0.dueDate ?? .distantFuture
            let b = $1.dueDate ?? .distantFuture
            if a != b { return a < b }
            return $0.created < $1.created
        }.first
    }

    func nextAppointment(at date: Date) -> KWidgetAppointment? {
        // Vergangene Uhrzeit-Termine nicht mehr als "naechsten Termin" zeigen.
        // Jahresgeburtstage bleiben bis zum Tagesende sichtbar.
        let startOfDay = Calendar.current.startOfDay(for: date)
        return appointments.first(where: { $0.birthday ? $0.date >= startOfDay : $0.date >= date })
    }

    func medicationPending(at date: Date) -> Bool {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date) != lastTakenDay
    }

    func nextReload(after date: Date) -> Date {
        var moments = [Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: date)) ?? date.addingTimeInterval(86400)]
        moments += tasks.compactMap(\.dueDate).filter { $0 > date }
        moments += appointments.map(\.date).filter { $0 > date }
        // WidgetKit bestimmt die tatsaechliche Aktualisierung; kein Echtzeitversprechen.
        return moments.min() ?? date.addingTimeInterval(3600)
    }
}

enum KWidgetSharedStore {
    static func load() -> KWidgetSnapshot? {
        guard let defaults = UserDefaults(suiteName: KWidgetConstants.suite),
              let data = defaults.data(forKey: KWidgetConstants.snapshotKey) else { return nil }
        return try? JSONDecoder().decode(KWidgetSnapshot.self, from: data)
    }
    @discardableResult static func save(_ snapshot: KWidgetSnapshot) -> Bool {
        guard let defaults = UserDefaults(suiteName: KWidgetConstants.suite),
              let data = try? JSONEncoder().encode(snapshot) else { return false }
        if defaults.data(forKey: KWidgetConstants.snapshotKey) == data { return false }
        defaults.set(data, forKey: KWidgetConstants.snapshotKey)
        return true
    }
}

struct KFocusActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var taskTitle: String
        // Anchor = jetzt - bereits geleistete Zeit; SwiftUI .timer zaehlt vorwaerts.
        var clockAnchor: Date
        var elapsedSeconds: Int
        var running: Bool
    }
    var taskID: String
}

enum KWidgetLink {
    static let now = URL(string: "kompass://now")!
    static let thought = URL(string: "kompass://thought")!
    static let calendar = URL(string: "kompass://calendar")!
    static let medication = URL(string: "kompass://medication")!
    static func focus(_ id: UUID) -> URL { URL(string: "kompass://focus/\(id.uuidString)")! }
}
