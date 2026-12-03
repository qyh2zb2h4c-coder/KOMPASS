import SwiftUI
import UniformTypeIdentifiers

// 2.5.1: Automatische Sicherung.
// Schreibt regelmaessig eine A2-Sicherung (dasselbe Format wie "A2 exportieren") plus eine
// Zusatzdatei mit den neuen KOMPASS-Werten (Stufe, Wochenlog, Wegzeiten ...).
// Ziel 1: ein Ordner, den du waehlst (z. B. iCloud Drive), der eine Neuinstallation uebersteht.
// Ziel 2: immer zusaetzlich eine Kopie in "Auf meinem iPhone > KOMPASS".
// Es wird nur gesichert. Wiederherstellen geht weiterhin nur von Hand ueber "Sicherung" mit Vorschau.

@MainActor
enum NAutoBackup {
    static let folderKey = "kompass.n.backupFolder.v1"
    static let lastKey = "kompass.n.backupLast.v1"
    static let everyKey = "kompass.n.backupEvery.v1"     // Tage: 1 oder 7
    static let errorKey = "kompass.n.backupError.v1"
    static let keep = 14

    static var last: Date? {
        let t = UserDefaults.standard.double(forKey: lastKey)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }
    static var everyDays: Int { max(1, UserDefaults.standard.integer(forKey: everyKey) == 0 ? 1 : UserDefaults.standard.integer(forKey: everyKey)) }

    // MARK: Ordner

    static var folderName: String? {
        guard let url = resolveFolder() else { return nil }
        return url.lastPathComponent
    }

    static func setFolder(_ url: URL) -> Bool {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else { return false }
        UserDefaults.standard.set(data, forKey: folderKey)
        return true
    }

    static func clearFolder() { UserDefaults.standard.removeObject(forKey: folderKey) }

    private static func resolveFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: folderKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: folderKey)
        }
        return url
    }

    private static var localFolder: URL? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let dir = docs.appendingPathComponent("Sicherungen", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: Sichern

    /// Beim App-Start und beim Zurueckkehren: sichern, wenn faellig.
    static func runIfDue(_ state: AppState) {
        if let last, Date().timeIntervalSince(last) < Double(everyDays) * 86400 - 3600 { return }
        _ = run(state)
    }

    /// Sichert sofort. Gibt eine kurze Meldung zurueck.
    @discardableResult
    static func run(_ state: AppState) -> String {
        let main: Data
        do { main = try state.exportBackup() } catch {
            return fail("Sicherung konnte nicht erstellt werden.")
        }
        let extras = (try? JSONSerialization.data(withJSONObject: extraValues(), options: [.prettyPrinted, .sortedKeys])) ?? Data()
        let stamp = Date().formatted(.iso8601.year().month().day())
        let files = [("KOMPASS-A2-\(stamp).json", main), ("KOMPASS-Zusatz-\(stamp).json", extras)]

        var wroteLocal = false, wroteFolder = false, folderProblem = false
        if let local = localFolder {
            wroteLocal = write(files, to: local)
            copyHandwriting(to: local)
        }
        if let folder = resolveFolder() {
            let access = folder.startAccessingSecurityScopedResource()
            wroteFolder = write(files, to: folder)
            if wroteFolder { copyHandwriting(to: folder) }
            folderProblem = !wroteFolder
            if access { folder.stopAccessingSecurityScopedResource() }
        }
        guard wroteLocal || wroteFolder else { return fail("Sicherung konnte nicht gespeichert werden.") }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastKey)
        if folderProblem {
            return fail("Der gewählte Ordner ist nicht erreichbar. Die Sicherung liegt auf dem iPhone.")
        }
        UserDefaults.standard.removeObject(forKey: errorKey)
        return wroteFolder ? "Gesichert im Ordner und auf dem iPhone." : "Gesichert auf dem iPhone."
    }

    private static func fail(_ text: String) -> String {
        UserDefaults.standard.set(text, forKey: errorKey)
        return text
    }

    /// 2.6: Handschriftliche Tagebuchseiten als eigene Dateien mitsichern (werden nie geloescht).
    private static func copyHandwriting(to folder: URL) {
        guard let source = NHandwriting.folder,
              let names = try? FileManager.default.contentsOfDirectory(atPath: source.path), !names.isEmpty else { return }
        let target = folder.appendingPathComponent("KOMPASS-Handschrift", isDirectory: true)
        try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        for name in names where name.hasSuffix(".drawing") {
            let dest = target.appendingPathComponent(name)
            guard !FileManager.default.fileExists(atPath: dest.path) || modified(source.appendingPathComponent(name)) > modified(dest) else { continue }
            try? FileManager.default.removeItem(at: dest)
            try? FileManager.default.copyItem(at: source.appendingPathComponent(name), to: dest)
        }
    }

    private static func modified(_ url: URL) -> Date {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date) ?? .distantPast
    }

    private static func write(_ files: [(String, Data)], to folder: URL) -> Bool {
        var ok = true
        let coordinator = NSFileCoordinator()
        for (name, data) in files {
            let target = folder.appendingPathComponent(name)
            var coordError: NSError?
            var writeOK = false
            coordinator.coordinate(writingItemAt: target, options: .forReplacing, error: &coordError) { url in
                writeOK = (try? data.write(to: url, options: .atomic)) != nil
            }
            if !writeOK || coordError != nil { ok = false }
        }
        if ok { prune(folder) }
        return ok
    }

    /// Behaelt die letzten 14 Sicherungen je Art. Fremde Dateien werden nie angefasst.
    private static func prune(_ folder: URL) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        for prefix in ["KOMPASS-A2-", "KOMPASS-Zusatz-"] {
            let mine = names.filter { $0.hasPrefix(prefix) && $0.hasSuffix(".json") }.sorted(by: >)
            for old in mine.dropFirst(keep) {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(old))
            }
        }
    }

    /// Neue Werte seit 2.0, die nicht im A2-Format stecken. Keine Schluessel oder Zugangsdaten.
    private static func extraValues() -> [String: Any] {
        let all = UserDefaults.standard.dictionaryRepresentation()
        var out: [String: Any] = ["erstellt": Date().formatted(.iso8601), "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""]
        for (k, v) in all where k.hasPrefix("kompass.n.") && k != folderKey {
            let lower = k.lowercased()
            guard !lower.contains("apikey"), !lower.contains("token"), !lower.contains("secret") else { continue }
            if let d = v as? Data { out[k] = ["base64": d.base64EncodedString()] }
            else if JSONSerialization.isValidJSONObject([v]) { out[k] = v }
            else if let date = v as? Date { out[k] = date.timeIntervalSince1970 }
        }
        return out
    }
}

// MARK: - Ordner waehlen

struct NFolderPicker: UIViewControllerRepresentable {
    var picked: (URL) -> Void
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        vc.allowsMultipleSelection = false
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(picked: picked) }
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let picked: (URL) -> Void
        init(picked: @escaping (URL) -> Void) { self.picked = picked }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { picked(url) }
        }
    }
}

// MARK: - Einstellungen

struct NAutoBackupView: View {
    @EnvironmentObject private var state: AppState
    @AppStorage(NAutoBackup.everyKey) private var every = 1
    @AppStorage(NAutoBackup.lastKey) private var last: Double = 0
    @AppStorage(NAutoBackup.errorKey) private var error = ""
    @State private var picking = false
    @State private var folder = NAutoBackup.folderName
    @State private var message = ""

    var body: some View {
        List {
            Section {
                LabeledContent("Letzte Sicherung", value: last > 0 ? Date(timeIntervalSince1970: last).formatted(date: .abbreviated, time: .shortened) : "Noch keine")
                if !error.isEmpty { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                Button("Jetzt sichern") {
                    message = NAutoBackup.run(state)
                    NHaptic.success()
                }
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
            Section {
                Picker("Wie oft", selection: $every) {
                    Text("Täglich").tag(1)
                    Text("Wöchentlich").tag(7)
                }
            } footer: {
                Text("Gesichert wird beim Öffnen von KOMPASS, wenn die letzte Sicherung älter ist. Die letzten \(NAutoBackup.keep) Sicherungen bleiben erhalten.")
            }
            Section {
                if let folder {
                    LabeledContent("Ordner", value: folder)
                    Button("Anderen Ordner wählen") { picking = true }
                    Button("Ordner nicht mehr verwenden", role: .destructive) { NAutoBackup.clearFolder(); self.folder = nil }
                } else {
                    Button { picking = true } label: { Label("Ordner wählen", systemImage: "folder.badge.plus") }
                }
            } header: { Text("Sicherer Ort") } footer: {
                Text("Wähle am besten einen Ordner in iCloud Drive, zum Beispiel „KOMPASS-Sicherung“. Der bleibt erhalten, auch wenn KOMPASS neu installiert werden muss. Zusätzlich liegt immer eine Kopie unter Dateien → Auf meinem iPhone → KOMPASS.")
            }
            Section {
                Text("Die Sicherung nutzt dasselbe A2-Format wie die Sicherung von Hand. Dazu kommt eine Zusatzdatei mit Stufe, Wochenrückblick und Wegzeiten. Wiederherstellen geht nur von Hand unter Sicherung, mit Vorschau und deiner Bestätigung.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Automatische Sicherung")
        .sheet(isPresented: $picking) {
            NFolderPicker { url in
                if NAutoBackup.setFolder(url) {
                    folder = NAutoBackup.folderName
                    message = NAutoBackup.run(state)
                } else {
                    message = "Dieser Ordner kann nicht verwendet werden."
                }
                picking = false
            }
            .ignoresSafeArea()
        }
    }
}
