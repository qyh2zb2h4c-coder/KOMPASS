import Foundation
import SwiftUI

// R-02: App-weite Suche. Kein zusätzlicher Speicher, kein externer Dienst,
// keine Änderung der bestehenden UUIDs oder des Backupformats.
enum KSearchArea: String, CaseIterable, Identifiable {
    case all = "Alle"
    case tasks = "Aufgaben"
    case routines = "Routinen"
    case appointments = "Termine"
    case thoughts = "Gedanken"
    case journal = "Journal"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .all: return "magnifyingglass"
        case .tasks: return "checkmark.circle"
        case .routines: return "repeat"
        case .appointments: return "calendar"
        case .thoughts: return "brain.head.profile"
        case .journal: return "heart.text.square"
        }
    }
}

struct KSearchEntry: Identifiable {
    let area: KSearchArea
    let recordID: UUID
    let title: String
    let preview: String
    let hint: String
    let date: Date
    let rank: Int

    var id: String { area.rawValue + "." + recordID.uuidString }
}

// Rein lesender Suchindex. Er wird aus den vorhandenen Live-Daten gebildet,
// damit Löschen/Ändern keine veralteten Treffer hinterlässt.
enum KSearchIndex {
    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale.current)
    }

    static func score(query: String, title: String, fields: [String]) -> Int? {
        let tokens = normalized(query)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return nil }
        let heading = normalized(title)
        let content = normalized(([title] + fields).joined(separator: " "))
        guard tokens.allSatisfy({ content.contains($0) }) else { return nil }
        if heading == tokens.joined(separator: " ") { return 120 }
        if heading.hasPrefix(tokens.joined(separator: " ")) { return 90 }
        if tokens.allSatisfy({ heading.contains($0) }) { return 70 }
        if tokens.contains(where: { heading.contains($0) }) { return 45 }
        return 20
    }

    static func search(_ query: String, area: KSearchArea,
                       tasks: [TaskItem], appointments: [KAppointment],
                       thoughts: [CapturedThought], journal: [JournalEntry]) -> [KSearchEntry] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        var matches: [KSearchEntry] = []

        for task in tasks {
            let kind: KSearchArea = task.repeatEveryDays == nil ? .tasks : .routines
            guard area == .all || area == kind else { continue }
            let stepTexts = task.steps.map(\.text)
            guard let rank = score(query: query, title: task.title,
                                   fields: stepTexts + [task.firstStep ?? "", task.ifCue ?? ""]) else { continue }
            let note = stepTexts.first(where: { !$0.isEmpty }) ?? task.firstStep ?? ""
            let status: String
            if task.done { status = "Erledigt" }
            else if task.routinePaused { status = "Pausiert" }
            else if task.repeatEveryDays != nil { status = "Wiederkehrend" }
            else { status = "Aufgabe" }
            matches.append(KSearchEntry(area: kind, recordID: task.id,
                                        title: task.title, preview: note, hint: status,
                                        date: task.nextDueDate ?? task.created, rank: rank))
        }
        if area == .all || area == .appointments {
            for item in appointments {
                guard let rank = score(query: query, title: item.title,
                                       fields: [item.notes]) else { continue }
                matches.append(KSearchEntry(area: .appointments, recordID: item.id,
                                            title: item.title, preview: item.notes,
                                            hint: item.isAnnualBirthday ? "Geburtstag" : "Termin",
                                            date: item.displayedStart, rank: rank))
            }
        }
        if area == .all || area == .thoughts {
            for item in thoughts {
                guard let rank = score(query: query, title: item.text,
                                       fields: [item.category]) else { continue }
                let title = String(item.text.prefix(90))
                matches.append(KSearchEntry(area: .thoughts, recordID: item.id,
                                            title: title, preview: "",
                                            hint: item.archived ? "Archiviert" : item.category,
                                            date: item.updatedAt, rank: rank))
            }
        }
        if area == .all || area == .journal {
            for item in journal {
                let heading = item.title.isEmpty ? "Journaleintrag" : item.title
                guard let rank = score(query: query, title: item.title,
                                       fields: [item.body]) else { continue }
                matches.append(KSearchEntry(area: .journal, recordID: item.id,
                                            title: heading, preview: item.body,
                                            hint: "Privater Journaleintrag",
                                            date: item.date, rank: rank))
            }
        }
        return matches.sorted {
            if $0.rank != $1.rank { return $0.rank > $1.rank }
            if $0.date != $1.date { return $0.date > $1.date }
            return $0.id < $1.id
        }
    }
}

struct KGlobalSearchView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var calendar = CalendarStore.shared
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @State private var query = ""
    @State private var area: KSearchArea = .all
    @FocusState private var searchFocused: Bool

    private var results: [KSearchEntry] {
        KSearchIndex.search(query, area: area, tasks: state.tasks,
                            appointments: calendar.entries,
                            thoughts: thoughts.entries, journal: state.journal)
    }
    private var hasQuery: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 11) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Was suchst du?", text: $query)
                            .focused($searchFocused)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .accessibilityLabel("Suchbegriff")
                        if !query.isEmpty {
                            Button { query = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Suche löschen")
                        }
                    }
                    .padding(.vertical, 4)
                    HStack {
                        Text("Bereich").foregroundStyle(.secondary)
                        Spacer()
                        Picker("Bereich", selection: $area) {
                            ForEach(KSearchArea.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                } footer: {
                    Text("Nur Daten in KOMPASS. Deine Suche wird nicht an eine KI oder einen Server gesendet.")
                }

                if !hasQuery {
                    Section {
                        ContentUnavailableView("Etwas wiederfinden", systemImage: "magnifyingglass",
                            description: Text("Suche nach Aufgaben, Routinen, Terminen, Gedanken oder Journaleinträgen."))
                    }
                } else if results.isEmpty {
                    Section {
                        ContentUnavailableView("Nichts gefunden", systemImage: "magnifyingglass",
                            description: Text("Versuche ein anderes Wort oder wähle „Alle“."))
                    }
                } else {
                    Section("Treffer") {
                        ForEach(results.prefix(100)) { result in
                            NavigationLink { destination(for: result) } label: {
                                resultRow(result)
                            }
                        }
                        if results.count > 100 {
                            Text("Es gibt weitere Treffer. Gib einen genaueren Suchbegriff ein.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Suche")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { dismiss() }
                }
            }
            .onAppear { searchFocused = true }
        }
    }

    private func resultRow(_ result: KSearchEntry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: result.area.symbol)
                .font(.system(size: 19))
                .foregroundStyle(.tint)
                .frame(width: 25)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 5) {
                Text(result.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                if !result.preview.isEmpty {
                    Text(result.preview)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Text("\(result.area.rawValue) · \(result.hint) · \(result.date.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private func destination(for result: KSearchEntry) -> some View {
        switch result.area {
        case .tasks, .routines: TaskCoachView(taskID: result.recordID)
        case .appointments: KConstellationAppointmentDetail(id: result.recordID)
        case .thoughts: ThoughtEditorView(id: result.recordID)
        case .journal: KSearchJournalDetail(entryID: result.recordID)
        case .all: EmptyView()
        }
    }
}

// Journal-Treffer öffnen genau den gewählten Eintrag. Einträge werden hier
// nicht kopiert: Bearbeiten nutzt unverändert AppState.journal.
struct KSearchJournalDetail: View {
    @EnvironmentObject private var state: AppState
    let entryID: UUID
    @State private var editing: JournalEntry?
    private var entry: JournalEntry? { state.journal.first(where: { $0.id == entryID }) }

    var body: some View {
        ScrollView {
            if let entry {
                VStack(alignment: .leading, spacing: 16) {
                    Text(entry.date.formatted(date: .long, time: .shortened))
                        .font(.caption).foregroundStyle(.secondary)
                    if !entry.title.isEmpty { Text(entry.title).font(.title2.bold()) }
                    Text(entry.body).font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { editing = entry } label: {
                        Label("Eintrag bearbeiten", systemImage: "pencil")
                    }
                    .buttonStyle(.bordered)
                    NavigationLink {
                        JournalAIAdviceView(entryID: entry.id)
                    } label: {
                        Label(entry.adviceMessages.isEmpty ? "Rat von KI" : "KI-Gespräch öffnen",
                              systemImage: "sparkles")
                    }
                    .buttonStyle(.bordered)
                    Text("KI wird nur auf deinen ausdrücklichen Wunsch geöffnet.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(20)
            } else {
                ContentUnavailableView("Eintrag nicht mehr vorhanden", systemImage: "doc.questionmark")
            }
        }
        .navigationTitle("Journaleintrag")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { current in
            JournalEditSheet(entry: current) { changed in
                guard let index = state.journal.firstIndex(where: { $0.id == changed.id }) else { return }
                state.journal[index] = changed
            }
        }
    }
}
