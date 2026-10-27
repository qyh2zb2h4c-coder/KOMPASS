import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

struct LocalCompanionView: View {
    @State private var input = ""
    @State private var messages: [ChatMessage] = []
    @State private var busy = false
    @State private var status = ""

    struct ChatMessage: Identifiable {
        let id = UUID()
        let user: Bool
        let text: String
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Dein lokaler Begleiter hilft beim Sortieren von Gedanken. Er ersetzt keine psychologische oder medizinische Hilfe.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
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
        .toolbar { Button("Chat löschen") { messages = []; status = "" } }
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        messages.append(ChatMessage(user: true, text: text))
        input = ""
        busy = true
        status = ""
        Task {
            let answer = await generateAnswer(for: text)
            messages.append(ChatMessage(user: false, text: answer))
            busy = false
        }
    }

    private func generateAnswer(for text: String) async -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard case .available = model.availability else {
                return "Das lokale Apple-Intelligence-Modell ist momentan nicht verfügbar. Prüfe Apple Intelligence in den iPhone-Einstellungen."
            }
            do {
                let session = LanguageModelSession(instructions: "Du bist KOMPASS, ein freundlicher Reflexionsbegleiter für Erwachsene. Antworte auf Deutsch, empathisch, knapp und ohne Diagnosen. Stelle höchstens eine offene Frage. Versprich keine Geheimhaltung über technische Fakten hinaus. Gib keine Medikamenten- oder Therapieanweisungen. Bei akuter Selbstgefährdung ermutige zu sofortiger menschlicher Hilfe und Notruf 112.")
                let reply = try await session.respond(to: text)
                return reply.content
            } catch {
                return "Die lokale Antwort konnte gerade nicht erstellt werden. Versuch es bitte später erneut."
            }
        }
        #endif
        return "Diese iOS-Version unterstützt das lokale KI-Modell nicht."
    }
}
