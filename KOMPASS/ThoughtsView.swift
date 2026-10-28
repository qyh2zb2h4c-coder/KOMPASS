import SwiftUI
import Foundation

struct CapturedThought: Identifiable, Codable {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var text: String
    var forAppointment: Bool = false
    var category: String = "Ohne Kategorie"
    var discussed: Bool = false
    var archived: Bool = false
    var priority: Int = 1 // 0 = Wichtig, 1 = Normal, 2 = Später
    var linkedTaskID: UUID? = nil
    var archivedAt: Date? = nil

    enum CodingKeys: String, CodingKey {
        case id, createdAt, updatedAt, text, forAppointment, category, discussed, archived, priority, linkedTaskID, archivedAt
    }
    init(text: String, forAppointment: Bool = false, category: String = "Ohne Kategorie") {
        self.text = text
        self.forAppointment = forAppointment
        self.category = category
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        text = try c.decode(String.self, forKey: .text)
        forAppointment = try c.decodeIfPresent(Bool.self, forKey: .forAppointment) ?? false
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "Ohne Kategorie"
        discussed = try c.decodeIfPresent(Bool.self, forKey: .discussed) ?? false
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        priority = try c.decodeIfPresent(Int.self, forKey: .priority) ?? 1
        linkedTaskID = try c.decodeIfPresent(UUID.self, forKey: .linkedTaskID)
        archivedAt = try c.decodeIfPresent(Date.self, forKey: .archivedAt)
    }
}

@MainActor final class ThoughtsStore: ObservableObject {
    static let shared = ThoughtsStore()
    @Published private(set) var entries: [CapturedThought] = []
    private let key = "kompass.thoughts.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([CapturedThought].self, from: data) {
            entries = saved
        }
    }

    func add(_ text: String, forAppointment: Bool = false, category: String = "Ohne Kategorie") {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        entries.insert(CapturedThought(text: clean, forAppointment: forAppointment, category: category), at: 0)
        persist()
    }

    func update(_ entry: CapturedThought) {
        guard let idx = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        var amended = entry
        amended.updatedAt = Date()
        if amended.archived && !entries[idx].archived && amended.archivedAt == nil { amended.archivedAt = Date() }
        if !amended.archived { amended.archivedAt = nil }
        entries[idx] = amended
        persist()
    }

    func archiveDiscussed() {
        entries = entries.map { entry in
            var copy = entry
            if copy.forAppointment && copy.discussed && !copy.archived { copy.archived = true; copy.archivedAt = Date() }
            return copy
        }
        persist()
    }

    // Erzeugt die Verknüpfung nur einmal, damit kein doppelter Task entsteht.
    @discardableResult
    func linkTask(thoughtID: UUID, taskID: UUID) -> Bool {
        guard let idx = entries.firstIndex(where: { $0.id == thoughtID }),
              entries[idx].linkedTaskID == nil else { return false }
        entries[idx].linkedTaskID = taskID
        entries[idx].updatedAt = Date()
        persist()
        return true
    }

    func restore(_ entries: [CapturedThought]) {
        self.entries = entries
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

struct QuickThoughtSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = ThoughtsStore.shared
    @State private var text = ""
    @State private var appointment = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Was geht dir durch den Kopf?", text: $text, axis: .vertical)
                        .lineLimit(4...12)
                        .focused($focused)
                } footer: {
                    Text("Ein Stichpunkt reicht. Du musst nichts sortieren oder erklären.")
                }
                Section {
                    Toggle("Für meinen nächsten Termin", isOn: $appointment)
                }
            }
            .navigationTitle("Gedanke festhalten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        store.add(text, forAppointment: appointment)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
    }
}

struct ThoughtsView: View {
    @ObservedObject private var store = ThoughtsStore.shared
    @State private var quickEntry = false
    @State private var showArchive = false

    private var inbox: [CapturedThought] { store.entries.filter { !$0.archived && !$0.forAppointment } }
    private var appointment: [CapturedThought] {
        store.entries.filter { !$0.archived && $0.forAppointment }
            .sorted { a, b in
                if a.discussed != b.discussed { return !a.discussed }
                if a.priority != b.priority { return a.priority < b.priority }
                return a.createdAt > b.createdAt
            }
    }
    private var archived: [CapturedThought] {
        store.entries.filter(\.archived)
            .sorted { ($0.archivedAt ?? $0.updatedAt) > ($1.archivedAt ?? $1.updatedAt) }
    }

    var body: some View {
        List {
            Section {
                Button { quickEntry = true } label: {
                    Label("Gedanke schnell festhalten", systemImage: "plus.circle.fill")
                        .font(.headline)
                }
            } footer: { Text("Nur auf diesem Gerät gespeichert. Keine automatische Weitergabe an KI-Anbieter.") }

            Section("Für meinen nächsten Termin · \(appointment.filter { !$0.discussed }.count) offen") {
                if appointment.isEmpty {
                    Text("Hier kannst du Beobachtungen und Fragen für deinen Psychiater sammeln.")
                        .foregroundStyle(.secondary)
                }
                ForEach(appointment) { entry in
                    NavigationLink { ThoughtEditorView(id: entry.id) } label: { thoughtRow(entry) }
                }
                if appointment.contains(where: { $0.discussed }) {
                    Button("Besprochene Themen archivieren") { store.archiveDiscussed() }
                }
            }
            Section("Eingangskorb · \(inbox.count)") {
                if inbox.isEmpty { Text("Alles aufgefangen – hier ist gerade nichts offen.").foregroundStyle(.secondary) }
                ForEach(inbox) { entry in
                    NavigationLink { ThoughtEditorView(id: entry.id) } label: { thoughtRow(entry) }
                }
            }
            if !archived.isEmpty {
                Section {
                    DisclosureGroup("Archiv · \(archived.count)", isExpanded: $showArchive) {
                        ForEach(archived) { entry in
                            NavigationLink { ThoughtEditorView(id: entry.id) } label: { thoughtRow(entry) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Gedankenfänger")
        .toolbar { Button { quickEntry = true } label: { Image(systemName: "square.and.pencil") } }
        .sheet(isPresented: $quickEntry) { QuickThoughtSheet() }
    }

    private func thoughtRow(_ entry: CapturedThought) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                if entry.discussed { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                if entry.forAppointment && !entry.discussed && entry.priority == 0 {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                }
                Text(entry.text).lineLimit(3)
            }
            Text(entry.createdAt, format: .dateTime.day().month().year().hour().minute())
                .font(.caption).foregroundStyle(.secondary)
            if entry.linkedTaskID != nil {
                Label("Als Aufgabe übernommen", systemImage: "checkmark.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if entry.archived, let archivedAt = entry.archivedAt {
                Text("Archiviert: \(archivedAt.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if entry.forAppointment && entry.category != "Ohne Kategorie" {
                Text(entry.category).font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 3)
    }
}

struct ThoughtEditorView: View {
    let id: UUID
    @ObservedObject private var store = ThoughtsStore.shared
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CapturedThought?
    @State private var showConvertConfirmation = false
    private let categories = ["Ohne Kategorie", "Medikamentenwirkung", "Nebenwirkungen", "Stimmung & Wohlbefinden", "ADHS im Alltag", "Sonstiges"]

    var body: some View {
        Form {
            if let binding = Binding($draft) {
                Section("Notiz") {
                    TextField("Dein Gedanke", text: binding.text, axis: .vertical)
                        .lineLimit(5...20)
                }
                Section("Einordnung (optional)") {
                    Toggle("Für meinen nächsten Termin", isOn: binding.forAppointment)
                    if draft?.forAppointment == true {
                        Picker("Thema", selection: binding.category) {
                            ForEach(categories, id: \.self) { Text($0).tag($0) }
                        }
                        Picker("Wichtigkeit", selection: binding.priority) {
                            Text("Wichtig").tag(0)
                            Text("Normal").tag(1)
                            Text("Später").tag(2)
                        }
                        Toggle("Beim Termin besprochen", isOn: binding.discussed)
                    }
                    Toggle("Archiviert", isOn: binding.archived)
                }
                Section("Weiterverarbeiten") {
                    if let taskID = draft?.linkedTaskID {
                        if let existing = appState.tasks.first(where: { $0.id == taskID }) {
                            Label("Aufgabe vorhanden: \(existing.title)", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.secondary)
                        } else {
                            Label("Bereits in eine Aufgabe umgewandelt", systemImage: "checkmark.circle")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Button {
                            showConvertConfirmation = true
                        } label: {
                            Label("Als neue Aufgabe übernehmen", systemImage: "checklist")
                        }
                        .disabled((draft?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) != false)
                    }
                    Text("Die ursprüngliche Notiz bleibt erhalten. Pro Notiz wird nur eine Aufgabe erstellt.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button("Änderungen speichern") {
                        guard let value = draft, !value.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        store.update(value)
                        dismiss()
                    }
                    .disabled((draft?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) != false)
                }
            }
        }
        .navigationTitle("Notiz bearbeiten")
        .confirmationDialog("Gedanken als Aufgabe übernehmen?", isPresented: $showConvertConfirmation) {
            Button("Aufgabe erstellen") { convertToTask() }
            Button("Abbrechen", role: .cancel) { }
        } message: {
            Text("Der gesamte Notiztext wird als Aufgabentitel übernommen und kann anschließend im Aufgabenbereich bearbeitet werden.")
        }
        .onAppear { draft = store.entries.first(where: { $0.id == id }) }
    }

    private func convertToTask() {
        guard var value = draft,
              let latest = store.entries.first(where: { $0.id == id }),
              latest.linkedTaskID == nil else { return }
        let clean = value.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        value.text = clean
        // Vorher die editierte Notiz speichern, dann die Aufgabe erzeugen.
        store.update(value)
        let task = TaskItem(title: clean)
        appState.tasks.insert(task, at: 0)
        if store.linkTask(thoughtID: id, taskID: task.id) {
            draft = store.entries.first(where: { $0.id == id })
        }
    }
}
