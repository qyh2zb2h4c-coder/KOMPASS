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

    @EnvironmentObject private var appState: AppState
    private var world: KWorld { KWorld(appState.settings.theme) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: "sparkles.rectangle.stack")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(world.accent)
                        .frame(width: 54, height: 54)
                        .background(world.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 18))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Mein Begleiter")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(world.ink)
                        Text("Ein Gedanke nach dem anderen.")
                            .font(.caption).foregroundStyle(world.muted)
                    }
                    Spacer()
                    Image(systemName: "lock.shield")
                        .font(.title3).foregroundStyle(world.secondary)
                        .accessibilityLabel("Lokal gespeicherter Chat")
                }
                Text(modelStatus).font(.caption2).foregroundStyle(world.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Dein lokales Modell hilft beim Sortieren von Gedanken, ersetzt aber keine psychologische oder medizinische Behandlung.")
                    .font(.caption).foregroundStyle(world.muted)
            }
            .padding(.horizontal, 19).padding(.top, 16).padding(.bottom, 16)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 15) {
                    if messages.isEmpty {
                        KGlassCard(world: world) {
                            Text("Was beschäftigt dich gerade?")
                                .font(.system(size: 23, weight: .bold, design: .rounded))
                                .foregroundStyle(world.ink)
                            Text("Du kannst einen Gedanken sortieren, einen kleinen Schritt finden oder dir etwas von der Seele schreiben.")
                                .font(.subheadline).foregroundStyle(world.muted)
                            prompt("Ich komme gerade nicht ins Tun")
                            prompt("Hilf mir, meine Gedanken zu ordnen")
                            prompt("Was wäre ein winziger nächster Schritt?")
                        }
                    }
                    ForEach(messages) { message in
                        HStack(alignment: .bottom, spacing: 8) {
                            if message.user { Spacer(minLength: 45) }
                            if !message.user {
                                Image(systemName: "safari.fill")
                                    .font(.caption).foregroundStyle(world.accent)
                                    .frame(width: 27, height: 27)
                                    .background(world.accent.opacity(0.12), in: Circle())
                            }
                            Text(message.text)
                                .font(.subheadline)
                                .foregroundStyle(message.user ? (world.dark ? Color.black : Color.white) : world.ink)
                                .padding(15)
                                .background(message.user ? world.accent : world.surface, in: UnevenRoundedRectangle(topLeadingRadius: 19, bottomLeadingRadius: message.user ? 19 : 5, bottomTrailingRadius: message.user ? 5 : 19, topTrailingRadius: 19))
                                .textSelection(.enabled)
                            if !message.user { Spacer(minLength: 45) }
                        }
                    }
                    if busy { ProgressView("KOMPASS denkt nach …").font(.caption).foregroundStyle(world.muted) }
                    if !status.isEmpty { Text(status).font(.caption).foregroundStyle(world.muted) }
                }.padding(.horizontal, 17).padding(.vertical, 10)
            }
            HStack(alignment: .bottom, spacing: 12) {
                TextField("Was geht dir durch den Kopf?", text: $input, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(world.surface, in: RoundedRectangle(cornerRadius: 19))
                Button { send() } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(world.dark ? Color.black : Color.white)
                        .frame(width: 47, height: 47)
                        .background(world.accent, in: Circle())
                }
                .disabled(busy || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Nachricht senden")
            }
            .padding(.horizontal, 15).padding(.top, 10).padding(.bottom, 12)
            .background(.ultraThinMaterial)
        }
        .background(KWorldBackground(world: world))
        .navigationTitle("Mein Begleiter")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button(role: .destructive) {
                    messages = []
                    status = ""
                    saveMessages()
                } label: {
                    Label("Chat löschen", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
        .onAppear(perform: loadMessages)
    }

    private func prompt(_ text: String) -> some View {
        Button { input = text } label: {
            HStack {
                Text(text).font(.subheadline).foregroundStyle(world.ink)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.left").foregroundStyle(world.accent)
            }
            .padding(12)
            .background(world.background.opacity(0.56), in: RoundedRectangle(cornerRadius: 13))
        }.buttonStyle(.plain)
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
