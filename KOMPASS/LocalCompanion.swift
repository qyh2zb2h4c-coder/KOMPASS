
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
    private static let service = "de.kompass.privat.app"
    private static let account = "kompass.gemini.apiKey"

    static func read() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?

        guard SecItemCopyMatching(
            query as CFDictionary,
            &result
        ) == errSecSuccess,
        let data = result as? Data,
        let value = String(data: data, encoding: .utf8) else {
            return ""
        }

        return value
    }

    static func save(_ value: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String:
                kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updated = SecItemUpdate(
            query as CFDictionary,
            attributes as CFDictionary
        )

        if updated == errSecSuccess {
            return true
        }

        guard updated == errSecItemNotFound else {
            return false
        }

        var newItem = query
        for (key, value) in attributes {
            newItem[key] = value
        }

        return SecItemAdd(
            newItem as CFDictionary,
            nil
        ) == errSecSuccess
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

private enum CompanionHistory {
    static func isError(_ text: String) -> Bool {
        let lower = text.lowercased()

        return [
            "gemini-fehler",
            "http 404",
            "http 429",
            "detected content likely to be unsafe",
            "die lokale antwort konnte nicht erstellt werden",
            "die verbindung zu gemini ist fehlgeschlagen",
            "das kostenlose gemini-limit wurde erreicht",
            "gemini hat diesmal keine textantwort",
            "dieser app-build enthält foundation models nicht"
        ].contains { lower.contains($0) }
    }

    static func clean(
        _ messages: [LocalCompanionView.ChatMessage],
        limit: Int
    ) -> [LocalCompanionView.ChatMessage] {
        Array(
            messages
                .filter { !isError($0.text) }
                .suffix(limit)
        )
    }
}

private enum GeminiService {
    static let model = "gemini-3.8-flash"

    static let instructions = """
    Du bist KOMPASS, ein freundlicher, natürlicher
    und konkreter Alltagsbegleiter.

    Du unterstützt Erwachsene, denen Aufgabenbeginn,
    Priorisierung, Organisation und Überforderung
    schwerfallen.

    Antworte auf Deutsch und wie ein guter
    Gesprächspartner, nicht wie ein Formular.

    Berücksichtige frühere Nachrichten.
    Wenn der Nutzer nach seinem Fortschritt fragt,
    fasse konkrete bereits genannte Erfolge zusammen.

    Bei Überforderung schlage zunächst nur einen
    kleinen, machbaren nächsten Schritt vor.

    Vermeide leere Motivationsfloskeln, Vorwürfe
    und unnötige Wiederholungen.

    Stelle höchstens eine Frage pro Antwort.
    Halte Antworten meistens kurz.

    Erfinde keine Informationen über den Nutzer.
    Behaupte keinen Zugriff auf Aufgaben, Kalender
    oder persönliche Daten, die nicht übermittelt wurden.

    Du bist kein Ersatz für medizinische oder
    psychologische Behandlung. Stelle keine Diagnosen
    und gib keine individuellen Medikationsanweisungen.

    Bei akuter Selbstgefährdung ermutige zu
    sofortiger menschlicher Hilfe.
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

    struct RequestBody: Encodable {
        let systemInstruction: SystemInstruction
        let contents: [Content]
    }

    struct ResponseBody: Decodable {
        struct Candidate: Decodable {
            struct ResponseContent: Decodable {
                struct ResponsePart: Decodable {
                    let text: String?
                }

                let parts: [ResponsePart]?
            }

            let content: ResponseContent?
        }

        let candidates: [Candidate]?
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
    ) async throws -> String {
        let urlString =
            "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent"

        guard let url = URL(string: urlString) else {
            throw CompanionError.message(
                "Ungültige Gemini-Adresse."
            )
        }

        let recent = CompanionHistory.clean(
            history,
            limit: 16
        )

        var contents: [Content] = []

        for message in recent {
            let role = message.user ? "user" : "model"

            if let last = contents.last,
               last.role == role {
                let previous = contents.removeLast()
                contents.append(
                    Content(
                        role: role,
                        parts: previous.parts + [
                            Part(text: message.text)
                        ]
                    )
                )
            } else {
                contents.append(
                    Content(
                        role: role,
                        parts: [Part(text: message.text)]
                    )
                )
            }
        }

        guard !contents.isEmpty else {
            throw CompanionError.message(
                "Keine Nachricht zum Senden vorhanden."
            )
        }

        let body = RequestBody(
            systemInstruction: SystemInstruction(
                parts: [Part(text: instructions)]
            ),
            contents: contents
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )

        request.setValue(
            key,
            forHTTPHeaderField: "x-goog-api-key"
        )

        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(
            for: request
        )

        guard let http = response as? HTTPURLResponse else {
            throw CompanionError.message(
                "Keine gültige Serverantwort."
            )
        }

        if http.statusCode == 429 {
            throw CompanionError.message(
                "Das kostenlose Gemini-Limit wurde erreicht. Bitte später erneut versuchen."
            )
        }

        guard (200...299).contains(http.statusCode) else {
            let detail = (
                try? JSONDecoder().decode(
                    ErrorBody.self,
                    from: data
                )
            )?.error?.message ?? "Unbekannter Fehler"

            throw CompanionError.message(
                "Gemini HTTP \(http.statusCode): \(detail)"
            )
        }

        let decoded = try JSONDecoder().decode(
            ResponseBody.self,
            from: data
        )

        let answer = decoded.candidates?
            .first?
            .content?
            .parts?
            .compactMap(\.text)
            .joined(separator: "\n")
            .trimmingCharacters(
                in: .whitespacesAndNewlines
            ) ?? ""

        guard !answer.isEmpty else {
            throw CompanionError.message(
                "Gemini hat keine Textantwort geliefert."
            )
        }

        return answer
    }
}

private enum CompanionError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text):
            return text
        }
    }
}

struct LocalCompanionView: View {
    @State private var input = ""
    @State private var messages: [ChatMessage] = []
    @State private var busy = false
    @State private var status = ""

    @State private var provider: CompanionProvider = .gemini

    @State private var showingSettings = false
    @State private var keyInput = ""
    @State private var hasGeminiKey = false
    @State private var showingClearConfirmation = false

    private let conversationKey =
        "kompass.companion.messages.v1"

    private let providerKey =
        "kompass.companion.provider.v1"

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
                        ? "Gemini 3.8 Flash: Deine letzten bis zu 16 Chatnachrichten werden an Google gesendet. Andere KOMPASS-Daten werden nicht automatisch übertragen."
                        : modelStatus
                )

                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal)

            if provider == .gemini && !hasGeminiKey {
                Button("Gemini-Schlüssel einrichten") {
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
                                        in: RoundedRectangle(
                                            cornerRadius: 14
                                        )
                                    )

                                if !message.user {
                                    Spacer(minLength: 30)
                                }
                            }
                            .id(message.id)
                        }

                        if busy {
                            ProgressView(
                                "Antwort wird erstellt …"
                            )
                        }

                        if !status.isEmpty {
                            Label(
                                status,
                                systemImage: "exclamationmark.circle"
                            )
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .padding(10)
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                            .background(
                                Color.orange.opacity(0.1),
                                in: RoundedRectangle(
                                    cornerRadius: 10
                                )
                            )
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
                    Image(
                        systemName: "arrow.up.circle.fill"
                    )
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

                    Button("Schlüssel speichern") {
                        let trimmed = keyInput
                            .trimmingCharacters(
                                in: .whitespacesAndNewlines
                            )

                        guard !trimmed.isEmpty else {
                            return
                        }

                        if GeminiKeychain.save(trimmed) {
                            hasGeminiKey = true
                            keyInput = ""
                            status = ""
                            showingSettings = false
                        } else {
                            status =
                                "API-Schlüssel konnte nicht gespeichert werden."
                        }
                    }
                    .disabled(
                        keyInput.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ).isEmpty
                    )

                    if hasGeminiKey {
                        Label(
                            "API-Schlüssel gespeichert",
                            systemImage: "checkmark.shield"
                        )

                        Button(
                            "Schlüssel entfernen",
                            role: .destructive
                        ) {
                            GeminiKeychain.delete()
                            hasGeminiKey = false
                            keyInput = ""
                        }
                    }
                }

                Section("Datenschutz") {
                    Text(
                        "Im Gemini-Modus werden Chatnachrichten an Google übertragen. Im kostenlosen API-Tarif können Inhalte zur Produktverbesserung verwendet werden. Teile deshalb keine Informationen, die du nicht an Google senden möchtest."
                    )
                    .font(.footnote)
                }

                Section("Kosten") {
                    Text(
                        "KOMPASS verwendet Gemini 3.8 Flash. Das Modell hat ein kostenloses Kontingent mit Limits. Die App kann keine kostenpflichtige Abrechnung bei Google deaktivieren. Kontrolliere den Tarif deines API-Projekts in Google AI Studio."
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
                return "Apple-KI bereit (offline)"

            case .unavailable(.appleIntelligenceNotEnabled):
                return "Apple Intelligence ist deaktiviert."

            case .unavailable(.deviceNotEligible):
                return "Gerät nicht für Apple-KI geeignet."

            case .unavailable(.modelNotReady):
                return "Lokales Modell noch nicht bereit."

            @unknown default:
                return "Lokales Modell nicht verfügbar."
            }
        }

        return "iOS 26 oder neuer erforderlich."
        #else
        return "Foundation Models nicht im App-Build enthalten."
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

        if let value = UserDefaults.standard.string(
            forKey: providerKey
        ),
        let savedProvider = CompanionProvider(
            rawValue: value
        ) {
            provider = savedProvider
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
            status = "Bitte API-Schlüssel einrichten."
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
        status = ""
        busy = true

        let history = messages

        Task {
            do {
                let answer: String

                if selectedProvider == .gemini {
                    answer = try await GeminiService.reply(
                        to: history,
                        key: key
                    )
                } else {
                    answer = try await generateLocalAnswer(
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
            } catch {
                // Fehler nur anzeigen, nicht im Chat speichern.
                status = error.localizedDescription
            }

            busy = false
        }
    }

    private func generateLocalAnswer(
        for history: [ChatMessage]
    ) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default

            guard case .available = model.availability else {
                throw CompanionError.message(modelStatus)
            }

            let session = LanguageModelSession(
                instructions: """
                Du bist KOMPASS, ein freundlicher
                deutschsprachiger Alltagsbegleiter.

                Berücksichtige den Gesprächsverlauf.
                Antworte konkret und natürlich.

                Wenn nach dem bisherigen Fortschritt
                gefragt wird, fasse genannte erledigte
                Schritte zusammen.

                Stelle höchstens eine Frage.
                Gib bei Überforderung zunächst
                nur einen kleinen nächsten Schritt.

                Stelle keine Diagnosen und gib keine
                individuellen Medikationsanweisungen.
                """
            )

            let recent = CompanionHistory.clean(
                history,
                limit: 8
            )

            let conversation = recent.map { message in
                let role = message.user
                    ? "Nutzer"
                    : "Begleiter"

                return "\(role): \(String(message.text.prefix(400)))"
            }
            .joined(separator: "\n")

            let prompt = """
            Gesprächsverlauf:

            \(conversation)

            Antworte auf die letzte Nachricht des Nutzers.
            Nutze konkrete Informationen aus dem Verlauf.
            """

            do {
                let response = try await session.respond(
                    to: prompt
                )

                return response.content
            } catch {
                throw CompanionError.message(
                    "Apple-KI konnte nicht antworten: \(error.localizedDescription)"
                )
            }
        }
        #endif

        throw CompanionError.message(modelStatus)
    }
}
