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
    var specialtyID: UUID? = nil
    var medicalAppointmentID: UUID? = nil
    var recurringMedicalTopic: Bool = false
    var archivedAt: Date? = nil

    enum CodingKeys: String, CodingKey {
        case id, createdAt, updatedAt, text, forAppointment, category, discussed, archived, priority, linkedTaskID, archivedAt, specialtyID, medicalAppointmentID, recurringMedicalTopic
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
        specialtyID = try c.decodeIfPresent(UUID.self, forKey: .specialtyID)
        medicalAppointmentID = try c.decodeIfPresent(UUID.self, forKey: .medicalAppointmentID)
        recurringMedicalTopic = try c.decodeIfPresent(Bool.self, forKey: .recurringMedicalTopic) ?? false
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

    func updateOrInsert(_ entry: CapturedThought) {
        if entries.contains(where: { $0.id == entry.id }) { update(entry) }
        else { entries.insert(entry, at: 0); persist() }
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

    func delete(thoughtID: UUID) {
        guard entries.contains(where: { $0.id == thoughtID }) else { return }
        entries.removeAll { $0.id == thoughtID }
        persist()
    }

    // Nur besprochene Arzt-Notizen archivieren. Offene bleiben für den nächsten Termin.
    func finishAppointment() -> [CapturedThought] {
        let finished = entries.filter { $0.forAppointment && !$0.archived && $0.discussed }
        guard !finished.isEmpty else { return [] }
        let now = Date()
        for idx in entries.indices where entries[idx].forAppointment && !entries[idx].archived && entries[idx].discussed {
            entries[idx].archived = true
            entries[idx].archivedAt = now
            entries[idx].updatedAt = now
        }
        persist()
        return finished
    }

    // J2.1 migration is additive: legacy MedicalTopic data remains intact for rollback.
    // Reusing the original UUID prevents duplicates on repeated launches.
    func migrateLegacyMedicalTopics(_ topics: [MedicalTopic]) {
        var changed = false
        for topic in topics where !entries.contains(where: { $0.id == topic.id }) {
            var thought = CapturedThought(text: topic.text, forAppointment: true)
            thought.id = topic.id
            thought.specialtyID = topic.specialtyID
            thought.discussed = topic.discussed
            thought.createdAt = topic.createdAt
            entries.append(thought)
            changed = true
        }
        if changed { persist() }
    }

    func assignSpecialty(thoughtID: UUID, specialtyID: UUID?) {
        guard let index = entries.firstIndex(where: { $0.id == thoughtID }) else { return }
        entries[index].specialtyID = specialtyID
        entries[index].forAppointment = true
        entries[index].updatedAt = Date()
        persist()
    }

    // J2.3: Der Originaleintrag bleibt erhalten; nur seine Terminverknüpfung ändert sich.
    func assignMedicalAppointment(thoughtID: UUID, appointmentID: UUID?) {
        guard let index = entries.firstIndex(where: { $0.id == thoughtID }) else { return }
        entries[index].medicalAppointmentID = appointmentID
        if appointmentID != nil { entries[index].recurringMedicalTopic = false }
        entries[index].forAppointment = true
        entries[index].updatedAt = Date()
        persist()
    }

    func reopen(thoughtID: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == thoughtID }) else { return }
        entries[index].discussed = false
        entries[index].archived = false
        entries[index].archivedAt = nil
        entries[index].updatedAt = Date()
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

struct AppointmentRecord: Identifiable, Codable {
    var id: UUID = UUID()
    var date: Date
    var topics: [String]
    var specialtyID: UUID? = nil
    var calendarAppointmentID: UUID? = nil
    var pointIDs: [UUID] = []
    var observations: [String] = []
    var recordedAt: Date = Date()

    enum CodingKeys: String, CodingKey {
        case id, date, topics, specialtyID, calendarAppointmentID, pointIDs, observations, recordedAt
    }
    init(date: Date, topics: [String], specialtyID: UUID? = nil, calendarAppointmentID: UUID? = nil,
         pointIDs: [UUID] = [], observations: [String] = []) {
        self.date = date
        self.topics = topics
        self.specialtyID = specialtyID
        self.calendarAppointmentID = calendarAppointmentID
        self.pointIDs = pointIDs
        self.observations = observations
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = try c.decode(Date.self, forKey: .date)
        topics = try c.decodeIfPresent([String].self, forKey: .topics) ?? []
        specialtyID = try c.decodeIfPresent(UUID.self, forKey: .specialtyID)
        calendarAppointmentID = try c.decodeIfPresent(UUID.self, forKey: .calendarAppointmentID)
        pointIDs = try c.decodeIfPresent([UUID].self, forKey: .pointIDs) ?? []
        observations = try c.decodeIfPresent([String].self, forKey: .observations) ?? []
        recordedAt = try c.decodeIfPresent(Date.self, forKey: .recordedAt) ?? date
    }
}

@MainActor final class AppointmentHistory: ObservableObject {
    static let shared = AppointmentHistory()
    @Published private(set) var records: [AppointmentRecord] = []
    private let key = "kompass.appointments.v1"
    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([AppointmentRecord].self, from: data) {
            records = decoded
        }
    }
    func restore(_ items: [AppointmentRecord]) {
        records = items
        persist()
    }
    private func persist() {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
    func record(date: Date, topics: [String], specialtyID: UUID? = nil, calendarAppointmentID: UUID? = nil,
                pointIDs: [UUID] = [], observations: [String] = []) {
        guard !topics.isEmpty || !observations.isEmpty else { return }
        records.insert(AppointmentRecord(date: date, topics: topics, specialtyID: specialtyID,
                                        calendarAppointmentID: calendarAppointmentID,
                                        pointIDs: pointIDs, observations: observations), at: 0)
        persist()
    }
}

struct QuickThoughtSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = ThoughtsStore.shared
    @StateObject private var speech = K1SpeechCapture()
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
                if let suggestion = K1ThoughtSuggestion.propose(for: text) {
                    Section("Mögliche Einordnung") {
                        Label(suggestion.title, systemImage: "lightbulb")
                        Text(suggestion.explanation)
                            .font(.footnote).foregroundStyle(.secondary)
                        Text("Unverbindlicher Vorschlag anhand von Stichwörtern, keine KI-Analyse. Speichere den Gedanken zuerst; danach kannst du ihn bewusst weiterverarbeiten.")
                            .font(.caption).foregroundStyle(.secondary)
                        if suggestion == .medical && !appointment {
                            Button("Für Arztgespräch vormerken") { appointment = true }
                        }
                    }
                }
                Section("Spracheingabe") {
                    Button {
                        if speech.isRecording { speech.finish() }
                        else { focused = false; Task { await speech.start() } }
                    } label: {
                        Label(speech.isRecording ? "Aufnahme beenden" : (speech.isFinishing ? "Erkennung abschließen …" : "Gedanken einsprechen"), systemImage: speech.isRecording ? "stop.circle.fill" : "mic.fill")
                    }
                    .disabled(speech.isFinishing)
                    if speech.isRecording { KKlarNahVoiceWave() }
                    if speech.isFinishing {
                        Text("Der letzte Audioteil wird noch verarbeitet.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if !speech.transcript.isEmpty {
                        Text(speech.transcript).textSelection(.enabled)
                        Button("Erkannten Text übernehmen") {
                            // Nur abgeschlossene Aufnahmen übernehmen: Teiltranskripte
                            // können sich bis zum finalen Ergebnis noch verändern.
                            guard !speech.isRecording && !speech.isFinishing else { return }
                            let spoken = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !spoken.isEmpty else { return }
                            text += (text.isEmpty ? "" : "\n") + spoken
                            speech.reset()
                        }
                        .disabled(speech.isRecording || speech.isFinishing)
                    }
                    if let error = speech.errorMessage {
                        Text(error).font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Der erkannte Text wird erst nach deiner Bestätigung in den Entwurf übernommen.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    Toggle("Für meinen nächsten Termin", isOn: $appointment)
                }
            }
            .navigationTitle("Gedanke")
            .kompassCanvas()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { speech.reset(); dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        speech.reset()
                        store.add(text, forAppointment: appointment)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onDisappear { speech.reset() }
        }
        .kompassKeyboardDone()
    }
}

struct ThoughtsView: View {
    @ObservedObject private var store = ThoughtsStore.shared
    @State private var quickEntry = false
    @State private var showArchive = false
    @State private var showAppointmentMode = false
    @State private var showMedicalSpecialties = false
    @ObservedObject private var specialties = MedicalSpecialtyStore.shared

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
                KR1HeroFrame {
                    HStack(spacing: 15) {
                        VStack(alignment: .leading, spacing: 7) {
                            KR1Brow(text: "ALLES DARF RAUS")
                            Text("Dein Gedankenraum.")
                                .font(.system(size: 25, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("Gedanken erst sammeln, dann entscheiden.")
                                .font(.subheadline).foregroundStyle(KR1Palette.silver)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 31))
                            .foregroundStyle(KR1Palette.cyan)
                    }
                }
                .listRowBackground(Color.clear)
            }
            Section {
                Button { quickEntry = true } label: {
                    Label("Gedanke schnell festhalten", systemImage: "plus.circle.fill")
                        .font(.headline)
                }
            } footer: { Text("Nur auf diesem Gerät gespeichert. Keine automatische Weitergabe an KI-Anbieter.") }

            Section {
                Button { showMedicalSpecialties = true } label: {
                    Label("Meine Arztgespräche & Fachrichtungen", systemImage: "cross.case")
                        .font(.headline)
                }
            } footer: {
                Text("Gesprächspunkte sammeln, Fachrichtungen verwalten und den vorhandenen Arztterminmodus starten.")
            }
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
        .kompassCanvas()
        .toolbar { Button { quickEntry = true } label: { Image(systemName: "square.and.pencil") } }
        .sheet(isPresented: $quickEntry) { QuickThoughtSheet() }
        .sheet(isPresented: $showAppointmentMode) { AppointmentModeView() }
        .sheet(isPresented: $showMedicalSpecialties) { MedicalSpecialtiesView() }
        .onAppear { store.migrateLegacyMedicalTopics(specialties.topics) }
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
    @State private var appleSuggestion: K1ThoughtSuggestion? = nil
    @State private var appleAnalyzedText: String = ""
    @State private var appleAnalysisError: String? = nil
    @State private var appleAnalysisRunning = false
    @State private var appleAnalysisRequestID: UUID? = nil
    @State private var conversionRepeatDays: Int? = nil
    @State private var showDeleteConfirmation = false
    @State private var selectedCalendarAppointmentID: UUID? = nil
    @State private var showCalendarLinkConfirmation = false
    @State private var showCreateCalendarConfirmation = false
    @State private var showCalendarProposal = false
    @State private var calendarPrefillNotice = ""
    @State private var newCalendarTitle = ""
    @State private var newCalendarDate = Date().addingTimeInterval(3600)
    @ObservedObject private var calendarStore = CalendarStore.shared
    private let categories = ["Ohne Kategorie", "Medikamentenwirkung", "Nebenwirkungen", "Stimmung & Wohlbefinden", "ADHS im Alltag", "Sonstiges"]

    var body: some View {
        Form {
            if let binding = Binding($draft) {
                Section("Notiz") {
                    TextField("Dein Gedanke", text: binding.text, axis: .vertical)
                        .lineLimit(5...20)
                }
                if let suggestion = K1ThoughtSuggestion.propose(for: draft?.text ?? ""),
                   draft?.linkedTaskID == nil {
                    Section("Vorschlag zur Weiterverarbeitung") {
                        Label(suggestion.title, systemImage: "lightbulb")
                        Text("Lokale Stichworterkennung, keine KI. Es wird nichts automatisch erstellt.")
                            .font(.caption).foregroundStyle(.secondary)
                        if suggestion == .medical && draft?.forAppointment == false {
                            Button("Als Arztgesprächspunkt vormerken") { draft?.forAppointment = true }
                        } else if suggestion == .calendar && draft?.forAppointment == false {
                            Button("Termin daraus machen") { prepareCalendarProposal() }
                        } else if (suggestion == .task || suggestion == .routine) && draft?.forAppointment == false {
                            Button("Aufgabe oder Routine auswählen") { showConvertConfirmation = true }
                        }
                    }
                }
                Section("Apple-KI · freiwillig") {
                    Button {
                        guard let thought = draft?.text.trimmingCharacters(in: .whitespacesAndNewlines), !thought.isEmpty else { return }
                        let requestID = UUID()
                        appleAnalysisRequestID = requestID
                        appleAnalysisRunning = true
                        appleAnalysisError = nil
                        appleSuggestion = nil
                        appleAnalyzedText = thought
                        Task { @MainActor in
                            do {
                                let result = try await K1AppleThoughtClassifier.classify(thought)
                                // Ergebnisse dürfen nicht nach Textänderung oder einem
                                // neueren Analyseauftrag in die Oberfläche gelangen.
                                guard appleAnalysisRequestID == requestID else { return }
                                guard draft?.text.trimmingCharacters(in: .whitespacesAndNewlines) == thought else {
                                    appleAnalysisRequestID = nil
                                    appleAnalysisRunning = false
                                    return
                                }
                                switch result {
                                case .suggestion(let suggestion): appleSuggestion = suggestion
                                case .noAction: appleAnalysisError = "Kein eindeutiger Handlungsbedarf erkannt. Du kannst den Gedanken einfach behalten."
                                }
                            } catch {
                                guard appleAnalysisRequestID == requestID else { return }
                                // Fehler einer inzwischen bearbeiteten Notiz nicht anzeigen.
                                if draft?.text.trimmingCharacters(in: .whitespacesAndNewlines) == thought {
                                    appleAnalysisError = error.localizedDescription
                                }
                            }
                            guard appleAnalysisRequestID == requestID else { return }
                            appleAnalysisRequestID = nil
                            appleAnalysisRunning = false
                        }
                    } label: {
                        Label(appleAnalysisRunning ? "Analysiere auf dem iPhone …" : "Gedanken lokal mit Apple-KI einordnen", systemImage: "sparkles")
                    }
                    .disabled(appleAnalysisRunning || (draft?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false))
                    if let suggestion = appleSuggestion, appleAnalyzedText == draft?.text.trimmingCharacters(in: .whitespacesAndNewlines) {
                        Label(suggestion.title, systemImage: "sparkles")
                        Text(suggestion.explanation).font(.caption).foregroundStyle(.secondary)
                        if suggestion == .medical && draft?.forAppointment == false {
                            Button("Als Arztgesprächspunkt vormerken") { draft?.forAppointment = true }
                        } else if (suggestion == .task || suggestion == .routine) && draft?.forAppointment == false && draft?.linkedTaskID == nil {
                            Button("Aufgabe oder Routine auswählen") { showConvertConfirmation = true }
                        } else if suggestion == .calendar && draft?.forAppointment == false {
                            Button("Termin daraus machen") { prepareCalendarProposal() }
                        }
                    }
                    if let error = appleAnalysisError,
                       appleAnalyzedText == draft?.text.trimmingCharacters(in: .whitespacesAndNewlines) {
                        Text(error).font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Nur auf ausdrücklichen Tastendruck. Keine Übertragung an Groq oder Gemini. Vorschläge werden nicht automatisch übernommen.")
                        .font(.footnote).foregroundStyle(.secondary)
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
                        Picker("Fachrichtung", selection: binding.specialtyID) {
                            Text("Noch nicht zugeordnet").tag(nil as UUID?)
                            ForEach(MedicalSpecialtyStore.shared.specialties) { specialty in
                                Text(specialty.name).tag(Optional(specialty.id))
                            }
                        }
                        if draft?.specialtyID != nil {
                            Picker("Gültigkeit des Gesprächspunkts", selection: binding.recurringMedicalTopic) {
                                Text("Nur für einen Termin").tag(false)
                                Text("Dauerhaftes Gesprächsthema").tag(true)
                            }
                            .onChange(of: draft?.recurringMedicalTopic) { _, isRecurring in
                                if isRecurring == true { draft?.medicalAppointmentID = nil }
                            }
                            if draft?.recurringMedicalTopic == false {
                                Picker("Konkreter Arzttermin", selection: binding.medicalAppointmentID) {
                                    Text("Noch keinem Termin zugeordnet").tag(nil as UUID?)
                                    ForEach(calendarStore.entries.sorted(by: { $0.start < $1.start })) { appointment in
                                        Text("\(appointment.title) · \(appointment.start.formatted(date: .abbreviated, time: .shortened))")
                                            .tag(Optional(appointment.id))
                                    }
                                }
                                Text("Ohne Terminzuordnung bleibt der Punkt für einen späteren Arzttermin verfügbar.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        } else {
                            Text("Wähle zuerst eine Fachrichtung. Ohne Zuordnung bleibt dein Gesprächspunkt in der allgemeinen Sammlung.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Toggle("Beim Termin besprochen", isOn: binding.discussed)
                    }
                    Toggle("Archiviert", isOn: binding.archived)
                }
                if draft?.forAppointment == false {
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
                            Label("Als Aufgabe oder Routine übernehmen", systemImage: "checklist")
                        }
                        .disabled((draft?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) != false)
                    }
                    Text("Die ursprüngliche Notiz bleibt erhalten. Pro Notiz wird nur eine Aufgabe erstellt.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                }
                if draft?.forAppointment == false {
                    Section("Mit einem bestehenden Termin verknüpfen") {
                        Picker("Termin auswählen", selection: $selectedCalendarAppointmentID) {
                            Text("Bitte auswählen").tag(nil as UUID?)
                            ForEach(calendarStore.entries.sorted(by: { $0.start < $1.start })) { appointment in
                                Text("\(appointment.title) · \(appointment.start.formatted(date: .abbreviated, time: .shortened))")
                                    .tag(Optional(appointment.id))
                            }
                        }
                        Button {
                            showCalendarLinkConfirmation = true
                        } label: {
                            Label("Gedanken mit Termin verknüpfen", systemImage: "calendar.badge.plus")
                        }
                        .disabled(selectedCalendarAppointmentID == nil)
                        Text("Der Gedanke bleibt unverändert. Er wird nur dem ausgewählten bestehenden KOMPASS-Termin zugeordnet.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Divider()
                        TextField("Neuer Termin – Titel", text: $newCalendarTitle)
                        DatePicker("Datum und Uhrzeit", selection: $newCalendarDate, displayedComponents: [.date, .hourAndMinute])
                        Button {
                            showCreateCalendarConfirmation = true
                        } label: {
                            Label("Neuen Termin aus Gedanken anlegen", systemImage: "calendar.badge.plus")
                        }
                        .disabled(newCalendarTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Text("Ein neuer Termin wird erst nach deiner Bestätigung angelegt. Dein Gedanke bleibt erhalten.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section {
                    Button("Änderungen speichern") {
                        guard let value = draft, !value.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        var saved = value
                        if saved.recurringMedicalTopic { saved.medicalAppointmentID = nil }
                        store.update(saved)
                        dismiss()
                    }
                    .disabled((draft?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) != false)
                }
                Section {
                    Button(role: .destructive) { showDeleteConfirmation = true } label: {
                        Label("Notiz endgültig löschen", systemImage: "trash")
                    }
                } footer: {
                    Text("Bereits aus dieser Notiz erstellte Aufgaben bleiben bestehen.")
                }
            }
        }
        .navigationTitle("Notiz bearbeiten")
        .kompassCanvas()
        .sheet(isPresented: $showCalendarProposal) {
            NavigationStack {
                Form {
                    Section {
                        TextField("Titel", text: $newCalendarTitle)
                        DatePicker("Datum und Uhrzeit", selection: $newCalendarDate,
                                   displayedComponents: [.date, .hourAndMinute])
                    } header: {
                        Text("Termin aus Gedanken")
                    } footer: {
                        Text(calendarPrefillNotice.isEmpty
                             ? "Bitte Datum, Uhrzeit und Titel prüfen, bevor du den Termin erstellst."
                             : calendarPrefillNotice)
                    }
                    Section {
                        Text("Der Originalgedanke bleibt erhalten und wird mit dem neuen KOMPASS-Termin verknüpft. Es erfolgt keine automatische Speicherung.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .navigationTitle("Termin vorbereiten")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") { showCalendarProposal = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Termin erstellen") {
                            createCalendarAppointment()
                            showCalendarProposal = false
                        }
                        .disabled(newCalendarTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .kompassKeyboardDone()
        }
        .confirmationDialog("Gedanken als Aufgabe übernehmen?", isPresented: $showConvertConfirmation) {
            Button("Einmalige Aufgabe erstellen") { conversionRepeatDays = nil; convertToTask() }
            Button("Tägliche Routine erstellen") { conversionRepeatDays = 1; convertToTask() }
            Button("Wöchentliche Routine erstellen") { conversionRepeatDays = 7; convertToTask() }
            Button("Abbrechen", role: .cancel) { }
        } message: {
            Text("Du entscheidest, ob aus dem Gedanken eine einmalige Aufgabe oder eine wiederkehrende Routine wird. Der Originalgedanke bleibt erhalten; es wird keine zweite Aufgabe aus demselben Gedanken angelegt.")
        }
        .confirmationDialog("Gedanken mit diesem Termin verknüpfen?", isPresented: $showCalendarLinkConfirmation, titleVisibility: .visible) {
            Button("Verknüpfung erstellen") { linkToCalendarAppointment() }
            Button("Abbrechen", role: .cancel) { }
        } message: {
            Text("Es wird kein neuer Termin angelegt. Der Gedanke bleibt in deiner Sammlung bestehen.")
        }
        .confirmationDialog("Neuen Termin wirklich erstellen?", isPresented: $showCreateCalendarConfirmation, titleVisibility: .visible) {
            Button("Termin erstellen und Gedanken verknüpfen") { createCalendarAppointment() }
            Button("Abbrechen", role: .cancel) { }
        } message: {
            Text("Der Termin wird lokal in KOMPASS gespeichert. Der ursprüngliche Gedanke bleibt erhalten.")
        }
        .confirmationDialog("Notiz endgültig löschen?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button("Endgültig löschen", role: .destructive) {
                store.delete(thoughtID: id)
                dismiss()
            }
            Button("Abbrechen", role: .cancel) { }
        } message: {
            Text("Diese Aktion kann nicht rückgängig gemacht werden. Eine bereits erstellte Aufgabe bleibt bestehen.")
        }
        .onAppear { draft = store.entries.first(where: { $0.id == id }) }
        .onDisappear { appleAnalysisRequestID = nil }
            .kompassKeyboardDone()
    }

    private func prepareCalendarProposal() {
        guard let thought = draft?.text.trimmingCharacters(in: .whitespacesAndNewlines),
              !thought.isEmpty, draft?.forAppointment == false else { return }
        newCalendarTitle = thought
        // Keine erfundene Zeit übernehmen: Nur klar erkennbare Angaben vorbefüllen.
        let recognizedDate = K1CalendarDateParser.parse(thought)
        newCalendarDate = recognizedDate ?? Date().addingTimeInterval(3600)
        if recognizedDate == nil {
            calendarPrefillNotice = "Datum oder Uhrzeit konnte nicht sicher erkannt werden. Die angezeigte Zeit ist nur ein Platzhalter – bitte unbedingt ändern."
        } else if !K1CalendarDateParser.containsExplicitTime(thought) {
            calendarPrefillNotice = "Ein Datum wurde erkannt, aber keine Uhrzeit. 09:00 Uhr ist nur ein Platzhalter – bitte prüfen."
        } else {
            calendarPrefillNotice = "Datum und Uhrzeit wurden aus dem Gedanken übernommen. Bitte vor dem Speichern prüfen."
        }
        showCalendarProposal = true
    }

    private func linkToCalendarAppointment() {
        guard let appointmentID = selectedCalendarAppointmentID,
              var appointment = calendarStore.entries.first(where: { $0.id == appointmentID }),
              let value = draft,
              !value.forAppointment,
              !value.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        // Die editierte Notiz vor der Verknüpfung sichern; UUID bleibt stabil.
        store.update(value)
        if !appointment.thoughtIDs.contains(id) {
            appointment.thoughtIDs.append(id)
            calendarStore.save(appointment)
        }
    }

    private func createCalendarAppointment() {
        guard let value = draft, !value.forAppointment,
              !value.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let title = newCalendarTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        // Ein bereits verknüpfter Termin mit identischem Titel und Start wird wiederverwendet.
        // So erzeugt wiederholtes Bestätigen keine zweite Kopie desselben Termins.
        if var existing = calendarStore.entries.first(where: {
            $0.title == title && abs($0.start.timeIntervalSince(newCalendarDate)) < 1 && $0.thoughtIDs.contains(id)
        }) {
            store.update(value)
            if !existing.thoughtIDs.contains(id) { existing.thoughtIDs.append(id) }
            calendarStore.save(existing)
            selectedCalendarAppointmentID = existing.id
            return
        }
        store.update(value)
        var appointment = KAppointment(title: title, start: newCalendarDate)
        appointment.thoughtIDs = [id]
        calendarStore.save(appointment)
        selectedCalendarAppointmentID = appointment.id
    }

    private func convertToTask() {
        guard var value = draft,
              let latest = store.entries.first(where: { $0.id == id }),
              latest.linkedTaskID == nil,
              !latest.forAppointment,
              !value.forAppointment else { return }
        let clean = value.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        value.text = clean
        // Vorher die editierte Notiz speichern, dann die Aufgabe erzeugen.
        store.update(value)
        var task = TaskItem(title: clean)
        task.repeatEveryDays = conversionRepeatDays
        appState.tasks.insert(task, at: 0)
        if store.linkTask(thoughtID: id, taskID: task.id) {
            draft = store.entries.first(where: { $0.id == id })
        }
    }
}


// Kein Pflichtfragebogen: Der Terminmodus zeigt ausschließlich bereits gesammelte Themen.
// J2.3: Fachrichtung = dauerhafte Sammlung, Termin = eigener Satz an Notizen.
// Die bisherigen UUIDs und UserDefaults-Daten bleiben erhalten.
struct MedicalVisitObservation: Identifiable, Codable {
    var id: UUID = UUID()
    var appointmentID: UUID
    var topicID: UUID
    var text: String
    var updatedAt: Date = Date()
}

@MainActor final class MedicalVisitObservationStore: ObservableObject {
    static let shared = MedicalVisitObservationStore()
    @Published private(set) var entries: [MedicalVisitObservation] = []
    private let key = "kompass.medical.visitObservations.v1"
    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([MedicalVisitObservation].self, from: data) {
            entries = saved
        }
    }
    func restore(_ values: [MedicalVisitObservation]) {
        entries = values
        persist()
    }
    private func persist() {
        if let data = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(data, forKey: key) }
    }
    func text(appointmentID: UUID, topicID: UUID) -> String {
        entries.first { $0.appointmentID == appointmentID && $0.topicID == topicID }?.text ?? ""
    }
    func setText(_ text: String, appointmentID: UUID, topicID: UUID) {
        if let index = entries.firstIndex(where: { $0.appointmentID == appointmentID && $0.topicID == topicID }) {
            entries[index].text = text
            entries[index].updatedAt = Date()
        } else {
            entries.append(MedicalVisitObservation(appointmentID: appointmentID, topicID: topicID, text: text))
        }
        persist()
    }
}

private struct MedicalVisitTopicRow: View {
    let topic: CapturedThought
    let appointmentID: UUID
    @ObservedObject private var observations = MedicalVisitObservationStore.shared
    private var note: Binding<String> {
        Binding(get: { observations.text(appointmentID: appointmentID, topicID: topic.id) },
                set: { observations.setText($0, appointmentID: appointmentID, topicID: topic.id) })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(topic.text, systemImage: "repeat")
            TextField("Beobachtung für diesen Termin", text: note, axis: .vertical)
                .lineLimit(2...5)
        }
    }
}

private struct MedicalVisitPointRow: View {
    let point: CapturedThought
    let appointmentID: UUID?
    @ObservedObject private var thoughts = ThoughtsStore.shared
    private var importance: String { ["Wichtig", "Normal", "Später"][max(0, min(2, point.priority))] }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                var changed = point
                changed.discussed.toggle()
                thoughts.update(changed)
            } label: {
                Label(point.text, systemImage: point.discussed ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(.primary)
            }
            HStack {
                Text("Wichtigkeit: \(importance)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Menu("Ändern") {
                    ForEach(0..<3, id: \.self) { value in
                        Button(["Wichtig", "Normal", "Später"][value]) {
                            var changed = point
                            changed.priority = value
                            thoughts.update(changed)
                        }
                    }
                }.font(.caption)
            }
            Menu {
                if !point.recurringMedicalTopic {
                    Button("Dauerhaft anheften", systemImage: "pin") {
                        var changed = point
                        changed.recurringMedicalTopic = true
                        changed.medicalAppointmentID = nil
                        changed.discussed = false
                        thoughts.update(changed)
                    }
                }
                if point.medicalAppointmentID == nil, let appointmentID {
                    Button("Diesem Termin fest zuordnen", systemImage: "calendar.badge.plus") {
                        thoughts.assignMedicalAppointment(thoughtID: point.id, appointmentID: appointmentID)
                    }
                } else if point.medicalAppointmentID != nil {
                    Button("Zurück zu allgemeinen Punkten", systemImage: "arrow.uturn.backward") {
                        thoughts.assignMedicalAppointment(thoughtID: point.id, appointmentID: nil)
                    }
                }
            } label: { Label("Zuordnung", systemImage: "ellipsis.circle").font(.caption) }
        }
    }
}

struct AppointmentModeView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @ObservedObject private var specialties = MedicalSpecialtyStore.shared
    @ObservedObject private var history = AppointmentHistory.shared
    @ObservedObject private var observations = MedicalVisitObservationStore.shared
    @ObservedObject private var calendar = CalendarStore.shared
    @State private var selectedSpecialtyID: UUID? = nil
    @State private var selectedAppointmentID: UUID? = nil
    @State private var newPoint = ""
    @State private var newPointPriority = 1
    @State private var newPointDestination = 0 // 0 = Termin, 1 = Allgemein, 2 = Dauerhaft
    @State private var confirmFinish = false
    @State private var showHistory = false

    private var selectedAppointment: KAppointment? {
        calendar.entries.first { $0.id == selectedAppointmentID }
    }
    private var eligibleAppointments: [KAppointment] {
        guard let specialty = specialties.specialties.first(where: { $0.id == selectedSpecialtyID }) else { return [] }
        // Bereits explizit zugeordnete Termine bleiben unabhängig von ihrem Titel verfügbar.
        let assignedIDs = Set(thoughts.entries.filter { $0.specialtyID == specialty.id }.compactMap(\.medicalAppointmentID))
        let words = specialty.name.lowercased().split(separator: " ").map(String.init)
        let candidates = calendar.entries.filter { item in
            guard !item.isAnnualBirthday else { return false }
            let title = item.title.lowercased()
            return assignedIDs.contains(item.id) || words.contains(where: { $0.count > 3 && title.contains($0) }) ||
                   title.contains("arzt") || title.contains("praxis") || title.contains("sprechstunde") ||
                   title.contains("psychiat") || title.contains("therapie")
        }.sorted { $0.start < $1.start }
        // Bei untypisch benannten Arztterminen die manuelle Auswahl nicht blockieren.
        return candidates.isEmpty ? calendar.entries.filter { !$0.isAnnualBirthday }.sorted { $0.start < $1.start } : candidates
    }
    private func prioritySorted(_ values: [CapturedThought]) -> [CapturedThought] {
        values.sorted { $0.priority == $1.priority ? $0.createdAt < $1.createdAt : $0.priority < $1.priority }
    }
    private var recurring: [CapturedThought] {
        prioritySorted(thoughts.entries.filter { $0.forAppointment && !$0.archived && $0.specialtyID == selectedSpecialtyID && $0.recurringMedicalTopic })
    }
    private var currentPoints: [CapturedThought] {
        prioritySorted(thoughts.entries.filter {
            $0.forAppointment && !$0.archived && $0.specialtyID == selectedSpecialtyID && !$0.recurringMedicalTopic &&
            $0.medicalAppointmentID == selectedAppointmentID && selectedAppointmentID != nil
        })
    }
    private var unassignedPoints: [CapturedThought] {
        prioritySorted(thoughts.entries.filter {
            $0.forAppointment && !$0.archived && $0.specialtyID == selectedSpecialtyID && !$0.recurringMedicalTopic && $0.medicalAppointmentID == nil
        })
    }
    private var completed: [CapturedThought] { currentPoints.filter(\.discussed) }
    private var hasWrittenObservations: Bool {
        guard let appointmentID = selectedAppointmentID else { return false }
        return observations.entries.contains { observation in
            observation.appointmentID == appointmentID && recurring.contains(where: { topic in topic.id == observation.topicID }) &&
            !observation.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var body: some View {
        NavigationStack {
            List {
                selectionSection
                if selectedSpecialtyID != nil {
                    recurringSection
                    if selectedAppointmentID != nil {
                        appointmentPointsSection
                        unassignedSection
                        journalSection
                        finishSection
                    } else {
                        Section {
                            Text("Wähle einen Kalendertermin, um eigene Gesprächspunkte und Beobachtungen für genau diesen Termin zu speichern.")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                historySection
            }
            .navigationTitle("Mein Arzttermin")
            .onChange(of: selectedSpecialtyID) { _, _ in selectedAppointmentID = nil }
            .kompassCanvas()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Schließen") { dismiss() } } }
            .confirmationDialog("Termin abschließen?", isPresented: $confirmFinish) {
                Button("Gespräch dokumentieren") { finishSelectedAppointment() }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("Besprochene Punkte und Beobachtungen werden dokumentiert. Dauerhafte Themen und andere Termine bleiben bestehen.")
            }
            .sheet(isPresented: $showHistory) { historySheet }
        }
    }

    private var selectionSection: some View {
        Section("Gespräch vorbereiten") {
            Picker("Fachrichtung", selection: $selectedSpecialtyID) {
                Text("Bitte auswählen").tag(nil as UUID?)
                ForEach(specialties.specialties) { specialty in
                    Text(specialty.name).tag(Optional(specialty.id))
                }
            }
            Picker("Kalendertermin", selection: $selectedAppointmentID) {
                Text("Bitte auswählen").tag(nil as UUID?)
                ForEach(eligibleAppointments) { item in
                    Text("\(item.title) · \(item.start.formatted(date: .abbreviated, time: .omitted)) um \(item.start.formatted(date: .omitted, time: .shortened))")
                        .tag(Optional(item.id))
                }
            }
            if selectedSpecialtyID != nil && eligibleAppointments.isEmpty {
                Text("Kein passender Arzttermin gefunden. Lege im Kalender einen Termin mit einem erkennbaren Arztnamen an.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private var recurringSection: some View {
        Section("Dauerhafte Gesprächsthemen") {
            if recurring.isEmpty { Text("Noch keine dauerhaften Themen").foregroundStyle(.secondary) }
            ForEach(recurring) { topic in
                VStack(alignment: .leading, spacing: 6) {
                    if let appointmentID = selectedAppointmentID {
                        MedicalVisitTopicRow(topic: topic, appointmentID: appointmentID)
                    } else { Text(topic.text) }
                    HStack {
                        Text(["Wichtig", "Normal", "Später"][max(0, min(2, topic.priority))])
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Menu("Bearbeiten") {
                            ForEach(0..<3, id: \.self) { value in
                                Button(["Wichtig", "Normal", "Später"][value]) {
                                    var changed = topic
                                    changed.priority = value
                                    thoughts.update(changed)
                                }
                            }
                            Button("Dauerhaft lösen", systemImage: "pin.slash") {
                                var changed = topic
                                changed.recurringMedicalTopic = false
                                changed.medicalAppointmentID = nil
                                changed.discussed = false
                                thoughts.update(changed)
                            }
                        }.font(.caption)
                    }
                }
            }
        }
    }
    private var appointmentPointsSection: some View {
        Section("Nur für diesen Termin") {
            TextField("Neuen Gesprächspunkt notieren", text: $newPoint, axis: .vertical)
            Picker("Speichern als", selection: $newPointDestination) {
                Text("Für diesen Termin").tag(0)
                Text("Allgemeiner Punkt").tag(1)
                Text("Dauerhaftes Thema").tag(2)
            }
            Picker("Wichtigkeit", selection: $newPointPriority) {
                Text("Wichtig").tag(0)
                Text("Normal").tag(1)
                Text("Später").tag(2)
            }
            Button("Gesprächspunkt hinzufügen") { addPoint() }
                .disabled(newPoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if currentPoints.isEmpty { Text("Noch keine Punkte für diesen Termin").foregroundStyle(.secondary) }
            ForEach(currentPoints) { point in
                MedicalVisitPointRow(point: point, appointmentID: selectedAppointmentID)
            }
        }
    }
    @ViewBuilder private var unassignedSection: some View {
        if !unassignedPoints.isEmpty {
            Section("Allgemeine Punkte übernehmen") {
                ForEach(unassignedPoints) { point in
                    MedicalVisitPointRow(point: point, appointmentID: selectedAppointmentID)
                }
            }
        }
    }
    @ViewBuilder private var journalSection: some View {
        if let appointmentID = selectedAppointmentID {
            let linked = appState.journal.filter { $0.linkedAppointmentID == appointmentID }
            if !linked.isEmpty {
                Section("Verknüpfte Journaleinträge") {
                    ForEach(linked) { entry in
                        VStack(alignment: .leading) {
                            Text(entry.title.isEmpty ? "Journaleintrag" : entry.title).font(.headline)
                            Text(entry.body).font(.subheadline)
                        }
                    }
                }
            }
        }
    }
    private var finishSection: some View {
        Section {
            Button("Termin abschließen") { confirmFinish = true }
                .disabled(completed.isEmpty && !hasWrittenObservations)
        } footer: {
            Text("Besprochene Punkte werden archiviert; terminbezogene Beobachtungen bleiben in der Historie. Dauerhafte Themen bleiben erhalten.")
        }
    }
    @ViewBuilder private var historySection: some View {
        if !history.records.isEmpty {
            Section {
                Button("Vergangene Termine anzeigen (\(history.records.count))") { showHistory = true }
            }
        }
    }
    private var historySheet: some View {
        NavigationStack {
            List {
                ForEach(history.records.sorted(by: { $0.date > $1.date })) { record in
                    Section(record.date.formatted(date: .long, time: .omitted)) {
                        if let specialty = specialties.specialties.first(where: { $0.id == record.specialtyID }) {
                            Text(specialty.name).font(.headline)
                        }
                        ForEach(Array(record.topics.enumerated()), id: \.offset) { item in Text(item.element) }
                        ForEach(Array(record.observations.enumerated()), id: \.offset) { item in
                            Label(item.element, systemImage: "note.text")
                        }
                    }
                }
            }
            .navigationTitle("Vergangene Termine")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { showHistory = false } } }
        }
    }
    private func addPoint() {
        guard let specialtyID = selectedSpecialtyID, let appointmentID = selectedAppointmentID else { return }
        let value = newPoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        var thought = CapturedThought(text: value, forAppointment: true)
        thought.specialtyID = specialtyID
        thought.medicalAppointmentID = newPointDestination == 0 ? appointmentID : nil
        thought.recurringMedicalTopic = newPointDestination == 2
        thought.priority = newPointPriority
        thoughts.updateOrInsert(thought)
        newPoint = ""
        newPointPriority = 1
        newPointDestination = 0
    }
    private func finishSelectedAppointment() {
        let finished = completed
        for point in finished {
            var changed = point
            changed.archived = true
            changed.archivedAt = Date()
            thoughts.update(changed)
        }
        // Terminbezogene Beobachtungen und Punkt-IDs bleiben auch nach dem Abschluss nachvollziehbar.
        let visitNotes: [String] = observations.entries.compactMap { observation in
            guard observation.appointmentID == selectedAppointmentID,
                  let topic = recurring.first(where: { $0.id == observation.topicID }),
                  !observation.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return "\(topic.text): \(observation.text)"
        }
        history.record(date: selectedAppointment?.start ?? Date(), topics: finished.map(\.text),
                       specialtyID: selectedSpecialtyID, calendarAppointmentID: selectedAppointmentID,
                       pointIDs: finished.map(\.id), observations: visitNotes)
    }
}

// K1-F01: Bewusst konservative, rein lokale Datumserkennung für konkrete deutsche
// Angaben. Bei uneindeutigen Formulierungen bleibt das Datum im Formular editierbar.
private enum K1CalendarDateParser {
    private static let months: [String: Int] = [
        "januar": 1, "februar": 2, "märz": 3, "maerz": 3, "april": 4,
        "mai": 5, "juni": 6, "juli": 7, "august": 8, "september": 9,
        "oktober": 10, "november": 11, "dezember": 12
    ]

    private static func captures(_ expression: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: expression, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { index in
            guard let range = Range(match.range(at: index), in: text) else { return "" }
            return String(text[range])
        }
    }

    static func containsExplicitTime(_ text: String) -> Bool {
        captures(#"\bum\s+\d{1,2}(?::\d{2})?\s*(?:uhr)?\b"#, in: text) != nil ||
        captures(#"\b\d{1,2}:\d{2}\s*(?:uhr)?\b"#, in: text) != nil
    }

    static func parse(_ text: String) -> Date? {
        var year = 0, month = 0, day = 0
        if let date = captures(#"\b(\d{1,2})\.\s*(\d{1,2})\.(?:\s*)(\d{4})\b"#, in: text),
           let d = Int(date[1]), let m = Int(date[2]), let y = Int(date[3]) {
            day = d; month = m; year = y
        } else if let date = captures(#"\b(\d{1,2})\.?\s+(januar|februar|märz|maerz|april|mai|juni|juli|august|september|oktober|november|dezember)\s+(\d{4})\b"#, in: text),
                  let d = Int(date[1]), let m = months[date[2].lowercased()], let y = Int(date[3]) {
            day = d; month = m; year = y
        } else {
            return nil
        }
        guard (2000...2100).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }

        var hour = 9, minute = 0
        if let time = captures(#"\bum\s+(\d{1,2})(?::(\d{2}))?\s*(?:uhr)?\b"#, in: text),
           let h = Int(time[1]) {
            hour = h; minute = Int(time[2]) ?? 0
        } else if let time = captures(#"\b(\d{1,2}):(\d{2})\s*(?:uhr)?\b"#, in: text),
                  let h = Int(time[1]), let m = Int(time[2]) {
            hour = h; minute = m
        }
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "de_DE")
        calendar.timeZone = .current
        let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        guard let result = calendar.date(from: parts) else { return nil }
        let checked = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: result)
        guard checked.year == year, checked.month == month, checked.day == day,
              checked.hour == hour, checked.minute == minute else { return nil }
        return result
    }
}
