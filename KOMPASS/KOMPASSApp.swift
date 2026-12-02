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


// Tappt man außerhalb eines aktiven Texteingabefelds, wird die Tastatur geschlossen.
// UIKit erkennt die Berührung, ohne SwiftUI-Buttons oder Scrollgesten abzufangen.
struct KOMPASSKeyboardTapDismiss: UIViewRepresentable {
    func makeUIView(context: Context) -> KeyboardTapHost {
        let view = KeyboardTapHost()
        return view
    }

    func updateUIView(_ uiView: KeyboardTapHost, context: Context) {}

    final class KeyboardTapHost: UIView, UIGestureRecognizerDelegate {
        private weak var installedWindow: UIWindow?
        private var recognizer: UITapGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard installedWindow !== window else { return }
            detach()
            guard let window else { return }
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
            tap.cancelsTouchesInView = false
            tap.delegate = self
            window.addGestureRecognizer(tap)
            installedWindow = window
            recognizer = tap
        }

        private func detach() {
            if let recognizer { installedWindow?.removeGestureRecognizer(recognizer) }
            recognizer = nil
            installedWindow = nil
        }

        deinit { detach() }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldReceive touch: UITouch) -> Bool {
            var view: UIView? = touch.view
            while let current = view {
                if current is UITextField || current is UITextView || current is UISearchBar {
                    return false
                }
                view = current.superview
            }
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        @objc private func tapped(_ sender: UITapGestureRecognizer) {
            guard sender.state == .ended else { return }
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil
            )
        }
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

struct Panel<Content: View>: View {
    @EnvironmentObject private var state: AppState
    @ViewBuilder let content: Content
    var body: some View {
        let world = KWorld(state.settings.theme)
        KGlassCard(world: world, padding: 20) {
            content
        }
    }
}

struct TodayView: View {
    @EnvironmentObject private var state: AppState
    @AppStorage("kompass.today.manualFocus.v1") private var usesManualFocus = false
    @AppStorage("kompass.today.focusIDs.v1") private var savedFocusIDs = ""
    @State private var showAddTask = false
    @State private var showFocusPicker = false
    @State private var showQuickThought = false
    @State private var showAllRoutines = false
    @AppStorage("kompass.today.energy.v1") private var energyLevel = "normal"
    @AppStorage("kompass.today.energyDay.v1") private var energyDay = ""

    private var todayKey: String { AppState.dayString(Date()) }
    private var effectiveEnergy: String {
        energyDay == todayKey ? energyLevel : "normal"
    }
    private var focusLimit: Int {
        switch effectiveEnergy {
        case "low": return 1
        case "high": return 3
        default: return 2
        }
    }
    private func selectEnergy(_ value: String) {
        energyLevel = value
        energyDay = todayKey
    }

    // Routinen bleiben von der manuellen Fokus-Auswahl unabhängig.
    // Durch die Berechnung aus dem aktuellen Datum erscheinen sie am Fälligkeitstag erneut.
    private var remaining: [TaskItem] {
        state.tasks.filter { $0.isAvailable && !($0.repeatEveryDays.map { $0 > 0 } ?? false) }
    }
    private var dueRoutines: [TaskItem] {
        state.tasks.filter { $0.isAvailable && ($0.repeatEveryDays.map { $0 > 0 } ?? false) }
            .sorted { ($0.nextDueDate ?? $0.created) < ($1.nextDueDate ?? $1.created) }
    }
    private var displayedRoutines: [TaskItem] {
        showAllRoutines ? dueRoutines : Array(dueRoutines.prefix(3))
    }
    private var selectedIDs: [UUID] {
        savedFocusIDs.split(separator: ",")
            .compactMap { UUID(uuidString: String($0)) }
            .filter { id in remaining.contains(where: { $0.id == id }) }
    }
    private var focusTasks: [TaskItem] {
        if !usesManualFocus { return Array(remaining.prefix(focusLimit)) }
        return Array(selectedIDs.compactMap { id in
            remaining.first(where: { $0.id == id })
        }.prefix(focusLimit))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                KOMPASSHero(themeName: state.settings.theme, focusCount: focusTasks.count, routineCount: dueRoutines.count)

                HStack(spacing: 12) {
                    Button { showQuickThought = true } label: {
                        Label("Gedanke", systemImage: "brain.head.profile")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button { showAddTask = true } label: {
                        Label("Aufgabe", systemImage: "plus.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
                .accessibilityElement(children: .contain)

                Panel {
                    Label("Gedankenfänger", systemImage: "square.and.pencil").font(.headline)
                    Text("Ein Gedanke, eine Frage oder etwas für deinen nächsten Termin?")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button { showQuickThought = true } label: {
                        Label("Schnell festhalten", systemImage: "plus.circle.fill")
                    }.buttonStyle(.borderedProminent)
                    NavigationLink("Zum Eingangskorb & Arzttermin") { ThoughtsView() }
                }

                Panel {
                    Label("Wie viel Energie hast du heute?", systemImage: "battery.50percent")
                        .font(.headline)
                    Picker("Deine Tagesform", selection: Binding(
                        get: { effectiveEnergy },
                        set: { selectEnergy($0) }
                    )) {
                        Text("Wenig").tag("low")
                        Text("Normal").tag("normal")
                        Text("Viel").tag("high")
                    }
                    .pickerStyle(.segmented)
                    Text("Heute zeigen wir dir zunächst \(focusLimit) \(focusLimit == 1 ? "Fokus-Aufgabe" : "Fokus-Aufgaben"). Deine übrigen Aufgaben und deine Auswahl bleiben erhalten.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Die Tagesform ist nur eine Anzeigehilfe und startet morgen wieder auf Normal.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Panel {
                    HStack {
                        Label("Dein Fokus", systemImage: "scope")
                            .font(.headline)
                        Spacer()
                        Button("Auswählen") { showFocusPicker = true }
                            .font(.subheadline)
                    }
                    Text(usesManualFocus
                         ? "Deine eigene Fokus-Auswahl. Du kannst sie jederzeit ändern."
                         : "Vorschläge aus deinen offenen Aufgaben. Du musst nicht alle schaffen.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if focusTasks.isEmpty {
                        Text(remaining.isEmpty
                             ? "Gerade ist keine Aufgabe offen. Eine Pause ist auch okay."
                             : "Noch kein Fokus ausgewählt. Du kannst bis zu drei Aufgaben auswählen.")
                            .foregroundStyle(.secondary)
                        Button(remaining.isEmpty ? "Aufgabe hinzufügen" : "Fokus auswählen") {
                            if remaining.isEmpty { showAddTask = true }
                            else { showFocusPicker = true }
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        ForEach(focusTasks) { task in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .top, spacing: 10) {
                                    Button { toggle(task) } label: {
                                        Image(systemName: "circle")
                                            .font(.title2)
                                            .frame(width: 28, height: 28)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("\(task.title) erledigen")

                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(task.title)
                                            .font(.body.weight(.semibold))
                                            .fixedSize(horizontal: false, vertical: true)
                                        if let step = task.firstStep,
                                           !step.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                            Text("Einstieg: \(step)")
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                NavigationLink {
                                    TaskCoachView(taskID: task.id)
                                } label: {
                                    Label("Schritte planen", systemImage: "list.bullet.rectangle")
                                }
                                .font(.subheadline)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 6)
                            if task.id != focusTasks.last?.id { Divider() }
                        }
                    }
                    if !remaining.isEmpty {
                        Text("\(remaining.count) offene \(remaining.count == 1 ? "Aufgabe" : "Aufgaben") insgesamt · Alle unter „Aufgaben“")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Panel {
                    HStack {
                        Label("Heute anstehend", systemImage: "repeat")
                            .font(.headline)
                        Spacer()
                        Text("\(dueRoutines.count) \(dueRoutines.count == 1 ? "Routine" : "Routinen")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if dueRoutines.isEmpty {
                        Text("Für heute stehen keine Routinen an.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Das sind Vorschläge für heute – kein zusätzlicher Leistungsdruck.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        ForEach(displayedRoutines) { task in
                            VStack(alignment: .leading, spacing: 9) {
                                HStack(alignment: .top, spacing: 10) {
                                    Button {
                                        state.completeTask(id: task.id)
                                    } label: {
                                        Image(systemName: "circle")
                                            .font(.title2)
                                            .frame(width: 28, height: 28)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Routine \(task.title) erledigen")
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(task.title)
                                            .font(.body.weight(.semibold))
                                            .fixedSize(horizontal: false, vertical: true)
                                        if let days = task.repeatEveryDays, days > 0 {
                                            Text(days == 1 ? "Täglich" : "Alle \(days) Tage")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                NavigationLink {
                                    TaskCoachView(taskID: task.id)
                                } label: {
                                    Label("Schritte planen", systemImage: "list.bullet.rectangle")
                                }
                                .font(.subheadline)
                            }
                            .padding(.vertical, 6)
                            if task.id != displayedRoutines.last?.id { Divider() }
                        }
                        if dueRoutines.count > 3 {
                            Button(showAllRoutines ? "Weniger anzeigen" : "Alle \(dueRoutines.count) Routinen anzeigen") {
                                showAllRoutines.toggle()
                            }
                            .font(.subheadline.weight(.medium))
                        }
                    }
                }

                Panel {
                    Label("Medikation", systemImage: "pills").font(.headline)
                    Text(state.takenToday ? "Für heute als eingenommen markiert." : "Heute noch nicht als eingenommen markiert.")
                    if state.settings.stock <= state.settings.refillThreshold {
                        Label("Vorrat niedrig: Folgerezept prüfen", systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                    NavigationLink("Zur Medikamentenübersicht") { MedicationView() }
                }

                Panel {
                    Label("Raum für dich", systemImage: "heart.fill").font(.headline)
                    Text("Du kannst Gedanken oder Gefühle festhalten – ohne daraus gleich eine Aufgabe machen zu müssen.")
                        .foregroundStyle(.secondary)
                    NavigationLink("Zum Wohlbefinden") { WellbeingView() }
                }
            }
            .padding()
        }
        .background(Color.clear)
        .navigationTitle("Heute")
        .kompassCanvas()
        .toolbar {
            Button { showAddTask = true } label: { Image(systemName: "plus") }
                .accessibilityLabel("Aufgabe hinzufügen")
        }
        .sheet(isPresented: $showAddTask) { AddTaskSheet() }
        .sheet(isPresented: $showFocusPicker) { focusPicker }
        .sheet(isPresented: $showQuickThought) { QuickThoughtSheet() }
    }

    private var focusPicker: some View {
        NavigationStack {
            List {
                Section {
                    if remaining.isEmpty {
                        Text("Es gibt noch keine offenen Aufgaben.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(remaining) { task in
                            let chosen = selectedIDs.contains(task.id) && usesManualFocus
                            Button {
                                toggleSelection(task.id)
                            } label: {
                                HStack {
                                    Text(task.title)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(chosen ? Color.accentColor : Color.secondary)
                                }
                            }
                            .disabled(!chosen && usesManualFocus && selectedIDs.count >= 3)
                        }
                    }
                } header: {
                    Text("Bis zu drei Aufgaben")
                } footer: {
                    Text("Die Auswahl wird auf diesem iPhone gespeichert. Erledigte Aufgaben verschwinden aus dem Fokus, bleiben aber in deiner Aufgabenliste.")
                }
                Section {
                    Button("Automatische Vorschläge verwenden") {
                        usesManualFocus = false
                        showFocusPicker = false
                    }
                }
            }
            .navigationTitle("Fokus auswählen")
        .kompassCanvas()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { showFocusPicker = false }
                }
            }
        }
    }

    private func toggleSelection(_ id: UUID) {
        var ids = usesManualFocus ? selectedIDs : []
        if let index = ids.firstIndex(of: id) {
            ids.remove(at: index)
        } else if ids.count < 3 {
            ids.append(id)
        }
        savedFocusIDs = ids.map(\.uuidString).joined(separator: ",")
        usesManualFocus = true
    }

    private func toggle(_ task: TaskItem) {
        state.completeTask(id: task.id)
    }
}

struct TasksView: View {
    @EnvironmentObject private var state: AppState
    @State private var adding = false
    @State private var editingTaskID: UUID?
    @State private var showingEditor = false
    @State private var schedulingRoutineID: UUID?
    @State private var showingSchedule = false
    @State private var schedulingTaskID: UUID?
    @State private var showingTaskSchedule = false
    @State private var skipCandidateID: UUID?
    @State private var showingSkipConfirmation = false
    @State private var reminderTaskID: UUID?
    @State private var showingReminder = false
    var body: some View {
        List {
            Section {
                KR1HeroFrame {
                    KR1Brow(text: "DEIN ARBEITSRAUM")
                    Text("Alles an einem Platz.")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Hier darfst du planen, erinnern und verändern.")
                        .font(.subheadline).foregroundStyle(KR1Palette.silver)
                }
                .listRowBackground(Color.clear)
            }
            Section {
                if state.tasks.isEmpty {
                    ContentUnavailableView("Alles frei", systemImage: "checkmark.circle", description: Text("Starte mit einer einzigen kleinen Aufgabe."))
                }
                ForEach(state.tasks) { task in
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 13) {
                        Button {
                            state.completeTask(id: task.id)
                        } label: {
                            Image(systemName: task.done ? "checkmark.circle.fill" : (task.isAvailable ? "circle" : "clock")).font(.title3)
                        }.buttonStyle(.plain)
                        .disabled(!task.isAvailable && !task.done)
                        .accessibilityLabel(task.done ? "Als offen markieren" : (task.isAvailable ? "Als erledigt markieren" : "Noch nicht geplant"))
                        NavigationLink {
                            TaskCoachView(taskID: task.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(task.title).strikethrough(task.done).foregroundStyle(task.done ? .secondary : .primary)
                                if task.routinePaused {
                                    Label("Pausiert", systemImage: "pause.circle")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                if let days = task.repeatEveryDays, days > 0 {
                                    Text(days == 1 ? "Täglich" : (days == 7 ? "Wöchentlich" : "Alle \(days) Tage"))
                                        .font(.caption).foregroundStyle(.secondary)
                                    if let due = task.nextDueDate, due > Date() {
                                        Text("Wieder fällig: \(due.formatted(date: .abbreviated, time: .omitted))")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                if task.repeatEveryDays == nil, let due = task.nextDueDate, !task.done {
                                    Text("Geplant: \(due.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                if let step = task.firstStep, !step.isEmpty {
                                    Text("Erster Schritt: " + step).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }.padding(.vertical, 6)
                        }
                        }
                        Button {
                            editingTaskID = task.id
                            showingEditor = true
                        } label: {
                            Label("Aufgabe / Routine bearbeiten", systemImage: "pencil")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .accessibilityLabel("Aufgabe oder Routine bearbeiten")
                        if true {
                            Button {
                                reminderTaskID = task.id
                                showingReminder = true
                            } label: {
                                Label((task.repeatEveryDays != nil ? (task.routineReminderHour != nil || !task.routineAdditionalReminderMinutes.isEmpty || task.snoozedReminderAt != nil) : (task.reminderAt != nil || !task.additionalReminderDates.isEmpty || task.snoozedReminderAt != nil)) ? "Erinnerung ändern" : "Erinnerung einstellen", systemImage: "bell")
                                    .font(.subheadline)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        if task.repeatEveryDays == nil && !task.done {
                            Button {
                                schedulingTaskID = task.id
                                showingTaskSchedule = true
                            } label: {
                                Label(task.nextDueDate == nil ? "Tag festlegen" : "Verschieben / Planung", systemImage: "calendar.badge.clock")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        if task.repeatEveryDays != nil {
                            HStack(spacing: 10) {
                                Button {
                                    schedulingRoutineID = task.id
                                    showingSchedule = true
                                } label: {
                                    Label("Verschieben", systemImage: "calendar.badge.clock")
                                }
                                .buttonStyle(.bordered)
                                Button {
                                    skipCandidateID = task.id
                                    showingSkipConfirmation = true
                                } label: {
                                    Label("Überspringen", systemImage: "forward.end")
                                }
                                .buttonStyle(.bordered)
                                .disabled(!task.isAvailable)
                            }
                            .font(.caption)
                            .controlSize(.small)
                            .disabled(task.routinePaused)
                        }
                    }
                }.onDelete { offsets in state.tasks.remove(atOffsets: offsets) }
            } header: { Text("Deine Schritte") } footer: { Text("Tippe auf den Kreis zum Abhaken oder öffne „Schritte planen“, um Teilschritte zu bearbeiten und zu sortieren. Wische zum Löschen.") }
        }
        .navigationTitle("Aufgaben")
        .kompassCanvas()
        .toolbar { Button { adding = true } label: { Image(systemName: "plus") } }
        .sheet(isPresented: $adding) { AddTaskSheet() }
        .sheet(isPresented: $showingReminder) {
            if let id = reminderTaskID { TaskReminderSheet(taskID: id) }
        }
        .sheet(isPresented: $showingEditor) {
            if let id = editingTaskID { EditTaskSheet(taskID: id) }
        }
        .sheet(isPresented: $showingTaskSchedule) {
            if let id = schedulingTaskID { PlanOneTimeTaskSheet(taskID: id) }
        }
        .sheet(isPresented: $showingSchedule) {
            if let id = schedulingRoutineID {
                PostponeRoutineSheet(taskID: id)
            }
        }
        .confirmationDialog("Diesen Routinedurchgang überspringen?", isPresented: $showingSkipConfirmation) {
            Button("Durchgang überspringen") {
                if let id = skipCandidateID { _ = state.skipRoutine(id: id) }
                skipCandidateID = nil
            }
            Button("Abbrechen", role: .cancel) { skipCandidateID = nil }
        } message: {
            Text("Es wird nichts als erledigt gezählt. Der nächste Durchgang wird ab heute geplant; vorhandene Teilschritt-Häkchen werden zurückgesetzt.")
        }
    }
}

// Einmalige Aufgaben nutzen das vorhandene optionale nextDueDate-Feld.
// Kein neues Backupfeld und keine Änderung an Routinen erforderlich.
struct PlanOneTimeTaskSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let taskID: UUID
    @State private var date = Calendar.current.startOfDay(for: Date())
    @State private var hasDate = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Wann passt es?") {
                    Toggle("Für einen Tag planen", isOn: $hasDate)
                    if hasDate {
                        DatePicker("Geplant für", selection: $date, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                        HStack {
                            Button("Heute") { date = Calendar.current.startOfDay(for: Date()) }
                            Spacer()
                            Button("Morgen") { date = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date())) ?? Date() }
                        }
                    }
                    Text("Ohne Datum bleibt die Aufgabe jederzeit verfügbar. Eine spätere Planung blendet sie bis zu diesem Tag aus dem Tagesfokus aus.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Aufgabe planen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        guard let i = state.tasks.firstIndex(where: { $0.id == taskID }),
                              state.tasks[i].repeatEveryDays == nil, !state.tasks[i].done else { return }
                        state.tasks[i].nextDueDate = hasDate ? Calendar.current.startOfDay(for: date) : nil
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let item = state.tasks.first(where: { $0.id == taskID }) {
                    hasDate = item.nextDueDate != nil
                    date = max(Calendar.current.startOfDay(for: Date()), item.nextDueDate ?? Date())
                }
            }
        }
        .presentationDetents([.medium])
    }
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

struct WellbeingView: View {
    @EnvironmentObject private var state: AppState
    @State private var selectedMood: Int? = nil
    @State private var searchText = ""
    @State private var entryToEdit: JournalEntry? = nil
    @State private var entryForAdvice: JournalEntry? = nil
    @State private var title = ""
    @State private var note = ""
    @State private var showSaved = false
    // J1: Nur der ausdrücklich ausgewählte Journaleintrag darf gelöscht werden.
    @State private var journalEntryToDelete: JournalEntry? = nil
    @ObservedObject private var calendarStore = CalendarStore.shared
    @State private var journalEntryToLink: UUID? = nil

    private let icons = ["😞", "😕", "😐", "🙂", "😊"]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                KWorldHeader(kicker: "WIE GEHT ES DIR?", title: "Raum für dich.", subtitle: "Hier zählt dein Gefühl. Nicht deine Leistung.", icon: "heart.text.square", world: KWorld(state.settings.theme))
                KR1HeroFrame {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 9) {
                            KR1Brow(text: "DEIN GESCHÜTZTER MOMENT")
                            Text("Alles darf sein.")
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("Du entscheidest, was du teilen möchtest – und wann.")
                                .font(.subheadline).foregroundStyle(KR1Palette.silver)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "heart.text.square.fill")
                            .font(.system(size: 45, weight: .ultraLight))
                            .foregroundStyle(KR1Palette.pink)
                            .shadow(color: KR1Palette.pink.opacity(0.49), radius: 18)
                    }
                }
                Panel {
                    KR1Brow(text: "GEFÜHL IST KEINE PFLICHT")
                    Text("Wie geht es dir gerade? (optional)").font(.title3.bold())
                    Text("Du kannst auch einfach schreiben, ohne eine Stimmung auszuwählen.")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        ForEach(1...5, id: \.self) { n in
                            Button { selectedMood = selectedMood == n ? nil : n } label: {
                                Text(icons[n - 1]).font(.largeTitle)
                                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                                    .background(selectedMood == n ? KR1Palette.violet.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 15))
                                    .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(selectedMood == n ? KR1Palette.pink.opacity(0.8) : .clear, lineWidth: 1.4))
                            }.buttonStyle(.plain).accessibilityLabel("Stimmung \(n) von 5")
                        }
                    }
                    TextField("Überschrift (optional)", text: $title)
                        .textFieldStyle(.roundedBorder)
                    TextField("Was beschäftigt dich?", text: $note, axis: .vertical)
                        .lineLimit(4...8).textFieldStyle(.roundedBorder)
                    Button("Eintrag speichern") {
                        state.journal.insert(JournalEntry(mood: selectedMood, title: title.trimmingCharacters(in: .whitespacesAndNewlines), body: note.trimmingCharacters(in: .whitespacesAndNewlines)), at: 0)
                        title = ""; note = ""; selectedMood = nil; showSaved = true
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Panel {
                    Label("Gedanken & nächster Termin", systemImage: "square.and.pencil")
                        .font(.headline)
                    NavigationLink("Gedankenfänger öffnen") { ThoughtsView() }
                }
                Panel {
                    Label("Für schwierige Momente", systemImage: "leaf").font(.headline)
                    Text("1. Benenne, was du gerade fühlst.\n2. Frag dich: Was brauche ich jetzt?\n3. Wähle eine kleine, freundliche Handlung.\n4. Du musst nicht alles sofort lösen.")
                    Text("Diese Übungen sind keine Therapie und keine Krisenversorgung.").font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Text("Dein Journal").font(.headline)
                    Spacer()
                    NavigationLink {
                        JournalAIArchiveView()
                    } label: {
                        Label("Frühere KI-Chats", systemImage: "archivebox")
                            .font(.caption)
                    }
                }
                if !state.journal.isEmpty {
                    TextField("Einträge durchsuchen", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                    ForEach(state.journal.filter { entry in
                        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        entry.title.localizedCaseInsensitiveContains(searchText) ||
                        entry.body.localizedCaseInsensitiveContains(searchText)
                    }.sorted { $0.date > $1.date }) { entry in
                        Panel {
                            HStack {
                                if let mood = entry.mood, (1...5).contains(mood) {
                                    Text(icons[mood - 1])
                                }
                                Text(entry.date, style: .date).font(.caption)
                                Spacer()
                                Menu {
                                    Button {
                                        updateJournal(entry.id) { $0.markedForDoctor.toggle() }
                                    } label: {
                                        Label(entry.markedForDoctor ? "Vormerkung entfernen" : "Für Arztgespräch vormerken", systemImage: "bookmark")
                                    }
                                    Button {
                                        journalEntryToLink = entry.id
                                    } label: {
                                        Label("Mit Termin verknüpfen", systemImage: "calendar.badge.plus")
                                    }
                                    if entry.linkedAppointmentID != nil {
                                        Button {
                                            updateJournal(entry.id) { $0.linkedAppointmentID = nil }
                                        } label: {
                                            Label("Terminverknüpfung lösen", systemImage: "link.badge.minus")
                                        }
                                    }
                                    Divider()
                                    Button {
                                        entryToEdit = entry
                                    } label: {
                                        Label("Eintrag bearbeiten", systemImage: "pencil")
                                    }
                                    Button(role: .destructive) {
                                        journalEntryToDelete = entry
                                    } label: {
                                        Label("Eintrag löschen", systemImage: "trash")
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .font(.title3)
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Rectangle())
                                }
                                .accessibilityLabel("Optionen für Journaleintrag vom \(entry.date.formatted(date: .abbreviated, time: .omitted))")
                            }
                            if entry.markedForDoctor {
                                Label("Für Arztgespräch vorgemerkt", systemImage: "bookmark.fill")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if let appointmentID = entry.linkedAppointmentID {
                                if let appointment = calendarStore.entries.first(where: { $0.id == appointmentID }) {
                                    Label("Termin: \(appointment.title) · \(appointment.start.formatted(date: .abbreviated, time: .shortened))", systemImage: "calendar")
                                        .font(.caption).foregroundStyle(.secondary)
                                } else {
                                    Label("Zugeordneter Termin nicht mehr vorhanden", systemImage: "calendar.badge.exclamationmark")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            if !entry.title.isEmpty { Text(entry.title).font(.headline) }
                            if !entry.body.isEmpty { Text(entry.body) }
                            Button {
                                entryForAdvice = entry
                            } label: {
                                Label(entry.adviceMessages.isEmpty ? "Rat von KI" : "KI-Gespräch öffnen",
                                      systemImage: "sparkles")
                            }
                            .buttonStyle(.bordered)
                            .accessibilityHint("Nur auf deinen Tastendruck. Zunächst wird kein Text übertragen.")
                        }
                    }
                }
            }.padding()
        }.background(Color.clear)
            .navigationTitle("Wohlbefinden")
        .kompassCanvas()
            .alert("Gespeichert", isPresented: $showSaved) { Button("Okay", role: .cancel) {} }
            .alert("Journaleintrag löschen?", isPresented: Binding(
                get: { journalEntryToDelete != nil },
                set: { if !$0 { journalEntryToDelete = nil } }
            )) {
                Button("Eintrag löschen", role: .destructive) {
                    if let id = journalEntryToDelete?.id,
                       let index = state.journal.firstIndex(where: { $0.id == id }) {
                        // Die bestehende @Published-Speicherung übernimmt den Persistenzschritt.
                        state.journal.remove(at: index)
                    }
                    journalEntryToDelete = nil
                }
                Button("Abbrechen", role: .cancel) {
                    journalEntryToDelete = nil
                }
            } message: {
                if let entry = journalEntryToDelete {
                    Text("Der Eintrag vom \(entry.date.formatted(date: .abbreviated, time: .omitted)) wird aus deinem aktuellen Journal entfernt. Das lässt sich in KOMPASS nicht rückgängig machen. Vorhandene externe Backups bleiben unverändert.")
                }
            }
            .sheet(isPresented: Binding(
                get: { journalEntryToLink != nil },
                set: { if !$0 { journalEntryToLink = nil } }
            )) {
                NavigationStack {
                    List {
                        Section {
                            if calendarStore.entries.isEmpty {
                                Text("Noch keine Termine vorhanden. Du kannst den Eintrag stattdessen für ein Arztgespräch vormerken.")
                                    .foregroundStyle(.secondary)
                            }
                            ForEach(calendarStore.entries.sorted { $0.start < $1.start }) { appointment in
                                Button {
                                    if let id = journalEntryToLink {
                                        updateJournal(id) { $0.linkedAppointmentID = appointment.id }
                                    }
                                    journalEntryToLink = nil
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(appointment.title)
                                        Text(appointment.start.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        } header: {
                            Text("Termin bewusst auswählen")
                        } footer: {
                            Text("KOMPASS erkennt nicht automatisch, welche Termine Arzttermine sind. Der Journaleintrag wird nicht in den Termin kopiert.")
                        }
                    }
                    .navigationTitle("Termin verknüpfen")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Abbrechen") { journalEntryToLink = nil }
                        }
                    }
                }
            }
            .sheet(item: $entryForAdvice) { entry in
                JournalAIAdviceView(entryID: entry.id)
            }
            .sheet(item: $entryToEdit) { entry in
                JournalEditSheet(entry: entry) { updated in
                    updateJournal(entry.id) { existing in
                        existing.title = updated.title
                        existing.body = updated.body
                        existing.mood = updated.mood
                    }
                }
            }
            .kompassKeyboardDone()
    }

    private func updateJournal(_ id: UUID, change: (inout JournalEntry) -> Void) {
        guard let index = state.journal.firstIndex(where: { $0.id == id }) else { return }
        var updated = state.journal[index]
        change(&updated)
        state.journal[index] = updated
    }
}

struct MedicationView: View {
    @EnvironmentObject private var state: AppState
    @State private var notificationsDenied = false
    @State private var confirmIntake = false
    @State private var bookingResult = ""
    @State private var newMedicationTime = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var medicationSnoozeOption = 15
    @State private var medicationReminderStatus = ""
    var body: some View {
        Form {
            Section("Deine Medikation") {
                TextField("Bezeichnung", text: $state.settings.dailyDoseLabel)
                DatePicker("Tägliche Haupterinnerung", selection: reminderTime, displayedComponents: .hourAndMinute)
                ForEach(state.settings.additionalMedicationReminderMinutes.sorted(), id: \.self) { minute in
                    HStack {
                        Text(String(format: "Weitere Erinnerung: %02d:%02d Uhr", minute / 60, minute % 60))
                        Spacer()
                        Button {
                            state.settings.additionalMedicationReminderMinutes.removeAll { $0 == minute }
                            medicationReminderStatus = "Änderungen mit ‚Erinnerungszeiten übernehmen‘ aktivieren."
                        } label: { Image(systemName: "minus.circle") }
                        .accessibilityLabel("Zusätzliche Erinnerung entfernen")
                    }
                }
                if state.settings.additionalMedicationReminderMinutes.count < 2 {
                    DatePicker("Weitere Uhrzeit", selection: $newMedicationTime, displayedComponents: .hourAndMinute)
                    Button("Uhrzeit hinzufügen") {
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: newMedicationTime)
                        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                        let main = state.settings.reminderHour * 60 + state.settings.reminderMinute
                        if minute != main && !state.settings.additionalMedicationReminderMinutes.contains(minute) {
                            state.settings.additionalMedicationReminderMinutes.append(minute)
                            state.settings.additionalMedicationReminderMinutes.sort()
                            medicationReminderStatus = "Änderungen mit ‚Erinnerungszeiten übernehmen‘ aktivieren."
                        }
                    }
                }
                Toggle("Einnahme-Erinnerung aktivieren", isOn: Binding(
                    get: { state.settings.reminderEnabled },
                    set: { on in
                        if on {
                            Task {
                                if !(await state.scheduleReminder()) { notificationsDenied = true }
                                else { medicationReminderStatus = "Tägliche Erinnerungen aktiviert." }
                            }
                        } else {
                            state.disableReminder()
                            medicationReminderStatus = "Alle Medikamenten-Erinnerungen ausgeschaltet."
                        }
                    }
                ))
                if state.settings.reminderEnabled {
                    Button("Erinnerungszeiten übernehmen") {
                        Task {
                            if !(await state.scheduleReminder()) { notificationsDenied = true }
                            else { medicationReminderStatus = "Die Erinnerungszeiten wurden aktualisiert." }
                        }
                    }
                }
                Text("Bis zu drei tägliche Uhrzeiten. Die zusätzlichen Mitteilungen sind Erinnerungen – keine zusätzlichen Einnahmen.")
                    .font(.footnote).foregroundStyle(.secondary)
                if !medicationReminderStatus.isEmpty { Text(medicationReminderStatus).font(.footnote).foregroundStyle(.secondary) }
            }
            if state.settings.reminderEnabled {
                Section("Später an Medikation erinnern") {
                    if let date = state.settings.medicationSnoozedReminderAt, date > Date() {
                        Text("Zusätzlich geplant: \(date.formatted(date: .abbreviated, time: .shortened))")
                            .font(.footnote)
                        Button("Nach-Erinnerung entfernen") { state.clearMedicationSnooze() }
                    }
                    Picker("Nochmal erinnern", selection: $medicationSnoozeOption) {
                        Text("In 15 Minuten").tag(15)
                        Text("In 1 Stunde").tag(60)
                        Text("Morgen um diese Zeit").tag(1440)
                    }
                    Button("Nach-Erinnerung einrichten") {
                        Task {
                            if !(await state.scheduleMedicationSnooze(afterMinutes: medicationSnoozeOption)) { notificationsDenied = true }
                        }
                    }
                    .disabled(state.takenToday && medicationSnoozeOption != 1440)
                    Text("Eine einmalige zusätzliche Erinnerung. Die tägliche Erinnerung bleibt aktiv. Bestätigst du die Einnahme, wird eine noch für heute geplante Nach-Erinnerung entfernt.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Tipp: Halte eine Medikamenten-Mitteilung gedrückt und wähle „In 15 Minuten erinnern“. Das bestätigt keine Einnahme.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Heute") {
                Label(state.takenToday ? "Einnahme bestätigt" : "Noch keine Einnahme bestätigt", systemImage: state.takenToday ? "checkmark.circle.fill" : "clock")
                LabeledContent("Vorrat aktuell", value: "\(state.settings.stock) Einheiten")
                if state.takenToday {
                    Button("Markierung rückgängig machen") {
                        let before = state.settings.stock
                        if state.undoTaken() {
                            bookingResult = "Markierung entfernt. Vorrat: \(before) → \(state.settings.stock)."
                        }
                    }
                } else {
                    Button("Tatsächliche Einnahme bestätigen") { confirmIntake = true }
                        .disabled(state.settings.stock == 0)
                }
                if !bookingResult.isEmpty {
                    Text(bookingResult).font(.footnote.weight(.semibold))
                }
                Text("Der Vorrat sinkt nur nach einer bestätigten tatsächlichen Einnahme – niemals allein durch die Erinnerung.")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("Hinweis: Tägliche Erinnerungen wiederholen sich auch an Tagen, an denen du die Einnahme bereits bestätigt hast. iOS kann diese wiederkehrenden Mitteilungen nicht für nur einen Tag aussetzen.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Vorrat & Folgerezept") {
                Stepper("Verfügbare Einheiten: \(state.settings.stock)", value: $state.settings.stock, in: 0...365)
                Stepper("Warnung bei ≤ \(state.settings.refillThreshold)", value: $state.settings.refillThreshold, in: 1...60)
                if state.settings.stock <= state.settings.refillThreshold {
                    Label("Bitte rechtzeitig ein Folgerezept organisieren.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                Text("Der Vorrat sinkt nur, wenn du die Einnahme manuell bestätigst. Die Warnung erscheint beim Öffnen der App; es gibt derzeit keine eigenständige Nachschub-Pushnachricht.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section { Text("Einnahme und Dosierung ausschließlich nach ärztlicher Anweisung. Keine automatischen Empfehlungen zur Dosierung.").font(.footnote) }
        }.navigationTitle("Medikation")
        .kompassCanvas()
            .confirmationDialog("Einnahme tatsächlich erfolgt?", isPresented: $confirmIntake, titleVisibility: .visible) {
                Button("Ja, Einnahme erfassen (1 Einheit)") {
                    let before = state.settings.stock
                    if state.markTaken() {
                        bookingResult = "Einnahme gespeichert. Vorrat: \(before) → \(state.settings.stock)."
                    } else {
                        bookingResult = "Keine Buchung: Bereits bestätigt oder kein Vorrat hinterlegt."
                    }
                }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("Nur bestätigen, wenn du dein Medikament tatsächlich eingenommen hast. Einmal pro Tag wird eine Einheit abgezogen.")
            }
            .alert("Mitteilungen nicht verfügbar", isPresented: $notificationsDenied) { Button("Okay", role: .cancel) {} } message: { Text("Prüfe die Mitteilungsberechtigung in den iOS-Einstellungen.") }
            .kompassKeyboardDone()
    }
    private var reminderTime: Binding<Date> {
        Binding(get: {
            Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: state.settings.reminderHour, minute: state.settings.reminderMinute)) ?? Date()
        }, set: { date in
            let hour = Calendar.current.component(.hour, from: date)
            let minute = Calendar.current.component(.minute, from: date)
            state.settings.reminderHour = hour
            state.settings.reminderMinute = minute
            // Keine doppelte Haupt- und Zusatzzeit in gespeicherten Einstellungen.
            state.settings.additionalMedicationReminderMinutes.removeAll { $0 == hour * 60 + minute }
        })
    }
}

struct PreferencesView: View {
    @EnvironmentObject private var state: AppState
    var body: some View {
        Form {
            Section("Darstellung") {
                NavigationLink {
                    KOMPASSThemeGallery()
                } label: {
                    Label("Designwelten – 3 Designs", systemImage: "paintpalette.fill")
                }
                LabeledContent("Aktiv", value: KOMPASSTheme.named(state.settings.theme).title)
                Text("Drei Farbwelten – jede kann hell, dunkel oder nach iOS angezeigt werden. Das App-Icon bleibt erhalten.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Deine Daten") {
                Text("Alle Einträge liegen lokal auf diesem Gerät. Keine Cloud-Anmeldung, kein Tracking, kein KI-Chat.")
                NavigationLink("Vollständiges Backup erstellen oder einspielen") { BackupView() }
                ShareLink("Journal als Text exportieren", item: exportText)
                Text("Achtung: Exportierte Textdateien enthalten sensible Angaben. Bewahre sie geschützt auf.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Über KOMPASS") {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unbekannt")
                Text("Ein freundlicher Tagesbegleiter, keine medizinische Diagnose- oder Therapie-App.")
            }
        }.navigationTitle("Einstellungen")
        .kompassCanvas()
    }
    private var exportText: String {
        state.journal.map { entry in
            let moodLabel = entry.mood.map { "Stimmung \($0)/5" } ?? "Keine Stimmung angegeben"
            return "\(entry.date.formatted(date: .numeric, time: .shortened)) · \(moodLabel)\n\(entry.title)\n\(entry.body)"
        }.joined(separator: "\n\n---\n\n")
    }
}
