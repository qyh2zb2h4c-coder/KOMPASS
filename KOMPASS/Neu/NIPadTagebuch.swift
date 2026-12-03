import SwiftUI
import PencilKit
import Vision
import UniformTypeIdentifiers

// 2.9: Tagebuch vom iPad. Auf dem iPad schreibst du auf einer Webseite mit dem Pencil
// (gleiche Fragen und Uebungen wie hier). Die Seite legt eine Datei in einen iCloud-Drive-Ordner.
// KOMPASS holt neue Dateien von dort, macht daraus eine Handschrift-Seite und erkennt den Text.
// Alles bleibt bei dir: iPad, iCloud Drive, iPhone.

struct NIPadFile: Decodable {
    struct Page: Decodable {
        struct Stroke: Decodable { let c: String; let w: Double; let pen: Bool?; let p: [[Double]] }
        let title: String?
        let strokes: [Stroke]
    }
    let format: String
    let version: Int
    let id: String
    let created: String
    let kind: String
    let prompt: String?
    let area: String?
    let exerciseID: String?
    let exerciseTitle: String?
    let mood: Int?
    let pageWidth: Double
    let pageHeight: Double
    let pages: [Page]
}

@MainActor
enum NIPadImport {
    static let pageURL = URL(string: "https://qyh2zb2h4c-coder.github.io/KOMPASS/tagebuch/")!
    static let folderKey = "kompass.n.ipadFolder.v1"
    static let doneKey = "kompass.n.ipadImported.v1"
    static let lastKey = "kompass.n.ipadLast.v1"
    private static let gap: Double = 40
    private static var running = false

    // MARK: Ordner

    static var folderName: String? { resolveFolder()?.lastPathComponent }

    static func setFolder(_ url: URL) -> Bool {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else { return false }
        UserDefaults.standard.set(data, forKey: folderKey)
        return true
    }

    static func clearFolder() { UserDefaults.standard.removeObject(forKey: folderKey) }

    private static func resolveFolder() -> URL? {
        #if targetEnvironment(simulator)
        if let test = UserDefaults.standard.string(forKey: "NIPadTestFolder") { return URL(fileURLWithPath: test, isDirectory: true) }
        #endif
        guard let data = UserDefaults.standard.data(forKey: folderKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: folderKey)
        }
        return url
    }

    private static var imported: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: doneKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: doneKey) }
    }

    static var lastInfo: String { UserDefaults.standard.string(forKey: lastKey) ?? "Noch nichts abgeholt." }

    // MARK: Abholen

    /// Holt neue Eintraege aus dem Ordner. Gibt die Anzahl zurueck.
    @discardableResult
    static func run(_ state: AppState) async -> Int {
        guard !running, let folder = resolveFolder() else { return 0 }
        running = true
        defer { running = false }
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }

        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
        var done = imported
        var count = 0
        var waiting = 0
        for name in names.sorted() {
            // Noch nicht vom iPad geladen? iCloud zeigt dann nur einen Platzhalter ".Name.icloud".
            if name.hasPrefix("."), name.hasSuffix(".icloud") {
                let real = String(name.dropFirst().dropLast(".icloud".count))
                if real.hasPrefix("KOMPASS-Tagebuch"), real.hasSuffix(".json") {
                    try? fm.startDownloadingUbiquitousItem(at: folder.appendingPathComponent(real))
                    waiting += 1
                }
                continue
            }
            guard name.hasPrefix("KOMPASS-Tagebuch"), name.lowercased().hasSuffix(".json") else { continue }
            let url = folder.appendingPathComponent(name)
            guard let data = read(url), let file = try? JSONDecoder().decode(NIPadFile.self, from: data),
                  file.format == "kompass-tagebuch" else { continue }
            if done.contains(file.id) { moveToDone(url, folder: folder); continue }
            await importFile(file, state: state)
            done.insert(file.id)
            imported = done
            moveToDone(url, folder: folder)
            count += 1
        }
        let stamp = Date().formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier: "de_DE")))
        if count > 0 {
            UserDefaults.standard.set("\(stamp): \(count) \(count == 1 ? "Eintrag" : "Einträge") übernommen.", forKey: lastKey)
        } else if waiting > 0 {
            UserDefaults.standard.set("\(stamp): \(waiting) \(waiting == 1 ? "Eintrag wird" : "Einträge werden") noch aus iCloud geladen.", forKey: lastKey)
        }
        return count
    }

    private static func read(_ url: URL) -> Data? {
        var result: Data?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { result = try? Data(contentsOf: $0) }
        return result ?? (try? Data(contentsOf: url))
    }

    /// Uebernommene Dateien wandern in den Unterordner "Übernommen", damit der Ordner aufgeraeumt bleibt.
    private static func moveToDone(_ url: URL, folder: URL) {
        let target = folder.appendingPathComponent("Übernommen", isDirectory: true)
        try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let dest = target.appendingPathComponent(url.lastPathComponent)
        if FileManager.default.fileExists(atPath: dest.path) { try? FileManager.default.removeItem(at: url); return }
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forMoving, writingItemAt: dest, options: .forReplacing, error: &error) { from, to in
            try? FileManager.default.moveItem(at: from, to: to)
        }
    }

    // MARK: Umwandeln

    static func importFile(_ file: NIPadFile, state: AppState) async {
        let pageDrawings = file.pages.map { drawing(for: $0, offsetY: 0) }
        var combined = PKDrawing()
        for (i, page) in file.pages.enumerated() {
            combined.append(drawing(for: page, offsetY: Double(i) * (file.pageHeight + gap)))
        }
        var texts: [String] = []
        for d in pageDrawings {
            texts.append(await recognize(d, width: file.pageWidth, height: file.pageHeight))
        }

        var parts: [String] = []
        switch file.kind {
        case "exercise":
            for (i, page) in file.pages.enumerated() {
                let answer = texts[i].trimmingCharacters(in: .whitespacesAndNewlines)
                if let t = page.title { parts.append("» \(t)\n\(answer.isEmpty ? "(handschriftlich)" : answer)") }
                else if !answer.isEmpty { parts.append(answer) }
            }
        default:
            if let prompt = file.prompt, !prompt.isEmpty { parts.append("» " + prompt) }
            let all = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
            if !all.isEmpty { parts.append(all) }
        }
        parts.append("(Handschrift vom iPad)")

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = iso.date(from: file.created) ?? ISO8601DateFormatter().date(from: file.created) ?? Date()
        let mood = file.mood.flatMap { (1...5).contains($0) ? $0 : nil }
        let entry = JournalEntry(id: UUID(uuidString: file.id) ?? UUID(), date: date, mood: mood,
                                 title: file.kind == "exercise" ? (file.exerciseTitle ?? "Übung") : "",
                                 body: parts.joined(separator: "\n\n"))
        guard !state.journal.contains(where: { $0.id == entry.id }) else { return }
        let index = state.journal.firstIndex { $0.date < entry.date } ?? state.journal.count
        state.journal.insert(entry, at: index)
        NHandwriting.save(combined, id: entry.id)
        let kind: NJournalMeta.Kind = file.kind == "exercise" ? .exercise : (file.kind == "question" ? .question : .diary)
        let ref = file.kind == "exercise" ? (file.exerciseID ?? "") : (file.kind == "question" ? (file.area ?? "") : "")
        NJournalMeta.set(entry.id, kind: kind, ref: ref, handwriting: true)
        if kind == .exercise, let id = file.exerciseID { NSelfCareLog.markExercise(id) }
    }

    static func drawing(for page: NIPadFile.Page, offsetY: Double) -> PKDrawing {
        var strokes: [PKStroke] = []
        for s in page.strokes where !s.p.isEmpty {
            let color = UIColor(hex: s.c)
            let ink = PKInk(.pen, color: color)
            let pen = s.pen ?? false
            var points: [PKStrokePoint] = []
            for (i, q) in s.p.enumerated() where q.count >= 2 {
                let pressure = q.count > 2 ? q[2] : 0.5
                let width = s.w * (pen ? (0.55 + 0.9 * pressure) : 1)
                points.append(PKStrokePoint(location: CGPoint(x: q[0], y: q[1] + offsetY), timeOffset: Double(i) * 0.008,
                                            size: CGSize(width: width, height: width), opacity: 1, force: pen ? pressure : 1,
                                            azimuth: 0, altitude: .pi / 2))
            }
            if points.count == 1, let only = points.first {
                // Ein Punkt allein waere unsichtbar: kurz verdoppeln.
                points.append(PKStrokePoint(location: CGPoint(x: only.location.x + 0.5, y: only.location.y), timeOffset: 0.008,
                                            size: only.size, opacity: 1, force: only.force, azimuth: 0, altitude: .pi / 2))
            }
            guard !points.isEmpty else { continue }
            strokes.append(PKStroke(ink: ink, path: PKStrokePath(controlPoints: points, creationDate: Date())))
        }
        return PKDrawing(strokes: strokes)
    }

    /// Texterkennung auf dem Geraet. Dunkle Schrift auf weissem Grund, Deutsch.
    static func recognize(_ drawing: PKDrawing, width: Double, height: Double) async -> String {
        guard !drawing.strokes.isEmpty else { return "" }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        var ink = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            ink = drawing.image(from: rect, scale: 2)
        }
        let format = UIGraphicsImageRendererFormat(); format.scale = 2
        let image = UIGraphicsImageRenderer(size: rect.size, format: format).image { ctx in
            UIColor.white.setFill(); ctx.fill(rect)
            ink.draw(in: rect)
        }
        guard let cg = image.cgImage else { return "" }
        return await Task.detached(priority: .userInitiated) { () -> String in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["de-DE"]
            request.usesLanguageCorrection = true
            try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
            let lines = (request.results ?? [])
                .sorted { a, b in
                    abs(a.boundingBox.midY - b.boundingBox.midY) > 0.012 ? a.boundingBox.midY > b.boundingBox.midY : a.boundingBox.minX < b.boundingBox.minX
                }
                .compactMap { $0.topCandidates(1).first?.string }
            return lines.joined(separator: "\n")
        }.value
    }
}

extension UIColor {
    /// "#0B1440" -> Farbe. Faellt auf Dunkelblau zurueck.
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0x0B1440
        if s.count == 6 { Scanner(string: s).scanHexInt64(&v) }
        self.init(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - Einstellungen

struct NIPadSettingsSection: View {
    @EnvironmentObject private var state: AppState
    @State private var picking = false
    @State private var folder = NIPadImport.folderName
    @State private var info = NIPadImport.lastInfo
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        Section {
            ShareLink(item: NIPadImport.pageURL) {
                Label("Link zur iPad-Seite senden", systemImage: "ipad.and.iphone")
            }
            Button { picking = true } label: {
                Label(folder.map { "Ordner: \($0)" } ?? "Ordner in iCloud Drive wählen", systemImage: "folder")
            }
            if folder != nil {
                Button {
                    busy = true
                    Task {
                        let n = await NIPadImport.run(state)
                        info = NIPadImport.lastInfo
                        if n == 0 && !info.contains("geladen") { info = "Gerade nichts Neues im Ordner." }
                        busy = false
                    }
                } label: {
                    HStack { Label("Jetzt abholen", systemImage: "arrow.down.circle"); if busy { Spacer(); ProgressView() } }
                }
                .disabled(busy)
                Text(info).font(.footnote).foregroundStyle(.secondary)
                Button("Ordner nicht mehr verwenden", role: .destructive) { NIPadImport.clearFolder(); folder = nil }
            }
            if let problem { Text(problem).font(.footnote).foregroundStyle(.red) }
        } header: {
            Text("Tagebuch vom iPad")
        } footer: {
            Text("Auf dem iPad schreibst du mit dem Pencil auf der Tagebuch-Seite. Sie zeigt dieselben Fragen und Übungen. Gespeicherte Seiten landen im gewählten iCloud-Drive-Ordner, KOMPASS holt sie beim Öffnen ab und erkennt die Schrift.")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                if NIPadImport.setFolder(url) { folder = NIPadImport.folderName; problem = nil }
                else { problem = "Der Ordner konnte nicht gemerkt werden. Bitte noch einmal wählen." }
            }
        }
    }
}
