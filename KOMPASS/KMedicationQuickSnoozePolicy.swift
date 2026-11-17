import Foundation

// Pure, lokal pruefbare Regeln fuer die bestehende Medikamenten-Nacherinnerung.
// Gleiche IDs und dieselbe Berechtigung wie das seit R-01 vorhandene App-Menue.
enum KMedicationQuickSnoozePolicy {
    static func isMedicationRequest(_ identifier: String) -> Bool {
        ["kompass.elvanse", "kompass.elvanse.extra.1", "kompass.elvanse.extra.2", "kompass.elvanse.snooze"].contains(identifier)
    }

    static func isAllowed(reminderEnabled: Bool, takenToday: Bool, minutes: Int) -> Bool {
        reminderEnabled && [15, 60, 1440].contains(minutes) && !(takenToday && minutes != 1440)
    }

    static func reminderDate(afterMinutes minutes: Int, from now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard [15, 60, 1440].contains(minutes) else { return nil }
        return calendar.date(byAdding: .minute, value: minutes, to: now)
    }

    static func notificationComponents(for date: Date, calendar: Calendar = .current) -> DateComponents {
        calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    }
}
