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

    private var task: TaskItem? { state.tasks.first(where: { $0.id == taskID }) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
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
                        TextField("z. B. Müllbeutel aus dem Schrank holen", text: $firstStep, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                        Button("Schritt speichern") { savePlan() }
                            .disabled(firstStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Panel {
                        Label("2 · An einen Auslöser knüpfen", systemImage: "arrow.triangle.branch").font(.headline)
                        Text("Wenn …, dann beginne ich mit meinem ersten Schritt.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        TextField("z. B. wenn mein Kaffee leer ist", text: $ifCue, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                        if !ifCue.isEmpty && !firstStep.isEmpty {
                            Text("Wenn \(ifCue), dann: \(firstStep).")
                                .font(.subheadline.weight(.medium))
                        }
                        Button("Plan speichern") { savePlan() }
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
                                savePlan()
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
                            guard let index = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
                            state.tasks[index].done = true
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
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadPlan() }
        .sheet(isPresented: $showingHelp) { BlockadeHelpView() }
    }

    private func loadPlan() {
        guard !didLoad, let task else { return }
        didLoad = true
        firstStep = task.firstStep ?? ""
        ifCue = task.ifCue ?? ""
    }
    private func savePlan() {
        guard let index = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        state.tasks[index].firstStep = firstStep
        state.tasks[index].ifCue = ifCue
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
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}
