
import SwiftUI
import Foundation
import Security

#if canImport(FoundationModels)
import FoundationModels
#endif

private enum CompanionProvider: String, CaseIterable, Identifiable {
    case local = "Lokal"
    case gemini = "Gemini"

    var id: String { rawValue }
}

private enum GeminiKeychain {
    private static let account = "kompass.gemini.apiKey"
    private static let service = "de.kompass.privat.app"

    static func read() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?

        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let key = String(data: data, encoding: .utf8) else {
            return ""
        }

        return key
    }

    static func save(_ key: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        SecItemDelete(query as CFDictionary)

        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data(key.utf8)
        ]

        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        SecItemDelete(query as CFDictionary)
    }
}

private enum GeminiService {
    static let model = "gemini-2.5-flash"

    static let instructions = """
    Du bist KOMPASS, ein zugewandter deutschsprachiger
    Alltagsbegleiter für Erwachsene mit ADHS-bedingten
    Organisationsschwierigkeiten.

    Antworte natürlich, konkret und ohne leere
    Motivationsfloskeln.

    Hilf bei Überforderung, Priorisierung,
    Aufgabenbeginn und kleinen nächsten Schritten.

    Frage nur nach, wenn es wirklich nötig ist,
    und stelle höchstens eine Frage pro Antwort.

    Gib meist kurze, leicht umsetzbare Antworten.

    Behaupte nicht, Therapeut zu sein.
    Stelle keine Diagnosen und gib keine individuellen
    Medikationsanweisungen.

    Bei akuter Selbstgefährdung ermutige zu
    unmittelbarer menschlicher Hilfe und dem
    örtlichen Notruf.

    Behaupte nicht, Zugriff auf Kalender,
    Aufgaben oder private Daten zu haben,
    die dir nicht ausdrücklich mitgeteilt wurden.
    """

    struct Part: Encodable {
        let text: String
    }

    struct Content: Encodable {
        let role: String
        let parts: [Part]
    }

    struct SystemInstruction: Encodable {
        let parts: [Part]
    }

    struct GenerationConfig: Encodable {
        let temperature: Double
        let maxOutputTokens: Int
    }

    struct RequestBody: Encodable {
        let systemInstruction: SystemInstruction
        let contents: [Content]
        let generationConfig: GenerationConfig
    }

    struct ResponseBody: Decodable {
        struct Candidate: Decodable {
            struct ResponseContent: Decodable {
                let parts: [ResponsePart]?
            }

            let content: ResponseContent?
        }

        struct ResponsePart: Decodable {
            let text: String?
        }

        let candidates: [Candidate]?
    }

    struct ResponsePart: Decodable {
        let text: String?
    }

    struct ErrorBody: Decodable {
        struct APIError: Decodable {
            let message: String?
        }

        let error: APIError?
    }

    static func reply(
        to history: [LocalCompanionView.ChatMessage],
        key: String
    ) async -> String {

        guard let url = URL(
            string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent"
        ) else {
            return "Die Gemini-Adresse ist ungültig."
        }

        let recent = Array(history.suffix(16))

        let contents = recent.map { message in
            Content(
                role: message.user ? "user" : "model",
                parts: [Part(text: message.text)]
            )
        }

        let body = RequestBody(
            systemInstruction: SystemInstruction(
                parts: [Part(text: instructions)]
            ),
            contents: contents,
            generationConfig: GenerationConfig(
                temperature: 0.7,
                maxOutputTokens: 900
            )
        )

        do {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"

            request.setValue(
                "application/json",
                forHTTPHeaderField: "Content-Type"
            )

            request.setValue(
                key,
                forHTTPHeaderField: "x-goog-api-key"
            )

            request.timeoutInterval = 45
            request.httpBody = try JSONEncoder().encode(body)

            let (data, response) = try await URLSession.shared.data(
                for: request
            )

            guard let http = response as? HTTPURLResponse else {
                return "Gemini hat keine gültige Serverantwort geliefert."
            }

            if http.statusCode == 429 {
                return """
                Das kostenlose Gemini-Limit wurde erreicht.
                Versuche es später erneut oder wechsle zur lokalen KI.
                """
            }

            guard (200...299).contains(http.statusCode) else {
                let detail = (
                    try? JSONDecoder().decode(
                        ErrorBody.self,
                        from: data
                    )
                )?.error?.message ?? "Unbekannter API-Fehler"

                return "Gemini-Fehler (HTTP \(http.statusCode)): \(detail)"
            }

            let decoded = try JSONDecoder().decode(
                ResponseBody.self,
                from: data
            )

            let text = decoded.candidates?
                .first?
                .content?
                .parts?
                .compactMap(\.text)
                .joined(separator: "\n") ?? ""

            return text.isEmpty
                ? "Gemini hat diesmal keine Textantwort zurückgegeben. Bitte versuche es erneut."
                : text

        } catch {
            return """
            Die Verbindung zu Gemini ist fehlgeschlagen:
            \(error.localizedDescription)
            """
        }
    }
}

struct LocalCompanionView: View {
    @State private var input = ""
    @State private var messages: [ChatMessage] = []
    @State private var busy = false
    @State private var status = ""

    @State private var provider: CompanionProvider = .local

    @State private var showingSettings = false
    @State private var keyInput = ""
    @State private var hasGeminiKey = false
    @State private var showingClearConfirmation = false

    private let conversationKey = "kompass.companion.messages.v1"
    private let providerKey = "kompass.companion.provider.v1"

    struct ChatMessage: Identifiable, Codable {
        var id: UUID = UUID()
        let user: Bool
        let text: String
    }

    var body: some View {
        VStack(spacing: 12) {

            Text(
                "Dein Begleiter hilft beim Sortieren von Gedanken. Er ersetzt keine psychologische oder medizinische Hilfe."
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal)

            Picker("KI-Modus", selection: $provider) {
                ForEach(CompanionProvider.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .onChange(of: provider) { _, newValue in
                UserDefaults.standard.set(
                    newValue.rawValue,
                    forKey: providerKey
                )
                status = ""
            }

            HStack(alignment: .top, spacing: 8) {
                Image(
                    systemName: provider == .gemini
                        ? "cloud"
                        : "iphone"
                )

                Text(
                    provider == .gemini
                        ? "Cloud-Modus: Die letzten bis zu 16 Chatnachrichten werden für jede Anfrage an Google gesendet. Keine Aufgaben, Journal- oder Medikationsdaten werden automatisch übertragen."
                        : modelStatus
                )

                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal)

            if provider == .gemini && !hasGeminiKey {
                Button("Gemini-API-Schlüssel einrichten") {
                    showingSettings = true
                }
                .buttonStyle(.borderedProminent)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(
                        alignment: .leading,
                        spacing: 12
                    ) {
                        ForEach(messages) { message in
                            HStack {
                                if message.user {
                                    Spacer(minLength: 30)
                                }

                                Text(message.text)
                                    .padding(12)
                                    .background(
                                        message.user
                                            ? Color.accentColor.opacity(0.18)
                                            : Color(uiColor: .secondarySystemGroupedBackground),
                                        in: RoundedRectangle(cornerRadius: 14)
                                    )

                                if !message.user {
                                    Spacer(minLength: 30)
                                }
                            }
                            .id(message.id)
                        }

                        if busy {
                            ProgressView("Antwort wird erstellt …")
                        }

                        if !status.isEmpty {
                            Text(status)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding()
                }
                .onChange(of: messages.count) { _, _ in
                    if let id = messages.last?.id {
                        withAnimation {
                            proxy.scrollTo(
                                id,
                                anchor: .bottom
                            )
                        }
                    }
                }
            }

            HStack {
                TextField(
                    "Was beschäftigt dich?",
                    text: $input,
                    axis: .vertical
                )
                .lineLimit(1...4)
                .textFieldStyle(.roundedBorder)

                Button {
                    send()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                }
                .disabled(
                    busy ||
                    input.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty ||
                    (provider == .gemini && !hasGeminiKey)
                )
                .accessibilityLabel("Nachricht senden")
            }
            .padding()
        }
        .navigationTitle("Mein Begleiter")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(
                        "Gemini-Einstellungen",
                        systemImage: "key"
                    ) {
                        showingSettings = true
                    }

                    Button(
                        "Chat löschen",
                        systemImage: "trash",
                        role: .destructive
                    ) {
                        showingClearConfirmation = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog(
            "Gesamten Chatverlauf löschen?",
            isPresented: $showingClearConfirmation
        ) {
            Button(
                "Chat löschen",
                role: .destructive
            ) {
                messages = []
                status = ""
                saveMessages()
            }
        }
        .sheet(isPresented: $showingSettings) {
            settingsSheet
        }
        .onAppear(perform: loadMessages)
    }

    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section("Gemini API-Schlüssel") {
                    SecureField(
                        "API-Schlüssel einfügen",
                        text: $keyInput
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    Button("Schlüssel sicher speichern") {
                        let trimmed = keyInput.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        )

                        guard !trimmed.isEmpty else {
                            return
                        }

                        if GeminiKeychain.save(trimmed) {
                            hasGeminiKey = true
                            keyInput = ""
                            status = "Gemini-Schlüssel im iPhone-Schlüsselbund gespeichert."
                            showingSettings = false
                        } else {
                            status = "Der Schlüssel konnte nicht gespeichert werden."
                        }
                    }
                    .disabled(
                        keyInput.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ).isEmpty
                    )

                    if hasGeminiKey {
                        Label(
                            "Ein API-Schlüssel ist gespeichert.",
                            systemImage: "checkmark.shield"
                        )

                        Button(
                            "Gespeicherten Schlüssel entfernen",
                            role: .destructive
                        ) {
                            GeminiKeychain.delete()
                            hasGeminiKey = false
                            keyInput = ""
                        }
                    }
                }

                Section("Datenschutz und Kosten") {
                    Text(
                        "Im Gemini-Modus werden deine Chatnachrichten an Google gesendet. Verwende keine sensiblen Angaben, die du nicht teilen möchtest. Das kostenlose API-Kontingent hat Limits; KOMPASS schaltet nicht selbstständig auf einen kostenpflichtigen Tarif um."
                    )
                    .font(.footnote)
                }
            }
            .navigationTitle("Gemini einrichten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") {
                        showingSettings = false
                    }
                }
            }
        }
    }

    private var modelStatus: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return "Lokales Apple-Modell: bereit (offline)"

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
        if let data = UserDefaults.standard.data(
            forKey: conversationKey
        ),
        let saved = try? JSONDecoder().decode(
            [ChatMessage].self,
            from: data
        ) {
            messages = saved
        }

        if let savedProvider = UserDefaults.standard.string(
            forKey: providerKey
        ),
        let selected = CompanionProvider(
            rawValue: savedProvider
        ) {
            provider = selected
        }

        hasGeminiKey = !GeminiKeychain.read().isEmpty
    }

    private func saveMessages() {
        if let data = try? JSONEncoder().encode(messages) {
            UserDefaults.standard.set(
                data,
                forKey: conversationKey
            )
        }
    }

    private func send() {
        let text = input.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !text.isEmpty, !busy else {
            return
        }

        let selectedProvider = provider

        let key = selectedProvider == .gemini
            ? GeminiKeychain.read()
            : ""

        if selectedProvider == .gemini && key.isEmpty {
            status = "Bitte zuerst den Gemini-API-Schlüssel speichern."
            showingSettings = true
            return
        }

        messages.append(
            ChatMessage(
                user: true,
                text: text
            )
        )

        saveMessages()

        input = ""
        busy = true
        status = ""

        let history = messages

        Task {
            let answer: String

            if selectedProvider == .gemini {
                answer = await GeminiService.reply(
                    to: history,
                    key: key
                )
            } else {
                answer = await generateLocalAnswer(
                    for: history
                )
            }

            messages.append(
                ChatMessage(
                    user: false,
                    text: answer
                )
            )

            saveMessages()
            busy = false
        }
    }

    private func generateLocalAnswer(
        for history: [ChatMessage]
    ) async -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default

            guard case .available = model.availability else {
                return modelStatus
            }

            do {
                let session = LanguageModelSession(
                    instructions: """
                    Du bist KOMPASS, ein freundlicher
                    Reflexionsbegleiter für Erwachsene.

                    Antworte auf Deutsch, empathisch,
                    knapp und ohne Diagnosen.

                    Stelle höchstens eine offene Frage.

                    Gib keine Medikamenten- oder
                    Therapieanweisungen.

                    Bei akuter Selbstgefährdung
                    ermutige zu sofortiger menschlicher
                    Hilfe und Notruf 112.
                    """
                )

                // Die letzten zehn Nachrichten einschließlich
                // der aktuellen Nachricht als Gesprächskontext.
                let recent = history.suffix(10)

                let conversation = recent.map { message in
                    let role = message.user
                        ? "Nutzer"
                        : "KOMPASS"

                    let shortened = String(
                        message.text.prefix(650)
                    )

                    return "\(role): \(shortened)"
                }
                .joined(separator: "\n")

                let prompt = """
                Bisheriges Gespräch (chronologisch,
                letzte Nachricht ist die aktuelle Anfrage):

                \(conversation)

                Antworte ausschließlich auf die letzte
                Nachricht des Nutzers.

                Berücksichtige den bisherigen Verlauf,
                wiederhole nicht unnötig frühere Antworten
                und gib bei Überforderung höchstens einen
                konkreten nächsten Schritt auf einmal.
                """

                let reply = try await session.respond(
                    to: prompt
                )

                return reply.content

            } catch {
                return """
                Die lokale Antwort konnte nicht erstellt werden:
                \(error.localizedDescription)
                """
            }
        }
        #endif

        return modelStatus
    }
}
