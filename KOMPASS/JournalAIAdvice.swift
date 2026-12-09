import Foundation
import SwiftUI

// KI-Hilfe ist eine OPT-IN-Aktion auf genau einem Journaleintrag.
// Die Ratschläge liegen ausschließlich im bestehenden JournalEntry-Codable
// und werden darum von den bisherigen A1/A2-Sicherungen mit exportiert.
struct JournalAIAdviceView: View {
    let entryID: UUID

    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @FocusState private var writingReply: Bool

    private let provider: AIProvider = .local
    @State private var pendingQuestion: String? = nil
    @State private var reply = ""
    @State private var errorText = ""
    @State private var busy = false
    @State private var activeTask: Task<Void, Never>?

    private var entry: JournalEntry? { state.journal.first { $0.id == entryID } }
    private var turns: [JournalAdviceTurn] { entry?.adviceMessages ?? [] }
    private var world: KWorld { KWorld(state.settings.theme) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                providerHeader
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            entryPreview
                            if turns.isEmpty {
                                introduction
                            } else {
                                ForEach(turns) { turn in
                                    messageBubble(turn).id(turn.id)
                                }
                            }
                            if busy {
                                HStack(spacing: 10) {
                                    ProgressView()
                                    Text("Anchor formuliert einen Gedanken …")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                .id("busy")
                            }
                            if !errorText.isEmpty {
                                Label(errorText, systemImage: "exclamationmark.circle")
                                    .font(.footnote)
                                    .foregroundStyle(.orange)
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(16)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: turns.count) { _, _ in
                        withAnimation(.easeOut(duration: 0.18)) {
                            proxy.scrollTo("bottom", anchor: .bottom)
                        }
                    }
                }
            }
            .background(world.background)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !turns.isEmpty { followupComposer }
            }
            .navigationTitle("Rat von KI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig") { writingReply = false; dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Tastatur schließen") { writingReply = false }
                }
            }
            .onDisappear { activeTask?.cancel(); activeTask = nil }
        }
    }

    private var providerHeader: some View {
        VStack(alignment: .leading, spacing: 9) {

            HStack(spacing: 8) {
                Image(systemName: "iphone.gen3")
                Text(NAI.ready ? "KI auf deinem iPhone (\(NAI.engineName)): Dein Eintrag verlässt das Gerät nicht." : "Lade die KI einmal unter Ich → KI auf dem iPhone herunter.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var entryPreview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Dein ausgewählter Journaleintrag", systemImage: "book.closed")
                .font(.caption.weight(.semibold))
                .foregroundStyle(world.accent)
            if let entry {
                Text(entry.title.isEmpty ? "Dein Eintrag" : entry.title)
                    .font(.headline)
                Text(entry.body.isEmpty ? "(Nur Titel vorhanden)" : entry.body)
                    .font(.subheadline)
                    .textSelection(.enabled)
                    .lineLimit(8)
            } else {
                Text("Dieser Eintrag ist nicht mehr vorhanden.")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background(world.surface, in: RoundedRectangle(cornerRadius: 17))
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Du bestimmst, ob die KI mitliest.")
                .font(.headline)
            Text("Dein Journal bleibt privat. Erst mit „Rat einholen“ liest die KI auf deinem iPhone diesen einen Eintrag. Die Antwort ist ein Gesprächsangebot, keine Diagnose.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button(action: beginAdvice) {
                Label("Rat einholen", systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy || entry == nil)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(world.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 17))
    }

    private func messageBubble(_ message: JournalAdviceTurn) -> some View {
        VStack(alignment: message.user ? .trailing : .leading, spacing: 5) {
            Text(message.user ? "Du" : "KI-Rat · \(message.provider ?? "")")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(message.text)
                .font(.subheadline)
                .foregroundStyle(message.user ? Color.white : world.ink)
                .padding(13)
                .background(message.user ? world.accent : world.surface,
                            in: RoundedRectangle(cornerRadius: 18))
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: message.user ? .trailing : .leading)
    }

    private var followupComposer: some View {
        HStack(alignment: .bottom, spacing: 9) {
            TextField("Deine Rückfrage …", text: $reply, axis: .vertical)
                .lineLimit(1...4)
                .focused($writingReply)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(world.surface, in: RoundedRectangle(cornerRadius: 15))
            Button(action: beginFollowup) {
                Image(systemName: "arrow.up")
                    .font(.headline)
                    .frame(width: 42, height: 42)
                    .foregroundStyle(.white)
                    .background(world.accent, in: Circle())
            }
            .disabled(busy || reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Rückfrage senden")
        }
        .padding(12)
        .background(.regularMaterial)
    }

    private func beginAdvice() {
        pendingQuestion = nil
        requestPermissionOrSubmit()
    }

    private func beginFollowup() {
        let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        pendingQuestion = text
        writingReply = false
        requestPermissionOrSubmit()
    }

    private func requestPermissionOrSubmit() {
        guard !busy else { return }
        submitAdvice()
    }

    private func submitAdvice() {
        guard !busy, let current = entry else { return }
        let question = pendingQuestion
        pendingQuestion = nil
        let chosenProvider = provider
        let bodyLimit = NLocalAI.shared.isDownloaded ? 8000 : 950
        let body = String(current.body.prefix(bodyLimit))
        let title = String(current.title.prefix(200))
        let context = """
        Dies ist ausschließlich der bewusst freigegebene Journaleintrag.
        Titel: \(title)
        Text: \(body)

        Hilf mir einfühlsam, ohne meinen schwierigen Tag unnötig zu dramatisieren.
        """
        var history = [AIService.Message(user: true, text: context)]
        history += current.adviceMessages.suffix(13).map {
            AIService.Message(user: $0.user, text: $0.text)
        }
        if let question { history.append(AIService.Message(user: true, text: question)) }
        busy = true
        errorText = ""
        activeTask = Task {
            do {
                let response = try await AIService.answer(
                    history: history,
                    instructionsOverride: AIService.journalInstructions
                )
                guard !Task.isCancelled else { return }
                guard let index = state.journal.firstIndex(where: { $0.id == entryID }) else { return }
                var updated = state.journal[index]
                if let question {
                    updated.adviceMessages.append(JournalAdviceTurn(user: true, text: question))
                    reply = ""
                }
                updated.adviceMessages.append(
                    JournalAdviceTurn(user: false, text: response, provider: chosenProvider.rawValue)
                )
                state.journal[index] = updated
            } catch {
                if !Task.isCancelled { errorText = error.localizedDescription }
            }
            busy = false
            activeTask = nil
        }
    }
}

// Lesbares Archiv der früheren providergetrennten Chats. Kein API-Aufruf,
// keine Löschung und keine Migration der historischen UserDefaults-Schlüssel.
struct JournalAIArchiveView: View {
    private struct Archive: Identifiable {
        let name: String
        let messages: [AIService.Message]
        var id: String { name }
    }

    @State private var archives: [Archive] = []

    var body: some View {
        List {
            if archives.isEmpty {
                ContentUnavailableView("Keine alten Chats", systemImage: "archivebox",
                                       description: Text("Bisherige Unterhaltungen werden hier angezeigt, sofern vorhanden."))
            }
            ForEach(archives) { archive in
                Section("\(archive.name) · nur lesen") {
                    ForEach(archive.messages) { message in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(message.user ? "Du" : "KI")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(message.text)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("Frühere KI-Chats")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { loadArchives() }
    }

    private func loadArchives() {
        let sources: [(String, String)] = [
            ("Groq", "kompass.companion.messages.v2.Groq"),
            ("Gemini (alt)", "kompass.companion.messages.v2.Gemini"),
            ("Lokal", "kompass.companion.messages.v2.Lokal"),
            ("Altes lokales Archiv", "kompass.companion.messages.v1")
        ]
        archives = sources.compactMap { source in
            guard let data = UserDefaults.standard.data(forKey: source.1),
                  let messages = try? JSONDecoder().decode([AIService.Message].self, from: data),
                  !messages.isEmpty else { return nil }
            return Archive(name: source.0, messages: messages)
        }
    }
}
