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
    @State private var preview: AppState.BackupPreview?
    @State private var previewTitle = ""
    @State private var showPreview = false
    @State private var confirmImport = false
    @State private var message = ""

    var body: some View {
        Form {
            Section("Sicherung") {
                Text("Das JSON-Backup enthält Aufgaben, Routinen, Gedanken, Arzt-Notizen, Journal, Termine und grundlegende Einstellungen einschließlich Medikation.")
                    .font(.footnote)
                Text("Noch nicht enthalten: KI-Gesprächsverläufe, KI-Anbieterwahl und bestimmte Anzeige-/Fokuseinstellungen. API-Schlüssel werden bewusst nicht ungeschützt exportiert.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Backup exportieren") {
                    do {
                        backup = BackupDocument(data: try state.exportBackup())
                        exporting = true
                    } catch {
                        message = "Export fehlgeschlagen: \(error.localizedDescription)"
                    }
                }
            }
            Section("Wiederherstellen") {
                Text("Vor einem Import zeigt KOMPASS den Unterschied zu deinen aktuellen Daten. Erst nach deiner Bestätigung werden Daten ersetzt.")
                    .font(.footnote)
                Button("Backup-Datei auswählen") { importing = true }
                if state.hasSafetyCopy {
                    Button("Letzten Stand vor einem Import wiederherstellen") {
                        do {
                            try prepare(data: state.latestSafetyCopyData(), title: "Interne Rückfallkopie")
                        } catch {
                            message = "Rückfallkopie konnte nicht geladen werden: \(error.localizedDescription)"
                        }
                    }
                }
                Text("Vor jeder Wiederherstellung legt KOMPASS eine separate interne Rückfallkopie des bisherigen JSON-Datenstands an. Ohne erfolgreiche Rückfallkopie findet kein Import statt.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section {
                Text("Bewahre eine exportierte Sicherung zusätzlich außerhalb der App auf. Interne Rückfallkopien können beim Löschen der App verloren gehen. Ein Import ist noch keine vollständige Sicherung aller KOMPASS-Daten.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Datensicherung")
        .kompassCanvas()
        .fileExporter(isPresented: $exporting, document: backup, contentType: .json, defaultFilename: "KOMPASS-Backup") { result in
            if case .failure(let error) = result { message = "Export fehlgeschlagen: \(error.localizedDescription)" }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                try prepare(data: Data(contentsOf: url), title: "Ausgewählte Backup-Datei")
            } catch {
                message = "Backup konnte nicht geprüft werden: \(error.localizedDescription)"
                clearPending()
            }
        }
        .sheet(isPresented: $showPreview, onDismiss: { clearPending() }) {
            NavigationStack {
                Form {
                    if let preview {
                        Section("Aktuelle Daten → Backup") {
                            countRow("Aufgaben / Routinen", current: preview.tasksBefore, incoming: preview.tasksAfter)
                            countRow("Journal", current: preview.journalBefore, incoming: preview.journalAfter)
                            countRow("Gedanken / Arzt-Notizen", current: preview.thoughtsBefore, incoming: preview.thoughtsAfter)
                            countRow("Arztgespräche", current: preview.historyBefore, incoming: preview.historyAfter)
                            countRow("Termine", current: preview.calendarBefore, incoming: preview.calendarAfter)
                            HStack {
                                Text("Grundlegende Einstellungen")
                                Spacer()
                                Text("werden ersetzt")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Section("Das solltest du wissen") {
                            ForEach(preview.warnings, id: \.self) { warning in
                                Label(warning, systemImage: "exclamationmark.triangle")
                                    .font(.footnote)
                            }
                            Text("Die Zahlen gelten für den aktuellen Stand beim Prüfen der Datei. Die Datei wird vor dem Import noch einmal validiert.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Section {
                            Button("Geprüftes Backup wiederherstellen", role: .destructive) {
                                confirmImport = true
                            }
                        }
                    }
                }
                .navigationTitle(previewTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") { showPreview = false }
                    }
                }
                .confirmationDialog("Aktuelle Daten wirklich ersetzen?", isPresented: $confirmImport, titleVisibility: .visible) {
                    Button("Daten endgültig ersetzen", role: .destructive) { performImport() }
                    Button("Abbrechen", role: .cancel) {}
                } message: {
                    Text("Die enthaltenen Bereiche werden ersetzt. Zuvor wird eine interne Rückfallkopie angelegt. Nicht enthaltene Bereiche bleiben unverändert.")
                }
            }
        }
        .alert("KOMPASS", isPresented: Binding(get: { !message.isEmpty }, set: { if !$0 { message = "" } })) {
            Button("OK") { message = "" }
        } message: { Text(message) }
    }

    private func countRow(_ title: String, current: Int, incoming: Int?) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 8)
            Text(incoming.map { "\(current) → \($0)" } ?? "\(current) → bleibt")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .font(.subheadline)
    }

    private func prepare(data: Data, title: String) throws {
        let checked = try state.previewBackup(data)
        pending = data
        preview = checked
        previewTitle = title
        showPreview = true
    }

    private func performImport() {
        guard let pending else { return }
        do {
            // Der AppState validiert erneut und speichert die Rückfallkopie VOR der Mutation.
            try state.importBackup(pending)
            showPreview = false
            message = "Wiederherstellung abgeschlossen. Dein vorheriger JSON-Datenstand ist als interne Rückfallkopie verfügbar. Bitte prüfe Aufgaben, Termine und Erinnerungen."
        } catch {
            message = "Import abgebrochen: \(error.localizedDescription)"
        }
    }

    private func clearPending() {
        pending = nil
        preview = nil
        previewTitle = ""
        confirmImport = false
    }
}
