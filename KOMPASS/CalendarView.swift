import Foundation
import SwiftUI

// KOMPASS-Termine bleiben lokal. Verknüpfungen verwenden vorhandene IDs, keine Kopien.
struct KAppointment: Identifiable, Codable {
    var id: UUID = UUID()
    var title: String
    var start: Date
    var notes: String = ""
    var reminderMinutesBefore: Int? = nil
    // R-01: Erweiterung im bestehenden Kalender-Speicherformat.
    var additionalReminderMinutesBefore: [Int] = []
    var snoozedReminderAt: Date? = nil
    var taskIDs: [UUID] = []
    var thoughtIDs: [UUID] = []
    var appleEventIdentifier: String? = nil
    var isAnnualBirthday: Bool = false
    var birthdayNotificationEnabled: Bool = false

    var displayedStart: Date {
        guard isAnnualBirthday else { return start }
        let cal = Calendar.current
        let parts = cal.dateComponents([.month, .day], from: start)
        let y = cal.component(.year, from: Date())
        // For 29 February birthdays use 28 February in non-leap years.
        func inYear(_ year: Int) -> Date? {
            if parts.month == 2 && parts.day == 29,
               cal.range(of: .day, in: .month, for: cal.date(from: DateComponents(year: year, month: 2, day: 1)) ?? Date())?.contains(29) != true {
                return cal.date(from: DateComponents(year: year, month: 2, day: 28, hour: 9))
            }
            return cal.date(from: DateComponents(year: year, month: parts.month, day: parts.day, hour: 9))
        }
        let today = cal.startOfDay(for: Date())
        if let current = inYear(y), current >= today { return current }
        return inYear(y + 1) ?? start
    }

    enum CodingKeys: String, CodingKey { case id, title, start, notes, reminderMinutesBefore, additionalReminderMinutesBefore, snoozedReminderAt, taskIDs, thoughtIDs, appleEventIdentifier, isAnnualBirthday, birthdayNotificationEnabled }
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
        additionalReminderMinutesBefore = try c.decodeIfPresent([Int].self, forKey: .additionalReminderMinutesBefore) ?? []
        snoozedReminderAt = try c.decodeIfPresent(Date.self, forKey: .snoozedReminderAt)
        taskIDs = try c.decodeIfPresent([UUID].self, forKey: .taskIDs) ?? []
        thoughtIDs = try c.decodeIfPresent([UUID].self, forKey: .thoughtIDs) ?? []
        appleEventIdentifier = try c.decodeIfPresent(String.self, forKey: .appleEventIdentifier)
        isAnnualBirthday = try c.decodeIfPresent(Bool.self, forKey: .isAnnualBirthday) ?? false
        birthdayNotificationEnabled = try c.decodeIfPresent(Bool.self, forKey: .birthdayNotificationEnabled) ?? false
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
    func restore(_ items: [KAppointment], syncReminders: Bool = true) {
        entries = items
        persist()
        if syncReminders { Task { await KOMPASSReminders.syncAllAppointments(items) } }
    }
    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
            // Termine werden unabhängig vom AppState-Snapshot gespeichert.
            // Nur die Anzeige spiegeln, keine vorhandenen Termine umschreiben.
            if let appState = KWidgetRuntimeState.current {
                KWidgetBridge.publish(tasks: appState.tasks, settings: appState.settings, appointments: entries)
            }
        }
    }
}

struct CalendarView: View {
    @ObservedObject private var calendar = CalendarStore.shared
    @ObservedObject private var apple = NAppleCalendar.shared
    @State private var adding = false
    @State private var importingApple = false
    @State private var appleItem: KAppointment?
    private var sorted: [KAppointment] { NCalendarMerge.entries.sorted { $0.displayedStart < $1.displayedStart } }
    var body: some View {
        List {
            Section {
                KR1HeroFrame {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            KR1Brow(text: "DEIN ZEITRAUM")
                            Text("Platz für das, was ansteht.")
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 30))
                            .foregroundStyle(KR1Palette.cyan)
                    }
                }
                .listRowBackground(Color.clear)
            }
            Section {
                Button { adding = true } label: { Label("Termin hinzufügen", systemImage: "plus.circle.fill") }
                if !apple.ready { Button { importingApple = true } label: { Label("Aus Apple-Kalender auswählen", systemImage: "calendar.badge.plus") } }
            } footer: { Text(apple.ready ? "Deine Apple-Termine erscheinen hier live. Neue Termine landen im Apple-Kalender." : "Nur ausdrücklich ausgewählte Apple-Termine werden einmalig kopiert.") }
            Section("Anstehende Termine") {
                let upcoming = sorted.filter { $0.displayedStart >= Calendar.current.startOfDay(for: Date()) }
                if upcoming.isEmpty { Text("Noch keine anstehenden Termine.").foregroundStyle(.secondary) }
                ForEach(upcoming) { item in
                    if apple.isLive(item.id) {
                        Button { appleItem = item } label: { appointmentRow(item) }.foregroundStyle(.primary)
                    } else {
                        NavigationLink { KConstellationAppointmentDetail(id: item.id) } label: { appointmentRow(item) }
                    }
                }
            }
            let past = sorted.filter { $0.displayedStart < Calendar.current.startOfDay(for: Date()) }
            if !past.isEmpty {
                Section("Vergangene Termine") {
                    ForEach(past) { item in
                        if apple.isLive(item.id) {
                            Button { appleItem = item } label: { appointmentRow(item) }.foregroundStyle(.primary)
                        } else {
                            NavigationLink { KConstellationAppointmentDetail(id: item.id) } label: { appointmentRow(item) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Termine")
        .kompassCanvas()
        .sheet(isPresented: $adding) { NNewAppointmentSheet { adding = false } }
        .sheet(item: $appleItem) { item in NAppointmentSheet(item: item) { appleItem = nil } }
        .sheet(isPresented: $importingApple) { AppleCalendarImportView() }
    }
    private func appointmentRow(_ item: KAppointment) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.isAnnualBirthday ? "🎂 " + item.title : item.title).font(.headline)
            Text(item.displayedStart.formatted(date: .abbreviated, time: item.isAnnualBirthday ? .omitted : .shortened))
                .foregroundStyle(.secondary)
            if item.isAnnualBirthday { Text("Jährlicher Geburtstag").font(.caption).foregroundStyle(.secondary) }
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
    @State private var selectedReminderOffsets: Set<Int> = []
    @State private var snoozeOption = -1
    @State private var existingSnoozeAt: Date? = nil
    @State private var isBirthday = false
    @State private var birthdayAlert = false
    private func reminderLabel(_ minutes: Int) -> String {
        switch minutes {
        case 0: return "Zum Terminbeginn"
        case 15: return "15 Minuten vorher"
        case 60: return "1 Stunde vorher"
        case 1440: return "1 Tag vorher"
        default: return "\(minutes) Minuten vorher"
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                TextField("Bezeichnung", text: $title)
                Toggle("Jährlicher Geburtstag 🎂", isOn: $isBirthday)
                DatePicker(isBirthday ? "Geburtstag" : "Datum und Uhrzeit", selection: $start, displayedComponents: isBirthday ? [.date] : [.date, .hourAndMinute])
                Section("Optionale Notiz") { TextEditor(text: $notes).frame(minHeight: 75) }
                if isBirthday {
                    Toggle("Jährlich am Geburtstag um 09:00 erinnern", isOn: $birthdayAlert)
                    Text("Freiwillige lokale Push-Mitteilung; ohne Namen in der Mitteilung.").font(.footnote).foregroundStyle(.secondary)
                }
                if !isBirthday {
                    Section("Erinnerungen (freiwillig)") {
                        ForEach([1440, 60, 15, 0], id: \.self) { offset in
                            Toggle(reminderLabel(offset), isOn: Binding(
                                get: { selectedReminderOffsets.contains(offset) },
                                set: { isOn in
                                    if isOn && selectedReminderOffsets.count < 3 { selectedReminderOffsets.insert(offset) }
                                    else if !isOn { selectedReminderOffsets.remove(offset) }
                                }
                            ))
                            .disabled(!selectedReminderOffsets.contains(offset) && selectedReminderOffsets.count >= 3)
                        }
                        Text("Wähle bis zu drei Zeitpunkte. Die Mitteilungen bleiben lokal auf deinem iPhone.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("Später erinnern") {
                        if let date = existingSnoozeAt, date > Date() {
                            Text("Zusätzlich geplant: \(date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.footnote)
                            Button("Zusätzliche Erinnerung entfernen") { existingSnoozeAt = nil }
                        }
                        Picker("Nochmal erinnern", selection: $snoozeOption) {
                            Text("Nicht ändern").tag(-1)
                            Text("In 15 Minuten").tag(15)
                            Text("In 1 Stunde").tag(60)
                            Text("Morgen um diese Zeit").tag(1440)
                        }
                        Text("Zusätzlich beim Speichern planen; bestehende Erinnerungen bleiben bestehen.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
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
                        item.isAnnualBirthday = isBirthday
                        item.birthdayNotificationEnabled = isBirthday && birthdayAlert
                        let selected = isBirthday ? [] : selectedReminderOffsets.sorted(by: >)
                        item.reminderMinutesBefore = selected.first
                        item.additionalReminderMinutesBefore = Array(selected.dropFirst())
                        if isBirthday { item.snoozedReminderAt = nil }
                        else if snoozeOption >= 0 {
                            item.snoozedReminderAt = snoozeOption == 1440
                                ? Calendar.current.date(byAdding: .day, value: 1, to: Date())
                                : Date().addingTimeInterval(TimeInterval(snoozeOption * 60))
                        }
                        else { item.snoozedReminderAt = existingSnoozeAt }
                        calendar.save(item); dismiss()
                    }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let existing {
                    title = existing.title; start = existing.start; notes = existing.notes
                    selectedReminderOffsets = Set(([existing.reminderMinutesBefore].compactMap { $0 }) + existing.additionalReminderMinutesBefore)
                    isBirthday = existing.isAnnualBirthday; birthdayAlert = existing.birthdayNotificationEnabled
                    existingSnoozeAt = existing.snoozedReminderAt
                }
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
                appointmentInfo(item: item)
                appointmentTasks(item: item)
                appointmentThoughts(item: item)
                appointmentDelete()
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

    private func appointmentInfo(item: KAppointment) -> some View {
    Section("Termin") {
        LabeledContent(item.isAnnualBirthday ? "Nächster Geburtstag" : "Wann", value: item.displayedStart.formatted(date: .complete, time: item.isAnnualBirthday ? .omitted : .shortened))
        if !item.notes.isEmpty { Text(item.notes) }
        let count = Set(([item.reminderMinutesBefore].compactMap { $0 }) + item.additionalReminderMinutesBefore).count
        if count > 0 { Label(count == 1 ? "Eine Erinnerung eingestellt" : "\(count) Erinnerungen eingestellt", systemImage: "bell") .font(.caption).foregroundStyle(.secondary) }
        if item.appleEventIdentifier != nil {
            Text("Aus Apple-Kalender übernommen · keine automatische Synchronisierung")
                .font(.caption).foregroundStyle(.secondary)
        }
        Button("Termin bearbeiten") { edit = true }
    }
    }

    private func appointmentTasks(item: KAppointment) -> some View {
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
    }

    private func appointmentThoughts(item: KAppointment) -> some View {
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
    }

    private func appointmentDelete() -> some View {
    Section {
        Button("Termin löschen", role: .destructive) { confirmDelete = true }
    } footer: { Text("Verknüpfte Aufgaben und Gedanken bleiben beim Löschen des Termins erhalten.") }
    }

    private var linkPickerTasks: some View {
        NavigationStack {
            List(state.tasks.filter { item?.taskIDs.contains($0.id) != true }) { task in
                Button(task.title) { mutate { $0.taskIDs.append(task.id) }; showTaskPicker = false }
            }
            .navigationTitle("Aufgabe verknüpfen")
        .kompassCanvas()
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
        .kompassCanvas()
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
