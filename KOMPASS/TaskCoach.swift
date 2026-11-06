import SwiftUI

// ADHS-orientierte, lokale Unterstützung zur Aufgabenaktivierung.
// Die konkreten Kurzzeitintervalle sind Anpassungsoptionen, keine klinisch validierten Dosierungen.
struct TaskCoachView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let taskID: UUID

    @State private var firstStep = ""
    @State private var ifCue = ""
    @State private var minutes = 5
    @State private var activeUntil: Date?
    @State private var showingHelp = false
    @State private var didLoad = false
    @State private var newStep = ""
    @State private var editingStepID: UUID?
    @State private var editStepText = ""
    @State private var editWaitMinutes = 0
    @State private var editDependencyID: UUID? = nil
    @State private var newWaitMinutes = 0
    @State private var showingStepEditor = false
    @State private var planMessage = ""
    @State private var planSaved = false
    @FocusState private var editingPlan: Bool

    private var task: TaskItem? { state.tasks.first(where: { $0.id == taskID }) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                KWorldHeader(kicker: "DEIN FOKUS", title: "Ein Schritt reicht.", subtitle: "Zerlegen, starten und ohne Druck weitermachen.", icon: "scope", world: KWorld(state.settings.theme))
                if let task {
                    Panel {
                        Label("Dein Vorhaben", systemImage: "flag.checkered").font(.headline)
                        Text(task.title).font(.title2.bold())
                        Text("Du musst nicht alles schaffen. Wir machen nur den Einstieg leichter.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Panel {
                        Label("1 · Der winzigste nächste Schritt", systemImage: "figure.walk").font(.headline)
                        Text("Was könntest du in weniger als zwei Minuten anfangen?")
                            .font(.subheadline).foregroundStyle(.secondary)
                        if !task.steps.isEmpty {
                            Menu {
                                ForEach(task.steps) { step in
                                    Button {
                                        firstStep = step.text
                                        planMessage = ""
                                        saveFirstStepSelection()
                                    } label: {
                                        if firstStep == step.text {
                                            Label(step.text, systemImage: "checkmark")
                                        } else {
                                            Text(step.text)
                                        }
                                    }
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "figure.walk")
                                    Text(firstStep.isEmpty ? "Einstiegsschritt auswählen" : "Mein Einstieg: \(firstStep)")
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.up.chevron.down")
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.bordered)
                            Text("Wähle einen vorhandenen Schritt für deinen Wenn-Dann-Plan. Du musst ihn nicht erneut eingeben.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if !firstStep.isEmpty {
                            Text("Bisheriger Einstieg: \(firstStep)")
                                .font(.subheadline)
                            Text("Füge unten einen Schritt hinzu, um einen neuen Einstieg auszuwählen.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if !task.steps.isEmpty {
                            ForEach(task.steps) { step in
                                HStack(spacing: 10) {
                                    Button {
                                        guard let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
                                              let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) else { return }
                                        state.tasks[ti].steps[si].done.toggle()
                                    } label: {
                                        Image(systemName: step.done ? "checkmark.circle.fill" : "circle")
                                    }.buttonStyle(.borderless)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(step.text).strikethrough(step.done)
                                        if let wait = step.waitMinutes, wait > 0 {
                                            Label("Einwirkzeit: \(wait) Min.", systemImage: "hourglass")
                                                .font(.caption2).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Button {
                                        editingStepID = step.id
                                        editStepText = step.text
                                        editWaitMinutes = step.waitMinutes ?? 0
                                        editDependencyID = step.waitsForStepID
                                        showingStepEditor = true
                                    } label: { Image(systemName: "pencil") }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Schritt bearbeiten")
                                    Button(role: .destructive) {
                                        guard let ti = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
                                        state.tasks[ti].steps.removeAll { $0.id == step.id }
                                    } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
                                }
                            }
                            let completed = task.steps.filter { $0.done }.count
                            let fraction = Double(completed) / Double(task.steps.count)
                            HStack {
                                Text("\(completed) von \(task.steps.count) erledigt")
                                Spacer()
                                Text("\(Int((fraction * 100).rounded())) %")
                                    .fontWeight(.semibold)
                            }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            ProgressView(value: fraction)
                                .tint(.accentColor)
                                .accessibilityLabel("Fortschritt")
                                .accessibilityValue("\(Int((fraction * 100).rounded())) Prozent")
                        }
                        TextField("Neuen Schritt hinzufügen", text: $newStep)
                            .textFieldStyle(.roundedBorder)
                        StepWaitPicker(minutes: $newWaitMinutes)
                        Button {
                            addStep()
                        } label: { Label("Schritt hinzufügen", systemImage: "plus.circle.fill") }
                            .buttonStyle(.borderedProminent)
                            .disabled(newStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button("Passende Schritte vorschlagen") { suggestSteps() }
                            .buttonStyle(.bordered)
                    }
                    Panel {
                        Label("2 · An einen Auslöser knüpfen", systemImage: "arrow.triangle.branch").font(.headline)
                        Text("Wenn …, dann beginne ich mit meinem ersten Schritt.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        TextField("z. B. wenn mein Kaffee leer ist", text: $ifCue, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .focused($editingPlan)
                            .onChange(of: ifCue) { _, _ in
                                planMessage = ""
                            }
                        if !ifCue.isEmpty && !firstStep.isEmpty {
                            Text("Wenn \(ifCue), dann: \(firstStep).")
                                .font(.subheadline.weight(.medium))
                        }
                        Button {
                            if savePlan(requireBoth: true) {
                                editingPlan = false
                            }
                        } label: {
                            Label("Wenn-Dann-Plan speichern", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        if !planMessage.isEmpty {
                            Label(planMessage, systemImage: planSaved ? "checkmark.circle.fill" : "exclamationmark.circle")
                                .font(.subheadline)
                                .foregroundStyle(planSaved ? Color.green : Color.orange)
                        }
                    }
                    Panel {
                        Label("3 · Nur kurz starten", systemImage: "timer").font(.headline)
                        Picker("Fokuszeit", selection: $minutes) {
                            Text("2 Min").tag(2)
                            Text("5 Min").tag(5)
                            Text("10 Min").tag(10)
                        }.pickerStyle(.segmented)
                        if let activeUntil {
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                let left = max(0, Int(ceil(activeUntil.timeIntervalSince(context.date))))
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(left == 0 ? "Zeit ist um – du entscheidest, wie es weitergeht." : "Noch \(left / 60):\(String(format: "%02d", left % 60))")
                                        .font(.title3.monospacedDigit().bold())
                                    ProgressView(value: Double(max(0, minutes * 60 - left)), total: Double(minutes * 60))
                                }
                            }
                            Button("Fokusphase beenden") { self.activeUntil = nil }
                                .buttonStyle(.bordered)
                        } else {
                            Button {
                                _ = savePlan()
                                activeUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
                            } label: {
                                Label("Jetzt \(minutes) Minuten anfangen", systemImage: "play.fill")
                                    .frame(maxWidth: .infinity)
                            }.buttonStyle(.borderedProminent)
                        }
                        Text("Der Timer funktioniert, solange dieser Bildschirm aktiv ist. Er sendet keine Hintergrund-Benachrichtigung.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Panel {
                        Label("Du kommst gerade nicht weiter?", systemImage: "hand.raised").font(.headline)
                        Button("Blockade-Hilfe öffnen") { showingHelp = true }
                            .buttonStyle(.bordered)
                        Button {
                            state.completeTask(id: taskID)
                            dismiss()
                        } label: { Label("Aufgabe abgeschlossen", systemImage: "checkmark.circle.fill") }
                            .buttonStyle(.bordered)
                    }
                } else {
                    ContentUnavailableView("Aufgabe nicht mehr vorhanden", systemImage: "checkmark.circle")
                }
            }.padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Aufgaben-Coach")
        .kompassCanvas()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadPlan() }
        .sheet(isPresented: $showingHelp) { BlockadeHelpView() }
        .sheet(isPresented: $showingStepEditor) {
            NavigationStack {
                Form {
                    TextField("Schritt", text: $editStepText)
                    StepWaitPicker(minutes: $editWaitMinutes)
                    if let task {
                        Picker("Warten auf Einwirkzeit von", selection: $editDependencyID) {
                            Text("Keine Abhängigkeit").tag(UUID?.none)
                            ForEach(task.steps.filter { $0.id != editingStepID && ($0.waitMinutes ?? 0) > 0 }) { source in
                                Text(source.text).tag(Optional(source.id))
                            }
                        }
                        Text("Nur dieser Schritt wartet auf den ausgewählten Timer. Andere Schritte bleiben frei.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Eine Einwirkzeit startet erst, wenn du sie im Fokusmodus aktivierst.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .navigationTitle("Schritt bearbeiten")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { showingStepEditor = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Speichern") { saveEditedStep(); showingStepEditor = false }
                            .disabled(editStepText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .presentationDetents([.medium])
        }
            .kompassKeyboardDone()
    }

    private func saveEditedStep() {
        let text = editStepText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              let id = editingStepID,
              let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
              let si = state.tasks[ti].steps.firstIndex(where: { $0.id == id }) else { return }
        var updated = state.tasks[ti]
        let oldText = updated.steps[si].text
        updated.steps[si].text = text
        updated.steps[si].waitMinutes = editWaitMinutes > 0 ? editWaitMinutes : nil
        if updated.steps[si].waitsForStepID != editDependencyID { updated.steps[si].manuallyReleased = false }
        updated.steps[si].waitsForStepID = editDependencyID

        if updated.firstStep == oldText {
            updated.firstStep = text
            firstStep = text
        }
        state.tasks[ti] = updated
        planMessage = ""
    }

    private func loadPlan() {
        guard !didLoad, let task else { return }
        didLoad = true
        // Alte Wenn-Dann-Pläne unverändert laden; keine automatische Neuauswahl.
        firstStep = task.firstStep ?? ""
        ifCue = task.ifCue ?? ""
    }
    private func addStep() {
        let text = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let index = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        state.tasks[index].steps.append(CoachStep(text: text, waitMinutes: newWaitMinutes > 0 ? newWaitMinutes : nil))
        newWaitMinutes = 0
        newStep = ""
    }
    private func suggestSteps() {
        guard let index = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        let title = state.tasks[index].title.lowercased()
        let ideas: [String]
        if title.contains("bad") || title.contains("putz") {
            ideas = ["Putzmittel und Lappen holen", "Waschbecken reinigen", "Spiegel abwischen", "Toilette reinigen", "Boden wischen"]
        } else if title.contains("wäsche") || title.contains("wasch") {
            ideas = ["Wäsche zusammensuchen", "Nach Farben sortieren", "Maschine beladen", "Waschprogramm starten"]
        } else if title.contains("aufräum") || title.contains("ordnung") {
            ideas = ["Einen kleinen Bereich auswählen", "Müll einsammeln", "Dinge an ihren Platz legen", "Fläche kurz abwischen"]
        } else {
            ideas = ["Material bereitlegen", "Den kleinsten ersten Schritt wählen", "Zwei Minuten anfangen", "Prüfen, was als Nächstes nötig ist"]
        }
        let existing = Set(state.tasks[index].steps.map { $0.text.lowercased() })
        state.tasks[index].steps.append(contentsOf: ideas.filter { !existing.contains($0.lowercased()) }.map { CoachStep(text: $0) })
    }
    private func saveFirstStepSelection() {
        guard let index = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        var updatedTask = state.tasks[index]
        updatedTask.firstStep = firstStep.isEmpty ? nil : firstStep
        state.tasks[index] = updatedTask
        state.save()
    }

    @discardableResult
    private func savePlan(requireBoth: Bool = false) -> Bool {
        let step = firstStep.trimmingCharacters(in: .whitespacesAndNewlines)
        let cue = ifCue.trimmingCharacters(in: .whitespacesAndNewlines)

        if requireBoth && (step.isEmpty || cue.isEmpty) {
            planSaved = false
            planMessage = "Bitte zuerst den Auslöser und den ersten Schritt eintragen."
            return false
        }

        guard let index = state.tasks.firstIndex(where: { $0.id == taskID }) else {
            planSaved = false
            planMessage = "Die Aufgabe wurde nicht gefunden. Der Plan wurde nicht gespeichert."
            return false
        }

        // Das gesamte Aufgabenelement zurückschreiben, damit @Published
        // zuverlässig eine Änderung des Arrays registriert.
        var updatedTask = state.tasks[index]
        updatedTask.firstStep = step.isEmpty ? nil : step
        updatedTask.ifCue = cue.isEmpty ? nil : cue
        state.tasks[index] = updatedTask
        state.save()

        if requireBoth {
            planSaved = true
            planMessage = "Wenn-Dann-Plan gespeichert. Du kannst ihn später erneut öffnen."
        }
        return true
    }
}

struct BlockadeHelpView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selected = 0
    private let choices: [(String, String, String)] = [
        ("Alles ist zu viel", "Verkleinern", "Schreib nur eine einzige Handlung auf, die weniger als zwei Minuten dauert. Den Rest darfst du ignorieren."),
        ("Ich weiß nicht, wie", "Klären", "Schreib auf, was dir fehlt: Information, Material oder eine Entscheidung. Suche nur die allererste Antwort."),
        ("Ich bin abgelenkt", "Umgebung vereinfachen", "Lege eine Ablenkung außer Reichweite und mach den ersten benötigten Gegenstand sichtbar."),
        ("Ich habe keine Energie", "Sanfter Einstieg", "Prüfe zunächst deine Grundbedürfnisse. Du darfst pausieren oder eine leichtere Alternative wählen."),
        ("Ich habe Angst, es falsch zu machen", "Gut genug reicht", "Erlaub dir eine unfertige erste Version. Entscheide erst danach, ob du weiterarbeiten möchtest.")
    ]
    var body: some View {
        NavigationStack {
            Form {
                Section("Was blockiert dich gerade am ehesten?") {
                    ForEach(choices.indices, id: \.self) { index in
                        Button {
                            selected = index
                        } label: {
                            HStack {
                                Text(choices[index].0).foregroundStyle(.primary)
                                Spacer()
                                if selected == index { Image(systemName: "checkmark.circle.fill") }
                            }
                        }
                    }
                }
                Section(choices[selected].1) {
                    Text(choices[selected].2)
                    Text("Das ist eine alltagspraktische Strategie, keine medizinische Einschätzung.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Wieder ins Tun kommen")
        .kompassCanvas()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}
