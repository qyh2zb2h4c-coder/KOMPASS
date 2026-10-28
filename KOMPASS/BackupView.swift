import SwiftUI
import UniformTypeIdentifiers

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct BackupView: View {
    @EnvironmentObject private var state: AppState
    @State private var exporting = false
    @State private var importing = false
    @State private var backup: BackupDocument?
    @State private var pending: Data?
    @State private var confirmImport = false
    @State private var message = ""

    var body: some View {
        Form {
            Section("Sicherung") {
                Text("Sichere Aufgaben, Teilschritte, Journal, Gedanken, Arztterminnotizen, archivierte Terminsitzungen, Kalendertermine und ihre Verknüpfungen sowie Einstellungen als JSON-Datei. Die Datei kann persönliche Informationen enthalten.")
                Button("Backup exportieren") {
                    do { backup = BackupDocument(data: try state.exportBackup()); exporting = true }
                    catch { message = "Export fehlgeschlagen: \(error.localizedDescription)" }
                }
                Button("Backup importieren") { importing = true }
                Text("Import ersetzt Aufgaben, Journal und Einstellungen. Gedanken, Terminsitzungen und Kalendertermine werden nur ersetzt, wenn sie im Backup enthalten sind.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Datensicherung")
        .fileExporter(isPresented: $exporting, document: backup, contentType: .json, defaultFilename: "KOMPASS-Backup") { result in
            if case .failure(let error) = result { message = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                pending = try Data(contentsOf: url)
                confirmImport = true
            } catch { message = "Import fehlgeschlagen: \(error.localizedDescription)" }
        }
        .confirmationDialog("Aktuelle Daten durch Backup ersetzen?", isPresented: $confirmImport) {
            Button("Daten ersetzen", role: .destructive) {
                guard let pending else { return }
                do { try state.importBackup(pending); message = "Backup importiert." }
                catch { message = "Ungültiges Backup: \(error.localizedDescription)" }
                self.pending = nil
            }
            Button("Abbrechen", role: .cancel) { pending = nil }
        }
        .alert("KOMPASS", isPresented: Binding(get: { !message.isEmpty }, set: { if !$0 { message = "" } })) {
            Button("OK") { message = "" }
        } message: { Text(message) }
    }
}
