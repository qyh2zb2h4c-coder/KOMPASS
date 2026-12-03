import SwiftUI

// 2.8: Kopf leeren mit drei Wegen: schreiben, sprechen (wird zu Text) und ein Gespraech
// mit der KI, die vorliest. Alles bleibt auf dem iPhone.

struct NTalkMsg: Identifiable, Hashable {
    let id = UUID()
    let user: Bool
    var text: String
}

struct NBrainDumpView: View {
    @Environment(\.nPalette) private var p
    @AppStorage("kompass.n.dumpMode.v1") private var mode = 0
    @State private var text = ""
    @State private var talk: [NTalkMsg] = []
    @State private var sortText = ""
    @State private var sorting = false
    @State private var result: Int?
    @FocusState private var focus: Bool
    @StateObject private var speech = K1SpeechCapture()
    @State private var wantsRecording = false
    @State private var startedAt = Date()

    private var recording: Bool { speech.isRecording || speech.isFinishing }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Modus", selection: $mode) {
                Text("Schreiben").tag(0)
                Text("Sprechen").tag(1)
                Text("Gespräch").tag(2)
            }
            .pickerStyle(.segmented)
            .onChange(of: mode) { _, _ in stopRecording(); focus = false }

            if mode == 2 {
                NDumpTalkView(messages: $talk) { all in sortText = all; sorting = true }
            } else {
                Text(mode == 0
                     ? "Schreib alles raus, was dir im Kopf herumschwirrt. Durcheinander ist erlaubt. Die KI macht daraus Aufgaben, Termine, Sorgen und Ideen."
                     : "Erzähl einfach drauflos. Dein Gesprochenes wird hier zu Text, den du noch ändern kannst. Danach sortiert die KI.")
                    .font(.system(size: 15, design: .rounded)).foregroundStyle(p.sub)
                    .fixedSize(horizontal: false, vertical: true)
                editor
                if let result {
                    Text("\(result) Punkte übernommen. Dein Kopf darf jetzt leichter sein.")
                        .font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(p.good)
                }
                if mode == 1 { micRow }
                Button { stopRecording(); focus = false; sortText = text; sorting = true } label: { Label("Sortieren", systemImage: "sparkles") }
                    .buttonStyle(NPrimaryButtonStyle(height: 54))
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).count < 3 || !NAI.ready || recording)
                if !NAI.ready { Text("Lade zuerst die KI unter Ich → KI auf dem iPhone.").font(.caption).foregroundStyle(p.sub) }
            }
        }
        .padding(.horizontal, 16).padding(.top, 8)
        // Platz fuer die schwebende Leiste unten, damit kein Knopf dahinter verschwindet
        .padding(.bottom, focus ? 8 : 84)
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Kopf leeren")
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fertig") { focus = false } } }
        .sheet(isPresented: $sorting) {
            NAISortSheet(text: sortText) { n in
                result = n
                if n > 0 { if mode == 2 { talk = [] } else { text = "" } }
            }
            .nSkin()
        }
        .onChange(of: recording) { _, active in
            guard !active else { return }
            commit()
            // Die Erkennung endet manchmal nach einer Pause von selbst. Dann einfach weiter zuhoeren.
            if wantsRecording && speech.errorMessage == nil && Date().timeIntervalSince(startedAt) > 2 {
                startRecording()
            } else {
                wantsRecording = false
            }
        }
        .onChange(of: speech.errorMessage) { _, msg in if msg != nil { wantsRecording = false } }
        .onDisappear { stopRecording() }
    }

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty && !recording {
                Text(mode == 0
                     ? "Zum Beispiel: Steuer noch machen, Mama zurückrufen, Freitag 10 Uhr Zahnarzt, mir fällt die Decke auf den Kopf …"
                     : "Tippe unten auf das Mikrofon und erzähl, was dir durch den Kopf geht.")
                    .font(.system(size: 17, design: .serif)).foregroundStyle(p.faint).padding(14).allowsHitTesting(false)
            }
            if recording {
                ScrollView {
                    Text(livePreview)
                        .font(.system(size: 17, design: .serif)).foregroundStyle(p.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
                .defaultScrollAnchor(.bottom)
            } else {
                TextEditor(text: $text).focused($focus).font(.system(size: 17, design: .serif))
                    .scrollContentBackground(.hidden).padding(8)
            }
        }
        .frame(maxHeight: .infinity)
        .background(p.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var livePreview: AttributedString {
        var a = AttributedString(text.isEmpty ? "" : text + "\n")
        var live = AttributedString(speech.transcript.isEmpty ? "Ich höre zu …" : speech.transcript)
        live.swiftUI.foregroundColor = p.accent2
        a.append(live)
        return a
    }

    private var micRow: some View {
        VStack(spacing: 6) {
            Button {
                if speech.isRecording { wantsRecording = false; speech.finish() } else if !speech.isFinishing { startRecording() }
                NHaptic.tap()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill").font(.system(size: 20, weight: .bold))
                    Text(speech.isRecording ? "Aufnahme beenden" : (speech.isFinishing ? "Wird abgeschlossen …" : "Sprechen"))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                }
                .foregroundStyle(speech.isRecording ? Color.white : p.ink)
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(speech.isRecording ? Color.red.opacity(0.85) : p.chip, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(speech.isRecording ? "Aufnahme beenden" : "Sprechen")
            if let msg = speech.errorMessage {
                Text(msg).font(.caption).foregroundStyle(p.sub)
            }
        }
    }

    private func startRecording() {
        focus = false
        wantsRecording = true
        startedAt = Date()
        Task { await speech.start() }
    }

    private func stopRecording() {
        wantsRecording = false
        if speech.isRecording { speech.finish() } else { commit(); speech.stop() }
    }

    private func commit() {
        let t = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text = t }
        else { text += (text.hasSuffix("\n") ? "" : "\n") + t }
        speech.reset()
    }
}

// MARK: - Gespraech

struct NDumpTalkView: View {
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    @Binding var messages: [NTalkMsg]
    let onSort: (String) -> Void

    enum Phase { case idle, listening, thinking, speaking }

    @StateObject private var speech = K1SpeechCapture()
    @StateObject private var speaker = NSpeaker()
    @AppStorage("kompass.n.talkHandsfree.v1") private var handsfree = true
    @AppStorage("kompass.n.talkReadAloud.v1") private var readAloud = true
    @State private var phase: Phase = .idle
    @State private var lastChange = Date()
    @State private var listenStart = Date()
    @State private var problem: String?
    @State private var showVoices = false
    @State private var pulse = false

    private var userText: String { messages.filter(\.user).map(\.text).joined(separator: "\n") }

    var body: some View {
        VStack(spacing: 12) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 10) {
                        if messages.isEmpty && phase == .idle { intro }
                        ForEach(messages) { bubble($0.text, user: $0.user).id($0.id) }
                        if phase == .listening {
                            bubble(speech.transcript.isEmpty ? "Ich höre zu …" : speech.transcript, user: true, live: true).id("live")
                        }
                        if phase == .thinking {
                            HStack(spacing: 8) { ProgressView(); Text("Überlegt …").foregroundStyle(p.sub) }
                                .font(.system(size: 15, design: .rounded))
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 6).id("think")
                        }
                        if let problem {
                            Text(problem).font(.footnote).foregroundStyle(p.sub).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.vertical, 6)
                }
                .scrollIndicators(.hidden)
                .onChange(of: messages.count) { _, _ in withAnimation { proxy.scrollTo("end") } }
                .onChange(of: speech.transcript) { _, _ in proxy.scrollTo("end") }
                .onChange(of: phase) { _, _ in withAnimation { proxy.scrollTo("end") } }
            }
            .frame(maxHeight: .infinity)
            controls
        }
        .sheet(isPresented: $showVoices) { NavigationStack { NVoicePickerView() }.nSkin() }
        .onChange(of: speech.transcript) { _, _ in lastChange = Date() }
        .onChange(of: speech.isRecording || speech.isFinishing) { _, active in
            guard !active, phase == .listening else { return }
            let t = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            speech.reset()
            if t.isEmpty { phase = .idle } else { send(t) }
        }
        .onChange(of: speech.errorMessage) { _, msg in
            if let msg { problem = msg; if phase == .listening { phase = .idle } }
        }
        .task(id: phase) {
            // Eine kurze Pause beendet deinen Satz. Nach langer Stille hoert sie auf zuzuhoeren.
            guard phase == .listening else { return }
            while !Task.isCancelled && phase == .listening {
                try? await Task.sleep(for: .milliseconds(400))
                guard speech.isRecording else { continue }
                if !speech.transcript.isEmpty && Date().timeIntervalSince(lastChange) > 1.8 { speech.finish(); break }
                if speech.transcript.isEmpty && Date().timeIntervalSince(listenStart) > 15 { speech.stop(); phase = .idle; break }
            }
        }
        .onDisappear { speech.stop(); speaker.stop(); phase = .idle }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("So geht's", systemImage: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.accent2)
            Text("Tippe auf das Mikrofon und erzähl einfach. Wenn du kurz Pause machst, antwortet die KI, liest vor und hört danach wieder zu. Mit „Sortieren“ wird aus allem, was du gesagt hast, eine Liste mit Aufgaben, Terminen und Gedanken.")
                .font(.system(size: 15, design: .rounded)).foregroundStyle(p.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !NAI.ready {
                Text("Lade zuerst die KI unter Ich → KI auf dem iPhone.").font(.footnote.weight(.semibold)).foregroundStyle(p.accent2)
            }
        }
        .nCard()
    }

    private func bubble(_ text: String, user: Bool, live: Bool = false) -> some View {
        HStack {
            if user { Spacer(minLength: 40) }
            Text(text)
                .font(.system(size: 16, design: .rounded))
                .foregroundStyle(user ? p.heroInk.opacity(live ? 0.75 : 1) : p.ink)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(user ? AnyShapeStyle(p.heroTop.opacity(live ? 0.6 : 1)) : AnyShapeStyle(p.card),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    if !user { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.cardBorder) }
                }
                .textSelection(.enabled)
            if !user { Spacer(minLength: 40) }
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Menu {
                Toggle("Antworten vorlesen", isOn: $readAloud)
                Toggle("Danach weiter zuhören", isOn: $handsfree)
                Button("Stimme wählen", systemImage: "speaker.wave.2") { showVoices = true }
                if !messages.isEmpty {
                    Button("Gespräch leeren", systemImage: "trash", role: .destructive) { stopAll(); messages = []; problem = nil }
                }
            } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 18, weight: .semibold)).foregroundStyle(p.ink)
                    .frame(width: 52, height: 52).background(p.chip, in: Circle())
            }
            .accessibilityLabel("Einstellungen zum Gespräch")
            Button { mainAction() } label: {
                ZStack {
                    Circle().fill(mainColor).frame(width: 72, height: 72)
                        .shadow(color: mainColor.opacity(0.45), radius: phase == .listening && pulse ? 16 : 6)
                    if phase == .thinking { ProgressView().tint(.white) }
                    else { Image(systemName: mainSymbol).font(.system(size: 26, weight: .bold)).foregroundStyle(.white) }
                }
            }
            .buttonStyle(.plain)
            .disabled(!NAI.ready || phase == .thinking)
            .accessibilityLabel(mainLabel)
            .onChange(of: phase) { _, now in
                pulse = false
                if now == .listening && motion.any {
                    withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
                }
            }
            Button { stopAll(); onSort(userText) } label: {
                VStack(spacing: 2) {
                    Image(systemName: "sparkles").font(.system(size: 18, weight: .bold))
                    Text("Sortieren").font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .foregroundStyle(userText.isEmpty ? p.faint : p.accent2)
                .frame(width: 72, height: 52).background(p.chip, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(userText.isEmpty || phase == .thinking)
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) {
            Text(mainLabel).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(p.sub)
                .offset(y: -18).allowsHitTesting(false)
        }
        .padding(.top, 14)
    }

    private var mainColor: Color {
        switch phase {
        case .listening: return .red.opacity(0.85)
        case .speaking: return p.heroTop
        default: return p.accent2
        }
    }
    private var mainSymbol: String {
        switch phase {
        case .listening: return "checkmark"
        case .speaking: return "stop.fill"
        default: return "mic.fill"
        }
    }
    private var mainLabel: String {
        switch phase {
        case .idle: return messages.isEmpty ? "Tippen und erzählen" : "Weiter erzählen"
        case .listening: return "Hört zu, Pause beendet den Satz"
        case .thinking: return "Die KI überlegt"
        case .speaking: return "Liest vor, tippen zum Stoppen"
        }
    }

    private func mainAction() {
        NHaptic.tap()
        switch phase {
        case .idle: listen()
        case .listening: if speech.isRecording { speech.finish() }
        case .speaking: speaker.stop(); phase = .idle
        case .thinking: break
        }
    }

    private func listen() {
        guard NAI.ready else { return }
        problem = nil
        lastChange = Date(); listenStart = Date()
        phase = .listening
        Task { await speech.start() }
    }

    private func stopAll() {
        speaker.stop()
        if phase == .listening { phase = .idle; speech.stop() }
    }

    private func send(_ said: String) {
        messages.append(NTalkMsg(user: true, text: said))
        phase = .thinking
        let history = messages.suffix(12).map { (user: $0.user, text: $0.text) }
        Task {
            do {
                let reply = try await NLocalAI.shared.answer(instructions: Self.system, messages: history, maxTokens: 220)
                let text = reply.isEmpty ? "Ich bin da. Erzähl gern weiter." : reply
                messages.append(NTalkMsg(user: false, text: text))
                if readAloud {
                    phase = .speaking
                    speaker.speak(text) { afterReply() }
                } else {
                    afterReply()
                }
            } catch {
                problem = error.localizedDescription
                phase = .idle
            }
        }
    }

    private func afterReply() {
        guard phase == .speaking || phase == .thinking else { return }
        if handsfree {
            Task { try? await Task.sleep(for: .milliseconds(350)); if phase == .speaking || phase == .thinking { listen() } }
        } else {
            phase = .idle
        }
    }

    static var system: String {
        """
        Du bist ein ruhiger, warmherziger Gesprächspartner in der App KOMPASS. Ein Mensch mit ADHS leert gerade seinen Kopf, indem er laut denkt. \(NAI.todayLine)
        Deine Antwort wird vorgelesen. Schreibe deshalb 1 bis 3 kurze Sätze in natürlicher, gesprochener Sprache. Keine Listen, keine Sternchen, keine Emojis, keine Überschriften.
        Hör zu, gib kurz wieder, was du verstanden hast, und stelle höchstens eine Frage, die hilft, noch mehr rauszulassen oder etwas zu ordnen, zum Beispiel: Gibt es dafür eine Frist? Was davon drückt am meisten?
        Gib keine Diagnosen und keine langen Ratschläge. Bewerte nicht. Wenn der Mensch sagt, dass alles raus ist, sag ihm freundlich, dass er jetzt auf Sortieren tippen kann.
        Wenn jemand davon spricht, sich etwas anzutun, nimm es ernst und nenne die TelefonSeelsorge unter 0800 111 0 111, kostenlos und rund um die Uhr, und im Notfall die 112.
        Antworte immer auf Deutsch und sprich den Menschen mit du an.
        """
    }
}
