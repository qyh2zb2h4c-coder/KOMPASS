import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

struct LocalCompanionView: View {
    @State private var input = ""
    @State private var messages: [ChatMessage] = []
    @State private var busy = false
    @State private var status = ""

    // Separate key: existing KOMPASS tasks, journal and settings remain untouched.
    private let conversationKey = "kompass.companion.messages.v1"

    struct ChatMessage: Identifiable, Codable {
        var id: UUID = UUID()
        let user: Bool
        let text: String
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Dein lokaler Begleiter hilft beim Sortieren von Gedanken. Er ersetzt keine psychologische oder medizinische Hilfe.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
            Text(modelStatus)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(messages) { message in
                        HStack {
                            if message.user { Spacer(minLength: 30) }
                            Text(message.text)
                                .padding(12)
                                .background(message.user ? Color.accentColor.opacity(0.18) : Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                            if !message.user { Spacer(minLength: 30) }
                        }
                    }
                    if busy { ProgressView("Antwort wird erstellt …") }
                    if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary) }
                }.padding()
            }
            HStack {
                TextField("Was beschäftigt dich?", text: $input, axis: .vertical)
                    .lineLimit(1...4).textFieldStyle(.roundedBorder)
                Button { send() } label: { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                    .disabled(busy || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.padding()
        }
        .navigationTitle("Mein Begleiter")
        .toolbar {
            Button("Chat löschen") {
                messages = []
                status = ""
                saveMessages()
            }
        }
        .onAppear(perform: loadMessages)
    }

    private var modelStatus: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return "Lokales Apple-Modell: bereit"
            case .unavailable(.appleIntelligenceNotEnabled):
                return "Apple Intelligence ist deaktiviert. Bitte in Einstellungen aktivieren."
            case .unavailable(.deviceNotEligible):
                return "Apple meldet: Gerät nicht für das lokale Modell geeignet."
            case .unavailable(.modelNotReady):
                return "Lokales Modell noch nicht bereit. Download oder Einrichtung prüfen."
            @unknown default:
                return "Lokales Modell derzeit nicht verfügbar (unbekannter Grund)."
            }
        }
        return "Mindestens iOS 26 ist für das lokale Modell erforderlich."
        #else
        return "Dieser App-Build enthält Foundation Models nicht. Bitte mit Xcode 26 oder neuer kompilieren."
        #endif
    }

    private func loadMessages() {
        guard let data = UserDefaults.standard.data(forKey: conversationKey),
              let saved = try? JSONDecoder().decode([ChatMessage].self, from: data) else { return }
        messages = saved
    }

    private func saveMessages() {
        if let data = try? JSONEncoder().encode(messages) {
            UserDefaults.standard.set(data, forKey: conversationKey)
        }
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        messages.append(ChatMessage(user: true, text: text))
        saveMessages()
        input = ""
        busy = true
        status = ""
        Task {
            let answer = await generateAnswer(for: text)
            messages.append(ChatMessage(user: false, text: answer))
            saveMessages()
            busy = false
        }
    }

    private func generateAnswer(for text: String) async -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard case .available = model.availability else { return modelStatus }
            do {
                let session = LanguageModelSession(instructions: "Du bist KOMPASS, ein freundlicher Reflexionsbegleiter für Erwachsene. Antworte auf Deutsch, empathisch, knapp und ohne Diagnosen. Stelle höchstens eine offene Frage. Versprich keine Geheimhaltung über technische Fakten hinaus. Gib keine Medikamenten- oder Therapieanweisungen. Bei akuter Selbstgefährdung ermutige zu sofortiger menschlicher Hilfe und Notruf 112.")
                let reply = try await session.respond(to: text)
                return reply.content
            } catch {
                return "Die lokale Antwort konnte nicht erstellt werden: \(error.localizedDescription)"
            }
        }
        #endif
        return modelStatus
    }
}
