import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

// 2.4: Schritte vorschlagen. Mit Apple Intelligence direkt auf dem iPhone (ab iOS 26),
// ohne Cloud und ohne Schluessel. Ohne Apple Intelligence: passende Vorlage oder ein
// einfacher Standard-Ablauf. Vorschlaege werden nie automatisch uebernommen.

enum NStepIdeas {
    /// Kurze, konkrete Vorlagen fuer haeufige Alltagsaufgaben.
    private static let templates: [([String], [String])] = [
        (["küche", "kueche"], ["Spülmaschine ausräumen", "Geschirr einräumen", "Arbeitsfläche frei räumen", "Flächen abwischen", "Müll rausbringen"]),
        (["bad", "badezimmer"], ["Putzmittel holen", "Waschbecken einsprühen", "WC reinigen", "Spiegel abziehen", "Boden wischen"]),
        (["wäsche", "waesche"], ["Wäsche sortieren", "Maschine befüllen und starten", "Wäsche aufhängen", "Trockene Wäsche falten", "Wegräumen"]),
        (["einkauf", "einkaufen"], ["Kühlschrank checken", "Liste schreiben", "Tasche und Geldbeutel einpacken", "Losgehen", "Einräumen"]),
        (["aufräumen", "aufraeumen", "zimmer"], ["Müll einsammeln", "Wäsche in den Korb", "Geschirr in die Küche", "Dinge an ihren Platz", "Fläche abwischen"]),
        (["steuer", "formular", "antrag", "brief"], ["Unterlagen zusammensuchen", "Formular öffnen", "Erste Seite ausfüllen", "Rest ausfüllen", "Prüfen und abschicken"]),
        (["anrufen", "telefon"], ["Nummer raussuchen", "Stichpunkte notieren", "Anrufen", "Ergebnis notieren"]),
        (["mail", "e-mail", "nachricht"], ["Wichtigste Nachricht öffnen", "Antwort in drei Sätzen schreiben", "Absenden"]),
        (["müll", "muell"], ["Mülleimer prüfen", "Beutel zubinden", "Neuen Beutel einsetzen", "Müll rausbringen"]),
        (["staubsaugen", "saugen"], ["Boden frei räumen", "Sauger holen", "Raum für Raum saugen", "Sauger wegräumen"]),
    ]

    static func template(for title: String) -> [String]? {
        let t = title.lowercased()
        return templates.first(where: { $0.0.contains(where: { t.contains($0) }) })?.1
    }

    static var aiAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// Liefert 3 bis 7 Schritte. Erst Apple Intelligence, dann Vorlage, dann ein allgemeiner Ablauf.
    @MainActor
    static func suggest(for title: String, notes: String = "") async -> (steps: [String], source: String) {
        // 2.7: Zuerst die KI auf dem iPhone (MLX), wenn geladen
        if NLocalAI.shared.isDownloaded,
           let raw = try? await NLocalAI.shared.answer(
               instructions: """
               Du hilfst einem Menschen mit ADHS, eine Alltagsaufgabe in kleine, machbare Schritte zu zerlegen.
               Antworte nur mit 3 bis 7 Schritten, jeder in einer eigenen Zeile, ohne Nummern, ohne Erklärungen, auf Deutsch.
               Jeder Schritt höchstens 6 Wörter und eine sichtbare Handlung. Der erste Schritt dauert höchstens 2 Minuten.
               """,
               messages: [(true, notes.isEmpty ? "Aufgabe: \(title)" : "Aufgabe: \(title)\nHinweis: \(notes)")],
               maxTokens: 200) {
            let steps = raw.split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "-•*0123456789.)"))) }
                .filter { !$0.isEmpty && $0.count < 80 }
            if steps.count >= 2 { return (Array(steps.prefix(7)), "KI auf dem iPhone") }
        }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), aiAvailable, let steps = try? await NStepAI.ask(title: title, notes: notes), steps.count >= 2 {
            return (steps, "Apple Intelligence")
        }
        #endif
        if let t = template(for: title) { return (t, "Vorlage") }
        return (["Alles Nötige bereitlegen", "Mit dem kleinsten Teil anfangen: 2 Minuten", "Den Hauptteil erledigen", "Kurz prüfen, ob es passt", "Aufräumen und abhaken"], "Standard")
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct NStepPlan {
    @Guide(description: "3 bis 7 kurze, konkrete Schritte auf Deutsch, jeweils höchstens 6 Wörter, beginnend mit einem Verb oder Gegenstand. Der erste Schritt ist so klein, dass er in 2 Minuten geht.")
    var steps: [String]
}

@available(iOS 26.0, *)
enum NStepAI {
    static func ask(title: String, notes: String) async throws -> [String] {
        let session = LanguageModelSession(instructions: """
        Du hilfst einem Menschen mit ADHS, eine Alltagsaufgabe in kleine, machbare Schritte zu zerlegen.
        Schreibe nur die Schritte. Keine Erklärungen, keine Nummern, keine Emojis.
        Jeder Schritt ist eine sichtbare Handlung. Der erste Schritt ist winzig, damit der Einstieg leicht fällt.
        """)
        let prompt = notes.isEmpty ? "Aufgabe: \(title)" : "Aufgabe: \(title)\nHinweis: \(notes)"
        let response = try await session.respond(to: prompt, generating: NStepPlan.self)
        return response.content.steps
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "-•0123456789.)"))) }
            .filter { !$0.isEmpty }
            .prefix(7).map { String($0) }
    }
}
#endif

/// Blatt mit Vorschlaegen zum Abhaken. Nur Ausgewaehltes wird uebernommen.
struct NStepIdeasSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    let title: String
    var add: ([String]) -> Void
    @State private var ideas: [String] = []
    @State private var picked: Set<Int> = []
    @State private var source = ""
    @State private var loading = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if loading {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Schritte werden überlegt …").foregroundStyle(p.sub)
                        }
                        .listRowBackground(p.card)
                    } else {
                        ForEach(Array(ideas.enumerated()), id: \.offset) { i, text in
                            Button {
                                if picked.contains(i) { picked.remove(i) } else { picked.insert(i) }
                                NHaptic.tap()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: picked.contains(i) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(picked.contains(i) ? p.accent2 : p.faint).font(.title3)
                                    TextField("Schritt", text: Binding(get: { ideas[safe: i] ?? "" }, set: { if ideas.indices.contains(i) { ideas[i] = $0 } }))
                                        .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(p.ink)
                                }
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(p.card)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                } header: {
                    Text(title)
                } footer: {
                    if !loading {
                        Text(source == "KI auf dem iPhone" || source == "Apple Intelligence" ? "Vorschlag der KI auf deinem iPhone. Nichts verlässt das Gerät."
                             : (source == "Vorlage" ? "Vorschlag aus einer Vorlage." : "Allgemeiner Ablauf. Mit Apple Intelligence werden die Vorschläge genauer."))
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Schritte vorschlagen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übernehmen (\(picked.count))") {
                        add(picked.sorted().compactMap { ideas[safe: $0] }.filter { !$0.isEmpty })
                        NHaptic.success()
                        dismiss()
                    }
                    .disabled(picked.isEmpty)
                }
            }
            .task {
                let result = await NStepIdeas.suggest(for: title)
                withAnimation(motion.any ? .spring(response: 0.5, dampingFraction: 0.8) : nil) {
                    ideas = result.steps
                    picked = Set(result.steps.indices)
                    source = result.source
                    loading = false
                }
            }
        }
    }
}
