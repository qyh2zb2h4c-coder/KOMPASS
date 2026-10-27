
import SwiftUI

// ADHS-orientierte Unterstützung für kleine, machbare Schritte.
struct TaskCoachView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    let taskID: UUID

    @State private var ifCue = ""
    @State private var minutes = 5
    @State private var activeUntil: Date?
    @State private var showingHelp = false
    @State private var didLoad = false
    @State private var newStep = ""
    @State private var confirmation = false

    private var task: TaskItem? {
        state.tasks.first { $0.id == taskID }
    }

    private var nextStep: String {
        guard let task else { return "" }

        if let step = task.steps.first(where: { !$0.done }) {
            return step.text
        }

        return task.steps.first?.text ?? ""
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let task {
                    Panel {
                        Label(
                            "Dein Vorhaben",
                            systemImage: "flag.checkered"
                        )
                        .font(.headline)

                        Text(task.title)
                            .font(.title2.bold())

                        Text(
                            "Du musst nicht alles schaffen. Wir machen nur den Einstieg leichter."
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }

                    Panel {
                        Label(
                            "1 · Deine kleinen Schritte",
                            systemImage: "figure.walk"
                        )
                        .font(.headline)

                        Text(
                            "Zerlege dein Vorhaben in kleine Schritte. Du kannst jeden Schritt einzeln abhaken."
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                        if !task.steps.isEmpty {
                            ForEach(task.steps) { step in
                                HStack(spacing: 12) {
                                    Button {
                                        toggleStep(step.id)
                                    } label: {
                                        Image(
                                            systemName: step.done
                                                ? "checkmark.circle.fill"
                                                : "circle"
                                        )
                                        .font(.title3)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel(
                                        step.done
                                            ? "Als offen markieren"
                                            : "Als erledigt markieren"
                                    )

                                    Text(step.text)
                                        .strikethrough(step.done)
                                        .foregroundStyle(
                                            step.done
                                                ? .secondary
                                                : .primary
                                        )

                                    Spacer(minLength: 4)

                                    Button(role: .destructive) {
                                        deleteStep(step.id)
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Schritt löschen")
                                }
                                .padding(.vertical, 4)
                            }

                            Text(
                                "\(task.steps.filter { $0.done }.count) von \(task.steps.count) erledigt"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)

                            ProgressView(
                                value: Double(
                                    task.steps.filter { $0.done }.count
                                ),
                                total: Double(task.steps.count)
                            )
                        } else {
                            Text(
                                "Noch keine Teilschritte vorhanden. Beginne mit einer einzigen kleinen Handlung."
                            )
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        }

                        TextField(
                            "Neuen Schritt hinzufügen",
                            text: $newStep,
                            axis: .vertical
                        )
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.done)
                        .onSubmit {
                            addStep()
                        }

                        Button {
                            addStep()
                        } label: {
                            Label(
                                "Schritt hinzufügen",
                                systemImage: "plus.circle.fill"
                            )
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(
                            newStep.trimmingCharacters(
                                in: .whitespacesAndNewlines
                            ).isEmpty
                        )

                        Button("Passende Schritte vorschlagen") {
                            suggestSteps()
                        }
                        .buttonStyle(.bordered)

                        if confirmation {
                            Label(
                                "Schritte hinzugefügt",
                                systemImage: "checkmark.circle.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(.green)
                        }
                    }

                    Panel {
                        Label(
                            "2 · An einen Auslöser knüpfen",
                            systemImage: "arrow.triangle.branch"
                        )
                        .font(.headline)

                        Text(
                            "Wann möchtest du mit deinem nächsten Schritt beginnen?"
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                        TextField(
                            "z. B. wenn mein Kaffee leer ist",
                            text: $ifCue,
                            axis: .vertical
                        )
                        .textFieldStyle(.roundedBorder)

                        if !ifCue.isEmpty && !nextStep.isEmpty {
                            Text(
                                "Wenn \(ifCue), dann: \(nextStep)."
                            )
                            .font(.subheadline.weight(.medium))
                        }

                        Button("Plan speichern") {
                            savePlan()
                        }
                        .buttonStyle(.bordered)
                    }

                    Panel {
                        Label(
                            "3 · Nur kurz starten",
                            systemImage: "timer"
                        )
                        .font(.headline)

                        Picker("Fokuszeit", selection: $minutes) {
                            Text("2 Min").tag(2)
                            Text("5 Min").tag(5)
                            Text("10 Min").tag(10)
                        }
                        .pickerStyle(.segmented)

                        if let activeUntil {
                            TimelineView(
                                .periodic(from: .now, by: 1)
                            ) { context in
                                let left = max(
                                    0,
                                    Int(
                                        ceil(
                                            activeUntil.timeIntervalSince(
                                                context.date
                                            )
                                        )
                                    )
                                )

                                VStack(
                                    alignment: .leading,
                                    spacing: 8
                                ) {
                                    Text(
                                        left == 0
                                            ? "Zeit ist um – du entscheidest, wie es weitergeht."
                                            : "Noch \(left / 60):\(String(format: "%02d", left % 60))"
                                    )
                                    .font(
                                        .title3.monospacedDigit().bold()
                                    )

                                    ProgressView(
                                        value: Double(
                                            max(0, minutes * 60 - left)
                                        ),
                                        total: Double(minutes * 60)
                                    )
                                }
                            }

                            Button("Fokusphase beenden") {
                                self.activeUntil = nil
                            }
                            .buttonStyle(.bordered)
                        } else {
                            Button {
                                savePlan()
                                activeUntil = Date()
                                    .addingTimeInterval(
                                        TimeInterval(minutes * 60)
                                    )
                            } label: {
                                Label(
                                    "Jetzt \(minutes) Minuten anfangen",
                                    systemImage: "play.fill"
                                )
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }

                        Text(
                            "Der Timer funktioniert, solange dieser Bildschirm aktiv ist. Er sendet keine Hintergrund-Benachrichtigung."
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Panel {
                        Label(
                            "Du kommst gerade nicht weiter?",
                            systemImage: "hand.raised"
                        )
                        .font(.headline)

                        Button("Blockade-Hilfe öffnen") {
                            showingHelp = true
                        }
                        .buttonStyle(.bordered)

                        Button {
                            guard let index = state.tasks.firstIndex(
                                where: { $0.id == taskID }
                            ) else {
                                return
                            }

                            state.tasks[index].done = true
                            dismiss()
                        } label: {
                            Label(
                                "Aufgabe abgeschlossen",
                                systemImage: "checkmark.circle.fill"
                            )
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    ContentUnavailableView(
                        "Aufgabe nicht mehr vorhanden",
                        systemImage: "checkmark.circle"
                    )
                }
            }
            .padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Aufgaben-Coach")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            loadPlan()
        }
        .sheet(isPresented: $showingHelp) {
            BlockadeHelpView()
        }
    }

    private func loadPlan() {
        guard !didLoad, let task else { return }

        didLoad = true
        ifCue = task.ifCue ?? ""
    }

    private func toggleStep(_ stepID: UUID) {
        guard let taskIndex = state.tasks.firstIndex(
            where: { $0.id == taskID }
        ),
        let stepIndex = state.tasks[taskIndex].steps.firstIndex(
            where: { $0.id == stepID }
        ) else {
            return
        }

        state.tasks[taskIndex].steps[stepIndex].done.toggle()
    }

    private func deleteStep(_ stepID: UUID) {
        guard let index = state.tasks.firstIndex(
            where: { $0.id == taskID }
        ) else {
            return
        }

        state.tasks[index].steps.removeAll {
            $0.id == stepID
        }
    }

    private func addStep() {
        let text = newStep.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !text.isEmpty,
              let index = state.tasks.firstIndex(
                where: { $0.id == taskID }
              ) else {
            return
        }

        state.tasks[index].steps.append(
            CoachStep(text: text)
        )

        newStep = ""
        confirmation = true
    }

    private func suggestSteps() {
        guard let index = state.tasks.firstIndex(
            where: { $0.id == taskID }
        ) else {
            return
        }

        let title = state.tasks[index].title.lowercased()
        let ideas: [String]

        if title.contains("bad") || title.contains("putz") {
            ideas = [
                "Putzmittel und Lappen holen",
                "Waschbecken reinigen",
                "Spiegel abwischen",
                "Toilette reinigen",
                "Boden wischen"
            ]
        } else if title.contains("wäsche")
                    || title.contains("wasch") {
            ideas = [
                "Wäsche zusammensuchen",
                "Nach Farben sortieren",
                "Maschine beladen",
                "Waschprogramm starten"
            ]
        } else if title.contains("aufräum")
                    || title.contains("ordnung") {
            ideas = [
                "Einen kleinen Bereich auswählen",
                "Müll einsammeln",
                "Dinge an ihren Platz legen",
                "Fläche kurz abwischen"
            ]
        } else {
            ideas = [
                "Material bereitlegen",
                "Den kleinsten ersten Schritt wählen",
                "Zwei Minuten anfangen",
                "Prüfen, was als Nächstes nötig ist"
            ]
        }

        let existing = Set(
            state.tasks[index].steps.map {
                $0.text.lowercased()
            }
        )

        let suggestions = ideas
            .filter {
                !existing.contains($0.lowercased())
            }
            .map {
                CoachStep(text: $0)
            }

        state.tasks[index].steps.append(
            contentsOf: suggestions
        )

        confirmation = !suggestions.isEmpty
    }

    private func savePlan() {
        guard let index = state.tasks.firstIndex(
            where: { $0.id == taskID }
        ) else {
            return
        }

        state.tasks[index].ifCue = ifCue
    }
}

struct BlockadeHelpView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selected = 0

    private let choices: [(String, String, String)] = [
        (
            "Alles ist zu viel",
            "Verkleinern",
            "Schreib nur eine einzige Handlung auf, die weniger als zwei Minuten dauert. Den Rest darfst du ignorieren."
        ),
        (
            "Ich weiß nicht, wie",
            "Klären",
            "Schreib auf, was dir fehlt: Information, Material oder eine Entscheidung. Suche nur die allererste Antwort."
        ),
        (
            "Ich bin abgelenkt",
            "Umgebung vereinfachen",
            "Lege eine Ablenkung außer Reichweite und mach den ersten benötigten Gegenstand sichtbar."
        ),
        (
            "Ich habe keine Energie",
            "Sanfter Einstieg",
            "Prüfe zunächst deine Grundbedürfnisse. Du darfst pausieren oder eine leichtere Alternative wählen."
        ),
        (
            "Ich habe Angst, es falsch zu machen",
            "Gut genug reicht",
            "Erlaub dir eine unfertige erste Version. Entscheide erst danach, ob du weiterarbeiten möchtest."
        )
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section(
                    "Was blockiert dich gerade am ehesten?"
                ) {
                    ForEach(
                        choices.indices,
                        id: \.self
                    ) { index in
                        Button {
                            selected = index
                        } label: {
                            HStack {
                                Text(choices[index].0)
                                    .foregroundStyle(.primary)

                                Spacer()

                                if selected == index {
                                    Image(
                                        systemName: "checkmark.circle.fill"
                                    )
                                }
                            }
                        }
                    }
                }

                Section(choices[selected].1) {
                    Text(choices[selected].2)

                    Text(
                        "Das ist eine alltagspraktische Strategie, keine medizinische Einschätzung."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Wieder ins Tun kommen")
            .toolbar {
                ToolbarItem(
                    placement: .confirmationAction
                ) {
                    Button("Fertig") {
                        dismiss()
                    }
                }
            }
        }
    }
}
