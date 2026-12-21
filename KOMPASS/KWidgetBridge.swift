import Foundation
import WidgetKit
import ActivityKit

// W-01: Einseitiger, datensparsamer Spiegel fuer die Widget-Extension.
// Kein Lesen/Schreiben des bestehenden AppState-Snapshots durch Widgets.
@MainActor enum KWidgetBridge {
    static func publish(tasks: [TaskItem], settings: SettingsData, appointments: [KAppointment]) {
        let ordered = tasks.filter { !$0.done && !$0.routinePaused && !NLaterBox.contains($0.id) }.sorted {
            let a = $0.nextDueDate ?? .distantFuture
            let b = $1.nextDueDate ?? .distantFuture
            if a != b { return a < b }
            return $0.created < $1.created
        }
        let manual = UserDefaults.standard.bool(forKey: "kompass.today.manualFocus.v1")
        let selectedIDs = (UserDefaults.standard.string(forKey: "kompass.today.focusIDs.v1") ?? "")
            .split(separator: ",").compactMap { UUID(uuidString: String($0)) }
        let now = Date()
        let available = ordered.filter { ($0.nextDueDate ?? .distantPast) <= now }
        let manualID = manual ? selectedIDs.first(where: { id in available.contains(where: { $0.id == id }) }) : nil
        // Schon faellige Aufgaben zuerst, damit weit vorausliegende Routinen
        // nicht die heute verfuegbaren Aufgaben aus der Vorschau verdraengen.
        // Eine manuell gewaehlte Aufgabe muss auch ausserhalb der Grenze erscheinen.
        let future = ordered.filter { ($0.nextDueDate ?? .distantPast) > now }
        var candidates = Array((available + future).prefix(14))
        if let manualID, !candidates.contains(where: { $0.id == manualID }),
           let item = ordered.first(where: { $0.id == manualID }) { candidates.append(item) }
        let summaries = candidates.map { item in
            let next = item.steps.first(where: {
                !$0.done && !KStepWaitAvailability.isWaiting($0, among: item.steps, at: now)
            })?.text ?? (item.steps.isEmpty ? item.firstStep : nil)
            return KWidgetTask(id: item.id, title: item.title, nextStep: next,
                               dueDate: item.nextDueDate, created: item.created)
        }
        let dates = appointments
            .map { KWidgetAppointment(id: $0.id, title: $0.title, date: $0.displayedStart,
                                      birthday: $0.isAnnualBirthday) }
            .filter { $0.date >= Calendar.current.startOfDay(for: now) }
            .sorted { $0.date < $1.date }
        let snapshot = KWidgetSnapshot(generatedAt: now, tasks: summaries,
            preferredTaskID: manualID, appointments: Array(dates.prefix(8)),
            lastTakenDay: settings.lastTakenDay,
            medicationReminderEnabled: settings.reminderEnabled,
            medicationStockAvailable: settings.stock > 0,
            lockShowsTitles: UserDefaults.standard.bool(forKey: "kompass.widget.lockTitles.v1"),
            lapsDone: tasks.filter { $0.lastCompletedDate.map { Calendar.current.isDate($0, inSameDayAs: now) } ?? false }.count,
            lapsTotal: tasks.filter { $0.lastCompletedDate.map { Calendar.current.isDate($0, inSameDayAs: now) } ?? false }.count + available.count)
        if KWidgetSharedStore.save(snapshot) {
            WidgetCenter.shared.reloadTimelines(ofKind: KWidgetConstants.overviewKind)
            WidgetCenter.shared.reloadTimelines(ofKind: KWidgetConstants.lockKind)
            WidgetCenter.shared.reloadTimelines(ofKind: KWidgetConstants.trackKind)
        }
    }
}

// B222: Geraete-Timer als Anzeige-Kopie fuer Widgets und Sperrbildschirm.
// Die echten Timer und ihre Mitteilungen bleiben unveraendert in KTimerStore.
@MainActor enum KApplianceMirror {
    /// 2.1: Der naechste Start kommt vom Sticker und bekommt die Startfolge (Fahrer rennt zum Wagen).
    static var introNext = false

    static func publish() {
        let now = Date()
        let timers = KTimerStore.records()
            .filter { $0.id.hasPrefix("appliance.") && $0.endsAt > now.addingTimeInterval(-2 * 3600) }
            .map { KWidgetTimer(id: $0.id, title: $0.title, endsAt: $0.endsAt, minutes: $0.minutes) }
        if KWidgetSharedStore.saveTimers(timers) {
            WidgetCenter.shared.reloadTimelines(ofKind: KWidgetConstants.devicesKind)
            WidgetCenter.shared.reloadTimelines(ofKind: KWidgetConstants.overviewKind)
            WidgetCenter.shared.reloadTimelines(ofKind: KWidgetConstants.lockKind)
        }
    }

    static func began(device: String, endsAt: Date, minutes: Int) {
        publish()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let intro = introNext
        introNext = false
        let state = KTimerActivityAttributes.ContentState(endsAt: endsAt, minutes: minutes, phase: intro ? 0 : nil)
        let content = ActivityContent(state: state, staleDate: endsAt)
        if let current = Activity<KTimerActivityAttributes>.activities.first(where: { $0.attributes.device == device }) {
            Task { await current.update(content) }
        } else {
            do {
                _ = try Activity<KTimerActivityAttributes>.request(
                    attributes: KTimerActivityAttributes(device: device), content: content, pushType: nil)
            } catch {
                // Das iPhone kann Live-Aktivitaeten ablehnen. Timer und Mitteilung laufen trotzdem.
            }
        }
    }

    /// Spielt die Startfolge in Live-Aktivitaet und Dynamic Island ab (wenige Einzelbilder).
    static func playIntro(device: String) async {
        guard let activity = Activity<KTimerActivityAttributes>.activities.first(where: { $0.attributes.device == device }) else { return }
        let base = activity.content.state
        for phase in 0...4 {
            var state = base
            state.phase = phase
            let content = ActivityContent(state: state, staleDate: base.endsAt)
            if phase == 0 {
                await activity.update(content, alertConfiguration: AlertConfiguration(
                    title: "\(device) startet", body: "Fahrer rennt zum Wagen", sound: .default))
            } else {
                await activity.update(content)
            }
            try? await Task.sleep(for: .milliseconds(phase == 3 ? 650 : 520))
        }
        try? await Task.sleep(for: .milliseconds(900))
        var final = base
        final.phase = nil
        await activity.update(ActivityContent(state: final, staleDate: base.endsAt))
    }

    static func ended(device: String) {
        publish()
        for activity in Activity<KTimerActivityAttributes>.activities where activity.attributes.device == device {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}

// Eine Live-Aktivitaet pro fokussiertem Vorgang. Keine automatischen Medikamente,
// keine Aufgaben-Abschluesse aus der Extension heraus.
@MainActor enum KFocusLiveActivity {
    static func display(taskID: UUID, title: String, stopwatch: KFocusClockSnapshot) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let now = Date()
        let seconds = max(0, Int(stopwatch.elapsed(at: now)))
        let state = KFocusActivityAttributes.ContentState(
            taskTitle: UserDefaults.standard.bool(forKey: "kompass.widget.lockTitles.v1") ? title : "Mein Fokus",
            clockAnchor: now.addingTimeInterval(-TimeInterval(seconds)),
            elapsedSeconds: seconds,
            running: stopwatch.runningSince != nil)
        let existing = Activity<KFocusActivityAttributes>.activities
        for other in existing where other.attributes.taskID != taskID.uuidString {
            Task { await other.end(nil, dismissalPolicy: .immediate) }
        }
        if let current = existing.first(where: { $0.attributes.taskID == taskID.uuidString }) {
            Task { await current.update(ActivityContent(state: state, staleDate: nil)) }
        } else {
            do {
                _ = try Activity<KFocusActivityAttributes>.request(
                    attributes: KFocusActivityAttributes(taskID: taskID.uuidString),
                    content: ActivityContent(state: state, staleDate: nil),
                    pushType: nil)
            } catch {
                // Das iPhone kann Live-Aktivitaeten ablehnen (Berechtigung, SideStore).
                // Fokus und Stoppuhr in KOMPASS funktionieren trotzdem weiter.
            }
        }
    }
    static func finish(taskID: UUID) {
        for activity in Activity<KFocusActivityAttributes>.activities
            where activity.attributes.taskID == taskID.uuidString {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}


/// 4.2 Fusion: Aufbruch als Live-Aktivitaet und in der Dynamic Island.
@MainActor enum KLeaveLiveActivity {
    static func start(anchorID: String, title: String, prepAt: Date, leaveAt: Date, startAt: Date, drive: Int) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = KLeaveActivityAttributes.ContentState(prepAt: prepAt, leaveAt: leaveAt, startAt: startAt, driveMinutes: drive)
        let content = ActivityContent(state: state, staleDate: startAt)
        let existing = Activity<KLeaveActivityAttributes>.activities
        for other in existing where other.attributes.anchorID != anchorID {
            Task { await other.end(nil, dismissalPolicy: .immediate) }
        }
        if let current = existing.first(where: { $0.attributes.anchorID == anchorID }) {
            Task { await current.update(content) }
        } else {
            do {
                _ = try Activity<KLeaveActivityAttributes>.request(
                    attributes: KLeaveActivityAttributes(anchorID: anchorID, title: title),
                    content: content, pushType: nil)
            } catch {
                // Live-Aktivitaeten koennen abgelehnt werden (Berechtigung, SideStore). Der Aufbruch in der App geht trotzdem.
            }
        }
    }

    static func endAll() {
        for activity in Activity<KLeaveActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .after(Date().addingTimeInterval(15 * 60))) }
        }
    }

    /// 4.4: Bin da beendet nur die Aktivität dieses Ankers, sofort.
    static func end(anchorID: String) {
        for activity in Activity<KLeaveActivityAttributes>.activities where activity.attributes.anchorID == anchorID {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    static var running: Bool { !Activity<KLeaveActivityAttributes>.activities.isEmpty }
}
