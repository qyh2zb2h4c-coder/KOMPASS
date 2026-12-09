import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// 3.5: Die Apple-KI des iPhones als Rueckfall, solange kein eigenes Modell geladen ist.
// Laeuft ebenfalls komplett auf dem Geraet. Das geladene Modell (Ich -> KI auf dem iPhone)
// hat immer Vorrang, weil es die besseren Antworten gibt.

enum NAppleAI {
    static var available: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
        #endif
    }

    static func answer(instructions: String, messages: [(user: Bool, text: String)]) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let session = LanguageModelSession(instructions: instructions)
            let prompt: String
            if messages.count == 1, let only = messages.first {
                prompt = String(only.text.prefix(4000))
            } else {
                let lines = messages.suffix(8).map { ($0.user ? "Nutzer: " : "Anchor: ") + String($0.text.prefix(1200)) }
                prompt = "Gesprächsverlauf:\n\n" + lines.joined(separator: "\n") + "\n\nAntworte auf die letzte Nachricht des Nutzers."
            }
            let response = try await session.respond(to: prompt)
            return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        #endif
        throw NLocalAIError.notDownloaded
    }
}
