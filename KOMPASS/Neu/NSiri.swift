import AppIntents
import Foundation

// 2.4: Siri, Kurzbefehle und Action-Button.
// Alles laeuft im Hintergrund, ohne die App zu oeffnen. Der bestehende Kurzbefehl
// "Haushaltstimer starten" (NFC-Sticker) bleibt unveraendert.

@MainActor
enum NSiriState {
    static var state: AppState { KWidgetRuntimeState.current ?? AppState() }

    /// Energie von heute, wie auf Jetzt gewaehlt (sonst neutral).
    static var energy: String {
        let d = UserDefaults.standard
        return d.string(forKey: "kompass.today.energyDay.v1") == AppState.dayString(Date()) ? (d.string(forKey: "kompass.today.energy.v1") ?? "") : ""
    }

    static func current(_ state: AppState) -> TaskItem? {
        NToday.next(state.tasks, energy: NSiriState.energy)
    }
}

/// "Was ist dran?" Sagt den naechsten Schritt an.
struct KWhatNowIntent: AppIntent {
    static var title: LocalizedStringResource = "Was ist dran?"
    static var description = IntentDescription("Sagt dir den nächsten Schritt aus Anchor.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let state = NSiriState.state
        guard let task = NSiriState.current(state) else {
            return .result(value: "", dialog: "Gerade ist nichts offen. Gönn dir eine Pause.")
        }
        let step = NToday.nextStepText(task)
        let text = step == task.title ? task.title : "\(task.title): \(step)"
        return .result(value: text, dialog: IntentDialog(stringLiteral: "Als Nächstes: \(text)"))
    }
}

/// "Schritt erledigt". Hakt den naechsten Schritt der aktuellen Aufgabe ab.
struct KCompleteNowIntent: AppIntent {
    static var title: LocalizedStringResource = "Nächsten Schritt erledigen"
    static var description = IntentDescription("Hakt den nächsten Schritt der aktuellen Aufgabe in Anchor ab.")
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let state = NSiriState.state
        guard let task = NSiriState.current(state) else {
            return .result(dialog: "Gerade ist nichts offen.")
        }
        let step = NToday.nextStepText(task)
        NWidgetSteps.complete(task.id.uuidString)
        if task.steps.isEmpty || state.tasks.first(where: { $0.id == task.id }).map({ !NTaskRules.isOpen($0) }) == true {
            return .result(dialog: IntentDialog(stringLiteral: "\(task.title) ist erledigt. Stark."))
        }
        let next = state.tasks.first(where: { $0.id == task.id }).map { NToday.nextStepText($0) } ?? ""
        return .result(dialog: IntentDialog(stringLiteral: "Abgehakt: \(step). Als Nächstes: \(next)"))
    }
}

/// "Festhalten". Fuer den Action-Button: Text sagen oder tippen, KOMPASS sortiert ihn ein.
struct KCaptureIntent: AppIntent {
    static var title: LocalizedStringResource = "In Anchor festhalten"
    static var description = IntentDescription("Hält einen Gedanken, eine Aufgabe oder einen Termin fest. Anchor sortiert ihn selbst ein.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Was?", requestValueDialog: "Was möchtest du festhalten?")
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return .result(dialog: "Da war nichts zum Festhalten.") }
        let guess = NCaptureParser.guess(clean)
        let (message, _) = NCaptureParser.save(guess, kind: guess.kind, raw: clean, state: NSiriState.state)
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

/// Oeffnet KOMPASS direkt im Fokus fuer die aktuelle Aufgabe.
struct KStartFocusIntent: AppIntent {
    static var title: LocalizedStringResource = "Fokus starten"
    static var description = IntentDescription("Öffnet Anchor im Fokus für die aktuelle Aufgabe.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        let url = URL(string: "\(KWidgetConstants.scheme)://fokus")!
        KQuickAction.pending = url
        NotificationCenter.default.post(name: KQuickAction.note, object: url)
        return .result()
    }
}
