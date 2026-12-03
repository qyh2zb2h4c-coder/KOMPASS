import SwiftUI

// 2.8: Haushalt-Tipps. Gepruefte Anleitungen plus Nachfragen an die KI auf dem iPhone,
// abgestimmt auf dein Haushaltsprofil (reizarm, Kind, Haustiere).

enum NHouseProfile {
    static let gentleKey = "kompass.n.haushalt.reizarm.v1"
    static let childKey = "kompass.n.haushalt.kind.v1"
    static let petsKey = "kompass.n.haushalt.tiere.v1"
    static let noteKey = "kompass.n.haushalt.notiz.v1"

    private static func flag(_ key: String, _ fallback: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) == nil ? fallback : UserDefaults.standard.bool(forKey: key)
    }
    static var gentle: Bool { flag(gentleKey, true) }
    static var child: Bool { flag(childKey, true) }
    static var pets: Bool { flag(petsKey, false) }
    static var note: String { UserDefaults.standard.string(forKey: noteKey) ?? "" }

    static var promptLines: String {
        var lines: [String] = []
        if gentle { lines.append("Der Mensch reagiert empfindlich auf reizende Dämpfe. Bevorzuge geruchsarme, milde Mittel wie Zitronensäure statt Essig, Natron, Spülmittel, Gallseife und Mikrofasertücher. Keine Sprays, keine Duftstoffe, kein Chlor. Begründe kurz, warum das Mittel milder ist.") }
        if child { lines.append("Ein Kind lebt im Haushalt. Erwähne, wenn nötig, das Kind während der Anwendung fernzuhalten, gut zu lüften und Mittel kindersicher zu lagern. Empfiehl keine ätzenden Mittel wie Rohrreiniger oder Backofenspray.") }
        if pets { lines.append("Haustiere leben im Haushalt. Achte darauf, was für Tiere giftig sein kann, zum Beispiel ätherische Öle.") }
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { lines.append("Außerdem wichtig: \(n)") }
        return lines.isEmpty ? "Keine Besonderheiten." : lines.joined(separator: "\n")
    }
}

@MainActor
enum NHouseAI {
    static func system(_ tip: NHouseTip?) -> String {
        var s = """
        Du bist ein erfahrener, vorsichtiger Haushaltsratgeber in der App KOMPASS für einen Menschen mit ADHS.
        Antworte praktisch und kurz: zuerst in einer Zeile, was man braucht, dann höchstens 6 nummerierte Schritte. Ohne lange Einleitung.
        Feste Sicherheitsregeln, immer einhalten:
        - Empfiehl niemals, Reinigungsmittel zu mischen. Chlorhaltige Mittel nie mit Säuren wie Essig, Zitronensäure, Entkalker oder WC-Reiniger und nie mit Ammoniak zusammenbringen.
        - Warne vor Säure auf Naturstein wie Marmor.
        - Die Anleitung des Herstellers geht vor. Elektrogeräte vor dem Reinigen ausstecken.
        - Erfinde keine Produktnamen und keine Zahlen. Wenn du etwas nicht sicher weißt, sag das offen.
        - Bei Schimmel auf großen Flächen, Gas, Strom oder Wasserschäden: an Vermieter oder Fachleute verweisen.
        Haushalt:
        \(NHouseProfile.promptLines)
        """
        if let tip { s += "\nEs geht um diese geprüfte Anleitung aus der App, auf die sich Nachfragen beziehen:\n\(tip.asContext)" }
        s += "\nAntworte immer auf Deutsch und sprich den Menschen mit du an."
        return s
    }

    /// Nummerierte oder mit Strich beginnende Zeilen einer Antwort als Schritte.
    static func steps(in text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).compactMap { raw -> String? in
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard let first = line.first else { return nil }
            if first.isNumber {
                guard let dot = line.firstIndex(where: { $0 == "." || $0 == ")" }), line.distance(from: line.startIndex, to: dot) <= 2 else { return nil }
                line = String(line[line.index(after: dot)...])
            } else if "-•*".contains(first) {
                line = String(line.dropFirst())
            } else { return nil }
            line = line.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespaces)
            return line.count > 2 ? String(line.prefix(140)) : nil
        }
    }

    /// Erkennt, ob eine Antwort ueberhaupt starke Mittel erwaehnt. Dann zeigen wir einen festen Warnhinweis.
    static func mentionsStrong(_ text: String) -> Bool {
        let t = text.lowercased()
        return ["chlor", "bleich", "ammoniak", "salmiak", "natronlauge", "abflussreiniger", "rohrreiniger"].contains { t.contains($0) }
    }

    static func makeTask(_ title: String, steps: [String], state: AppState) {
        var task = TaskItem(title: title)
        task.created = Date()
        task.steps = steps.map { CoachStep(text: $0) }
        state.tasks.append(task)
        NHaptic.success(); NSound.shared.play(.save)
    }
}

// MARK: - Uebersicht

struct NHouseTipsView: View {
    @Environment(\.nPalette) private var p
    @State private var query = ""
    @State private var showSafety = false
    @State private var showProfile = false

    private var filtered: [NHouseTip] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? NHouseContent.tips : NHouseContent.tips.filter { $0.searchText.contains(q) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(p.sub)
                    TextField("Was willst du sauber machen?", text: $query)
                        .font(.system(size: 16, design: .rounded))
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(p.faint) }
                    }
                }
                .nCard(padding: 14)

                NavigationLink { NHouseAskView(tip: nil, initial: query).nSkin() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles").font(.system(size: 22, weight: .semibold)).foregroundStyle(p.heroInk)
                            .frame(width: 46, height: 46).background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Frag die KI").font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(p.heroInk)
                            Text(query.isEmpty ? "Alles, was hier nicht steht. Auch per Sprache." : "„\(query)“ fragen")
                                .font(.system(size: 13, design: .rounded)).foregroundStyle(p.heroSub).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(p.heroSub)
                    }
                    .padding(16)
                    .background(LinearGradient(colors: [p.heroTop, p.heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(.plain)

                profileLine
                safetyCard

                if filtered.isEmpty {
                    Text("Dazu gibt es noch keine Anleitung. Frag einfach die KI.").font(.system(size: 15, design: .rounded)).foregroundStyle(p.sub)
                        .nCard()
                }
                ForEach(NHouseTip.Area.allCases, id: \.self) { area in
                    let items = filtered.filter { $0.area == area }
                    if !items.isEmpty {
                        NSectionLabel(text: area.rawValue)
                        VStack(spacing: 0) {
                            ForEach(items) { tip in
                                NavigationLink { NHouseTipView(tip: tip).nSkin() } label: { row(tip) }
                                    .buttonStyle(.plain)
                                if tip.id != items.last?.id { Divider().overlay(p.line).padding(.leading, 50) }
                            }
                        }
                        .nCard(padding: 6)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Haushalt-Tipps")
        .sheet(isPresented: $showProfile) { NHouseProfileView().nSkin() }
    }

    private var profileLine: some View {
        Button { showProfile = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "house.and.flag").foregroundStyle(p.accent2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dein Haushalt").font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(p.ink)
                    Text(profileSummary).font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub).lineLimit(1)
                }
                Spacer()
                Text("Ändern").font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(p.accent2)
            }
            .nCard(padding: 14)
        }
        .buttonStyle(.plain)
    }

    private var profileSummary: String {
        var parts: [String] = []
        if NHouseProfile.gentle { parts.append("möglichst reizarm") }
        if NHouseProfile.child { parts.append("Kind im Haushalt") }
        if NHouseProfile.pets { parts.append("Haustiere") }
        return parts.isEmpty ? "Keine Besonderheiten" : parts.joined(separator: ", ")
    }

    private var safetyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.easeOut(duration: 0.2)) { showSafety.toggle() } } label: {
                HStack {
                    Image(systemName: "exclamationmark.shield.fill").foregroundStyle(p.warm)
                    Text("Sicherheit zuerst").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                    Spacer()
                    Image(systemName: showSafety ? "chevron.up" : "chevron.down").font(.caption.weight(.bold)).foregroundStyle(p.faint)
                }
            }
            .buttonStyle(.plain)
            if showSafety {
                ForEach(NHouseContent.safety, id: \.self) { line in
                    HStack(alignment: .top, spacing: 8) {
                        Circle().fill(p.warm).frame(width: 6, height: 6).padding(.top, 7)
                        Text(line).font(.system(size: 14, design: .rounded)).foregroundStyle(p.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .nCard(padding: 14)
    }

    private func row(_ tip: NHouseTip) -> some View {
        HStack(spacing: 12) {
            Image(systemName: tip.symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(p.accent2)
                .frame(width: 34, height: 34).background(p.chip, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(tip.title).font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(p.ink)
                Text("\(tip.steps.count) Schritte, etwa \(tip.minutes) Min. aktiv").font(.system(size: 12, design: .rounded)).foregroundStyle(p.sub)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(p.faint)
        }
        .padding(.horizontal, 8).padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

// MARK: - Eine Anleitung

struct NHouseTipView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    @StateObject private var speaker = NSpeaker()
    let tip: NHouseTip
    @State private var added = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: tip.symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(p.accent2)
                        .frame(width: 52, height: 52).background(p.chip, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tip.title).font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundStyle(p.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(tip.area.rawValue), etwa \(tip.minutes) Min. aktiv").font(.system(size: 14, design: .rounded)).foregroundStyle(p.sub)
                    }
                }
                if NHouseProfile.gentle, let gentle = tip.gentle {
                    note("Für dich: reizarm", gentle, "leaf.fill", p.good)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Du brauchst").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                    ForEach(tip.need, id: \.self) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(p.accent2).padding(.top, 4)
                            Text(item).font(.system(size: 16, design: .rounded)).foregroundStyle(p.ink).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .nCard()
                VStack(alignment: .leading, spacing: 12) {
                    Text("So geht's").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                    ForEach(Array(tip.steps.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(i + 1)").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(p.accentInk)
                                .frame(width: 26, height: 26).background(p.accent2, in: Circle())
                            Text(step).font(.system(size: 16, design: .rounded)).foregroundStyle(p.ink).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .nCard()
                if let caution = tip.caution { note("Achtung", caution, "exclamationmark.triangle.fill", p.warm) }
                if let extra = tip.tip { note("Gut zu wissen", extra, "lightbulb.fill", p.accent) }

                Button {
                    NHouseAI.makeTask(tip.title, steps: tip.steps, state: state)
                    withAnimation { added = true }
                } label: { Label(added ? "Als Aufgabe angelegt" : "Als Aufgabe übernehmen", systemImage: added ? "checkmark" : "plus") }
                    .buttonStyle(NPrimaryButtonStyle(height: 54))
                    .disabled(added)
                HStack(spacing: 10) {
                    Button {
                        if speaker.speaking { speaker.stop() }
                        else { speaker.speak("\(tip.title). Du brauchst: \(tip.need.joined(separator: ", ")). " + tip.steps.enumerated().map { "Schritt \($0.offset + 1): \($0.element)" }.joined(separator: " ")) }
                    } label: { Label(speaker.speaking ? "Stopp" : "Vorlesen", systemImage: speaker.speaking ? "stop.fill" : "speaker.wave.2") }
                        .buttonStyle(NQuietButtonStyle())
                    NavigationLink { NHouseAskView(tip: tip).nSkin() } label: {
                        Label("Nachfragen", systemImage: "bubble.left.and.text.bubble.right")
                            .font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(p.ink)
                            .frame(maxWidth: .infinity).frame(height: 48)
                            .background(p.chip, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(tip.area.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { speaker.stop() }
    }

    private func note(_ title: String, _ text: String, _ symbol: String, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(color).font(.system(size: 18))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                Text(text).font(.system(size: 15, design: .rounded)).foregroundStyle(p.ink).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(color.opacity(0.35)))
    }
}

// MARK: - Nachfragen an die KI

struct NHouseAskView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    let tip: NHouseTip?
    var initial = ""

    /// Das Gespraech bleibt erhalten, solange die App laeuft.
    private static var memory: [String: [NTalkMsg]] = [:]
    private var memoryKey: String { tip?.id ?? "_frei" }

    @StateObject private var speech = K1SpeechCapture()
    @StateObject private var speaker = NSpeaker()
    @AppStorage("kompass.n.haushaltVorlesen.v1") private var autoRead = false
    @State private var messages: [NTalkMsg] = []
    @State private var input = ""
    @State private var thinking = false
    @State private var problem: String?
    @State private var addedFor: Set<UUID> = []
    @State private var speakingID: UUID?
    @FocusState private var focus: Bool

    private var suggestions: [String] {
        if let tip {
            var s = ["Geht das auch ohne \(tip.need.first?.components(separatedBy: " ").first ?? "das")?", "Was, wenn ich das nicht da habe?", "Wie oft sollte ich das machen?"]
            if NHouseProfile.gentle { s.insert("Was ist am wenigsten reizend für die Atemwege?", at: 0) }
            return s
        }
        return ["Wie reinige ich den Wasserkocher ohne Essig?", "Was hilft gegen Kalk an der Duschwand?", "Wie bekomme ich Rotwein aus dem Teppich?", "Wie oft sollte ich die Bettwäsche wechseln?"]
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if messages.isEmpty { emptyState }
                        ForEach(messages) { msg in
                            if msg.user { userBubble(msg.text) } else { aiBubble(msg) }
                        }
                        if thinking {
                            HStack(spacing: 8) { ProgressView(); Text("Die KI überlegt …").foregroundStyle(p.sub) }
                                .font(.system(size: 15, design: .rounded))
                        }
                        if let problem { Text(problem).font(.footnote).foregroundStyle(p.sub) }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.count) { _, _ in withAnimation { proxy.scrollTo("end") } }
                .onChange(of: thinking) { _, _ in withAnimation { proxy.scrollTo("end") } }
            }
            inputBar
        }
        .background(p.bg.ignoresSafeArea())
        .navigationTitle(tip.map { "Frage zu: \($0.title)" } ?? "Frag die KI")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Toggle("Antworten vorlesen", isOn: $autoRead)
                    if !messages.isEmpty {
                        Button("Gespräch leeren", systemImage: "trash", role: .destructive) { messages = []; Self.memory[memoryKey] = nil }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .onAppear {
            messages = Self.memory[memoryKey] ?? []
            if messages.isEmpty && !initial.trimmingCharacters(in: .whitespaces).isEmpty { input = initial }
        }
        .onChange(of: messages) { _, now in Self.memory[memoryKey] = now }
        .onChange(of: speech.isRecording || speech.isFinishing) { _, active in
            guard !active else { return }
            let t = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { input = input.isEmpty ? t : input + " " + t }
            speech.reset()
        }
        .onDisappear { speech.stop(); speaker.stop() }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tip == nil ? "Frag alles rund um Putzen, Waschen und Pflegen. Die KI kennt dein Haushaltsprofil." : "Frag nach, wenn etwas nicht passt oder fehlt. Die KI kennt diese Anleitung und dein Haushaltsprofil.")
                .font(.system(size: 15, design: .rounded)).foregroundStyle(p.sub)
                .fixedSize(horizontal: false, vertical: true)
            if !NAI.ready {
                Text("Lade zuerst die KI unter Ich → KI auf dem iPhone.").font(.footnote.weight(.semibold)).foregroundStyle(p.accent2)
            }
            ForEach(suggestions, id: \.self) { s in
                Button { input = s; send() } label: {
                    HStack {
                        Text(s).font(.system(size: 15, weight: .medium, design: .rounded)).foregroundStyle(p.ink).multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "arrow.up.circle.fill").foregroundStyle(p.accent2)
                    }
                    .nCard(padding: 12)
                }
                .buttonStyle(.plain)
                .disabled(!NAI.ready || thinking)
            }
        }
    }

    private func userBubble(_ text: String) -> some View {
        HStack {
            Spacer(minLength: 40)
            Text(text).font(.system(size: 16, design: .rounded)).foregroundStyle(p.heroInk)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(p.heroTop, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func aiBubble(_ msg: NTalkMsg) -> some View {
        let steps = NHouseAI.steps(in: msg.text)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").font(.system(size: 11, weight: .bold))
                Text("KI-Antwort, bitte mit gesundem Menschenverstand prüfen").font(.system(size: 11, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(p.faint)
            Text(rich(msg.text)).font(.system(size: 16, design: .rounded)).foregroundStyle(p.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if NHouseAI.mentionsStrong(msg.text) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.warm)
                    Text("Starke Reiniger nie mit anderen Mitteln mischen, vor allem nicht mit Essig oder Säure. Lüften und Kinder fernhalten.")
                        .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(p.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(p.warm.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            HStack(spacing: 8) {
                Button {
                    if speakingID == msg.id { speaker.stop(); speakingID = nil }
                    else { speakingID = msg.id; speaker.speak(msg.text) { speakingID = nil } }
                } label: {
                    Label(speakingID == msg.id ? "Stopp" : "Vorlesen", systemImage: speakingID == msg.id ? "stop.fill" : "speaker.wave.2")
                }
                if steps.count >= 2 {
                    Button {
                        NHouseAI.makeTask(taskTitle(for: msg), steps: steps, state: state)
                        addedFor.insert(msg.id)
                    } label: {
                        Label(addedFor.contains(msg.id) ? "Aufgabe angelegt" : "Als Aufgabe", systemImage: addedFor.contains(msg.id) ? "checkmark" : "plus")
                    }
                    .disabled(addedFor.contains(msg.id))
                }
            }
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .buttonStyle(.bordered)
            .tint(p.accent2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.cardBorder))
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            Button {
                if speech.isRecording { speech.finish() } else if !speech.isFinishing { focus = false; Task { await speech.start() } }
                NHaptic.tap()
            } label: {
                Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill").font(.system(size: 17, weight: .bold))
                    .foregroundStyle(speech.isRecording ? Color.white : p.ink)
                    .frame(width: 46, height: 46)
                    .background(speech.isRecording ? Color.red.opacity(0.85) : p.chip, in: Circle())
            }
            .accessibilityLabel(speech.isRecording ? "Aufnahme beenden" : "Frage einsprechen")
            TextField(speech.isRecording ? (speech.transcript.isEmpty ? "Ich höre zu …" : speech.transcript) : "Deine Frage …", text: $input, axis: .vertical)
                .lineLimit(1...4)
                .focused($focus)
                .font(.system(size: 16, design: .rounded))
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(p.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(p.cardBorder))
            Button { send() } label: {
                Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)).foregroundStyle(p.accentInk)
                    .frame(width: 46, height: 46).background(p.accent2, in: Circle())
            }
            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || thinking || !NAI.ready)
            .opacity(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
            .accessibilityLabel("Senden")
        }
        .padding(.horizontal, 12).padding(.top, 8)
        .padding(.bottom, focus ? 8 : 84)
        .background(p.bg.opacity(0.96).ignoresSafeArea(edges: .bottom))
    }

    private func rich(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }

    private func taskTitle(for msg: NTalkMsg) -> String {
        if let tip { return tip.title }
        guard let i = messages.firstIndex(of: msg), i > 0 else { return "Haushalt" }
        let q = messages[..<i].last(where: \.user)?.text ?? "Haushalt"
        return String(q.trimmingCharacters(in: CharacterSet(charactersIn: "?!. ")).prefix(60))
    }

    private func send() {
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, NAI.ready, !thinking else { return }
        input = ""; focus = false; problem = nil
        if speech.isRecording { speech.stop() }
        messages.append(NTalkMsg(user: true, text: q))
        thinking = true
        let history = messages.suffix(10).map { (user: $0.user, text: $0.text) }
        let system = NHouseAI.system(tip)
        Task {
            do {
                let reply = try await NLocalAI.shared.answer(instructions: system, messages: history, maxTokens: 450)
                let msg = NTalkMsg(user: false, text: reply.isEmpty ? "Dazu fällt mir gerade nichts Sicheres ein. Frag gern anders." : reply)
                messages.append(msg)
                thinking = false
                if autoRead { speakingID = msg.id; speaker.speak(msg.text) { speakingID = nil } }
            } catch {
                thinking = false
                problem = error.localizedDescription
            }
        }
    }
}

// MARK: - Haushaltsprofil

struct NHouseProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @AppStorage(NHouseProfile.gentleKey) private var gentle = true
    @AppStorage(NHouseProfile.childKey) private var child = true
    @AppStorage(NHouseProfile.petsKey) private var pets = false
    @AppStorage(NHouseProfile.noteKey) private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Möglichst reizarm für die Atemwege", isOn: $gentle)
                    Toggle("Kind im Haushalt", isOn: $child)
                    Toggle("Haustiere", isOn: $pets)
                } footer: {
                    Text("Die KI berücksichtigt das bei jeder Antwort, ohne dass du es wiederholen musst. Bei „reizarm“ zeigen die Anleitungen außerdem die sanfte Variante.")
                }
                Section("Sonst noch wichtig") {
                    TextField("Zum Beispiel: Allergie gegen Duftstoffe, Marmor im Bad", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .navigationTitle("Dein Haushalt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
