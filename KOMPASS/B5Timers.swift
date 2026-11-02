import SwiftUI
import UserNotifications
import AppIntents

// B5: eigenständige lokale Timer. Ein Zeitpunkt statt eines laufenden Hintergrundprozesses.
// Die Benachrichtigung wird vom iOS-System ausgeliefert, auch wenn KOMPASS geschlossen ist.
struct KTimerRecord: Codable, Identifiable {
    var id: String
    var title: String
    var endsAt: Date
    var minutes: Int
}

enum KTimerStore {
    private static let key = "kompass.b5.timers.v1"
    private static let defaultsPrefix = "kompass.b5.appliance.minutes."
    static let appliances = ["Waschmaschine", "Spülmaschine", "Trockner"]

    static func records() -> [KTimerRecord] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode([KTimerRecord].self, from: data) else { return [] }
        return value
    }
    static func record(_ id: String) -> KTimerRecord? { records().first { $0.id == id } }
    static func defaultMinutes(_ device: String) -> Int {
        let saved = UserDefaults.standard.integer(forKey: defaultsPrefix + device)
        if saved > 0 { return saved }
        switch device {
        case "Spülmaschine": return 150
        case "Trockner": return 120
        default: return 90
        }
    }
    static func setDefault(_ minutes: Int, for device: String) {
        UserDefaults.standard.set(max(1, min(minutes, 1440)), forKey: defaultsPrefix + device)
    }
    static func start(id: String, title: String, minutes: Int) async -> Bool {
        let duration = max(1, min(minutes, 1440))
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        let item = KTimerRecord(id: id, title: title, endsAt: Date().addingTimeInterval(TimeInterval(duration * 60)), minutes: duration)
        var values = records().filter { $0.id != id }
        values.append(item)
        if let data = try? JSONEncoder().encode(values) { UserDefaults.standard.set(data, forKey: key) }
        center.removePendingNotificationRequests(withIdentifiers: ["kompass.b5.timer." + id])
        if granted {
            let content = UNMutableNotificationContent()
            content.title = "KOMPASS · Zeit abgelaufen"
            content.body = title + " – du kannst jetzt weitermachen."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(duration * 60), repeats: false)
            let request = UNNotificationRequest(identifier: "kompass.b5.timer." + id, content: content, trigger: trigger)
            do { try await center.add(request) } catch { return false }
        }
        return granted
    }
    static func stop(id: String) {
        let values = records().filter { $0.id != id }
        if let data = try? JSONEncoder().encode(values) { UserDefaults.standard.set(data, forKey: key) }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["kompass.b5.timer." + id])
    }
}

struct StepWaitPicker: View {
    @Binding var minutes: Int
    var body: some View {
        Stepper(value: $minutes, in: 0...240, step: 1) {
            Label(minutes == 0 ? "Keine Einwirkzeit" : "Einwirkzeit: \(minutes) Minuten", systemImage: "hourglass")
        }
    }
}

struct KHouseholdTimerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selected = "Waschmaschine"
    @State private var minutes = 90
    @State private var revision = 0
    @State private var notice = ""
    var body: some View {
        NavigationStack {
            Form {
                Section("Haushaltsgerät") {
                    Picker("Gerät", selection: $selected) {
                        ForEach(KTimerStore.appliances, id: \.self) { Text($0).tag($0) }
                    }
                    .onChange(of: selected) { _, value in minutes = KTimerStore.defaultMinutes(value); notice = "" }
                    Stepper("Laufzeit: \(minutes) Minuten", value: $minutes, in: 1...1440)
                    Button("Timer starten oder aktualisieren") {
                        KTimerStore.setDefault(minutes, for: selected)
                        Task {
                            let granted = await KTimerStore.start(id: "appliance." + selected, title: selected, minutes: minutes)
                            revision += 1
                            notice = granted ? "Timer läuft. Du wirst benachrichtigt." : "Timer gespeichert. Bitte Benachrichtigungen in iOS erlauben, damit eine Erinnerung erscheint."
                        }
                    }
                }
                Section("Aktuelle Timer") {
                    let _ = revision
                    ForEach(KTimerStore.records().filter { $0.id.hasPrefix("appliance.") && $0.endsAt > Date() }) { record in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(record.title).font(.headline)
                            Text("Voraussichtlich fertig: \(record.endsAt.formatted(date: .omitted, time: .shortened))")
                            Button("Timer beenden", role: .destructive) {
                                KTimerStore.stop(id: record.id); revision += 1
                            }
                        }
                    }
                }
                if !notice.isEmpty { Section { Text(notice).font(.footnote) } }
                Section {
                    Text("NFC: In Apple Kurzbefehle eine persönliche NFC-Automation anlegen und die KOMPASS-Aktion ‚Haushaltstimer starten‘ mit dem passenden Gerät wählen. Der Sticker erkennt nicht die echte Restlaufzeit des Geräts.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Haushaltstimer")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .onAppear { minutes = KTimerStore.defaultMinutes(selected) }
        }
    }
}

enum KApplianceChoice: String, AppEnum {
    case washer, dishwasher, dryer
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Haushaltsgerät"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .washer: "Waschmaschine", .dishwasher: "Spülmaschine", .dryer: "Trockner"
    ]
    var title: String {
        switch self { case .washer: return "Waschmaschine"; case .dishwasher: return "Spülmaschine"; case .dryer: return "Trockner" }
    }
}

struct KStartApplianceTimerIntent: AppIntent {
    static var title: LocalizedStringResource = "Haushaltstimer starten"
    static var description = IntentDescription("Startet den gespeicherten KOMPASS-Timer für ein Haushaltsgerät.")
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Gerät") var appliance: KApplianceChoice
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let device = appliance.title
        let minutes = KTimerStore.defaultMinutes(device)
        let granted = await KTimerStore.start(id: "appliance." + device, title: device, minutes: minutes)
        if granted {
            return .result(dialog: "Haushaltstimer gestartet.")
        }
        return .result(dialog: "Timer gespeichert. Bitte Benachrichtigungen für KOMPASS erlauben.")
    }
}

struct KHouseholdShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: KStartApplianceTimerIntent(),
                    phrases: ["Starte Haushaltstimer mit \(.applicationName)"],
                    shortTitle: "Haushaltstimer", systemImageName: "washer")
    }
}
