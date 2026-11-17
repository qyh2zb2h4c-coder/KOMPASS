import UIKit
import UserNotifications

// W-02: Kontextaktion beim langen Druecken auf eine Medikamentenmitteilung.
// Die Kategorie wird NUR an Medication-Notifications gehaengt und veraendert
// weder Einnahme noch Bestand, Aufgabe, Termin oder andere Erinnerungstypen.
enum KMedicationNotificationAction {
    static let categoryIdentifier = "kompass.medication.reminder.actions.v1"
    static let snooze15Identifier = "kompass.medication.reminder.snooze15"

    static func register() {
        let center = UNUserNotificationCenter.current()
        let action = UNNotificationAction(
            identifier: snooze15Identifier,
            title: "In 15 Minuten erinnern",
            options: [] // Hintergrundaktion ohne automatisches Oeffnen
        )
        let category = UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [action],
            intentIdentifiers: [],
            options: []
        )
        // Vorhandene Kategorien anderer App-Funktionen nicht ersetzen.
        center.getNotificationCategories { existing in
            var categories = existing
            categories.insert(category)
            center.setNotificationCategories(categories)
        }
    }
}

final class KOMPASSNotificationAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        KMedicationNotificationAction.register()
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let request = response.notification.request
        guard response.actionIdentifier == KMedicationNotificationAction.snooze15Identifier,
              request.content.categoryIdentifier == KMedicationNotificationAction.categoryIdentifier,
              KMedicationQuickSnoozePolicy.isMedicationRequest(request.identifier) else {
            completionHandler()
            return
        }

        // Das iPhone kann uns hier im Hintergrund starten, ohne dass irgendeine
        // SwiftUI-Ansicht aufgebaut wurde. Dann den unveraenderten AppState aus
        // dem bestehenden lokalen Snapshot laden, statt einen zweiten Key oder
        // ein neues Medikamentenprotokoll einzufuehren.
        Task { @MainActor in
            let state = KWidgetRuntimeState.current ?? AppState()
            let scheduled = await state.scheduleMedicationSnooze(afterMinutes: 15)
            if !scheduled {
                // Nur technische Diagnose, keine Medikamente im Log ausgeben.
                print("KOMPASS: Mitteilungsaktion konnte nicht eingeplant werden.")
            }
            // Erst nach dem abgeschlossenen (oder fehlgeschlagenen) Vorgang
            // die iOS-Aktionsverarbeitung beenden.
            completionHandler()
        }
    }
}
