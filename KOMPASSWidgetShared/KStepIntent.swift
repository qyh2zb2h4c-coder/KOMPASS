import AppIntents
import Foundation

// 2.3: "Erledigt" direkt im Widget und auf dem Sperrbildschirm. Als LiveActivityIntent
// laeuft die Aktion im Prozess der App (wie der NFC-Timer), die App haengt ihren
// Handler beim Start ein. Laeuft sie doch einmal im Widget, wird der Wunsch in der
// App-Gruppe vorgemerkt und beim naechsten Oeffnen der App nachgeholt.

enum KStepIntentHook {
    static var handler: ((String) async -> Void)?
    static let pendingKey = "kompass.n.pendingSteps.v1"

    static func enqueue(_ taskID: String) {
        guard let defaults = UserDefaults(suiteName: KWidgetConstants.suite) else { return }
        var list = defaults.stringArray(forKey: pendingKey) ?? []
        list.append(taskID)
        defaults.set(list, forKey: pendingKey)
    }

    static func drain() -> [String] {
        guard let defaults = UserDefaults(suiteName: KWidgetConstants.suite) else { return [] }
        let list = defaults.stringArray(forKey: pendingKey) ?? []
        defaults.removeObject(forKey: pendingKey)
        return list
    }
}

struct KCompleteStepIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Schritt erledigt"
    static var description = IntentDescription("Hakt den nächsten Schritt einer KOMPASS-Aufgabe ab.")
    static var openAppWhenRun: Bool = false
    static var isDiscoverable: Bool = false

    @Parameter(title: "Aufgabe") var taskID: String

    init() {}
    init(taskID: String) { self.taskID = taskID }

    func perform() async throws -> some IntentResult {
        if let handler = KStepIntentHook.handler {
            await handler(taskID)
        } else {
            KStepIntentHook.enqueue(taskID)
        }
        return .result()
    }
}
