import SwiftUI
import UIKit

// Gemeinsame Tastaturleiste: Return bleibt bei mehrzeiligen Feldern ein Zeilenumbruch.
private struct KOMPASSKeyboardDoneModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Fertig") {
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder),
                        to: nil, from: nil, for: nil
                    )
                }
                .accessibilityLabel("Tastatur schließen")
            }
        }
    }
}

extension View {
    func kompassKeyboardDone() -> some View {
        modifier(KOMPASSKeyboardDoneModifier())
    }
}



@main struct KOMPASSApp: App {
    // iOS ruft den Delegate auch auf, wenn eine Mitteilungsaktion die App
    // im Hintergrund startet. Keine Abhaengigkeit von einer sichtbaren View.
    @UIApplicationDelegateAdaptor(KOMPASSNotificationAppDelegate.self) private var notificationDelegate
    @StateObject private var state = AppState()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(state)
                .onAppear {
                    KWidgetRuntimeState.current = state
                    // Schon aus B203 geplante Medikationserinnerungen hatten noch
                    // keine Kategorie. Einmal gezielt neu einplanen, ohne andere
                    // Erinnerungstypen oder Einnahmebuchungen zu beruehren.
                    state.ensureMedicationQuickSnoozeAction()
                }
                .tint(KDesignPalette.adaptive(KDesignPalette.mirroredWorld, .primary)) // Farbwelt auch in modalen Ansichten
        }
    }
}

struct RootView: View {
    // 2.0: neue App-Wurzel. Die alte Oberflaeche (K2ExperienceRoot) bleibt im Code als Rueckfall.
    var body: some View { NRoot() }
}

struct PostponeRoutineSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let taskID: UUID
    @State private var selectedDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var errorMessage = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Neuer Termin") {
                    DatePicker("Fällig am", selection: $selectedDate,
                               in: (Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date())) ?? Date())...,
                               displayedComponents: .date)
                    Text("Die Routine bleibt offen, wird aber erst am gewählten Tag wieder angezeigt. Bisherige Teilschritte bleiben unverändert.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if !errorMessage.isEmpty {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle("Routine verschieben")
        .kompassCanvas()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        if state.postponeRoutine(id: taskID, to: selectedDate) {
                            dismiss()
                        } else {
                            errorMessage = "Die Routine konnte nicht verschoben werden. Bitte prüfe, ob sie aktiv ist und das Datum in der Zukunft liegt."
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct EditTaskSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let taskID: UUID
    @State private var title = ""
    @State private var repeatDays = 0
    @State private var routineBufferDays = 0
    @State private var paused = false
    @State private var loaded = false
    @State private var showPostponeSheet = false
    @State private var hasPlannedDay = false
    @State private var plannedDay = Calendar.current.startOfDay(for: Date())
    private let intervals = [0, 1, 2, 3, 7, 14, 28]

    var body: some View {
        NavigationStack {
            Form {
                Section("Aufgabe") {
                    TextField("Bezeichnung", text: $title)
                }
                Section("Wiederholung") {
                    Picker("Rhythmus", selection: $repeatDays) {
                        Text("Einmalig").tag(0)
                        Text("Täglich").tag(1)
                        Text("Alle 2 Tage").tag(2)
                        Text("Alle 3 Tage").tag(3)
                        Text("Wöchentlich").tag(7)
                        Text("Alle 2 Wochen").tag(14)
                        Text("Alle 4 Wochen").tag(28)
                    }
                    if repeatDays > 0 {
                        Picker("Zeitpuffer", selection: $routineBufferDays) {
                            Text("Kein Puffer").tag(0)
                            Text("1 Tag").tag(1)
                            Text("2 Tage").tag(2)
                            Text("3 Tage").tag(3)
                            Text("7 Tage").tag(7)
                        }
                        Text("Nur eine freundliche Einordnung nach der Fälligkeit. Erinnerungen kommen weiterhin wie eingestellt. Der nächste Durchgang startet ab dem tatsächlichen Abschluss.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Toggle("Routine pausieren", isOn: $paused)
                        Text("Pausierte Routinen erscheinen nicht im Tagesfokus. Beim Fortsetzen bleibt eine bereits gespeicherte Fälligkeit erhalten.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Text("Beim Ändern des Rhythmus bleibt ein bereits geplanter nächster Termin erhalten. Der neue Abstand gilt nach dem nächsten Abschluss.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if repeatDays == 0 {
                    Section("Einmalige Aufgabe planen") {
                        Toggle("Für einen Tag planen", isOn: $hasPlannedDay)
                        if hasPlannedDay {
                            DatePicker("Geplant für", selection: $plannedDay, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                        }
                        Text("Ohne Datum ist die Aufgabe jederzeit verfügbar. Ein zukünftiger Tag hält sie bis dahin aus dem Tagesfokus heraus.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if repeatDays > 0 {
                    Section("Nächste Fälligkeit") {
                        if let item = state.tasks.first(where: { $0.id == taskID }),
                           let nextDate = item.nextDueDate {
                            LabeledContent("Geplant für", value: nextDate.formatted(date: .abbreviated, time: .omitted))
                        } else {
                            LabeledContent("Geplant für", value: "Heute / offen")
                        }
                        Button {
                            showPostponeSheet = true
                        } label: {
                            Label("Routine auf anderen Tag verschieben", systemImage: "calendar.badge.clock")
                        }
                        .disabled(paused)
                        Text(paused
                             ? "Pausierte Routinen zuerst fortsetzen, um sie zu verschieben."
                             : "Ändert nur den nächsten Fälligkeitstag. Der Wiederholungsrhythmus und die Erinnerungsuhrzeit bleiben erhalten.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Aufgabe bearbeiten")
        .kompassCanvas()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear(perform: load)
            .sheet(isPresented: $showPostponeSheet) {
                PostponeRoutineSheet(taskID: taskID)
            }
        }
            .kompassKeyboardDone()
    }

    private func load() {
        guard !loaded, let item = state.tasks.first(where: { $0.id == taskID }) else { return }
        loaded = true
        title = item.title
        repeatDays = item.repeatEveryDays ?? 0
        paused = item.routinePaused
        routineBufferDays = KRoutineBufferPolicy.allowedDays.contains(item.routineBufferDays) ? item.routineBufferDays : 0
        hasPlannedDay = item.nextDueDate != nil
        plannedDay = max(Calendar.current.startOfDay(for: Date()), item.nextDueDate ?? Date())
    }

    private func save() {
        guard let index = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        var item = state.tasks[index]
        item.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if repeatDays > 0 && item.repeatEveryDays == nil && item.done {
            item.done = false
        }
        // 5.0: Wer hier den Rhythmus ändert, verlässt die Wiederholung nach Wochentagen.
        if repeatDays != (item.repeatEveryDays ?? 0) { item.routineWeekdays = nil }
        item.repeatEveryDays = repeatDays == 0 ? nil : repeatDays
        item.routinePaused = repeatDays > 0 && paused
        item.routineBufferDays = repeatDays > 0 ? routineBufferDays : 0
        if repeatDays == 0 { item.nextDueDate = hasPlannedDay ? Calendar.current.startOfDay(for: plannedDay) : nil }
        state.tasks[index] = item
        dismiss()
    }
}

struct AddTaskSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var repeatDays = 0
    @State private var routineBufferDays = 0
    @State private var hasPlannedDay = false
    @State private var plannedDay = Calendar.current.startOfDay(for: Date())
    // K-05: Schritte schon bei der Anlage erfassen; keine Coach-Zwischenstation.
    @State private var draftSteps: [CoachStep] = []
    @State private var draftStepText = ""
    @State private var draftStepWaitMinutes = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("Aufgabe") {
                    TextField("Was möchtest du erledigen?", text: $title)
                }
                Section("Wiederholung") {
                    Picker("Rhythmus", selection: $repeatDays) {
                        Text("Einmalig").tag(0)
                        Text("Täglich").tag(1)
                        Text("Alle 2 Tage").tag(2)
                        Text("Alle 3 Tage").tag(3)
                        Text("Wöchentlich").tag(7)
                        Text("Alle 2 Wochen").tag(14)
                        Text("Alle 4 Wochen").tag(28)
                    }
                    if repeatDays > 0 {
                        Picker("Zeitpuffer", selection: $routineBufferDays) {
                            Text("Kein Puffer").tag(0)
                            Text("1 Tag").tag(1)
                            Text("2 Tage").tag(2)
                            Text("3 Tage").tag(3)
                            Text("7 Tage").tag(7)
                        }
                        Text("Puffer wirkt nur auf die Anzeige. Erinnerungen bleiben unverändert.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if repeatDays == 0 {
                        Toggle("Für einen Tag planen", isOn: $hasPlannedDay)
                        if hasPlannedDay {
                            DatePicker("Geplant für", selection: $plannedDay,
                                       in: Calendar.current.startOfDay(for: Date())...,
                                       displayedComponents: .date)
                        }
                    }
                    Text("Routinen erscheinen nach Abschluss am nächsten Fälligkeitstag erneut.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Teilschritte (optional)") {
                    ForEach(draftSteps) { step in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(step.text)
                                if let minutes = step.waitMinutes, minutes > 0 {
                                    Label("Einwirkzeit: \(minutes) Min.", systemImage: "hourglass")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 4)
                            Button { moveDraftStep(id: step.id, by: -1) } label: {
                                Image(systemName: "chevron.up")
                            }
                            .disabled(draftSteps.first?.id == step.id)
                            .accessibilityLabel("Schritt nach oben verschieben")
                            Button { moveDraftStep(id: step.id, by: 1) } label: {
                                Image(systemName: "chevron.down")
                            }
                            .disabled(draftSteps.last?.id == step.id)
                            .accessibilityLabel("Schritt nach unten verschieben")
                            Button(role: .destructive) {
                                draftSteps.removeAll { $0.id == step.id }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .accessibilityLabel("Schritt entfernen")
                        }
                        .buttonStyle(.borderless)
                    }
                    TextField("Neuen Schritt eingeben", text: $draftStepText)
                        .submitLabel(.done)
                        .onSubmit(addDraftStep)
                    StepWaitPicker(minutes: $draftStepWaitMinutes)
                    Button { addDraftStep() } label: {
                        Label("Schritt hinzufügen", systemImage: "plus.circle.fill")
                    }
                    .disabled(draftStepText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Text("Reihenfolge und Einwirkzeit sind hier schon festlegbar. Abhängigkeiten kannst du später unter „Schritte planen“ ergänzen.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Neue Aufgabe")
            .kompassCanvas()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { saveTask() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .kompassKeyboardDone()
    }

    private func addDraftStep() {
        let text = draftStepText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draftSteps.append(CoachStep(text: text, waitMinutes: draftStepWaitMinutes > 0 ? draftStepWaitMinutes : nil))
        draftStepText = ""
        draftStepWaitMinutes = 0
    }

    private func moveDraftStep(id: UUID, by direction: Int) {
        guard let from = draftSteps.firstIndex(where: { $0.id == id }),
              draftSteps.indices.contains(from + direction) else { return }
        draftSteps.swapAt(from, from + direction)
    }

    private func saveTask() {
        var item = TaskItem(title: title.trimmingCharacters(in: .whitespacesAndNewlines))
        item.repeatEveryDays = repeatDays == 0 ? nil : repeatDays
        item.routineBufferDays = repeatDays > 0 ? routineBufferDays : 0
        if repeatDays == 0 && hasPlannedDay {
            item.nextDueDate = Calendar.current.startOfDay(for: plannedDay)
        }
        // Auch einen bereits getippten letzten Schritt beim Speichern übernehmen.
        var allSteps = draftSteps
        let pending = draftStepText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pending.isEmpty {
            allSteps.append(CoachStep(text: pending, waitMinutes: draftStepWaitMinutes > 0 ? draftStepWaitMinutes : nil))
        }
        item.steps = allSteps
        item.firstStep = allSteps.first?.text
        state.tasks.insert(item, at: 0)
        dismiss()
    }
}

struct JournalEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    let entry: JournalEntry
    let onSave: (JournalEntry) -> Void
    @State private var title: String
    @State private var bodyText: String
    @State private var mood: Int?
    private let icons = ["😞", "😕", "😐", "🙂", "😊"]

    init(entry: JournalEntry, onSave: @escaping (JournalEntry) -> Void) {
        self.entry = entry
        self.onSave = onSave
        _title = State(initialValue: entry.title)
        _bodyText = State(initialValue: entry.body)
        _mood = State(initialValue: entry.mood)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Dein Eintrag") {
                    TextField("Überschrift (optional)", text: $title)
                    TextField("Deine Gedanken", text: $bodyText, axis: .vertical)
                        .lineLimit(5...12)
                }
                Section("Stimmung (optional)") {
                    HStack(spacing: 4) {
                        ForEach(1...5, id: \.self) { n in
                            Button { mood = mood == n ? nil : n } label: {
                                Text(icons[n - 1]).font(.largeTitle)
                                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                                    .background(mood == n ? Color.accentColor.opacity(0.17) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                            }.buttonStyle(.plain)
                                .accessibilityLabel("Stimmung \(n) von 5")
                        }
                    }
                    if mood != nil {
                        Button("Stimmung entfernen") { mood = nil }
                    }
                }
            }
            .navigationTitle("Eintrag bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        var changed = entry
                        changed.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        changed.body = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
                        changed.mood = mood
                        onSave(changed)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
