import SwiftUI
import MLX
import MLXLLM
import MLXLMCommon
import HuggingFace
import Tokenizers

// 2.7: Lokale KI auf dem iPhone (MLX). Ein offenes Sprachmodell wird einmal heruntergeladen
// und laeuft danach komplett auf dem Geraet. Nichts verlaesst das iPhone.
// Wird genutzt, wenn als Anbieter "Auf dem iPhone" gewaehlt ist (Journal, Gedanken, Begleiter)
// und fuer "Schritte vorschlagen".

enum NLocalModel: String, CaseIterable, Identifiable {
    case gross = "mlx-community/Qwen3-4B-4bit"
    case klein = "mlx-community/Qwen3.5-2B-4bit"

    var id: String { rawValue }
    var name: String { self == .gross ? "Ausführlich (Qwen 3, 4B)" : "Schnell (Qwen 3.5, 2B)" }
    var size: String { self == .gross ? "etwa 2,3 GB" : "etwa 1,3 GB" }
    var info: String { self == .gross ? "Beste Antworten, braucht etwas länger." : "Antwortet schneller, etwas einfacher." }
    var configuration: ModelConfiguration { self == .gross ? LLMRegistry.qwen3_4b_4bit : LLMRegistry.qwen3_5_2b_4bit }
}

@MainActor
final class NLocalAI: ObservableObject {
    static let shared = NLocalAI()

    enum Phase: Equatable { case missing, downloading(Double), loading, ready, failed(String) }

    static let modelKey = "kompass.n.localModel.v1"
    static let readyKey = "kompass.n.localModelReady.v1"   // Modell-ID, die vollstaendig geladen wurde

    @Published private(set) var phase: Phase = .missing
    private var container: ModelContainer?
    private var loadedID: String?
    private var loadTask: Task<ModelContainer, Error>?

    var model: NLocalModel { NLocalModel(rawValue: UserDefaults.standard.string(forKey: Self.modelKey) ?? "") ?? .gross }
    /// Nur ein Blick in die Einstellungen. Beruehrt MLX nicht, damit der App-Start sicher bleibt.
    nonisolated static var downloadedFlag: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        let model = UserDefaults.standard.string(forKey: modelKey) ?? NLocalModel.gross.rawValue
        return UserDefaults.standard.string(forKey: readyKey) == model
        #endif
    }
    var isDownloaded: Bool { Self.downloadedFlag }
    private var mlxConfigured = false

    private init() {
        phase = Self.downloadedFlag ? .ready : .missing
    }

    func select(_ m: NLocalModel) {
        guard m != model else { return }
        UserDefaults.standard.set(m.rawValue, forKey: Self.modelKey)
        container = nil; loadedID = nil; loadTask = nil
        phase = isDownloaded ? .ready : .missing
    }

    /// Laedt das Modell herunter (nur auf ausdruecklichen Wunsch) bzw. in den Speicher.
    func prepare() async throws -> ModelContainer {
        #if targetEnvironment(simulator)
        throw NLocalAIError.simulator
        #else
        if !mlxConfigured {
            // Wenig GPU-Zwischenspeicher, damit das iPhone genug Arbeitsspeicher behaelt
            Memory.cacheLimit = 20 * 1024 * 1024
            mlxConfigured = true
        }
        if let container, loadedID == model.rawValue { return container }
        if let loadTask { return try await loadTask.value }
        let m = model
        let fresh = !isDownloaded
        phase = fresh ? .downloading(0) : .loading
        let task = Task { () throws -> ModelContainer in
            try await loadModelContainer(from: NHubDownloader(), using: NTokenizerLoader(), configuration: m.configuration) { progress in
                let value = progress.fractionCompleted
                Task { @MainActor in
                    if case .downloading = NLocalAI.shared.phase { NLocalAI.shared.phase = .downloading(value) }
                }
            }
        }
        loadTask = task
        do {
            let c = try await task.value
            container = c; loadedID = m.rawValue; loadTask = nil
            UserDefaults.standard.set(m.rawValue, forKey: Self.readyKey)
            phase = .ready
            return c
        } catch {
            loadTask = nil
            phase = .failed(error.localizedDescription)
            throw error
        }
        #endif
    }

    /// Gibt den Arbeitsspeicher wieder frei (z. B. beim Wechsel in den Hintergrund).
    func unload() {
        container = nil; loadedID = nil
        if case .loading = phase { return }
        phase = isDownloaded ? .ready : .missing
    }

    /// Loescht die Modelldateien vom iPhone.
    func delete() {
        unload()
        for m in NLocalModel.allCases {
            if let repo = Repo.ID(rawValue: m.rawValue) {
                try? FileManager.default.removeItem(at: HubCache.default.repoDirectory(repo: repo, kind: .model))
            }
        }
        UserDefaults.standard.removeObject(forKey: Self.readyKey)
        phase = .missing
    }

    /// Eine Antwort erzeugen. Nur wenn das Modell bereits heruntergeladen ist, sonst Fehler.
    func answer(instructions: String, messages: [(user: Bool, text: String)], maxTokens: Int = 700) async throws -> String {
        guard isDownloaded else { throw NLocalAIError.notDownloaded }
        let container = try await prepare()
        let session = ChatSession(container, instructions: instructions,
                                  generateParameters: GenerateParameters(maxTokens: maxTokens, temperature: 0.6, topP: 0.9),
                                  additionalContext: ["enable_thinking": false])
        let chat = messages.map { $0.user ? Chat.Message.user($0.text) : Chat.Message.assistant($0.text) }
        let raw = try await session.respond(to: chat)
        return Self.clean(raw)
    }

    /// Entfernt Denk-Bloecke und Rest-Markierungen.
    static func clean(_ text: String) -> String {
        var t = text
        while let start = t.range(of: "<think>") {
            if let end = t.range(of: "</think>", range: start.upperBound..<t.endIndex) { t.removeSubrange(start.lowerBound..<end.upperBound) }
            else { t.removeSubrange(start.lowerBound..<t.endIndex) }
        }
        return t.replacingOccurrences(of: "<|im_end|>", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Bruecken zu Hugging Face (ohne Makros, damit der Build ueberall klappt)

struct NHubDownloader: MLXLMCommon.Downloader {
    private let upstream = HubClient()

    func download(id: String, revision: String?, matching patterns: [String], useLatest: Bool,
                  progressHandler: @Sendable @escaping (Foundation.Progress) -> Void) async throws -> URL {
        guard let repoID = Repo.ID(rawValue: id) else { throw NLocalAIError.badModel }
        return try await upstream.downloadSnapshot(of: repoID, revision: revision ?? "main", matching: patterns,
                                                   progressHandler: { @MainActor progress in progressHandler(progress) })
    }
}

struct NTokenizerLoader: MLXLMCommon.TokenizerLoader {
    func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer {
        NTokenizerBridge(upstream: try await Tokenizers.AutoTokenizer.from(modelFolder: directory))
    }
}

struct NTokenizerBridge: MLXLMCommon.Tokenizer {
    let upstream: any Tokenizers.Tokenizer
    func encode(text: String, addSpecialTokens: Bool) -> [Int] { upstream.encode(text: text, addSpecialTokens: addSpecialTokens) }
    func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String { upstream.decode(tokens: tokenIds, skipSpecialTokens: skipSpecialTokens) }
    func convertTokenToId(_ token: String) -> Int? { upstream.convertTokenToId(token) }
    func convertIdToToken(_ id: Int) -> String? { upstream.convertIdToToken(id) }
    var bosToken: String? { upstream.bosToken }
    var eosToken: String? { upstream.eosToken }
    var unknownToken: String? { upstream.unknownToken }
    func applyChatTemplate(messages: [[String: any Sendable]], tools: [[String: any Sendable]]?,
                           additionalContext: [String: any Sendable]?) throws -> [Int] {
        do {
            return try upstream.applyChatTemplate(messages: messages, tools: tools, additionalContext: additionalContext)
        } catch Tokenizers.TokenizerError.missingChatTemplate {
            throw MLXLMCommon.TokenizerError.missingChatTemplate
        }
    }
}

enum NLocalAIError: LocalizedError {
    case badModel
    case simulator
    case notDownloaded
    var errorDescription: String? {
        switch self {
        case .notDownloaded: return "Die KI auf dem iPhone ist noch nicht geladen. Lade sie unter Ich → KI auf dem iPhone herunter."
        case .badModel: return "Unbekanntes Modell."
        case .simulator: return "Im Simulator nicht verfügbar."
        }
    }
}

// MARK: - Einstellungen

struct NLocalAIView: View {
    @ObservedObject private var ai = NLocalAI.shared
    @State private var confirmDelete = false
    @State private var testAnswer = ""
    @State private var testing = false

    var body: some View {
        List {
            Section {
                ForEach(NLocalModel.allCases) { m in
                    Button { ai.select(m) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.name).foregroundStyle(.primary)
                                Text("\(m.size) · \(m.info)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if ai.model == m { Image(systemName: "checkmark").foregroundStyle(.orange) }
                        }
                    }
                }
            } header: { Text("Modell") } footer: {
                Text("Die KI läuft komplett auf deinem iPhone. Deine Texte verlassen das Gerät nie. Das Modell wird einmal heruntergeladen, am besten im WLAN.")
            }
            Section {
                switch ai.phase {
                case .missing:
                    Button { Task { try? await ai.prepare() } } label: { Label("Herunterladen (\(ai.model.size))", systemImage: "arrow.down.circle.fill") }
                case .downloading(let p):
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Wird geladen … \(Int(p * 100)) %")
                        ProgressView(value: p)
                        Text("Du kannst die App dabei offen lassen. Bei Abbruch geht es beim nächsten Mal weiter.").font(.caption).foregroundStyle(.secondary)
                    }
                case .loading:
                    HStack { ProgressView(); Text("Wird vorbereitet …") }
                case .ready:
                    Label("Bereit", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    Button(testing ? "Denkt nach …" : "Kurz ausprobieren") { test() }.disabled(testing)
                    if !testAnswer.isEmpty { Text(testAnswer).font(.callout) }
                case .failed(let message):
                    Label("Fehler: \(message)", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Button("Erneut versuchen") { Task { try? await ai.prepare() } }
                }
            } header: { Text("Status") }
            if ai.isDownloaded {
                Section {
                    Button("Modell vom iPhone löschen", role: .destructive) { confirmDelete = true }
                } footer: { Text("Gibt den Speicher frei. Du kannst es jederzeit neu laden.") }
            }
            Section {
                Text("Wo die KI hilft: Journal (KI um Rat fragen), Gedanken sortieren, Begleiter und „Schritte vorschlagen“. Wähle dort als Anbieter „Auf dem iPhone“.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("KI auf dem iPhone")
        .confirmationDialog("Modell löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) { ai.delete() }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    private func test() {
        testing = true
        testAnswer = ""
        Task {
            do {
                testAnswer = try await ai.answer(instructions: "Du bist ein freundlicher Begleiter. Antworte auf Deutsch, kurz und warm.",
                                                 messages: [(true, "Sag mir in zwei Sätzen etwas Aufmunterndes für heute.")], maxTokens: 120)
            } catch {
                testAnswer = error.localizedDescription
            }
            testing = false
        }
    }
}
