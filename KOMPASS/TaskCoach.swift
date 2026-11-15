import SwiftUI

// K-05: Eine einzige Schrittplanung für Aufgaben und Routinen.
// Die eigentliche Fokuszeit und Einwirkzeit-Timer bleiben im separaten Fokusmodus.
// Schritte werden immer mit ihrer bestehenden UUID verschoben; Abhängigkeiten
// zeigen auf UUIDs und bleiben auch bei einer anderen Reihenfolge erhalten.
struct TaskCoachView: View {
    @EnvironmentObject private var state: AppState
    let taskID: UUID

    @State private var newStep = ""
    @State private var newWaitMinutes = 0
    @State private var editingStepID: UUID?
    @State private var editStepText = ""
    @State private var editWaitMinutes = 0
    @State private var editDependencyID: UUID?
    @State private var showingStepEditor = false
    @State private var pendingDeletion: [UUID] = []
    @State private var showingDeleteConfirmation = false

    private var task: TaskItem? { state.tasks.first(where: { $0.id == taskID }) }
    private var steps: [CoachStep] { task?.steps ?? [] }
    private var editingTimerActive: Bool {
        guard let id = editingStepID,
              let timer = KTimerStore.record("step." + id.uuidString) else { return false }
        return timer.endsAt > Date()
    }

    var body: some View {
        List {
            if let task {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(task.title).font(.title3.bold())
                        Text(task.repeatEveryDays == nil ? "Einmalige Aufgabe" : "Wiederkehrende Routine")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 5)
                }

                Section {
                    if task.steps.isEmpty {
                        Text("Noch keine Schritte. Du kannst direkt unten anfangen.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(task.steps) { step in
                        let position = task.steps.firstIndex(where: { $0.id == step.id }) ?? 0
                        HStack(spacing: 10) {
                            Text("\(position + 1)")
                                .font(.caption.monospacedDigit().bold())
                                .foregroundStyle(.secondary)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(step.text).font(.body.weight(.medium))
                                if let duration = step.waitMinutes, duration > 0 {
                                    Label("Einwirkzeit: \(duration) Min.", systemImage: "hourglass")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                if let sourceID = step.waitsForStepID {
                                    if let source = task.steps.first(where: { $0.id == sourceID }) {
                                        Label("Wartet auf: \(source.text)", systemImage: "lock")
                                            .font(.caption).foregroundStyle(.secondary)
                                    } else {
                                        Label("Verknüpfung fehlt – bitte bearbeiten", systemImage: "exclamationmark.triangle")
                                            .font(.caption).foregroundStyle(.orange)
                                    }
                                }
                            }
                            Spacer(minLength: 5)
                            VStack(spacing: 6) {
                                Button { moveStep(id: step.id, by: -1) } label: {
                                    Image(systemName: "chevron.up")
                                }
                                .disabled(position == 0)
                                .accessibilityLabel("\(step.text) nach oben verschieben")
                                Button { moveStep(id: step.id, by: 1) } label: {
                                    Image(systemName: "chevron.down")
                                }
                                .disabled(position == task.steps.count - 1)
                                .accessibilityLabel("\(step.text) nach unten verschieben")
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.borderless)
                            Button { edit(step) } label: { Image(systemName: "pencil.circle") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("\(step.text) bearbeiten")
                        }
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .onMove(perform: moveSteps)
                    .onDelete(perform: requestDeletion)
                } header: {
                    Text("Schritte · \(task.steps.count)")
                } footer: {
                    Text("Mit den Pfeilen oder über „Sortieren“ verschieben. Einwirkzeit-Abhängigkeiten bleiben beim Verschieben erhalten. Zum Entfernen nach links wischen.")
                }

                Section("Schritt hinzufügen") {
                    TextField("Zum Beispiel: Badreiniger auftragen", text: $newStep)
                        .submitLabel(.done)
                        .onSubmit(addStep)
                    StepWaitPicker(minutes: $newWaitMinutes)
                    Button { addStep() } label: {
                        Label("Schritt hinzufügen", systemImage: "plus.circle.fill")
                    }
                    .disabled(newStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Text("Ob ein Schritt auf eine Einwirkzeit warten soll, stellst du danach über das Stiftsymbol ein.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section {
                    Text("Der Fokusmodus und die Timer bleiben dort, wo du sie im Alltag nutzt. Hier bearbeitest du ausschließlich die Schrittfolge.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let cue = task.ifCue, !cue.isEmpty {
                        Text("Bisheriger Wenn-Dann-Plan: \(cue)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else {
                ContentUnavailableView("Aufgabe nicht mehr vorhanden", systemImage: "checkmark.circle")
            }
        }
        .navigationTitle("Schritte planen")
        .navigationBarTitleDisplayMode(.inline)
        .kompassCanvas()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !steps.isEmpty { EditButton() }
            }
        }
        .sheet(isPresented: $showingStepEditor) {
            NavigationStack {
                Form {
                    Section("Schritt") {
                        TextField("Schritt", text: $editStepText)
                        StepWaitPicker(minutes: $editWaitMinutes)
                            .disabled(editingTimerActive)
                        if editingTimerActive {
                            Text("Während einer laufenden Einwirkzeit kann die Dauer nicht verändert werden. Du kannst den Timer im Fokusmodus beenden.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Section("Abhängigkeit") {
                        if let task {
                            Picker("Warten auf Einwirkzeit von", selection: $editDependencyID) {
                                Text("Keine Abhängigkeit").tag(UUID?.none)
                                ForEach(task.steps.filter { $0.id != editingStepID && ($0.waitMinutes ?? 0) > 0 }) { source in
                                    Text(source.text).tag(Optional(source.id))
                                }
                            }
                        }
                        Text("Die Abhängigkeit bleibt beim Sortieren und beim nächsten Routinezyklus erhalten. Ein Timer startet nur im Fokusmodus.")
                            .font(.caption).foregroundStyle(.secondary)
                        if let editedID = editingStepID, editWaitMinutes == 0,
                           steps.contains(where: { $0.waitsForStepID == editedID }) {
                            Text("Ohne Einwirkzeit können andere Schritte nicht länger darauf warten. Ihre Abhängigkeiten werden beim Speichern entfernt.")
                                .font(.caption).foregroundStyle(.orange)
                        }
                    }
                }
                .navigationTitle("Schritt bearbeiten")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") { showingStepEditor = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Speichern") { saveEditedStep(); showingStepEditor = false }
                            .disabled(editStepText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .kompassKeyboardDone()
        }
        .confirmationDialog("Schritt wirklich löschen?", isPresented: $showingDeleteConfirmation) {
            Button("Schritt löschen", role: .destructive) { deletePendingSteps() }
            Button("Abbrechen", role: .cancel) { pendingDeletion = [] }
        } message: {
            Text("Abhängige Schritte werden von diesem Schritt gelöst. Laufende Einwirkzeit-Timer dieses Schritts werden beendet.")
        }
        .kompassKeyboardDone()
    }

    private func writeSteps(_ updatedSteps: [CoachStep]) {
        guard let i = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        var item = state.tasks[i]
        item.steps = updatedSteps
        // Das historische Textfeld entspricht der sichtbaren ersten Schrittposition,
        // damit ältere Heute-Ansichten keine widersprüchlichen Einstiege anzeigen.
        item.firstStep = updatedSteps.first?.text
        state.tasks[i] = item
    }

    private func moveStep(id: UUID, by direction: Int) {
        var updated = steps
        guard let from = updated.firstIndex(where: { $0.id == id }) else { return }
        let to = from + direction
        guard updated.indices.contains(to) else { return }
        updated.swapAt(from, to)
        writeSteps(updated)
    }

    private func moveSteps(from source: IndexSet, to destination: Int) {
        var updated = steps
        updated.move(fromOffsets: source, toOffset: destination)
        writeSteps(updated)
    }

    private func requestDeletion(at offsets: IndexSet) {
        let current = steps
        pendingDeletion = offsets.compactMap { current.indices.contains($0) ? current[$0].id : nil }
        showingDeleteConfirmation = !pendingDeletion.isEmpty
    }

    private func deletePendingSteps() {
        let removed = Set(pendingDeletion)
        pendingDeletion = []
        guard !removed.isEmpty else { return }
        for id in removed { KTimerStore.stop(id: "step." + id.uuidString) }
        var updated = steps.filter { !removed.contains($0.id) }
        for index in updated.indices where updated[index].waitsForStepID.map(removed.contains) == true {
            updated[index].waitsForStepID = nil
            updated[index].manuallyReleased = false
        }
        writeSteps(updated)
    }

    private func addStep() {
        let title = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        var updated = steps
        updated.append(CoachStep(text: title, waitMinutes: newWaitMinutes > 0 ? newWaitMinutes : nil))
        writeSteps(updated)
        newStep = ""
        newWaitMinutes = 0
    }

    private func edit(_ step: CoachStep) {
        editingStepID = step.id
        editStepText = step.text
        editWaitMinutes = step.waitMinutes ?? 0
        editDependencyID = step.waitsForStepID
        showingStepEditor = true
    }

    private func saveEditedStep() {
        let title = editStepText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let id = editingStepID else { return }
        var updated = steps
        guard let index = updated.firstIndex(where: { $0.id == id }) else { return }
        let previousMinutes = updated[index].waitMinutes ?? 0
        updated[index].text = title
        // Eine bestehende laufende Timerdauer kann in der Oberfläche nicht verändert werden.
        let minutes = editingTimerActive ? previousMinutes : editWaitMinutes
        updated[index].waitMinutes = minutes > 0 ? minutes : nil
        if minutes != previousMinutes {
            KTimerStore.stop(id: "step." + id.uuidString)
            updated[index].waitStartedAt = nil
        }
        let eligibleIDs = Set(updated.filter { $0.id != id && ($0.waitMinutes ?? 0) > 0 }.map(\.id))
        let dependency = editDependencyID.flatMap { eligibleIDs.contains($0) ? $0 : nil }
        if updated[index].waitsForStepID != dependency {
            updated[index].manuallyReleased = false
        }
        updated[index].waitsForStepID = dependency
        if minutes == 0 {
            for i in updated.indices where updated[i].waitsForStepID == id {
                updated[i].waitsForStepID = nil
                updated[i].manuallyReleased = false
            }
        }
        writeSteps(updated)
    }
}
