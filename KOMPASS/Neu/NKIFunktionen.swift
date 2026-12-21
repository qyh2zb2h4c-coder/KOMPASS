import SwiftUI
import AppIntents

// 2.7: Die KI auf dem iPhone, tief eingebunden. Alles laeuft lokal.
// Jede Funktion zeigt erst einen Vorschlag; uebernommen wird nur, was du bestaetigst.

@MainActor
enum NAI {
    /// 3.5: Bereit, wenn das geladene Modell da ist oder die Apple-KI des iPhones laeuft.
    static var ready: Bool { NLocalAI.downloadedFlag || NAppleAI.available }
    /// Welche KI gerade antwortet (fuer kurze Hinweise in der Oberflaeche).
    static var engineName: String { NLocalAI.downloadedFlag ? NLocalAI.shared.model.name : (NAppleAI.available ? "Apple-KI" : "keine") }

    static func ask(_ system: String, _ user: String, max: Int = 500) async throws -> String {
        try await chat(instructions: system + "\nAntworte immer auf Deutsch.", messages: [(true, user)], maxTokens: max)
    }

    /// Eine Stelle fuer alle KI-Antworten: zuerst das geladene Modell (MLX), sonst die Apple-KI.
    /// Alles bleibt auf dem iPhone.
    static func chat(instructions: String, messages: [(user: Bool, text: String)], maxTokens: Int = 700) async throws -> String {
        if NLocalAI.downloadedFlag {
            return try await NLocalAI.shared.answer(instructions: instructions, messages: messages, maxTokens: maxTokens)
        }
        if NAppleAI.available {
            return try await NAppleAI.answer(instructions: instructions, messages: messages)
        }
        throw NLocalAIError.notDownloaded
    }

    static var todayLine: String {
        let f = Date.FormatStyle().weekday(.wide).day().month(.wide).year().hour().minute().locale(Locale(identifier: "de_DE"))
        return "Jetzt ist \(Date().formatted(f))."
    }
}

// MARK: - Sortieren (Festhalten und Kopf leeren)

struct NAIItem: Identifiable, Hashable {
    enum Kind: String, CaseIterable { case aufgabe = "Aufgabe", termin = "Termin", besorgung = "Besorgung", ausflug = "Ausflug", gedanke = "Gedanke", sorge = "Sorge", idee = "Idee", arzt = "Arztthema"
        var symbol: String {
            switch self {
            case .aufgabe: return "checkmark.circle"
            case .besorgung: return "cart"
            case .ausflug: return "car"
            case .termin: return "calendar"
            case .gedanke: return "bubble.left"
            case .sorge: return "cloud.rain"
            case .idee: return "lightbulb"
            case .arzt: return "stethoscope"
            }
        }
    }
    let id = UUID()
    var kind: Kind
    var title: String
    var date: Date?
    var steps: [String]
    var keep = true
    /// 4.3: Halte einer Besorgungsrunde oder eines Ausflugs
    var stops: [TWTripStop] = []
    var withKid = false
}

@MainActor
enum NAISorter {
    /// 4.2 Fusion: Mehrere Gedanken auf einmal. Zuerst die KI auf dem iPhone (eigenes Modell, sonst Apple-KI),
    /// ohne KI oder wenn sie nichts findet die festen Regeln aus Tagwerk.
    static func sort(_ text: String) async throws -> [NAIItem] {
        guard NAI.ready else { return withTrips(text, rules(text)) }
        do {
            let result = try await sortAI(text)
            return withTrips(text, result.isEmpty ? rules(text) : result)
        } catch {
            let fallback = rules(text)
            if fallback.isEmpty { throw error }
            return withTrips(text, fallback)
        }
    }

    /// 4.3: Erkennt Tagwerks Runden („erst zu dm, dann IKEA, mit dem Kind“) und macht daraus einen Ausflug
    /// oder eine Besorgungsrunde. Einzelne Einkäufe an diesen Orten gehen darin auf.
    static func withTrips(_ text: String, _ items: [NAIItem]) -> [NAIItem] {
        guard !NVariante.freunde else { return items }
        let kidName = TWStore.shared.setup.prefs.kidName
        guard let trip = TWTripParser.detect(text, kidName: kidName), !trip.stops.isEmpty else { return items }
        let places = trip.stops.map { $0.place.lowercased() }.filter { $0.count >= 2 }
        var out = items.filter { item in
            guard item.kind == .besorgung || item.kind == .aufgabe else { return true }
            let t = item.title.lowercased()
            return !places.contains { t.contains($0) }
        }
        let resolved = TWThoughtParser.resolve(trip.when)
        var date: Date? = nil
        if let day = resolved.day { date = day.addingTimeInterval(TimeInterval((resolved.minute ?? 0) * 60)) }
        var item = NAIItem(kind: .ausflug, title: trip.title, date: date, steps: [])
        item.stops = trip.stops
        item.withKid = trip.withKid
        out.insert(item, at: 0)
        return out
    }

    /// Feste Regeln aus Tagwerk: zerlegt Saetze, erkennt Termine, Besorgungen und Gedanken.
    static func rules(_ text: String) -> [NAIItem] {
        TWThoughtParser.parse(text).map { item -> NAIItem in
            let resolved = TWThoughtParser.resolve(item.when)
            var date: Date? = nil
            if let day = resolved.day ?? (resolved.minute != nil ? Calendar.current.startOfDay(for: Date()) : nil) {
                date = day.addingTimeInterval(TimeInterval((resolved.minute ?? 9 * 60) * 60))
            }
            let kind: NAIItem.Kind
            switch item.kind {
            case .termin: kind = date == nil ? .aufgabe : .termin
            case .besorgung: kind = .besorgung
            case .gedanke: kind = .gedanke
            case .aufgabe: kind = .aufgabe
            }
            return NAIItem(kind: kind, title: item.title, date: date, steps: [])
        }
    }

    private static func sortAI(_ text: String) async throws -> [NAIItem] {
        let system = """
        Du sortierst, was ein Mensch mit ADHS schnell aufgeschrieben hat. \(NAI.todayLine)
        Zerlege den Text in einzelne Punkte. Schreibe für jeden Punkt genau eine Zeile in diesem Format:
        TYP | Titel | Datum | Schritte
        TYP ist eines von: AUFGABE, TERMIN, BESORGUNG, GEDANKE, SORGE, IDEE, ARZT.
        BESORGUNG heißt: etwas kaufen, holen oder abholen (Einkauf, Apotheke, Paket).
        Titel: kurz, höchstens 7 Wörter.
        Datum: nur bei Terminen oder Fristen, im Format JJJJ-MM-TT HH:MM, sonst leer lassen.
        Schritte: nur bei Aufgaben, 2 bis 5 kurze Schritte getrennt mit Semikolon, sonst leer.
        Keine Erklärungen, keine Nummern, nur die Zeilen.
        """
        let raw = try await NAI.ask(system, text, max: 600)
        return parse(raw)
    }

    static func parse(_ raw: String) -> [NAIItem] {
        let df = DateFormatter()
        df.locale = Locale(identifier: "de_DE"); df.dateFormat = "yyyy-MM-dd HH:mm"
        let dfDay = DateFormatter()
        dfDay.locale = Locale(identifier: "de_DE"); dfDay.dateFormat = "yyyy-MM-dd"
        return raw.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "-•*"))) }
            guard parts.count >= 2, !parts[1].isEmpty else { return nil }
            let kind: NAIItem.Kind
            switch parts[0].uppercased() {
            case let s where s.contains("TERMIN"): kind = .termin
            case let s where s.contains("BESORG") || s.contains("EINKAUF"): kind = .besorgung
            case let s where s.contains("SORGE"): kind = .sorge
            case let s where s.contains("IDEE"): kind = .idee
            case let s where s.contains("ARZT"): kind = .arzt
            case let s where s.contains("GEDANKE"): kind = .gedanke
            default: kind = .aufgabe
            }
            let dateText = parts.count > 2 ? parts[2] : ""
            let date = df.date(from: dateText) ?? dfDay.date(from: dateText)
            let steps = parts.count > 3 ? parts[3].split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } : []
            return NAIItem(kind: kind == .termin && date == nil ? .aufgabe : kind, title: String(parts[1].prefix(80)), date: date, steps: kind == .aufgabe ? steps : [])
        }
    }

    /// Speichert die angehakten Punkte ueber die bestehenden Wege von KOMPASS.
    static func save(_ items: [NAIItem], state: AppState) -> Int {
        var count = 0
        for item in items where item.keep {
            switch item.kind {
            case .termin:
                let guess = NCaptureGuess(kind: .termin, title: item.title, date: item.date, hasTime: true, device: nil)
                _ = NCaptureParser.save(guess, kind: .termin, raw: item.title, state: state)
            case .aufgabe:
                let guess = NCaptureGuess(kind: .aufgabe, title: item.title, date: item.date, hasTime: false, device: nil)
                let (_, id) = NCaptureParser.save(guess, kind: .aufgabe, raw: item.title, state: state)
                if let id, let i = state.tasks.firstIndex(where: { $0.id == id }), !item.steps.isEmpty {
                    state.tasks[i].steps.append(contentsOf: item.steps.map { CoachStep(text: $0) })
                }
            case .ausflug:
                let guess = NCaptureGuess(kind: .aufgabe, title: item.title, date: nil, hasTime: false, device: nil)
                let (_, id) = NCaptureParser.save(guess, kind: .aufgabe, raw: item.title, state: state)
                if let id, let i = state.tasks.firstIndex(where: { $0.id == id }) {
                    state.tasks[i].tripStops = item.stops.isEmpty ? [TWTripStop(place: item.title)] : item.stops
                    state.tasks[i].withKid = item.withKid ? true : nil
                    state.tasks[i].kindHint = item.withKid ? nil : "besorgung"
                    if let d = item.date {
                        state.tasks[i].plannedDay = Calendar.current.startOfDay(for: d)
                        let m = TWTime.minuteOfDay(d)
                        if m > 0 { state.tasks[i].plannedMinute = m }
                    }
                }
            case .besorgung:
                let guess = NCaptureGuess(kind: .aufgabe, title: item.title, date: item.date, hasTime: false, device: nil)
                let (_, id) = NCaptureParser.save(guess, kind: .aufgabe, raw: item.title, state: state)
                if let id, let i = state.tasks.firstIndex(where: { $0.id == id }) { state.tasks[i].kindHint = "besorgung" }
            case .arzt:
                let guess = NCaptureGuess(kind: .arzt, title: item.title, date: nil, hasTime: false, device: nil)
                _ = NCaptureParser.save(guess, kind: .arzt, raw: item.title, state: state)
            case .gedanke, .sorge, .idee:
                let prefix = item.kind == .sorge ? "Sorge: " : (item.kind == .idee ? "Idee: " : "")
                let guess = NCaptureGuess(kind: .gedanke, title: prefix + item.title, date: nil, hasTime: false, device: nil)
                _ = NCaptureParser.save(guess, kind: .gedanke, raw: prefix + item.title, state: state)
            }
            count += 1
        }
        return count
    }
}

/// Vorschau der sortierten Punkte zum Abhaken.
struct NAISortSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    let text: String
    var done: (Int) -> Void = { _ in }
    @State private var items: [NAIItem] = []
    @State private var loading = true
    @State private var error = ""

    var body: some View {
        NavigationStack {
            List {
                if loading {
                    HStack(spacing: 12) { ProgressView(); Text(NAI.ready ? "Die KI sortiert … (bleibt auf dem iPhone)" : "Wird sortiert …").foregroundStyle(p.sub) }
                        .listRowBackground(p.card)
                } else if !error.isEmpty {
                    Text(error).foregroundStyle(p.sub).listRowBackground(p.card)
                } else {
                    ForEach(NAIItem.Kind.allCases, id: \.self) { kind in
                        let group = items.indices.filter { items[$0].kind == kind }
                        if !group.isEmpty {
                            Section(kind.rawValue) {
                                ForEach(group, id: \.self) { i in row(i) }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Sortiert")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Alles übernehmen (\(items.filter(\.keep).count))") {
                        let n = NAISorter.save(items, state: state)
                        NHaptic.success(); NSound.shared.play(.save)
                        done(n)
                        dismiss()
                    }
                    .disabled(loading || !items.contains { $0.keep })
                }
            }
            .task {
                do {
                    let result = try await NAISorter.sort(text)
                    withAnimation { items = result; loading = false }
                    if result.isEmpty { error = "Die KI konnte darin nichts Einzelnes finden. Speichere es einfach als Gedanken." }
                } catch {
                    self.error = error.localizedDescription; loading = false
                }
            }
        }
    }

    private func row(_ i: Int) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button { items[i].keep.toggle(); NHaptic.tap() } label: {
                Image(systemName: items[i].keep ? "checkmark.circle.fill" : "circle").font(.title3)
                    .foregroundStyle(items[i].keep ? p.accent2 : p.faint)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 4) {
                // 4.2: Ein Tipp wechselt die Art, lange druecken zeigt alle Arten.
                Button {
                    let all = NAIItem.Kind.allCases
                    let next = all[((all.firstIndex(of: items[i].kind) ?? 0) + 1) % all.count]
                    items[i].kind = next
                    NHaptic.tap()
                } label: {
                    Label(items[i].kind.rawValue, systemImage: items[i].kind.symbol).font(.caption.weight(.bold)).foregroundStyle(p.accent2)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(p.accent2.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    ForEach(NAIItem.Kind.allCases, id: \.self) { k in Button(k.rawValue, systemImage: k.symbol) { items[i].kind = k } }
                }
                TextField("Titel", text: $items[i].title).font(.system(size: 16, weight: .semibold))
                if let d = items[i].date {
                    Text(NFormat.relativeDay(d) + ", " + NFormat.time(d)).font(.caption).foregroundStyle(p.sub)
                }
                if !items[i].steps.isEmpty {
                    Text(items[i].steps.joined(separator: " · ")).font(.caption).foregroundStyle(p.sub)
                }
                if !items[i].stops.isEmpty {
                    Text(items[i].stops.map(\.displayName).joined(separator: " → ") + (items[i].withKid ? " · mit Kind" : ""))
                        .font(.caption).foregroundStyle(p.sub)
                }
            }
        }
        .listRowBackground(p.card)
    }
}

// 2.8: Kopf leeren ist nach NKopfLeeren.swift umgezogen (Schreiben, Sprechen, Gespraech).

// MARK: - Was jetzt?

@MainActor
enum NWhatNowAI {
    /// Waehlt eine Aufgabe und begruendet in einem Satz.
    static func choose(_ state: AppState, energy: String) async throws -> (TaskItem, String)? {
        let open = NToday.available(state.tasks)
        guard !open.isEmpty else { return nil }
        let nextAppt = NCalendarMerge.entries.filter { $0.displayedStart > Date() && !$0.isAnnualBirthday }.min { $0.displayedStart < $1.displayedStart }
        let list = open.prefix(12).enumerated().map { i, t in
            let est = NStats.estimate(t.id).map { "\($0) Min." } ?? "unbekannt"
            let part = NDayPart.of(t.id)?.label ?? "egal wann"
            return "\(i + 1). \(t.title) (Dauer: \(est), Schritte: \(t.steps.filter { !$0.done }.count), Tageszeit: \(part))"
        }.joined(separator: "\n")
        let apptLine = nextAppt.map { "Nächster Termin: \($0.title) in \(Int($0.displayedStart.timeIntervalSinceNow / 60)) Minuten." } ?? "Heute kein Termin mehr."
        let system = """
        Du hilfst einem Menschen mit ADHS, die eine Aufgabe zu wählen, die jetzt am besten passt. \(NAI.todayLine)
        Berücksichtige Energie, die Zeit bis zum nächsten Termin, die Tageszeit und dass ein leichter Einstieg hilft.
        Antworte in genau zwei Zeilen:
        NUMMER: <Zahl>
        WARUM: <ein freundlicher Satz, höchstens 20 Wörter>
        """
        let user = "Energie: \(energy.isEmpty ? "normal" : energy). \(apptLine)\nOffene Aufgaben:\n\(list)"
        let raw = try await NAI.ask(system, user, max: 80)
        let number = raw.split(whereSeparator: \.isNewline).first { $0.uppercased().contains("NUMMER") }
            .flatMap { Int($0.filter(\.isNumber)) } ?? 1
        let why = raw.split(whereSeparator: \.isNewline).first { $0.uppercased().contains("WARUM") }
            .map { String($0).components(separatedBy: ":").dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespaces) } ?? ""
        let index = max(0, min(open.count - 1, number - 1))
        return (open[index], why.isEmpty ? "Passt gerade gut." : why)
    }
}

// MARK: - Journal: Rueckfrage, Spiegel nach Uebungen, Wochenrueckblick, Nachrichten

@MainActor
enum NJournalAI {
    static let tone = "Du bist ein warmer, kluger Begleiter für einen Erwachsenen mit ADHS, der mehr auf sich achten und seinen Selbstwert stärken möchte. Du bist ehrlich, freundlich, nie kitschig, nie belehrend. Du stellst keine Diagnosen."

    static func followUp(_ text: String) async throws -> String {
        let raw = try await NAI.ask(tone + " Lies den Tagebuchtext und stelle genau eine offene, behutsame Frage, die beim Weiterschreiben hilft. Nur die Frage.",
                                    String(text.suffix(3000)), max: 60)
        return raw.split(whereSeparator: \.isNewline).first.map(String.init) ?? raw
    }

    static func mirror(_ exercise: NSWExercise, answers: [String]) async throws -> String {
        let pairs = zip(exercise.steps, answers).filter { !$0.1.isEmpty }.map { "Frage: \($0.0)\nAntwort: \($0.1)" }.joined(separator: "\n\n")
        return try await NAI.ask(tone + " Spiegle in 3 bis 4 Sätzen, was du an Stärke, Wert und Gutem in den Antworten siehst. Sprich die Person mit du an. Keine Ratschläge, keine Aufzählung.",
                                 "Übung: \(exercise.title)\n\n\(pairs)", max: 220)
    }

    static func weekStory(entries: [JournalEntry], doneTitles: [String]) async throws -> String {
        let text = entries.prefix(20).map { e in
            let mood = e.mood.map { "Stimmung \($0)/5" } ?? "ohne Stimmung"
            return "\(e.date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "de_DE")))) (\(mood)): \(e.title) \(String(e.body.prefix(400)))"
        }.joined(separator: "\n")
        return try await NAI.ask(tone + """
         Schreibe einen sanften Wochenrückblick in 5 bis 7 Sätzen: Was war schwer, was hat gutgetan, welches Muster fällt auf \
        (zum Beispiel an welchen Tagen es besser ging und was da anders war), und ein freundlicher Gedanke für die neue Woche. Keine Aufzählung.
        """, "Einträge dieser Woche:\n\(text)\n\nErledigt diese Woche: \(doneTitles.prefix(25).joined(separator: ", "))", max: 380)
    }

    static func message(situation: String, to person: String, style: String) async throws -> String {
        try await NAI.ask(tone + """
         Hilf beim Formulieren einer Nachricht, die freundlich ist und trotzdem klar für die eigenen Bedürfnisse und Grenzen einsteht.
        Schreibe zwei Varianten. Beginne jede mit einer Zeile "Variante 1:" bzw. "Variante 2:". Kurz, alltagstauglich, ohne Rechtfertigungsorgien.
        """, "An: \(person.isEmpty ? "eine Person" : person)\nTon: \(style)\nWorum es geht: \(situation)", max: 400)
    }
}

/// Wochenrueckblick in Worten. Wird auf Wunsch erzeugt und pro Woche gemerkt.
struct NWeekStoryCard: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    var weekDate = Date()
    @State private var story = ""
    @State private var busy = false

    private var key: String {
        let c = Calendar(identifier: .iso8601)
        return "kompass.n.weekStory.\(c.component(.yearForWeekOfYear, from: weekDate))-\(c.component(.weekOfYear, from: weekDate))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Deine Woche in Worten", systemImage: "text.book.closed.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(p.accent2)
            if !story.isEmpty {
                Text(story).font(.system(size: 16, design: .serif)).foregroundStyle(p.ink).lineSpacing(4)
            }
            if busy {
                HStack(spacing: 10) { ProgressView(); Text("Die KI liest deine Woche … nur auf dem iPhone").font(.caption).foregroundStyle(p.sub) }
            } else {
                Button(story.isEmpty ? "Rückblick schreiben lassen" : "Neu schreiben") { make() }
                    .font(.system(size: 14, weight: .bold))
                    .disabled(!NAI.ready)
                if !NAI.ready { Text("Lade zuerst die KI unter Ich → KI auf dem iPhone.").font(.caption).foregroundStyle(p.sub) }
            }
        }
        .nCard()
        .onAppear { story = UserDefaults.standard.string(forKey: key) ?? "" }
    }

    private func make() {
        busy = true
        let start = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: weekDate)
        let entries = state.journal.filter { start?.contains($0.date) ?? false }
        let done = NWeekLog.all().filter { start?.contains(Date(timeIntervalSince1970: $0.date)) ?? false }.map(\.title)
        Task {
            do {
                story = entries.isEmpty && done.isEmpty ? "Diese Woche gibt es noch keine Einträge. Das ist in Ordnung." :
                    try await NJournalAI.weekStory(entries: entries, doneTitles: done)
                UserDefaults.standard.set(story, forKey: key)
            } catch { story = error.localizedDescription }
            busy = false
        }
    }
}

/// Schwierige Nachrichten formulieren.
struct NMessageHelperView: View {
    @Environment(\.nPalette) private var p
    @State private var situation = ""
    @State private var person = ""
    @State private var style = "Freundlich und klar"
    @State private var result = ""
    @State private var busy = false

    var body: some View {
        List {
            Section {
                TextField("An wen? (optional)", text: $person)
                TextField("Worum geht es? Zum Beispiel: Ich möchte am Samstag absagen, weil ich Ruhe brauche.", text: $situation, axis: .vertical)
                    .lineLimit(3...8)
                Picker("Ton", selection: $style) {
                    ForEach(["Freundlich und klar", "Sanft", "Bestimmt", "Kurz und sachlich"], id: \.self) { Text($0) }
                }
            } footer: { Text("Die KI auf dem iPhone schlägt zwei Varianten vor. Nichts wird verschickt.") }
            Section {
                Button(busy ? "Formuliert …" : "Vorschläge schreiben") { make() }
                    .disabled(busy || situation.trimmingCharacters(in: .whitespaces).count < 5 || !NAI.ready)
                if !NAI.ready { Text("Lade zuerst die KI unter Ich → KI auf dem iPhone.").font(.caption).foregroundStyle(.secondary) }
            }
            if !result.isEmpty {
                ForEach(variants(), id: \.self) { v in
                    Section {
                        Text(v).textSelection(.enabled)
                        Button { UIPasteboard.general.string = v; NHaptic.success() } label: { Label("Kopieren", systemImage: "doc.on.doc") }
                        ShareLink(item: v) { Label("Teilen", systemImage: "square.and.arrow.up") }
                    }
                }
            }
        }
        .navigationTitle("Nachricht formulieren")
    }

    private func variants() -> [String] {
        let parts = result.components(separatedBy: "Variante").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .map { s in s.drop { $0.isNumber || $0 == ":" || $0 == " " } }.map(String.init).filter { !$0.isEmpty }
        return parts.isEmpty ? [result] : parts
    }

    private func make() {
        busy = true
        Task {
            do { result = try await NJournalAI.message(situation: situation, to: person, style: style) } catch { result = error.localizedDescription }
            busy = false
        }
    }
}

// MARK: - Siri: Frag KOMPASS

struct KAskIntent: AppIntent {
    static var title: LocalizedStringResource = "Anchor fragen"
    static var description = IntentDescription("Stellt der KI auf dem iPhone eine Frage. Sie kennt deine offenen Aufgaben und Termine.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Frage", requestValueDialog: "Was möchtest du wissen?")
    var question: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard NAI.ready else { return .result(dialog: "Lade zuerst die KI in Anchor unter Ich, KI auf dem iPhone.") }
        let state = NSiriState.state
        let tasks = NToday.available(state.tasks).prefix(10).map(\.title).joined(separator: ", ")
        let appts = NCalendarMerge.entries.filter { $0.displayedStart > Date() && $0.displayedStart < Date().addingTimeInterval(3 * 86400) }
            .sorted { $0.displayedStart < $1.displayedStart }.prefix(6)
            .map { "\($0.title) \(NFormat.relativeDay($0.displayedStart)) \(NFormat.time($0.displayedStart))" }.joined(separator: "; ")
        let system = "Du bist Anchor, ein freundlicher Alltagshelfer für einen Menschen mit ADHS. \(NAI.todayLine) Antworte in höchstens drei kurzen Sätzen, gut zum Vorlesen."
        let answer = try await NAI.ask(system, "Offene Aufgaben: \(tasks.isEmpty ? "keine" : tasks)\nTermine: \(appts.isEmpty ? "keine" : appts)\n\nFrage: \(question)", max: 160)
        return .result(dialog: IntentDialog(stringLiteral: answer))
    }
}
