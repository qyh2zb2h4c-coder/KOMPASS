import SwiftUI

// 4.1 Fusion: Routinen an festen Wochentagen, wie Tagwerks Haushalt.
// repeatEveryDays bleibt gesetzt (7), damit alle bisherigen Routine-Stellen weiter greifen.
// Die Fälligkeit (nextDueDate) folgt den Wochentagen. Ein Tag, den der Planer vorschlägt
// (plannedDay), verschiebt sie nie.

extension TaskItem {
    /// "Täglich", "Alle 3 Tage", "Mo Mi Fr" oder nil bei einmaligen Aufgaben.
    var repeatText: String? {
        guard let every = repeatEveryDays else { return nil }
        if let days = routineWeekdays, !days.isEmpty {
            let text = TWTime.weekdaysText(days)
            return text == "täglich" ? "Täglich" : text
        }
        return every == 1 ? "Täglich" : "Alle \(every) Tage"
    }
}

struct TWWeekdayRoutineSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let taskID: UUID
    @State private var days: Set<Int> = []
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TWWeekdayPicker(days: $days)
                        .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                } header: {
                    Text("Wiederholen an")
                } footer: {
                    Text(footer)
                }
            }
            .navigationTitle("Wochentage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern") { save() }.disabled(days.isEmpty) }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                days = Set(state.tasks.first { $0.id == taskID }?.routineWeekdays ?? [])
            }
        }
        .presentationDetents([.medium])
    }

    private var footer: String {
        guard !days.isEmpty else { return "Tippe die Tage an, an denen die Routine dran ist." }
        return "Fällig: \(TWTime.weekdaysText(Array(days))). Schlägt der Planer die Routine an einem anderen Tag vor, bleibt die Fälligkeit, wie sie ist."
    }

    private func save() {
        guard let i = state.tasks.firstIndex(where: { $0.id == taskID }), !days.isEmpty else { return }
        var task = state.tasks[i]
        let list = TWTime.order.filter { days.contains($0) }
        task.routineWeekdays = list
        if task.repeatEveryDays == nil {
            task.repeatEveryDays = 7
            task.done = false
        }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        // Heute schon erledigt: erst der nächste passende Tag. Sonst heute, wenn heute passt.
        let doneToday = task.lastCompletedDate.map { cal.isDate($0, inSameDayAs: today) } ?? false
        if !doneToday && list.contains(cal.component(.weekday, from: today)) {
            task.nextDueDate = today
        } else {
            task.nextDueDate = TWTime.next(weekdays: list, after: today, cal: cal)
        }
        state.tasks[i] = task
        NHaptic.tap()
        dismiss()
    }
}

/// Sieben runde Tasten, Montag zuerst.
struct TWWeekdayPicker: View {
    @Binding var days: Set<Int>

    var body: some View {
        HStack(spacing: 6) {
            ForEach(TWTime.order, id: \.self) { d in
                let on = days.contains(d)
                Button {
                    if on { days.remove(d) } else { days.insert(d) }
                    NHaptic.tap()
                } label: {
                    Text(TWTime.short[d] ?? "")
                        .font(.system(size: 14, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(on ? NAnchorColor.ink : Color.secondary.opacity(0.15), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(TWTime.short[d] ?? "")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
