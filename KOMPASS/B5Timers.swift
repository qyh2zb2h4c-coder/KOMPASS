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
struct KLiveTimerCard: View {
    let record: KTimerRecord
    var compact = false
    var onStop: (() -> Void)? = nil

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = max(0, Int(ceil(record.endsAt.timeIntervalSince(context.date))))
            let total = max(1, record.minutes * 60)
            let elapsed = max(0, min(1, 1 - Double(seconds) / Double(total)))
            VStack(alignment: .leading, spacing: compact ? 7 : 13) {
                HStack {
                    Label(record.title, systemImage: record.id.hasPrefix("appliance.") ? "washer" : "hourglass")
                        .font(.headline)
                    Spacer()
                    Text(seconds == 0 ? "Abgelaufen" : "Läuft")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(seconds == 0 ? Color.secondary : Color.orange)
                }
                Text(String(format: "%02d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60))
                    .font(.system(size: compact ? 25 : 39, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .accessibilityLabel("Verbleibende Zeit")
                KR1ShimmerBar(progress: elapsed, tint: .orange, height: 8, isActive: seconds > 0)
                HStack {
                    Text("Fertig um " + record.endsAt.formatted(date: .omitted, time: .shortened))
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if let onStop {
                        Button("Beenden", role: .destructive, action: onStop)
                            .font(.caption.weight(.medium))
                    }
                }
            }
            .padding(compact ? 13 : 18)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

struct KHouseholdTimerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selected = "Waschmaschine"
    @State private var minutes = 90
    @State private var revision = 0
    @State private var notice = ""
    @State private var isStarting = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    let _ = revision
                    let active = KTimerStore.records().filter { $0.id.hasPrefix("appliance.") && $0.endsAt > Date() }
                    if !active.isEmpty {
                        Text("Aktive Timer").font(.title2.bold())
                        ForEach(active) { record in
                            KLiveTimerCard(record: record) {
                                KTimerStore.stop(id: record.id)
                                revision += 1
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Timer starten oder ändern").font(.headline)
                        Picker("Gerät", selection: $selected) {
                            ForEach(KTimerStore.appliances, id: \.self) { Text($0).tag($0) }
                        }
                        .onChange(of: selected) { _, value in minutes = KTimerStore.defaultMinutes(value); notice = "" }
                        Stepper("Laufzeit: \(minutes) Minuten", value: $minutes, in: 1...1440)
                        Button {
                            guard !isStarting else { return }
                            isStarting = true
                            KTimerStore.setDefault(minutes, for: selected)
                            Task {
                                let granted = await KTimerStore.start(id: "appliance." + selected, title: selected, minutes: minutes)
                                revision += 1
                                isStarting = false
                                notice = granted ? "Timer gestartet." : "Timer gespeichert. Bitte iOS-Mitteilungen erlauben."
                            }
                        } label: {
                            Label(isStarting ? "Timer wird gestartet …" : "Timer starten oder aktualisieren", systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isStarting)
                    }
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                    if !notice.isEmpty { Text(notice).font(.footnote) }
                    Text("NFC: In Apple Kurzbefehle eine persönliche NFC-Automation anlegen und die KOMPASS-Aktion ‚Haushaltstimer starten‘ mit dem passenden Gerät wählen. Der Sticker erkennt nicht die echte Restlaufzeit des Geräts.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Haushaltstimer")
            .kompassCanvas()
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

struct KStartApplianceTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Haushaltstimer starten"
    static var description = IntentDescription("Startet den gespeicherten KOMPASS-Timer für ein Haushaltsgerät.")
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
                    shortTitle: "KOMPASS fragen", systemImageName: "sparkles")
        AppShortcut(intent: KStartFocusIntent(),
                    phrases: ["Starte Fokus in \(.applicationName)", "\(.applicationName) Fokus"],
                    shortTitle: "Fokus starten", systemImageName: "scope")
    }
}
