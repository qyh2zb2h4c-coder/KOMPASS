import SwiftUI
import EventKit

// Einmalige, vom Nutzer bestätigte Übernahme. Keine Schreibzugriffe auf Apple-Kalender.
private struct AppleCalendarCandidate: Identifiable {
    let id: String
    let title: String
    let start: Date
    let calendarName: String
    let notes: String
    let isBirthday: Bool
}

@MainActor
private final class AppleCalendarReader: ObservableObject {
    @Published var events: [AppleCalendarCandidate] = []
    @Published var message = ""
    @Published var loading = false
    private let store = EKEventStore()

    func load() {
        loading = true
        message = ""
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .fullAccess || status == .authorized {
            fetchEvents()
            return
        }
        if status == .denied || status == .restricted || status == .writeOnly {
            loading = false
            message = "Kein Lesezugriff auf den Apple-Kalender. Du kannst diesen in iOS unter Einstellungen → Datenschutz & Sicherheit → Kalender → KOMPASS erlauben."
            return
        }
        if #available(iOS 17.0, *) {
            store.requestFullAccessToEvents { [weak self] granted, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if granted { self.fetchEvents() }
                    else {
                        self.loading = false
                        self.message = error?.localizedDescription ?? "Kalenderzugriff nicht erlaubt. Du kannst KOMPASS weiterhin ohne Apple-Kalender verwenden."
                    }
                }
            }
        } else {
            loading = false
            message = "Für diese Funktion wird iOS 17 oder neuer benötigt."
        }
    }

    private func fetchEvents() {
        let now = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 180, to: now) ?? now
        let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        let fetched = store.events(matching: predicate)
        events = fetched.compactMap { event in
            guard let id = event.eventIdentifier, let start = event.startDate else { return nil }
            return AppleCalendarCandidate(id: id,
                title: (event.title ?? "Termin").trimmingCharacters(in: .whitespacesAndNewlines),
                start: start, calendarName: event.calendar.title,
                notes: "",
                isBirthday: event.calendar.type == .birthday)
        }.sorted { $0.start < $1.start }
        loading = false
        if events.isEmpty { message = "Keine Termine für die kommenden 180 Tage gefunden." }
    }
}

struct AppleCalendarImportView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var calendar = CalendarStore.shared
    @StateObject private var reader = AppleCalendarReader()
    @State private var chosen: Set<String> = []
    @State private var result = ""

    private var available: [AppleCalendarCandidate] {
        reader.events.filter { event in
            !calendar.entries.contains(where: { $0.appleEventIdentifier == event.id })
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Wähle einzelne Termine. KOMPASS erstellt lokale Kopien und verändert deinen Apple-Kalender nicht.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text("Zeitraum: heute bis 180 Tage im Voraus. Geburtstage werden jährlich angezeigt. Jährliche Erinnerungen kannst du danach im Termin aktivieren. Keine automatische Synchronisierung.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if reader.loading {
                    Section { ProgressView("Kalender wird gelesen …") }
                }
                if !reader.message.isEmpty {
                    Section { Text(reader.message).foregroundStyle(.secondary) }
                }
                if !available.isEmpty {
                    Section("Termine auswählen") {
                        ForEach(available) { event in
                            Button {
                                if chosen.contains(event.id) { chosen.remove(event.id) }
                                else { chosen.insert(event.id) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: chosen.contains(event.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(chosen.contains(event.id) ? Color.accentColor : Color.secondary)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(event.title).foregroundStyle(.primary)
                                        Text(event.start.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption).foregroundStyle(.secondary)
                                        Text(event.isBirthday ? "🎂 Geburtstag · jährlich" : event.calendarName).font(.caption2).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                if !reader.events.isEmpty && available.isEmpty {
                    Section { Text("Alle gefundenen Termine sind bereits übernommen.").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Apple-Kalender")
        .kompassCanvas()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übernehmen (\(chosen.count))") { importChosen() }
                        .disabled(chosen.isEmpty)
                }
            }
            .onAppear { reader.load() }
            .alert("KOMPASS", isPresented: Binding(get: { !result.isEmpty }, set: { if !$0 { result = "" } })) {
                Button("Fertig") { result = ""; dismiss() }
            } message: { Text(result) }
        }
    }

    private func importChosen() {
        var imported = 0
        for event in available where chosen.contains(event.id) {
            guard !calendar.entries.contains(where: { $0.appleEventIdentifier == event.id }) else { continue }
            var item = KAppointment(title: event.title.isEmpty ? "Termin" : event.title, start: event.start)
            item.appleEventIdentifier = event.id
            item.isAnnualBirthday = event.isBirthday
            calendar.save(item)
            imported += 1
        }
        result = "\(imported) Termin(e) lokal übernommen. Die Originaltermine im Apple-Kalender wurden nicht verändert."
        chosen.removeAll()
    }
}
