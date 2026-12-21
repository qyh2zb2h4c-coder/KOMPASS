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
        // 2.3: Knoepfe in Aufgaben-Mitteilungen und "Erledigt" aus dem Widget.
        KTaskNotificationAction.register()
        KStepIntentHook.handler = { id in
            await MainActor.run { NWidgetSteps.complete(id) }
        }
        #if !FREUNDE
        // 4.3: Fahrzeit vor dem Aufbruch im Hintergrund auffrischen
        MainActor.assumeIsolated { TWUnterwegs.registerBackground() }
        // 4.4: Bin da in Mitteilungen, Ankommen erkennen (iOS weckt Anchor dafür auch im Hintergrund)
        NTWArrival.registerCategories()
        MainActor.assumeIsolated { NTWGeofence.shared.refresh() }
        #endif
        return true
    }

    // 2.3: Schnellaktionen am App-Icon laufen ueber eine eigene Szenen-Hilfe.
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = KSceneDelegate.self
        return config
    }

    /// 4.4: „Bist du da?“ auch zeigen, wenn Anchor gerade offen ist. Alles andere wie bisher.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler(notification.request.content.categoryIdentifier == NTWArrival.arriveCategory ? [.banner, .sound] : [])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let request = response.notification.request
        // 4.4: Bin da / Noch nicht aus Aufbruch- und Ankommen-Mitteilungen
        if response.actionIdentifier == NTWArrival.arrivedAction || response.actionIdentifier == NTWArrival.notYetAction {
            let anchor = request.content.userInfo["anchor"] as? String
            let arrived = response.actionIdentifier == NTWArrival.arrivedAction
            Task { @MainActor in
                if arrived, let anchor { NTWArrival.mark(anchor) }
                completionHandler()
            }
            return
        }
        // 2.6: Abend-Impuls oeffnet das Journal
        if request.identifier == NJournalSettings.notificationID {
            Task { @MainActor in
                let url = URL(string: "\(KWidgetConstants.scheme)://journal")!
                KQuickAction.pending = url
                NotificationCenter.default.post(name: KQuickAction.note, object: url)
                completionHandler()
            }
            return
        }
        // 4.2: Mitteilungen mit Ziel (Planung, Aufbruch) oeffnen direkt die passende Stelle
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let raw = request.content.userInfo["url"] as? String, let url = URL(string: raw) {
            Task { @MainActor in
                KQuickAction.pending = url
                NotificationCenter.default.post(name: KQuickAction.note, object: url)
                completionHandler()
            }
            return
        }
        if KTaskNotificationAction.isTaskRequest(request.identifier),
           [KTaskNotificationAction.done, KTaskNotificationAction.snooze, KTaskNotificationAction.later].contains(response.actionIdentifier),
           let id = KTaskNotificationAction.taskID(from: request.identifier) {
            let action = response.actionIdentifier
            Task { @MainActor in
                KTaskNotificationAction.handle(action, id: id)
                completionHandler()
            }
            return
        }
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
