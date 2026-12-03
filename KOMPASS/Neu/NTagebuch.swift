import SwiftUI
import PencilKit
import LocalAuthentication
import UserNotifications

// 2.6: Tagebuch. Eintraege landen wie bisher in state.journal (damit sie in der A2-Sicherung sind,
// fuer den Arzt markiert und mit der KI besprochen werden koennen). Zusatzinfos wie Art des Eintrags
// und Handschrift liegen daneben. Handschrift wird als Datei gespeichert und mitgesichert.

// MARK: - Zusatzinfos zu Eintraegen

enum NJournalMeta {
    enum Kind: String { case quick, diary, exercise, question }
    private static let key = "kompass.n.journalMeta.v1"   // [id: [String: String]]

    private static var all: [String: [String: String]] {
        get { (UserDefaults.standard.dictionary(forKey: key) as? [String: [String: String]]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
    static func set(_ id: UUID, kind: Kind, ref: String = "", handwriting: Bool = false) {
        var a = all
        a[id.uuidString] = ["kind": kind.rawValue, "ref": ref, "hand": handwriting ? "1" : "0"]
        all = a
    }
    static func kind(_ id: UUID) -> Kind { Kind(rawValue: all[id.uuidString]?["kind"] ?? "") ?? .quick }
    static func ref(_ id: UUID) -> String { all[id.uuidString]?["ref"] ?? "" }
    static func hasHandwriting(_ id: UUID) -> Bool { all[id.uuidString]?["hand"] == "1" }
    static func remove(_ id: UUID) {
        var a = all; a[id.uuidString] = nil; all = a
        NHandwriting.delete(id)
    }
    static func label(_ id: UUID) -> String? {
        switch kind(id) {
        case .quick: return nil
        case .diary: return hasHandwriting(id) ? "Tagebuch · Handschrift" : "Tagebuch"
        case .exercise: return "Übung"
        case .question: return "Frage"
        }
    }
}

// MARK: - Handschrift

enum NHandwriting {
    static var folder: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("Tagebuch", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static func url(_ id: UUID) -> URL? { folder?.appendingPathComponent("\(id.uuidString).drawing") }
    static func save(_ drawing: PKDrawing, id: UUID) { if let u = url(id) { try? drawing.dataRepresentation().write(to: u, options: .atomic) } }
    static func load(_ id: UUID) -> PKDrawing? {
        guard let u = url(id), let data = try? Data(contentsOf: u) else { return nil }
        return try? PKDrawing(data: data)
    }
    static func delete(_ id: UUID) { if let u = url(id) { try? FileManager.default.removeItem(at: u) } }
    static func image(_ id: UUID, width: CGFloat) -> UIImage? {
        guard let d = load(id), !d.bounds.isEmpty else { return nil }
        let rect = CGRect(x: 0, y: 0, width: max(d.bounds.maxX + 20, 300), height: d.bounds.maxY + 20)
        return d.image(from: rect, scale: max(1, width / rect.width) * UIScreen.main.scale / 2)
    }
}

/// Liniertes Papier mit PencilKit. Mit dem Finger schreiben (auf dem iPhone gibt es keinen Apple Pencil).
/// 2.8: Die Zeichenflaeche hat jetzt die richtige Breite (vorher 0, daher kein Strich sichtbar).
/// Gescrollt wird mit zwei Fingern, das Blatt laesst sich beim Schreiben nicht wegwischen.
struct NHandCanvas: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    var tool: PKTool
    let dark: Bool

    /// Nur fuer den Test im Simulator: alter Aufbau ohne die Korrekturen aus 2.8.
    static var testMode: String {
        #if targetEnvironment(simulator)
        return UserDefaults.standard.string(forKey: "NHandMode") ?? "neu"
        #else
        return "neu"
        #endif
    }
    static var legacy: Bool { testMode == "alt" }

    final class InkCanvas: PKCanvasView {
        var fitWidth = true
        override func layoutSubviews() {
            super.layoutSubviews()
            // PencilKit zeichnet nur innerhalb der Inhaltsflaeche. Frueher war sie 0 Punkte breit,
            // deshalb blieb jeder Strich unsichtbar. Jetzt: so breit wie das Blatt, lang genug zum Scrollen.
            guard fitWidth, bounds.width > 0 else { return }
            let inkBottom = drawing.bounds.isNull ? 0 : drawing.bounds.maxY
            let height = max(contentSize.height, bounds.height * 3, inkBottom + bounds.height)
            if abs(contentSize.width - bounds.width) > 0.5 || contentSize.height < height {
                contentSize = CGSize(width: bounds.width, height: height)
            }
        }
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let legacy = Self.legacy
        let v = InkCanvas()
        v.fitWidth = Self.testMode == "neu"
        v.drawingPolicy = .anyInput
        v.backgroundColor = .clear
        v.isOpaque = false
        v.drawing = drawing
        v.tool = tool
        v.delegate = context.coordinator
        v.alwaysBounceVertical = true
        if Self.testMode == "neu" {
            v.panGestureRecognizer.minimumNumberOfTouches = 2
        } else if legacy {
            v.contentSize = CGSize(width: 0, height: 3000)
        }
        v.overrideUserInterfaceStyle = dark ? .dark : .light
        v.accessibilityIdentifier = "handCanvas"
        context.coordinator.lastTool = toolKey
        return v
    }

    private var toolKey: String {
        if let ink = tool as? PKInkingTool { return "ink-\(ink.color.description)-\(ink.width)" }
        return "eraser"
    }

    func updateUIView(_ v: PKCanvasView, context: Context) {
        if Self.legacy {
            v.tool = tool
        } else if context.coordinator.lastTool != toolKey {
            // Nur bei echtem Wechsel setzen, sonst wuerde ein laufender Strich abgebrochen.
            v.tool = tool
            context.coordinator.lastTool = toolKey
        }
        if v.drawing != drawing { v.drawing = drawing }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, PKCanvasViewDelegate {
        let parent: NHandCanvas
        var lastTool = ""
        init(_ p: NHandCanvas) { parent = p }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { parent.drawing = canvasView.drawing }
    }
}

struct NPaperLines: View {
    @Environment(\.nPalette) private var p
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 44
            while y < size.height {
                ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }, with: .color(p.line), lineWidth: 1)
                y += 36
            }
            ctx.stroke(Path { $0.move(to: CGPoint(x: 34, y: 0)); $0.addLine(to: CGPoint(x: 34, y: size.height)) }, with: .color(p.accent.opacity(0.35)), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Editor

/// Ganze Seite zum Schreiben. Getippt oder von Hand.
struct NDiaryEditor: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion

    var prompt: String? = nil
    var kind: NJournalMeta.Kind = .diary
    var ref: String = ""
    var startHandwriting = false

    @State private var title = ""
    @State private var text = ""
    @State private var mood: Int?
    @State private var promptShift = 0
    @State private var showPrompt = true
    @State private var hand = false
    @State private var drawing = PKDrawing()
    @State private var penColor = 0
    @State private var eraser = false
    @State private var confirmClose = false
    @State private var aiQuestion: String?
    @State private var asking = false
    @FocusState private var focus: Bool

    private var currentPrompt: String { aiQuestion ?? prompt ?? NSWContent.diaryPrompt(shift: promptShift) }
    private var hasContent: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !drawing.strokes.isEmpty || !title.isEmpty }
    private var inks: [UIColor] { p.dark ? [.white, UIColor(red: 0.55, green: 0.72, blue: 1, alpha: 1), UIColor(red: 1, green: 0.63, blue: 0.3, alpha: 1)]
                                         : [UIColor(red: 0.04, green: 0.08, blue: 0.25, alpha: 1), UIColor(red: 0.1, green: 0.3, blue: 0.85, alpha: 1), UIColor(red: 0.85, green: 0.35, blue: 0.05, alpha: 1)] }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                if hand { handPage } else { textPage }
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE"))))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { if hasContent { confirmClose = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }.fontWeight(.bold).disabled(!hasContent)
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fertig") { focus = false } }
            }
            .confirmationDialog("Eintrag verwerfen?", isPresented: $confirmClose, titleVisibility: .visible) {
                Button("Speichern") { save() }
                Button("Verwerfen", role: .destructive) { dismiss() }
                Button("Weiter schreiben", role: .cancel) {}
            }
        }
        .onAppear {
            hand = startHandwriting
            if !hand { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { focus = true } }
        }
        .interactiveDismissDisabled(hasContent || (hand && !NHandCanvas.legacy))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showPrompt {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: kind == .question ? "questionmark.bubble.fill" : "sparkles")
                        .foregroundStyle(p.accent2)
                    Text(currentPrompt).font(.system(size: 16, weight: .semibold, design: .serif)).italic()
                        .foregroundStyle(p.ink).fixedSize(horizontal: false, vertical: true)
                        .id(currentPrompt)
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                    Spacer(minLength: 4)
                    if prompt == nil {
                        Button { withAnimation(motion.any ? .spring(response: 0.35) : nil) { promptShift += 1 }; NHaptic.tap() } label: {
                            Image(systemName: "shuffle").font(.system(size: 14, weight: .bold)).foregroundStyle(p.sub)
                                .frame(width: 32, height: 32).background(p.chip, in: Circle())
                        }
                        .accessibilityLabel("Anderer Impuls")
                    }
                    Button { withAnimation { showPrompt = false } } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(p.sub)
                            .frame(width: 32, height: 32).background(p.chip, in: Circle())
                    }
                    .accessibilityLabel("Impuls ausblenden")
                }
                .padding(14)
                .background(p.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { n in
                    Button { mood = mood == n ? nil : n; NHaptic.tap() } label: {
                        Text(NJournalView.faces[n - 1]).font(.system(size: 22))
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(mood == n ? p.selected.opacity(0.25) : p.chip, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Stimmung \(n) von 5")
                }
                Picker("", selection: $hand) {
                    Image(systemName: "keyboard").tag(false)
                    Image(systemName: "pencil.and.scribble").tag(true)
                }
                .pickerStyle(.segmented).frame(width: 96)
                .accessibilityLabel(hand ? "Handschrift" : "Tippen")
            }
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 8)
    }

    private var textPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("Überschrift (optional)", text: $title)
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundStyle(p.ink)
                .padding(.horizontal, 20).padding(.top, 6)
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Schreib einfach los. Niemand liest mit.")
                        .font(.system(size: 18, design: .serif)).foregroundStyle(p.faint)
                        .padding(.horizontal, 21).padding(.top, 16)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .focused($focus)
                    .font(.system(size: 18, design: .serif))
                    .lineSpacing(6)
                    .foregroundStyle(p.ink)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 16).padding(.top, 8)
            }
            HStack {
                Text("\(text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count) Wörter")
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(p.faint)
                Spacer()
                if NAI.ready && text.count > 40 {
                    // 2.7: Wenn du haengst, stellt die KI eine passende naechste Frage
                    Button { askFollowUp() } label: {
                        Label(asking ? "Überlegt …" : "Frag mich weiter", systemImage: "sparkles")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(p.chip, in: Capsule()).foregroundStyle(p.accent2)
                    }
                    .disabled(asking)
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 8)
        }
    }

    private var handPage: some View {
        VStack(spacing: 0) {
            ZStack {
                NPaperLines()
                NHandCanvas(drawing: $drawing, tool: eraser ? PKEraserTool(.vector) : PKInkingTool(.pen, color: inks[penColor], width: 3), dark: p.dark)
            }
            .background(p.card)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 12)
            #if targetEnvironment(simulator)
            Text("Striche: \(drawing.strokes.count)").font(.caption2).foregroundStyle(p.faint)
                .accessibilityIdentifier("strokeCount")
            #endif
            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { i in
                    Button { penColor = i; eraser = false; NHaptic.tap() } label: {
                        Circle().fill(Color(uiColor: inks[i])).frame(width: 28, height: 28)
                            .overlay(Circle().strokeBorder(p.accent2, lineWidth: !eraser && penColor == i ? 3 : 0).padding(-4))
                    }
                    .accessibilityLabel(["Schwarz", "Blau", "Orange"][i])
                }
                Button { eraser = true; NHaptic.tap() } label: {
                    Image(systemName: "eraser.fill").font(.system(size: 18)).foregroundStyle(eraser ? p.accent2 : p.sub)
                        .frame(width: 40, height: 40).background(p.chip, in: Circle())
                }
                .accessibilityLabel("Radierer")
                Spacer()
                Button { if !drawing.strokes.isEmpty { drawing.strokes.removeLast() } } label: {
                    Image(systemName: "arrow.uturn.backward").font(.system(size: 16, weight: .bold)).foregroundStyle(p.sub)
                        .frame(width: 40, height: 40).background(p.chip, in: Circle())
                }
                .accessibilityLabel("Rückgängig")
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
        }
    }

    private func askFollowUp() {
        asking = true
        Task {
            if let q = try? await NJournalAI.followUp(text), !q.isEmpty {
                withAnimation(motion.any ? .spring(response: 0.4) : nil) { aiQuestion = q; showPrompt = true }
                NHaptic.tap()
            }
            asking = false
        }
    }

    private func save() {
        let entry = JournalEntry(mood: mood, title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                 body: composedBody())
        state.journal.insert(entry, at: 0)
        let handwritten = !drawing.strokes.isEmpty
        if handwritten { NHandwriting.save(drawing, id: entry.id) }
        NJournalMeta.set(entry.id, kind: kind, ref: ref, handwriting: handwritten)
        NHaptic.success(); NSound.shared.play(.save)
        dismiss()
    }

    private func composedBody() -> String {
        var parts: [String] = []
        if kind == .question || (prompt != nil && showPrompt) { parts.append("» " + currentPrompt) }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { parts.append(t) }
        if !drawing.strokes.isEmpty { parts.append("(Handschriftliche Seite)") }
        return parts.joined(separator: "\n\n")
    }
}

// MARK: - Uebung Schritt fuer Schritt

struct NExerciseRun: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    let exercise: NSWExercise
    @State private var page = 0          // 0 Einleitung, 1...n Schritte, n+1 Abschluss
    @State private var answers: [String] = []
    @State private var toJar = false
    @State private var mirror = ""
    @State private var mirroring = false
    @FocusState private var focus: Bool

    private var area: NSWArea { NSWContent.area(exercise.area) }
    private var last: Int { exercise.steps.count + 1 }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                progress
                Group {
                    if page == 0 { intro } else if page == last { closing } else { step(page - 1) }
                }
                .id(page)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                Spacer(minLength: 0)
                buttons
            }
            .padding(20)
            .background(
                LinearGradient(colors: [nColor(area.tint, p.dark ? 0.22 : 0.14), p.bg], startPoint: .top, endPoint: .center).ignoresSafeArea()
            )
            .background(p.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fertig") { focus = false } }
            }
        }
        .onAppear { answers = Array(repeating: "", count: exercise.steps.count) }
        .interactiveDismissDisabled(answers.contains { !$0.isEmpty })
    }

    private var progress: some View {
        HStack(spacing: 4) {
            ForEach(0...last, id: \.self) { i in
                Capsule().fill(i <= page ? nColor(area.tint) : p.chip).frame(height: 5)
            }
        }
        .animation(.easeInOut, value: page)
        .accessibilityLabel("Schritt \(page) von \(last)")
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(area.name, systemImage: area.symbol).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(nColor(area.tint))
            Text(exercise.title).font(.system(size: 32, weight: .heavy, design: .serif)).foregroundStyle(p.ink)
            Text("Etwa \(exercise.minutes) Minuten").font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(p.sub)
            Text(exercise.intro).font(.system(size: 18, design: .serif)).foregroundStyle(p.ink).lineSpacing(5)
            Text("Schreib so viel oder so wenig, wie du magst. Du kannst jeden Schritt auch überspringen.")
                .font(.system(size: 14, design: .rounded)).foregroundStyle(p.sub)
        }
    }

    private func step(_ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Schritt \(i + 1) von \(exercise.steps.count)").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(nColor(area.tint))
            Text(exercise.steps[i]).font(.system(size: 22, weight: .bold, design: .serif)).foregroundStyle(p.ink).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: Binding(get: { answers.indices.contains(i) ? answers[i] : "" }, set: { if answers.indices.contains(i) { answers[i] = $0 } }))
                .focused($focus)
                .font(.system(size: 17, design: .serif))
                .scrollContentBackground(.hidden)
                .padding(12)
                .frame(minHeight: 180)
                .background(p.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.cardBorder))
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { focus = true } }
    }

    private var closing: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "heart.circle.fill").font(.system(size: 54)).foregroundStyle(nColor(area.tint))
                .symbolEffect(.bounce, value: page)
            Text("Gut gemacht.").font(.system(size: 30, weight: .heavy, design: .serif)).foregroundStyle(p.ink)
            Text(exercise.closing).font(.system(size: 18, design: .serif)).foregroundStyle(p.ink).lineSpacing(5)
            if NAI.ready && answers.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                // 2.7: Die KI spiegelt, was sie Gutes in den Antworten sieht
                VStack(alignment: .leading, spacing: 8) {
                    Label("Was die KI in deinen Antworten sieht", systemImage: "sparkles").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(nColor(area.tint))
                    if mirroring { HStack(spacing: 8) { ProgressView(); Text("liest mit, nur auf dem iPhone …").font(.caption).foregroundStyle(p.sub) } }
                    else if !mirror.isEmpty { Text(mirror).font(.system(size: 16, design: .serif)).foregroundStyle(p.ink).lineSpacing(4) }
                }
                .padding(14)
                .background(nColor(area.tint, p.dark ? 0.16 : 0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .task {
                    guard mirror.isEmpty, !mirroring else { return }
                    mirroring = true
                    mirror = (try? await NJournalAI.mirror(exercise, answers: answers)) ?? ""
                    mirroring = false
                }
            }
            if exercise.id == "dreigute" || exercise.id == "erfolge" {
                Toggle("Antworten in „Was für mich spricht“ übernehmen", isOn: $toJar)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .tint(nColor(area.tint))
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            if page > 0 && page < last {
                Button("Zurück") { go(-1) }
                    .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(p.sub)
                    .frame(width: 90, height: 54).background(p.chip, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            Button(page == 0 ? "Los geht's" : (page == last ? "Speichern" : (page == last - 1 ? "Abschließen" : "Weiter"))) {
                if page == last { save() } else { go(1) }
            }
            .buttonStyle(NPrimaryButtonStyle(height: 54))
        }
    }

    private func go(_ d: Int) {
        focus = false
        withAnimation(motion.any ? .spring(response: 0.45, dampingFraction: 0.85) : nil) { page = max(0, min(last, page + d)) }
        NHaptic.tap()
    }

    private func save() {
        let pairs = zip(exercise.steps, answers).filter { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let body = pairs.map { "» \($0.0)\n\($0.1.trimmingCharacters(in: .whitespacesAndNewlines))" }.joined(separator: "\n\n")
        let full = mirror.isEmpty ? body : body + "\n\n✦ Was die KI darin sieht:\n" + mirror
        let entry = JournalEntry(title: exercise.title, body: full.isEmpty ? "Übung gemacht." : full)
        state.journal.insert(entry, at: 0)
        NJournalMeta.set(entry.id, kind: .exercise, ref: exercise.id)
        if toJar { for (_, a) in pairs { NWorthJar.add(a.trimmingCharacters(in: .whitespacesAndNewlines)) } }
        NSelfCareLog.markExercise(exercise.id)
        NHaptic.success(); NSound.shared.play(.calm)
        dismiss()
    }
}

// MARK: - Sammlung "Was fuer mich spricht", Favoriten, Verlauf

struct NJarItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var date = Date()
}

enum NWorthJar {
    static let key = "kompass.n.worthJar.v1"
    static var items: [NJarItem] {
        guard let d = UserDefaults.standard.data(forKey: key), let list = try? JSONDecoder().decode([NJarItem].self, from: d) else { return [] }
        return list
    }
    static func save(_ list: [NJarItem]) { if let d = try? JSONEncoder().encode(list) { UserDefaults.standard.set(d, forKey: key) } }
    static func add(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        save([NJarItem(text: t)] + items)
    }
    static func remove(_ id: UUID) { save(items.filter { $0.id != id }) }
}

enum NSelfCareLog {
    static let favKey = "kompass.n.swFavorites.v1"
    static let doneKey = "kompass.n.swExercisesDone.v1"
    static var favorites: [String] { UserDefaults.standard.stringArray(forKey: favKey) ?? [] }
    static func toggleFavorite(_ s: String) {
        var f = favorites
        if let i = f.firstIndex(of: s) { f.remove(at: i) } else { f.insert(s, at: 0) }
        UserDefaults.standard.set(f, forKey: favKey)
    }
    static func markExercise(_ id: String) {
        var d = (UserDefaults.standard.dictionary(forKey: doneKey) as? [String: Int]) ?? [:]
        d[id, default: 0] += 1
        UserDefaults.standard.set(d, forKey: doneKey)
    }
    static func timesDone(_ id: String) -> Int { ((UserDefaults.standard.dictionary(forKey: doneKey) as? [String: Int]) ?? [:])[id] ?? 0 }
}

// MARK: - Abend-Impuls und Schutz

enum NJournalSettings {
    static let eveningKey = "kompass.n.journalEvening.v1"
    static let eveningTimeKey = "kompass.n.journalEveningTime.v1"   // Minuten nach Mitternacht
    static let lockKey = "kompass.n.journalLock.v1"
    static let notificationID = "kompass.n.journalEvening"

    static func scheduleEvening() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        guard UserDefaults.standard.bool(forKey: eveningKey) else { return }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }
        let minutes = UserDefaults.standard.object(forKey: eveningTimeKey) as? Int ?? 21 * 60
        let content = UNMutableNotificationContent()
        content.title = "Drei Minuten für dich"
        content.body = "Eine Frage oder ein paar Zeilen im Journal. Ganz ohne Druck."
        content.sound = .default
        var parts = DateComponents(); parts.hour = minutes / 60; parts.minute = minutes % 60
        try? await center.add(UNNotificationRequest(identifier: notificationID, content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)))
    }

    static func unlock() async -> Bool {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        return (try? await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Dein Journal öffnen")) ?? false
    }
}
