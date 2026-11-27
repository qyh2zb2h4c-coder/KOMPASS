import Foundation

// F-02: Rein visuelle Einordnung des aktuell offenen Routinedurchgangs.
// Weder nextDueDate noch Reminder-Uhrzeiten oder Abschlusslogik werden verändert.
enum KRoutineBufferPolicy {
    static let allowedDays = [0, 1, 2, 3, 7]

    enum Status: Equatable {
        case planned
        case dueToday
        case inBuffer(remainingDays: Int)
        case overdue
        case paused
    }

    static func status(nextDueDate: Date?, bufferDays: Int, paused: Bool,
                       at now: Date = Date(), calendar: Calendar = .current) -> Status {
        if paused { return .paused }
        guard let dueDate = nextDueDate else { return .dueToday }
        let dueDay = calendar.startOfDay(for: dueDate)
        let currentDay = calendar.startOfDay(for: now)
        let elapsedDays = calendar.dateComponents([.day], from: dueDay, to: currentDay).day ?? 0
        if elapsedDays < 0 { return .planned }
        if elapsedDays == 0 { return .dueToday }
        // Ungültige lokale Altwerte bewirken niemals eine unbegrenzte Schonfrist.
        let buffer = allowedDays.contains(bufferDays) ? bufferDays : 0
        if elapsedDays <= buffer { return .inBuffer(remainingDays: buffer - elapsedDays) }
        return .overdue
    }

    static func bufferEndDate(nextDueDate: Date?, bufferDays: Int,
                              calendar: Calendar = .current) -> Date? {
        guard let nextDueDate, allowedDays.contains(bufferDays), bufferDays > 0 else { return nil }
        return calendar.date(byAdding: .day, value: bufferDays,
                             to: calendar.startOfDay(for: nextDueDate))
    }
}
