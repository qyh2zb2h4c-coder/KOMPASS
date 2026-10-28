
import SwiftUI
import Foundation
import Security

#if canImport(FoundationModels)
import FoundationModels
#endif

private enum AIProvider: String, CaseIterable, Identifiable {
    case groq = "Groq"
    case gemini = "Gemini"
    case local = "Lokal"

    var id: String { rawValue }

    var isCloud: Bool {
        self != .local
    }

    var modelName: String {
        switch self {
        case .groq:
            return "openai/gpt-oss-20b"
        case .gemini:
            return "gemini-3.8-flash"
        case .local:
            return "Apple Foundation Models"
        }
    }

    var description: String {
        switch self {
        case .groq:
            return "Cloud-KI von Groq"
        case .gemini:
            return "Cloud-KI von Google"
        case .local:
            return "Apple-KI auf deinem iPhone"
        }
    }
}

private enum AIKeychain {
    private static let service = "de.kompass.privat.app"

    private static func account(
        for provider: AIProvider
    ) -> String {
        switch provider {
        case .groq:
            return "kompass.groq.apiKey"
        case .gemini:
            return "kompass.gemini.apiKey"
        case .local:
            return ""
        }
    }

    static func read(
        for provider: AIProvider
    ) -> String {
        guard provider.isCloud else {
            return ""
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account(for: provider),
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?

        guard SecItemCopyMatching(
            query as CFDictionary,
            &result
        ) == errSecSuccess,
        let data = result as? Data,
        let value = String(
            data: data,
            encoding: .utf8
        ) else {
            return ""
        }

        return value
    }

    static func save(
        _ key: String,
        for provider: AIProvider
    ) -> Bool {
        guard provider.isCloud else {
            return false
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account(for: provider)
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String:
                kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let result = SecItemUpdate(
            query as CFDictionary,
            attributes as CFDictionary
        )

        if result == errSecSuccess {
            return true
        }

        guard result == errSecItemNotFound else {
            return false
        }

        var item = query

        for (key, value) in attributes {
            item[key] = value
        }

        return SecItemAdd(
            item as CFDictionary,
            nil
        ) == errSecSuccess
    }

    static func delete(
        for provider: AIProvider
    ) {
        guard provider.isCloud else {
            return
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account(for: provider)
        ]

        SecItemDelete(query as CFDictionary)
    }
}

private enum AIError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text):
            return text
        }
    }
}

private enum AIService {
    static let instructions = """
    Du bist KOMPASS, ein freundlicher und intelligenter
    deutschsprachiger Alltagsbegleiter.

    Du unterstützt Erwachsene bei Organisation,
    Priorisierung, Aufgabenbeginn und Überforderung.

    Sprich natürlich und respektvoll.
    Vermeide leere Motivationsfloskeln.

    Berücksichtige den bisherigen Gesprächsverlauf.

    Wenn der Nutzer nach seinem Fortschritt fragt,
    nenne konkret die bereits erledigten Dinge.

    Wenn der Nutzer überfordert ist, schlage zunächst
    nur einen kleinen, machbaren nächsten Schritt vor.

    Stelle höchstens eine Frage pro Antwort.

    Antworte normalerweise kurz und verständlich.
    Bei komplexeren Fragen darfst du ausführlicher sein.

    Erfinde keine persönlichen Informationen.
    Behaupte keinen Zugriff auf Aufgaben oder Kalender,
    wenn diese Daten nicht übermittelt wurden.

    Du ersetzt keine medizinische oder psychologische
    Behandlung. Stelle keine Diagnosen und gib keine
    individuellen Medikationsanweisungen.

    Bei akuter Selbstgefährdung ermutige zu
    sofortiger menschlicher Hilfe.
    """

    struct Message: Identifiable, Codable {
        var id: UUID = UUID()
        let user: Bool
        let text: String
    }

    private struct GeminiPart: Encodable {
        let text: String
    }

    private struct GeminiContent: Encodable {
        let role: String
        let parts: [GeminiPart]
    }

    private struct GeminiInstruction: Encodable {
        let parts: [GeminiPart]
    }

    private struct GeminiRequest: Encodable {
        let systemInstruction: GeminiInstruction
        let contents: [GeminiContent]
    }

    private struct GeminiResponse: Decodable {
        struct Candidate: Decodable {
            struct Content: Decodable {
                struct Part: Decodable {
                    let text: String?
                }

                let parts: [Part]?
            }

            let content: Content?
        }

        let candidates: [Candidate]?
    }

    private struct GroqMessage: Encodable {
        let role: String
        let content: String
    }

    private struct GroqRequest: Encodable {
        let model: String
        let messages: [GroqMessage]
        let max_completion_tokens: Int
    }

    private struct GroqResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let content: String?
            }

            let message: Message
        }

        let choices: [Choice]?
    }

    private struct APIErrorResponse: Decodable {
        struct Detail: Decodable {
            let message: String?
        }

        let error: Detail?
    }

    private static func clean(
        _ history: [Message],
        limit: Int
    ) -> [Message] {
        let errorPhrases = [
            "gemini-fehler",
            "gemini http",
            "detected content likely to be unsafe",
            "die lokale antwort konnte nicht erstellt werden",
            "die verbindung zu gemini ist fehlgeschlagen",
            "dieser app-build enthält foundation models nicht"
        ]

        return Array(
            history.filter { message in
                if message.user {
                    return true
                }

                let lower = message.text.lowercased()

                return !errorPhrases.contains {
                    lower.contains($0)
                }
            }
            .suffix(limit)
        )
    }

    static func answer(
        provider: AIProvider,
        history: [Message],
        key: String
    ) async throws -> String {
        switch provider {
        case .groq:
            return try await groqAnswer(
                history: history,
                key: key
            )
        case .gemini:
            return try await geminiAnswer(
                history: history,
                key: key
            )
        case .local:
            return try await localAnswer(
                history: history
            )
        }
    }

    static func checkConnection(
        provider: AIProvider,
        key: String
    ) async throws -> String {
        guard provider.isCloud else {
            throw AIError.message(
                "Für die lokale KI ist kein API-Test nötig."
            )
        }

        let urlString: String

        switch provider {
        case .groq:
            urlString =
                "https://api.groq.com/openai/v1/models"
        case .gemini:
            urlString =
                "https://generativelanguage.googleapis.com/v1beta/models"
        case .local:
            return ""
        }

        guard let url = URL(string: urlString) else {
            throw AIError.message(
                "Ungültige API-Adresse."
            )
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 20

        switch provider {
        case .groq:
            request.setValue(
                "Bearer \(key)",
                forHTTPHeaderField: "Authorization"
            )
        case .gemini:
            request.setValue(
                key,
                forHTTPHeaderField: "x-goog-api-key"
            )
        case .local:
            break
        }

        let (data, response) = try await URLSession.shared.data(
            for: request
        )

        try validate(response, data: data)

        let text = String(
            data: data,
            encoding: .utf8
        ) ?? ""

        if text.contains(provider.modelName) {
            return "Verbindung erfolgreich. Das ausgewählte Modell wird in der Modellliste angezeigt."
        }

        return """
        API-Verbindung erfolgreich. Das ausgewählte Modell wurde
        in der Modellliste jedoch nicht gefunden.
        """
    }

    private static func validate(
        _ response: URLResponse,
        data: Data
    ) throws {
        guard let http = response as? HTTPURLResponse else {
            throw AIError.message(
                "Keine gültige Serverantwort."
            )
        }

        guard !(200...299).contains(http.statusCode) else {
            return
        }

        switch http.statusCode {
        case 401, 403:
            throw AIError.message(
                "API-Zugriff verweigert. Bitte Schlüssel und Berechtigungen prüfen."
            )
        case 429:
            throw AIError.message(
                "Das Nutzungslimit wurde erreicht. Bitte später erneut versuchen."
            )
        case 503:
            throw AIError.message(
                "Der KI-Anbieter ist momentan überlastet. Bitte später erneut versuchen oder manuell den Anbieter wechseln."
            )
        default:
            let detail = (
                try? JSONDecoder().decode(
                    APIErrorResponse.self,
                    from: data
                )
            )?.error?.message ?? "Unbekannter Fehler"

            throw AIError.message(
                "API HTTP \(http.statusCode): \(detail)"
            )
        }
    }

    private static func groqAnswer(
        history: [Message],
        key: String
    ) async throws -> String {
        guard let url = URL(
            string: "https://api.groq.com/openai/v1/chat/completions"
        ) else {
            throw AIError.message(
                "Ungültige Groq-Adresse."
            )
        }

        var conversation = [
            GroqMessage(
                role: "system",
                content: instructions
            )
        ]

        conversation += clean(
            history,
            limit: 16
        ).map {
            GroqMessage(
                role: $0.user ? "user" : "assistant",
                content: $0.text
            )
        }

        let body = GroqRequest(
            model: AIProvider.groq.modelName,
            messages: conversation,
            max_completion_tokens: 1200
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 45

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )

        request.setValue(
            "Bearer \(key)",
            forHTTPHeaderField: "Authorization"
        )

        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(
            for: request
        )

        try validate(response, data: data)

        let decoded = try JSONDecoder().decode(
            GroqResponse.self,
            from: data
        )

        let answer = decoded.choices?
            .first?
            .message
            .content?
            .trimmingCharacters(
                in: .whitespacesAndNewlines
            ) ?? ""

        guard !answer.isEmpty else {
            throw AIError.message(
                "Groq hat keine Textantwort geliefert."
            )
        }

        return answer
    }

    private static func geminiAnswer(
        history: [Message],
        key: String
    ) async throws -> String {
        let urlString =
            "https://generativelanguage.googleapis.com/v1beta/models/\(AIProvider.gemini.modelName):generateContent"

        guard let url = URL(string: urlString) else {
            throw AIError.message(
                "Ungültige Gemini-Adresse."
            )
        }

        let recent = clean(
            history,
            limit: 16
        )

        var contents: [GeminiContent] = []

        for message in recent {
            let role = message.user ? "user" : "model"

            if let previous = contents.last,
               previous.role == role {
                contents.removeLast()

                contents.append(
                    GeminiContent(
                        role: role,
                        parts: previous.parts + [
                            GeminiPart(text: message.text)
                        ]
                    )
                )
            } else {
                contents.append(
                    GeminiContent(
                        role: role,
                        parts: [
                            GeminiPart(text: message.text)
                        ]
                    )
                )
            }
        }

        let body = GeminiRequest(
            systemInstruction: GeminiInstruction(
                parts: [
                    GeminiPart(text: instructions)
                ]
            ),
            contents: contents
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 45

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

        try validate(response, data: data)

        let decoded = try JSONDecoder().decode(
            GeminiResponse.self,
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
            throw AIError.message(
                "Gemini hat keine Textantwort geliefert."
            )
        }

        return answer
    }

    private static func localAnswer(
        history: [Message]
    ) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default

            guard case .available = model.availability else {
                throw AIError.message(
                    "Das lokale Apple-Modell ist nicht bereit."
                )
            }

            let session = LanguageModelSession(
                instructions: instructions
            )

            let conversation = clean(
                history,
                limit: 8
            ).map { message in
                let role = message.user
                    ? "Nutzer"
                    : "KOMPASS"

                return "\(role): \(String(message.text.prefix(400)))"
            }
            .joined(separator: "\n")

            let prompt = """
            Gesprächsverlauf:

            \(conversation)

            Antworte auf die letzte Nachricht des Nutzers.
            Berücksichtige konkrete Informationen aus dem Verlauf.
            """

            do {
                let response = try await session.respond(
                    to: prompt
                )

                return response.content
            } catch {
                throw AIError.message(
                    "Apple-KI: \(error.localizedDescription)"
                )
            }
        }
        #endif

        throw AIError.message(
            "Apple Foundation Models sind in diesem Build nicht verfügbar."
        )
    }
}

struct LocalCompanionView: View {
    @State private var provider: AIProvider = .groq
    @State private var input = ""
    @State private var messages: [AIService.Message] = []
    @State private var busy = false
    @State private var checkingConnection = false
    @State private var status = ""

    @State private var showingSettings = false
    @State private var showingDeleteConfirmation = false
    @State private var keyInput = ""
    @State private var hasKey = false

    @State private var activeTask: Task<Void, Never>?
    @State private var requestID = UUID()

    private let legacyConversationKey =
        "kompass.companion.messages.v1"

    private let providerKey =
        "kompass.companion.provider.v2"

    private func conversationKey(
        for provider: AIProvider
    ) -> String {
        "kompass.companion.messages.v2.\(provider.rawValue)"
    }

    var body: some View {
        VStack(spacing: 12) {
            Text(
                "Dein Begleiter hilft beim Sortieren von Gedanken und beim Einstieg in Aufgaben."
            )
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal)

            Picker("KI-Anbieter", selection: $provider) {
                ForEach(AIProvider.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .disabled(busy || checkingConnection)
            .onChange(of: provider) { _, newValue in
                UserDefaults.standard.set(
                    newValue.rawValue,
                    forKey: providerKey
                )

                loadConversation()
                hasKey = !AIKeychain.read(
                    for: newValue
                ).isEmpty

                status = ""
            }

            HStack(alignment: .top, spacing: 8) {
                Image(
                    systemName: provider.isCloud
                        ? "cloud"
                        : "iphone"
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(provider.description)
                        .fontWeight(.medium)

                    Text(
                        provider.isCloud
                            ? "Modell: \(provider.modelName). Nachrichten dieses Chats werden nur an den ausgewählten Anbieter gesendet."
                            : "Offline-Modus mit begrenztem Gesprächskontext."
                    )
                }

                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal)

            if provider.isCloud && !hasKey {
                Button("API-Schlüssel einrichten") {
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
                            HStack {
                                ProgressView()

                                Text("Antwort wird erstellt …")
                                    .font(.footnote)

                                Spacer()

                                Button("Abbrechen") {
                                    cancelRequest()
                                }
                                .font(.footnote)
                            }
                            .padding(.horizontal, 4)
                        }

                        if !status.isEmpty {
                            Label(
                                status,
                                systemImage: "info.circle"
                            )
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .padding(12)
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                            .background(
                                Color.orange.opacity(0.1),
                                in: RoundedRectangle(cornerRadius: 12)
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

            HStack(spacing: 10) {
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
                    checkingConnection ||
                    input.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    ).isEmpty ||
                    (provider.isCloud && !hasKey)
                )
                .accessibilityLabel("Nachricht senden")
            }
            .padding()
        }
        .navigationTitle("Mein Begleiter")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if provider.isCloud {
                        Button(
                            "API-Einstellungen",
                            systemImage: "key"
                        ) {
                            showingSettings = true
                        }
                    }

                    Button(
                        "Chat löschen",
                        systemImage: "trash",
                        role: .destructive
                    ) {
                        showingDeleteConfirmation = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showingSettings) {
            settingsSheet
        }
        .confirmationDialog(
            "Diesen Chatverlauf löschen?",
            isPresented: $showingDeleteConfirmation
        ) {
            Button(
                "Chat löschen",
                role: .destructive
            ) {
                cancelRequest()
                messages = []
                status = ""
                saveConversation()
            }
        }
        .onAppear {
            loadInitialState()
        }
        .onDisappear {
            cancelRequest()
        }
            .kompassKeyboardDone()
    }

    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section("\(provider.rawValue) API-Schlüssel") {
                    SecureField(
                        "API-Schlüssel einfügen",
                        text: $keyInput
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    Button("Schlüssel speichern") {
                        let value = keyInput
                            .trimmingCharacters(
                                in: .whitespacesAndNewlines
                            )

                        guard !value.isEmpty else {
                            return
                        }

                        if AIKeychain.save(
                            value,
                            for: provider
                        ) {
                            hasKey = true
                            keyInput = ""
                            status = ""
                        } else {
                            status = "Schlüssel konnte nicht gespeichert werden."
                        }
                    }
                    .disabled(
                        keyInput.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ).isEmpty
                    )

                    if hasKey {
                        Label(
                            "API-Schlüssel gespeichert",
                            systemImage: "checkmark.shield"
                        )

                        Button {
                            checkConnection()
                        } label: {
                            if checkingConnection {
                                ProgressView()
                            } else {
                                Label(
                                    "Verbindung prüfen",
                                    systemImage: "network"
                                )
                            }
                        }
                        .disabled(checkingConnection)

                        Button(
                            "Schlüssel entfernen",
                            role: .destructive
                        ) {
                            AIKeychain.delete(
                                for: provider
                            )

                            hasKey = false
                            keyInput = ""
                        }
                    }
                }

                Section("Datenschutz") {
                    Text(
                        "Nur Nachrichten aus dem Chat des ausgewählten Anbieters werden an dessen Cloud-API übertragen. Die übrigen KOMPASS-Daten werden nicht automatisch mitgesendet. Im kostenlosen API-Tarif können Anbieter Daten für die Produktverbesserung verwenden."
                    )
                    .font(.footnote)
                }

                Section("Kosten") {
                    Text(
                        "Die kostenlosen API-Tarife haben Nutzungslimits. KOMPASS aktiviert keine kostenpflichtige Abrechnung. Prüfe die Tarif- und Abrechnungseinstellungen beim jeweiligen Anbieter."
                    )
                    .font(.footnote)
                }
            }
            .kompassKeyboardDone()
            .navigationTitle("\(provider.rawValue) einrichten")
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

    private func loadInitialState() {
        if let saved = UserDefaults.standard.string(
            forKey: providerKey
        ),
        let selected = AIProvider(
            rawValue: saved
        ) {
            provider = selected
        }

        hasKey = !AIKeychain.read(
            for: provider
        ).isEmpty

        loadConversation()
    }

    private func loadConversation() {
        let key = conversationKey(
            for: provider
        )

        if let data = UserDefaults.standard.data(
            forKey: key
        ),
        let saved = try? JSONDecoder().decode(
            [AIService.Message].self,
            from: data
        ) {
            messages = saved
            return
        }

        // Alte Chats nur in den lokalen Modus übernehmen.
        if provider == .local,
           let data = UserDefaults.standard.data(
               forKey: legacyConversationKey
           ),
           let saved = try? JSONDecoder().decode(
               [AIService.Message].self,
               from: data
           ) {
            messages = saved
            saveConversation()
            return
        }

        messages = []
    }

    private func saveConversation() {
        if let data = try? JSONEncoder().encode(
            messages
        ) {
            UserDefaults.standard.set(
                data,
                forKey: conversationKey(for: provider)
            )
        }
    }

    private func cancelRequest() {
        requestID = UUID()
        activeTask?.cancel()
        activeTask = nil
        busy = false
    }

    private func send() {
        let text = input.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !text.isEmpty, !busy else {
            return
        }

        let selectedProvider = provider

        let key = selectedProvider.isCloud
            ? AIKeychain.read(for: selectedProvider)
            : ""

        if selectedProvider.isCloud && key.isEmpty {
            status = "Bitte zuerst den API-Schlüssel einrichten."
            showingSettings = true
            return
        }

        messages.append(
            AIService.Message(
                user: true,
                text: text
            )
        )

        saveConversation()

        input = ""
        status = ""
        busy = true

        let history = messages
        let currentRequestID = UUID()
        requestID = currentRequestID

        activeTask = Task {
            do {
                let answer = try await AIService.answer(
                    provider: selectedProvider,
                    history: history,
                    key: key
                )

                guard !Task.isCancelled,
                      requestID == currentRequestID else {
                    return
                }

                messages.append(
                    AIService.Message(
                        user: false,
                        text: answer
                    )
                )

                saveConversation()
            } catch {
                guard !Task.isCancelled,
                      requestID == currentRequestID else {
                    return
                }

                status = error.localizedDescription
            }

            guard requestID == currentRequestID else {
                return
            }

            busy = false
            activeTask = nil
        }
    }

    private func checkConnection() {
        guard provider.isCloud,
              !checkingConnection else {
            return
        }

        let selectedProvider = provider
        let key = AIKeychain.read(
            for: selectedProvider
        )

        guard !key.isEmpty else {
            status = "Kein API-Schlüssel gespeichert."
            return
        }

        checkingConnection = true

        Task {
            do {
                let result = try await AIService.checkConnection(
                    provider: selectedProvider,
                    key: key
                )

                status = result
            } catch {
                status = error.localizedDescription
            }

            checkingConnection = false
            showingSettings = false
        }
    }
}
