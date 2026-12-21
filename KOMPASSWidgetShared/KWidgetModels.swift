import Foundation
#if os(iOS)
import ActivityKit
#endif

// W-01: Ausschliesslich Anzeige-Daten fuer Widgets. Bestehende AppState-/Kalender-
// und Backup-Modelle werden NICHT in die Extension gegeben oder veraendert.
enum KWidgetConstants {
    // Freunde-Version: eigene App-Gruppe und eigenes URL-Schema, damit beide Apps
    // nebeneinander auf einem iPhone laufen koennen, ohne sich Daten oder Links zu teilen.
    #if FREUNDE
    static let defaultSuite = "group.de.anchor.freunde.app"
    static let scheme = "anchorfreunde"
    #else
    static let defaultSuite = "group.de.kompass.privat.app"
    static let scheme = "kompass"
    #endif
    // SideStore schreibt die tatsaechlich registrierte App-Gruppe als "ALTAppGroups" in die
    // Info.plist (oft mit angehaengter Team-ID). App und Widget lesen dieselbe Gruppe,
    // sonst bleibt das Widget leer. Ohne Eintrag gilt die feste Kennung.
    static let suite: String = {
        let groups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        return groups.first(where: { $0.hasPrefix(defaultSuite) }) ?? groups.first ?? defaultSuite
    }()
    static let snapshotKey = "kompass.widget.summary.v1"
    static let timersKey = "kompass.widget.timers.v1"
    static let overviewKind = "KOMPASSOverview"
    static let lockKind = "KOMPASSLock"
    static let devicesKind = "KOMPASSDevices"
    static let trackKind = "KOMPASSTrack"
}

// Geraete-Timer als reine Anzeige-Kopie fuer Widget und Sperrbildschirm.
struct KWidgetTimer: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let endsAt: Date
    let minutes: Int
    func progress(at date: Date) -> Double {
        let total = Double(max(1, minutes * 60))
        return max(0, min(1, 1 - endsAt.timeIntervalSince(date) / total))
    }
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
    // 2.0: Runden des Tages fuer das Strecken-Widget. Fehlt in alten Spiegeln -> nil.
    var lapsDone: Int? = nil
    var lapsTotal: Int? = nil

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

extension KWidgetSharedStore {
    static func loadTimers() -> [KWidgetTimer] {
        guard let defaults = UserDefaults(suiteName: KWidgetConstants.suite),
              let data = defaults.data(forKey: KWidgetConstants.timersKey),
              let value = try? JSONDecoder().decode([KWidgetTimer].self, from: data) else { return [] }
        return value
    }
    @discardableResult static func saveTimers(_ timers: [KWidgetTimer]) -> Bool {
        guard let defaults = UserDefaults(suiteName: KWidgetConstants.suite),
              let data = try? JSONEncoder().encode(timers) else { return false }
        if defaults.data(forKey: KWidgetConstants.timersKey) == data { return false }
        defaults.set(data, forKey: KWidgetConstants.timersKey)
        return true
    }
}

#if os(iOS)
struct KTimerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var endsAt: Date
        var minutes: Int
        /// 2.1: Startfolge nach dem Sticker-Scan (0...3 Fahrer rennt, 4 Wagen faehrt los). nil = normaler Timer.
        var phase: Int? = nil
    }
    var device: String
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

/// 4.2 Fusion: Aufbruch zu einem Anker (aus Tagwerk) als Live-Aktivitaet.
struct KLeaveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Aufhoeren und fertig machen ab
        var prepAt: Date
        /// Losfahren
        var leaveAt: Date
        /// Beginn am Ziel
        var startAt: Date
        var driveMinutes: Int
    }
    var anchorID: String
    var title: String
}
#endif

enum KWidgetLink {
    static let now = URL(string: "\(KWidgetConstants.scheme)://now")!
    static let thought = URL(string: "\(KWidgetConstants.scheme)://thought")!
    static let calendar = URL(string: "\(KWidgetConstants.scheme)://calendar")!
    static let medication = URL(string: "\(KWidgetConstants.scheme)://medication")!
    static func timer(_ device: String) -> URL {
        var parts = URLComponents()
        parts.scheme = KWidgetConstants.scheme; parts.host = "timer"; parts.path = "/" + device
        return parts.url ?? URL(string: "\(KWidgetConstants.scheme)://timer")!
    }
    static func focus(_ id: UUID) -> URL { URL(string: "\(KWidgetConstants.scheme)://focus/\(id.uuidString)")! }
}
