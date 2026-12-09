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
    static let didChange = Notification.Name("kompass.b5.timers.changed")
    private static func announceChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: didChange, object: nil)
        }
    }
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
        if let data = try? JSONEncoder().encode(values) {
            UserDefaults.standard.set(data, forKey: key)
            announceChange()
        }
        if id.hasPrefix("appliance.") {
            let device = String(id.dropFirst("appliance.".count))
            await MainActor.run { KApplianceMirror.began(device: device, endsAt: item.endsAt, minutes: duration) }
        }
        center.removePendingNotificationRequests(withIdentifiers: ["kompass.b5.timer." + id])
        if granted {
            let content = UNMutableNotificationContent()
            content.title = "Anchor · Zeit abgelaufen"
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
        if let data = try? JSONEncoder().encode(values) {
            UserDefaults.standard.set(data, forKey: key)
            announceChange()
        }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["kompass.b5.timer." + id])
        if id.hasPrefix("appliance.") {
            let device = String(id.dropFirst("appliance.".count))
            Task { @MainActor in KApplianceMirror.ended(device: device) }
        }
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

// Gemeinsame, sekundengenau aktualisierte Anzeige. Kein laufender Hintergrund-Timer nötig.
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

struct KStartApplianceTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Haushaltstimer starten"
    static var description = IntentDescription("Startet den gespeicherten Anchor-Timer für ein Haushaltsgerät.")
    // 2.1: Kein Popup mehr. Der Scan startet den Timer im Hintergrund, die Dynamic Island
    // zeigt die Startfolge. Antippen der Live-Aktivitaet oeffnet das Timerfenster.
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Gerät") var appliance: KApplianceChoice
    func perform() async throws -> some IntentResult {
        let device = appliance.title
        let minutes = KTimerStore.defaultMinutes(device)
        await MainActor.run { KApplianceMirror.introNext = true }
        _ = await KTimerStore.start(id: "appliance." + device, title: device, minutes: minutes)
        await KApplianceMirror.playIntro(device: device)
        return .result()
    }
}

struct KHouseholdShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: KStartApplianceTimerIntent(),
                    phrases: ["Starte Haushaltstimer mit \(.applicationName)"],
                    shortTitle: "Haushaltstimer", systemImageName: "washer")
        // 2.4: Siri und Action-Button
        AppShortcut(intent: KWhatNowIntent(),
                    phrases: ["Was ist dran in \(.applicationName)", "Was ist dran bei \(.applicationName)", "\(.applicationName) was jetzt"],
                    shortTitle: "Was ist dran?", systemImageName: "sparkles")
        AppShortcut(intent: KCompleteNowIntent(),
                    phrases: ["Schritt erledigt in \(.applicationName)", "\(.applicationName) Schritt erledigt", "Hake ab in \(.applicationName)"],
                    shortTitle: "Schritt erledigt", systemImageName: "checkmark.circle.fill")
        AppShortcut(intent: KCaptureIntent(),
                    phrases: ["Halte in \(.applicationName) fest", "\(.applicationName) festhalten", "Notiere in \(.applicationName)"],
                    shortTitle: "Festhalten", systemImageName: "plus.bubble.fill")
        AppShortcut(intent: KAskIntent(),
                    phrases: ["Frag \(.applicationName)", "\(.applicationName) fragen", "Frage an \(.applicationName)"],
                    shortTitle: "Anchor fragen", systemImageName: "sparkles")
        AppShortcut(intent: KStartFocusIntent(),
                    phrases: ["Starte Fokus in \(.applicationName)", "\(.applicationName) Fokus"],
                    shortTitle: "Fokus starten", systemImageName: "scope")
    }
}
