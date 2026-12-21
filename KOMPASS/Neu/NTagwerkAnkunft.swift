import SwiftUI
import CoreLocation
import UserNotifications

// 4.4: Ankommen beim Termin.
// „Bin da“ beendet für diesen Termin alle Los-Meldungen und die Live-Aktivität.
// Mit Standort „Immer“ merkt Anchor selbst, wenn du an der Adresse bist (etwa 150 m), und fragt nach.
// Gespeichert wird nur, bei welchem Anker du heute angekommen bist (kompass.n.tw.arrived.v1), keine Orte.

enum NTWArrival {
    static let key = "kompass.n.tw.arrived.v1"            // ["ankerID|tag"]
    static let detectKey = "kompass.n.tw.arriveDetect.v1" // Ankommen automatisch erkennen
    static let changed = Notification.Name("kompass.n.tw.arrivedChanged")

    static let leaveCategory = "kompass.n.leave.v1"
    static let arriveCategory = "kompass.n.arrive.v1"
    static let arrivedAction = "kompass.n.leave.arrived"
    static let notYetAction = "kompass.n.arrive.notyet"

    private static func entry(_ anchorID: String, _ day: Date) -> String { "\(anchorID)|\(TWTime.dayKey(day))" }

    static func isArrived(_ anchorID: String, day: Date = Date()) -> Bool {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(entry(anchorID, day))
    }

    /// Bin da: merken, Los-Meldungen und Live-Aktivität für diesen Anker beenden.
    @MainActor static func mark(_ anchorID: String) {
        var list = (UserDefaults.standard.stringArray(forKey: key) ?? [])
        // Nur die letzten Tage behalten
        let keep = Set((0...2).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) }.map { TWTime.dayKey($0) })
        list = list.filter { keep.contains(String($0.split(separator: "|").last ?? "")) }
        let e = entry(anchorID, Date())
        if !list.contains(e) { list.append(e) }
        UserDefaults.standard.set(list, forKey: key)

        let center = UNUserNotificationCenter.current()
        var ids = ["kompass.n.tw.leave.\(anchorID).go", "kompass.n.tw.leave.\(anchorID).prep", "kompass.n.arrive.\(anchorID)"]
        if anchorID.hasPrefix("cal-") {
            let uuid = String(anchorID.dropFirst(4))
            ids += ["kompass.n.transition.\(uuid).a", "kompass.n.transition.\(uuid).b"]
        }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
        KLeaveLiveActivity.end(anchorID: anchorID)
        NTWGeofence.shared.stop(anchorID)
        NHaptic.tap()
        NotificationCenter.default.post(name: changed, object: anchorID)
    }

    /// Doch nicht da: zurücknehmen, Meldungen neu planen.
    @MainActor static func undo(_ anchorID: String) {
        let e = entry(anchorID, Date())
        let list = (UserDefaults.standard.stringArray(forKey: key) ?? []).filter { $0 != e }
        UserDefaults.standard.set(list, forKey: key)
        NotificationCenter.default.post(name: changed, object: anchorID)
        NTravel.scheduleAll()
        NTWGeofence.shared.refresh()
    }

    static var detect: Bool { UserDefaults.standard.bool(forKey: detectKey) }

    /// Knöpfe in den Mitteilungen. Vorhandene Kategorien bleiben.
    static func registerCategories() {
        let arrived = UNNotificationAction(identifier: arrivedAction, title: "Bin da", options: [])
        let notYet = UNNotificationAction(identifier: notYetAction, title: "Noch nicht", options: [])
        let leave = UNNotificationCategory(identifier: leaveCategory, actions: [arrived], intentIdentifiers: [], options: [])
        let arrive = UNNotificationCategory(identifier: arriveCategory, actions: [arrived, notYet], intentIdentifiers: [], options: [])
        let center = UNUserNotificationCenter.current()
        center.getNotificationCategories { existing in
            var all = existing.filter { $0.identifier != leaveCategory && $0.identifier != arriveCategory }
            all.insert(leave)
            all.insert(arrive)
            center.setNotificationCategories(all)
        }
    }
}

// MARK: - Ankommen erkennen

/// Beobachtet die Adressen der nächsten Termine heute (höchstens 5, Umkreis 150 m).
/// Braucht Standort „Immer“. iOS weckt Anchor beim Ankommen auch im Hintergrund.
@MainActor
final class NTWGeofence: NSObject, CLLocationManagerDelegate {
    static let shared = NTWGeofence()
    private let manager = CLLocationManager()
    private let prefix = "kompass.arrive."
    private var titles: [String: (String, Date)] = [:]   // Anker-ID -> (Titel, Beginn)

    override init() {
        super.init()
        manager.delegate = self
    }

    var authorization: CLAuthorizationStatus { manager.authorizationStatus }

    /// Beim Einschalten: erst „Beim Verwenden“, dann „Immer“ anfragen.
    func requestAlways() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: manager.requestAlwaysAuthorization()
        default: break
        }
    }

    func stop(_ anchorID: String) {
        for r in manager.monitoredRegions where r.identifier == prefix + anchorID { manager.stopMonitoring(for: r) }
    }

    private func stopAll() {
        for r in manager.monitoredRegions where r.identifier.hasPrefix(prefix) { manager.stopMonitoring(for: r) }
    }

    /// Orte der nächsten Anker neu setzen. Läuft beim Öffnen und nach Planänderungen.
    func refresh() {
        guard NTWArrival.detect, !NVariante.freunde,
              manager.authorizationStatus == .authorizedAlways,
              CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { stopAll(); return }
        let now = Date()
        let nowMinute = TWTime.minuteOfDay(now)
        let upcoming = NTWToday.anchors(on: now)
            .filter { !$0.hidden && !$0.byOther && $0.minute + 30 > nowMinute && !NTWArrival.isArrived($0.id) }
            .prefix(5)
        Task {
            var wanted: [String: CLLocationCoordinate2D] = [:]
            var info: [String: (String, Date)] = [:]
            for a in upcoming {
                guard let c = await Self.coordinate(of: a) else { continue }
                wanted[a.id] = c
                info[a.id] = (a.title, NTWToday.date(a.minute))
            }
            titles = info
            for r in manager.monitoredRegions where r.identifier.hasPrefix(prefix) {
                if wanted[String(r.identifier.dropFirst(prefix.count))] == nil { manager.stopMonitoring(for: r) }
            }
            let active = Set(manager.monitoredRegions.map(\.identifier))
            for (id, c) in wanted where !active.contains(prefix + id) {
                let region = CLCircularRegion(center: c, radius: 150, identifier: prefix + id)
                region.notifyOnEntry = true
                region.notifyOnExit = false
                manager.startMonitoring(for: region)
            }
        }
    }

    /// Wo ist der Anker? Kalender-Ort, Adresse des Ankers oder des Nebenjobs.
    static func coordinate(of a: TWDayAnchor) async -> CLLocationCoordinate2D? {
        let setup = TWStore.shared.setup
        switch a.source {
        case .calendar:
            guard a.id.hasPrefix("cal-"), let uuid = UUID(uuidString: String(a.id.dropFirst(4))),
                  let e = NAppleCalendar.shared.event(uuid) else { return nil }
            if let c = e.coordinate { return c }
            return e.location.isEmpty ? nil : await TWTravel.shared.coordinate(for: e.location)
        case .work:
            guard let b = setup.bookings.first(where: { $0.id.uuidString == a.id }),
                  let q = setup.quotas.first(where: { $0.id == b.quotaID }),
                  let addr = q.address, !addr.isEmpty else { return nil }
            return await TWTravel.shared.coordinate(for: addr)
        case .routine:
            guard let t = a.templateID, let anchor = setup.anchors.first(where: { $0.id == t }),
                  !anchor.isHome, let addr = anchor.address, !addr.isEmpty else { return nil }
            return await TWTravel.shared.coordinate(for: addr)
        case .termin:
            return nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let id = region.identifier
        Task { @MainActor in self.entered(id) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            // Nach „Beim Verwenden“ direkt nach „Immer“ fragen, wenn das Erkennen an ist
            if status == .authorizedWhenInUse && NTWArrival.detect { manager.requestAlwaysAuthorization() }
            self.refresh()
        }
    }

    private func entered(_ identifier: String) {
        guard identifier.hasPrefix(prefix) else { return }
        let anchorID = String(identifier.dropFirst(prefix.count))
        guard !NTWArrival.isArrived(anchorID) else { return }
        // Nach einem Neustart im Hintergrund kennt Anchor den Titel evtl. noch nicht
        let known = titles[anchorID] ?? NTWToday.anchors(on: Date()).first { $0.id == anchorID }.map { ($0.title, NTWToday.date($0.minute)) }
        guard let known else { return }
        let (title, start) = known
        // Nur rund um den Termin fragen (ab 90 Min vorher bis 30 Min nach Beginn)
        let now = Date()
        guard now > start.addingTimeInterval(-90 * 60), now < start.addingTimeInterval(30 * 60) else { return }
        let content = UNMutableNotificationContent()
        content.title = "Bist du da? \(title)"
        content.body = "Du bist an der Adresse. Ein Tipp auf „Bin da“, dann ist Ruhe."
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = NTWArrival.arriveCategory
        content.userInfo = ["anchor": anchorID, "url": "\(KWidgetConstants.scheme)://aufbruch"]
        NNotify.add(UNNotificationRequest(identifier: "kompass.n.arrive.\(anchorID)", content: content, trigger: nil),
                    priority: .critical)
    }
}

// MARK: - Einstellung

struct NTWArrivalSettings: View {
    @AppStorage(NTWArrival.detectKey) private var detect = false
    @State private var status = NTWGeofence.shared.authorization

    var body: some View {
        Section {
            Toggle("Ankommen erkennen", isOn: $detect)
                .onChange(of: detect) { _, on in
                    if on { NTWGeofence.shared.requestAlways() }
                    NTWGeofence.shared.refresh()
                }
            if detect && status != .authorizedAlways {
                Button("Standort auf „Immer“ stellen") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
        } footer: {
            Text(detect && status != .authorizedAlways
                 ? "Dafür braucht Anchor den Standort „Immer“. Bis dahin geht nur der Knopf „Bin da“."
                 : "Bist du etwa 150 m an der Adresse eines Termins, fragt Anchor „Bist du da?“. Ein Tipp beendet die Los-Meldungen. Orte werden nicht gespeichert.")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            status = NTWGeofence.shared.authorization
        }
    }
}
