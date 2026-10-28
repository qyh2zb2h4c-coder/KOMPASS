import Foundation
import SwiftUI

// KOMPASS-Termine bleiben lokal. Verknüpfungen verwenden vorhandene IDs, keine Kopien.
struct KAppointment: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String
    var start: Date
    var notes: String = ""
    var reminderMinutesBefore: Int? = nil
    var taskIDs: [UUID] = []
    var thoughtIDs: [UUID] = []

    enum CodingKeys: String, CodingKey { case id, title, start, notes, reminderMinutesBefore, taskIDs, thoughtIDs }
    init(title: String, start: Date, notes: String = "") {
        self.title = title; self.start = start; self.notes = notes
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        start = try c.decode(Date.self, forKey: .start)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        reminderMinutesBefore = try c.decodeIfPresent(Int.self, forKey: .reminderMinutesBefore)
        taskIDs = try c.decodeIfPresent([UUID].self, forKey: .taskIDs) ?? []
        thoughtIDs = try c.decodeIfPresent([UUID].self, forKey: .thoughtIDs) ?? []
    }
}

@MainActor final class CalendarStore: ObservableObject {
    static let shared = CalendarStore()
    @Published private(set) var entries: [KAppointment] = []
    private let key = "kompass.calendar.v1"
    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([KAppointment].self, from: data) { entries = saved }
    }
    func save(_ item: KAppointment) {
        if let index = entries.firstIndex(where: { $0.id == item.id }) { entries[index] = item }
        else { entries.append(item) }
        persist()
        Task { await KOMPASSReminders.syncAppointment(item) }
    }
    func delete(_ id: UUID) {
        entries.removeAll { $0.id == id }; persist()
        KOMPASSReminders.cancelAppointment(id)
    }
    func restore(_ items: [KAppointment]) { entries = items; persist(); Task { await KOMPASSReminders.syncAllAppointments(items) } }
    private func persist() {
        if let data = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(data, forKey: key) }
    }
}

struct CalendarView: View {
    @ObservedObject private var calendar = CalendarStore.shared
    @State private var adding = false
    private var sorted: [KAppointment] { calendar.entries.sorted { $0.start < $1.start } }
    var body: some View {
        List {
            Section {
                Button { adding = true } label: { Label("Termin hinzufügen", systemImage: "plus.circle.fill") }
            } footer: { Text("Termine bleiben lokal auf diesem iPhone. Apple-Kalender wird nicht verändert.") }
            Section("Anstehende Termine") {
                let upcoming = sorted.filter { $0.start >= Calendar.current.startOfDay(for: Date()) }
                if upcoming.isEmpty { Text("Noch keine anstehenden Termine.").foregroundStyle(.secondary) }
                ForEach(upcoming) { item in
                    NavigationLink { AppointmentDetailView(id: item.id) } label: { appointmentRow(item) }
                }
            }
            let past = sorted.filter { $0.start < Calendar.current.startOfDay(for: Date()) }
            if !past.isEmpty {
                Section("Vergangene Termine") {
                    ForEach(past) { item in
                        NavigationLink { AppointmentDetailView(id: item.id) } label: { appointmentRow(item) }
                    }
                }
            }
        }
        .navigationTitle("Termine")
        .sheet(isPresented: $adding) { AppointmentEditSheet(existing: nil) }
    }
    private func appointmentRow(_ item: KAppointment) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.title).font(.headline)
            Text(item.start.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
            if !item.taskIDs.isEmpty || !item.thoughtIDs.isEmpty {
                Text("\(item.taskIDs.count) Aufgaben · \(item.thoughtIDs.count) Gedanken")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct AppointmentEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var calendar = CalendarStore.shared
    let existing: KAppointment?
    @State private var title = ""
    @State private var start = Date()
    @State private var notes = ""
    @State private var reminderChoice = -1
    var body: some View {
        NavigationStack {
            Form {
                TextField("Bezeichnung", text: $title)
                DatePicker("Datum und Uhrzeit", selection: $start)
                Section("Optionale Notiz") { TextEditor(text: $notes).frame(minHeight: 75) }
                Section("Erinnerung (freiwillig)") {
                    Picker("Mich erinnern", selection: $reminderChoice) {
                        Text("Keine Erinnerung").tag(-1)
                        Text("Zum Terminbeginn").tag(0)
                        Text("15 Minuten vorher").tag(15)
                        Text("1 Stunde vorher").tag(60)
                        Text("1 Tag vorher").tag(1440)
                    }
                    Text("Nur eine lokale Mitteilung. Keine Übertragung an externe Dienste.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(existing == nil ? "Neuer Termin" : "Termin bearbeiten")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        var item = existing ?? KAppointment(title: title, start: start)
                        item.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        item.start = start; item.notes = notes
                        item.reminderMinutesBefore = reminderChoice < 0 ? nil : reminderChoice
                        calendar.save(item); dismiss()
                    }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let existing { title = existing.title; start = existing.start; notes = existing.notes; reminderChoice = existing.reminderMinutesBefore ?? -1 }
            }
        }
            .kompassKeyboardDone()
    }
}

struct AppointmentDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var state: AppState
    @ObservedObject private var calendar = CalendarStore.shared
    @ObservedObject private var thoughts = ThoughtsStore.shared
    let id: UUID
    @State private var edit = false
    @State private var confirmDelete = false
    @State private var showTaskPicker = false
    @State private var showThoughtPicker = false
    @State private var newTask = ""
    @State private var newThought = ""
    private var item: KAppointment? { calendar.entries.first(where: { $0.id == id }) }
    var body: some View {
        List {
            if let item {
                Section("Termin") {
                    LabeledContent("Wann", value: item.start.formatted(date: .complete, time: .shortened))
                    if !item.notes.isEmpty { Text(item.notes) }
                    if let minutes = item.reminderMinutesBefore { Label(minutes == 0 ? "Erinnerung zum Terminbeginn" : "Erinnerung: \(minutes) Minuten vorher", systemImage: "bell") .font(.caption).foregroundStyle(.secondary) }
                    Button("Termin bearbeiten") { edit = true }
                }
                Section("Aufgaben") {
                    ForEach(item.taskIDs, id: \.self) { taskID in
                        if let task = state.tasks.first(where: { $0.id == taskID }) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Button { state.completeTask(id: taskID) } label: {
                                        Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel(task.done ? "Aufgabe als offen markieren" : "Aufgabe abschließen")
                                    Text(task.title).strikethrough(task.done)
                                    Spacer(minLength: 8)
                                }
                                Button {
                                    unlinkTask(taskID)
                                } label: {
                                    Label("Verknüpfung lösen", systemImage: "link.badge.minus")
                                        .font(.subheadline)
                                }
                                .buttonStyle(.borderless)
                                .foregroundStyle(.secondary)
                                .accessibilityHint("Entfernt nur die Verbindung zu diesem Termin; die Aufgabe bleibt erhalten.")
                            }
                        } else {
                            Text("Aufgabe nicht mehr vorhanden").foregroundStyle(.secondary)
                        }
                    }
                    HStack {
                        TextField("Neue Aufgabe", text: $newTask)
                        Button("Hinzufügen") { addTask() }
                            .disabled(newTask.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Button("Vorhandene Aufgabe verknüpfen") { showTaskPicker = true }
                }
                Section("Gedanken & Arzt-Notizen") {
                    ForEach(item.thoughtIDs, id: \.self) { thoughtID in
                        if let thought = thoughts.entries.first(where: { $0.id == thoughtID }) {
                            VStack(alignment: .leading, spacing: 8) {
                                NavigationLink { ThoughtEditorView(id: thoughtID) } label: {
                                    Text(thought.text).lineLimit(2)
                                }
                                Button {
                                    unlinkThought(thoughtID)
                                } label: {
                                    Label("Verknüpfung lösen", systemImage: "link.badge.minus")
                                        .font(.subheadline)
                                }
                                .buttonStyle(.borderless)
                                .foregroundStyle(.secondary)
                                .accessibilityHint("Entfernt nur die Verbindung zu diesem Termin; der Gedanke bleibt erhalten.")
                            }
                        } else { Text("Gedanke nicht mehr vorhanden").foregroundStyle(.secondary) }
                    }
                    HStack {
                        TextField("Neuer Gedanke", text: $newThought, axis: .vertical).lineLimit(1...3)
                        Button("Speichern") { addThought() }
                            .disabled(newThought.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Button("Vorhandenen Gedanken verknüpfen") { showThoughtPicker = true }
                }
                Section {
                    Button("Termin löschen", role: .destructive) { confirmDelete = true }
                } footer: { Text("Verknüpfte Aufgaben und Gedanken bleiben beim Löschen des Termins erhalten.") }
            }
        }
        .navigationTitle(item?.title ?? "Termin")
        .sheet(isPresented: $edit) { if let item { AppointmentEditSheet(existing: item) } }
        .sheet(isPresented: $showTaskPicker) { linkPickerTasks }
        .sheet(isPresented: $showThoughtPicker) { linkPickerThoughts }
        .confirmationDialog("Diesen Termin wirklich löschen?", isPresented: $confirmDelete) {
            Button("Termin löschen", role: .destructive) { calendar.delete(id); dismiss() }
            Button("Abbrechen", role: .cancel) { }
        } message: { Text("Aufgaben und Gedanken bleiben erhalten.") }
            .kompassKeyboardDone()
    }
    private var linkPickerTasks: some View {
        NavigationStack {
            List(state.tasks.filter { item?.taskIDs.contains($0.id) != true }) { task in
                Button(task.title) { mutate { $0.taskIDs.append(task.id) }; showTaskPicker = false }
            }
            .navigationTitle("Aufgabe verknüpfen")
            .toolbar { Button("Fertig") { showTaskPicker = false } }
        }
    }
    private var linkPickerThoughts: some View {
        NavigationStack {
            List(thoughts.entries.filter { item?.thoughtIDs.contains($0.id) != true }) { thought in
                Button {
                    mutate { $0.thoughtIDs.append(thought.id) }; showThoughtPicker = false
                } label: {
                    VStack(alignment: .leading) {
                        Text(thought.text).lineLimit(3)
                        if thought.forAppointment { Text("Arzt-Notiz").font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            .navigationTitle("Gedanken verknüpfen")
            .toolbar { Button("Fertig") { showThoughtPicker = false } }
        }
    }
    private func mutate(_ change: (inout KAppointment) -> Void) {
        guard var value = item else { return }
        change(&value); calendar.save(value)
    }
    private func addTask() {
        let clean = newTask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let task = TaskItem(title: clean)
        state.tasks.insert(task, at: 0)
        mutate { $0.taskIDs.append(task.id) }
        newTask = ""
    }
    private func addThought() {
        let clean = newThought.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let thought = CapturedThought(text: clean)
        thoughts.updateOrInsert(thought)
        mutate { $0.thoughtIDs.append(thought.id) }
        newThought = ""
    }
    private func unlinkTask(_ id: UUID) { mutate { $0.taskIDs.removeAll { $0 == id } } }
    private func unlinkThought(_ id: UUID) { mutate { $0.thoughtIDs.removeAll { $0 == id } } }
}
