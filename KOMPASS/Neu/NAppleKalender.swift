import SwiftUI
import EventKit
import EventKitUI
import MapKit
import CoreLocation
import CryptoKit

// 2.5: Apple-Kalender live und in beide Richtungen.
// - Liest alle Kalender ausser den abonnierten FCN- und F1-Kalendern (die zeigt die Zentrale).
// - Neue Termine aus KOMPASS landen im Apple-Kalender.
// - Wegzeit kommt aus Apple Karten (die Wegzeit-Angabe des Kalenders gibt Apple nicht frei).
// - Bisherige KOMPASS-Termine bleiben unveraendert erhalten.

struct NCalEvent: Identifiable {
    let id: UUID                 // stabil aus Termin-ID und Beginn (auch fuer Serien)
    let eventID: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let location: String
    let coordinate: CLLocationCoordinate2D?
    let notes: String
    let calendarTitle: String
    let color: CGColor?
    let alarmMinutes: [Int]
    let isBirthday: Bool

    var appointment: KAppointment {
        var a = KAppointment(title: title, start: start, notes: notes)
        a.id = id
        a.appleEventIdentifier = eventID
        a.reminderMinutesBefore = alarmMinutes.first
        return a
    }
}

@MainActor
final class NAppleCalendar: ObservableObject {
    static let shared = NAppleCalendar()

    @Published private(set) var events: [NCalEvent] = []
    @Published private(set) var calendars: [EKCalendar] = []
    @Published private(set) var access = EKEventStore.authorizationStatus(for: .event)
    let store = EKEventStore()

    private let excludedKey = "kompass.n.calExcluded.v1"
    private let defaultsKey = "kompass.n.calDefaultsApplied.v1"
    static let enabledKey = "kompass.n.calLive.v1"
    static let targetKey = "kompass.n.calTarget.v1"
    private var observer: NSObjectProtocol?
    private var byID: [UUID: EKEvent] = [:]

    var enabled: Bool { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }
    var ready: Bool { enabled && (access == .fullAccess || access == .authorized) }

    private init() {
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
    }

    // MARK: Zugriff und Laden

    func start() async {
        access = EKEventStore.authorizationStatus(for: .event)
        if enabled && access == .notDetermined {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            access = granted ? .fullAccess : .denied
        }
        reload()
    }

    func reload() {
        access = EKEventStore.authorizationStatus(for: .event)
        guard ready else { events = []; calendars = []; byID = [:]; return }
        store.refreshSourcesIfNecessary()
        calendars = store.calendars(for: .event).sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
        applyDefaultExclusions()
        let excluded = excludedIDs
        let active = calendars.filter { !excluded.contains($0.calendarIdentifier) }
        guard !active.isEmpty else { events = []; byID = [:]; return }
        let from = Calendar.current.date(byAdding: .day, value: -1, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        let to = Calendar.current.date(byAdding: .day, value: 90, to: Date()) ?? Date()
        let found = store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: active))
        var map: [UUID: EKEvent] = [:]
        events = found.map { e in
            let id = Self.stableID(e.eventIdentifier ?? e.calendarItemIdentifier, e.startDate)
            map[id] = e
            return NCalEvent(id: id, eventID: e.eventIdentifier ?? e.calendarItemIdentifier, title: e.title ?? "Termin",
                             start: e.startDate, end: e.endDate, allDay: e.isAllDay,
                             location: e.structuredLocation?.title ?? e.location ?? "",
                             coordinate: e.structuredLocation?.geoLocation?.coordinate,
                             notes: e.notes ?? "", calendarTitle: e.calendar?.title ?? "",
                             color: e.calendar?.cgColor,
                             alarmMinutes: (e.alarms ?? []).compactMap { $0.absoluteDate == nil ? Int(-$0.relativeOffset / 60) : nil }.filter { $0 >= 0 },
                             isBirthday: e.calendar?.type == .birthday)
        }
        .sorted { $0.start < $1.start }
        byID = map
        NTravelAuto.refresh(events)
    }

    static func stableID(_ eventID: String, _ start: Date) -> UUID {
        let digest = SHA256.hash(data: Data("\(eventID)|\(Int(start.timeIntervalSince1970))".utf8))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    func ekEvent(_ id: UUID) -> EKEvent? { byID[id] }
    func event(_ id: UUID) -> NCalEvent? { events.first { $0.id == id } }
    func isLive(_ id: UUID) -> Bool { byID[id] != nil }

    // MARK: Kalenderauswahl

    var excludedIDs: Set<String> { Set(UserDefaults.standard.stringArray(forKey: excludedKey) ?? []) }

    func setIncluded(_ calendar: EKCalendar, _ on: Bool) {
        var set = excludedIDs
        if on { set.remove(calendar.calendarIdentifier) } else { set.insert(calendar.calendarIdentifier) }
        UserDefaults.standard.set(Array(set), forKey: excludedKey)
        reload()
    }

    /// FCN und F1 sind schon in der Zentrale. Deren Abo-Kalender beim ersten Mal ausblenden.
    private func applyDefaultExclusions() {
        let applied = Set(UserDefaults.standard.stringArray(forKey: defaultsKey) ?? [])
        var excluded = excludedIDs
        var seen = applied
        for c in calendars where !applied.contains(c.calendarIdentifier) {
            seen.insert(c.calendarIdentifier)
            if Self.isSportsFeed(c) { excluded.insert(c.calendarIdentifier) }
        }
        UserDefaults.standard.set(Array(excluded), forKey: excludedKey)
        UserDefaults.standard.set(Array(seen), forKey: defaultsKey)
    }

    static func isSportsFeed(_ c: EKCalendar) -> Bool {
        if NVariante.freunde { return false }   // Freunde-Version hat keine Zentrale: alle Kalender zeigen
        let t = c.title
        let sports = ["Nürnberg", "Nuernberg", "FCN", "1. FC", "Club", "Formel 1", "Formula 1", "F1", "Grand Prix"].contains { t.localizedCaseInsensitiveContains($0) }
        return sports && (c.type == .subscription || !c.allowsContentModifications)
    }

    // MARK: Schreiben

    var writableCalendars: [EKCalendar] {
        calendars.filter { $0.allowsContentModifications && !excludedIDs.contains($0.calendarIdentifier) && $0.type != .birthday }
    }

    var targetCalendar: EKCalendar? {
        if let id = UserDefaults.standard.string(forKey: Self.targetKey), let c = writableCalendars.first(where: { $0.calendarIdentifier == id }) { return c }
        if let d = store.defaultCalendarForNewEvents, d.allowsContentModifications { return d }
        return writableCalendars.first
    }

    /// Legt einen Termin im Apple-Kalender an. Gibt nil zurueck, wenn das nicht geht (dann speichert KOMPASS lokal).
    @discardableResult
    func create(title: String, start: Date, minutes: Int = 60, alarmMinutes: Int? = 60, notes: String = "") -> UUID? {
        guard ready, let calendar = targetCalendar else { return nil }
        let e = EKEvent(eventStore: store)
        e.title = title
        e.startDate = start
        e.endDate = start.addingTimeInterval(Double(minutes * 60))
        e.calendar = calendar
        if !notes.isEmpty { e.notes = notes }
        if let alarmMinutes { e.addAlarm(EKAlarm(relativeOffset: Double(-alarmMinutes * 60))) }
        do {
            try store.save(e, span: .thisEvent, commit: true)
            reload()
            return Self.stableID(e.eventIdentifier ?? "", e.startDate)
        } catch {
            return nil
        }
    }

    /// Kopiert bisherige KOMPASS-Termine in den Apple-Kalender. Die lokalen Termine bleiben erhalten
    /// und werden nur als verknuepft markiert, damit nichts doppelt erscheint.
    func copyLocalAppointments() -> Int {
        guard ready, let calendar = targetCalendar else { return 0 }
        var count = 0
        for item in CalendarStore.shared.entries where item.appleEventIdentifier == nil && !item.isAnnualBirthday && item.start > Date().addingTimeInterval(-86400) {
            let e = EKEvent(eventStore: store)
            e.title = item.title
            e.startDate = item.start
            e.endDate = item.start.addingTimeInterval(3600)
            e.calendar = calendar
            if !item.notes.isEmpty { e.notes = item.notes }
            for m in Set(([item.reminderMinutesBefore].compactMap { $0 }) + item.additionalReminderMinutesBefore) where m >= 0 {
                e.addAlarm(EKAlarm(relativeOffset: Double(-m * 60)))
            }
            guard (try? store.save(e, span: .thisEvent, commit: false)) != nil, let ident = e.eventIdentifier else { continue }
            var linked = item
            linked.appleEventIdentifier = ident
            // Nur die Verknuepfung speichern. KOMPASS-Erinnerungen fuer diesen Termin entfallen,
            // weil der Apple-Kalender jetzt selbst erinnert.
            linked.reminderMinutesBefore = nil
            linked.additionalReminderMinutesBefore = []
            CalendarStore.shared.save(linked)
            count += 1
        }
        try? store.commit()
        reload()
        return count
    }
}

// MARK: - Alle Termine zusammen

@MainActor
enum NCalendarMerge {
    /// Apple-Termine live plus KOMPASS-Termine, ohne Doppelte.
    static var entries: [KAppointment] {
        let apple = NAppleCalendar.shared
        guard apple.ready else { return CalendarStore.shared.entries }
        let liveIDs = Set(apple.events.map(\.eventID))
        let local = CalendarStore.shared.entries.filter { item in
            guard let ident = item.appleEventIdentifier else { return true }
            return !liveIDs.contains(ident)
        }
        return local + apple.events.map(\.appointment)
    }

    static func isAllDay(_ item: KAppointment) -> Bool { NAppleCalendar.shared.event(item.id)?.allDay ?? false }
}

// MARK: - Wegzeit aus Apple Karten

@MainActor
enum NTravelAuto {
    static let modeKey = "kompass.n.travelMode.v1"   // auto, transit, walk
    private static let cacheKey = "kompass.n.travelAuto.v1"   // [id: [Minuten, berechnet]]
    private static let location = NLocation()

    static var mode: String { UserDefaults.standard.string(forKey: modeKey) ?? "auto" }

    static func minutes(_ id: UUID) -> Int? {
        guard let cache = UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: [Double]], let v = cache[id.uuidString], v.count == 2 else { return nil }
        return Int(v[0])
    }

    /// Fuer Termine in den naechsten 24 Stunden mit Ort: Fahrzeit holen, hoechstens alle 30 Minuten.
    static func refresh(_ events: [NCalEvent]) {
        let now = Date()
        let due = events.filter { !$0.allDay && !$0.location.isEmpty && $0.start > now && $0.start < now.addingTimeInterval(24 * 3600) }
        guard !due.isEmpty else { return }
        Task {
            guard let here = await location.current() else { return }
            var cache = (UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: [Double]]) ?? [:]
            for e in due {
                if let v = cache[e.id.uuidString], v.count == 2, now.timeIntervalSince1970 - v[1] < 1800 { continue }
                guard let target = await destination(e) else { continue }
                let request = MKDirections.Request()
                request.source = MKMapItem(placemark: MKPlacemark(coordinate: here))
                request.destination = target
                request.transportType = mode == "transit" ? .transit : (mode == "walk" ? .walking : .automobile)
                request.arrivalDate = e.start
                guard let eta = try? await MKDirections(request: request).calculateETA() else { continue }
                // Auf 5 Minuten aufrunden, plus 5 Minuten Puffer zum Ankommen
                let m = Int((eta.expectedTravelTime / 60 / 5).rounded(.up)) * 5 + 5
                cache[e.id.uuidString] = [Double(m), now.timeIntervalSince1970]
            }
            UserDefaults.standard.set(cache, forKey: cacheKey)
            NotificationCenter.default.post(name: changed, object: nil)
            for e in due { await NTravel.schedule(e.appointment) }
        }
    }

    static let changed = Notification.Name("kompass.n.travelAutoChanged")

    private static func destination(_ e: NCalEvent) async -> MKMapItem? {
        if let c = e.coordinate { return MKMapItem(placemark: MKPlacemark(coordinate: c)) }
        let geocoder = CLGeocoder()
        guard let placemark = try? await geocoder.geocodeAddressString(e.location).first else { return nil }
        return MKMapItem(placemark: MKPlacemark(placemark: placemark))
    }
}

/// Einmaliger Standortabruf, nur waehrend die App benutzt wird.
@MainActor
final class NLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocationCoordinate2D?, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func current() async -> CLLocationCoordinate2D? {
        switch manager.authorizationStatus {
        case .denied, .restricted: return nil
        case .notDetermined: manager.requestWhenInUseAuthorization()
        default: break
        }
        return await withCheckedContinuation { c in
            waiting.append(c)
            if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways { manager.requestLocation() }
        }
    }

    private func finish(_ value: CLLocationCoordinate2D?) {
        let list = waiting; waiting = []
        list.forEach { $0.resume(returning: value) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let c = locations.last?.coordinate
        Task { @MainActor in self.finish(c) }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                if !self.waiting.isEmpty { self.manager.requestLocation() }
            } else if status == .denied || status == .restricted {
                self.finish(nil)
            }
        }
    }
}

// MARK: - System-Ansichten fuer Apple-Termine

/// Zeigt einen Apple-Termin in der System-Ansicht. Bearbeiten (inkl. Wegzeit) geht dort direkt.
struct NEventView: UIViewControllerRepresentable {
    let event: EKEvent
    var close: () -> Void

    func makeUIViewController(context: Context) -> UINavigationController {
        let vc = EKEventViewController()
        vc.event = event
        vc.allowsEditing = true
        vc.allowsCalendarPreview = true
        vc.delegate = context.coordinator
        vc.navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { _ in close() })
        return UINavigationController(rootViewController: vc)
    }
    func updateUIViewController(_ controller: UINavigationController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(close: close) }

    final class Coordinator: NSObject, EKEventViewDelegate {
        let close: () -> Void
        init(close: @escaping () -> Void) { self.close = close }
        func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction) { close() }
    }
}

/// Neuer Termin mit dem Apple-Editor (Ort, Wegzeit, Erinnerungen, Wiederholung).
struct NEventEditor: UIViewControllerRepresentable {
    var start: Date = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
    var close: () -> Void

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let vc = EKEventEditViewController()
        let apple = NAppleCalendar.shared
        vc.eventStore = apple.store
        let e = EKEvent(eventStore: apple.store)
        e.startDate = start
        e.endDate = start.addingTimeInterval(3600)
        e.calendar = apple.targetCalendar
        e.addAlarm(EKAlarm(relativeOffset: -3600))
        vc.event = e
        vc.editViewDelegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(close: close) }

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let close: () -> Void
        init(close: @escaping () -> Void) { self.close = close }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            Task { @MainActor in NAppleCalendar.shared.reload() }
            close()
        }
    }
}

/// Entscheidet, welche Detailansicht ein Termin bekommt.
struct NAppointmentSheet: View {
    let item: KAppointment
    var close: () -> Void

    var body: some View {
        if let e = NAppleCalendar.shared.ekEvent(item.id) {
            NEventView(event: e, close: close).ignoresSafeArea()
        } else {
            NavigationStack { AppointmentDetailView(id: item.id) }
        }
    }
}

/// Termin anlegen: mit Apple-Kalender der System-Editor, sonst wie bisher.
struct NNewAppointmentSheet: View {
    @ObservedObject private var apple = NAppleCalendar.shared
    var close: () -> Void
    var body: some View {
        if apple.ready, apple.targetCalendar != nil {
            NEventEditor(close: close).ignoresSafeArea()
        } else {
            AppointmentEditSheet(existing: nil)
        }
    }
}

// MARK: - Einstellungen

struct NCalendarSettings: View {
    @ObservedObject private var apple = NAppleCalendar.shared
    @AppStorage(NAppleCalendar.enabledKey) private var live = true
    @AppStorage(NAppleCalendar.targetKey) private var target = ""
    @AppStorage(NTravelAuto.modeKey) private var mode = "auto"
    @State private var copied: Int?
    @State private var confirmCopy = false

    var body: some View {
        List {
            Section {
                Toggle("Apple-Kalender live anzeigen", isOn: $live)
                    .onChange(of: live) { _, _ in Task { await apple.start() } }
            } footer: {
                Text(apple.access == .denied ? "Kein Zugriff. Erlaube ihn in iOS unter Einstellungen → Apps → Anchor → Kalender."
                     : "Anchor zeigt deine Apple-Termine immer aktuell. Neue Termine aus Anchor landen im Apple-Kalender.")
            }
            if apple.ready {
                Section("Kalender") {
                    ForEach(apple.calendars, id: \.calendarIdentifier) { c in
                        Toggle(isOn: Binding(get: { !apple.excludedIDs.contains(c.calendarIdentifier) }, set: { apple.setIncluded(c, $0) })) {
                            HStack(spacing: 10) {
                                Circle().fill(Color(cgColor: c.cgColor)).frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(c.title)
                                    if NAppleCalendar.isSportsFeed(c) { Text("Sportkalender, anfangs ausgeblendet").font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                        }
                    }
                }
                Section("Neue Termine speichern in") {
                    Picker("Kalender", selection: $target) {
                        Text("Standard").tag("")
                        ForEach(apple.writableCalendars, id: \.calendarIdentifier) { c in Text(c.title).tag(c.calendarIdentifier) }
                    }
                }
                Section {
                    Picker("Unterwegs mit", selection: $mode) {
                        Text("Auto").tag("auto")
                        Text("Bus und Bahn").tag("transit")
                        Text("Zu Fuß").tag("walk")
                    }
                } header: { Text("Wegzeit") } footer: {
                    Text("Für Termine mit Ort berechnet Apple Karten die Wegzeit von deinem Standort, plus 5 Minuten Puffer. Daraus wird „Losgehen um“ mit zwei leisen Vorwarnungen.")
                }
                let local = CalendarStore.shared.entries.filter { $0.appleEventIdentifier == nil && !$0.isAnnualBirthday && $0.start > Date() }
                if !local.isEmpty {
                    Section {
                        Button("\(local.count) Anchor-Termine in den Apple-Kalender kopieren") { confirmCopy = true }
                    } footer: {
                        Text(copied.map { "\($0) Termine kopiert. Sie bleiben auch in Anchor gespeichert." } ?? "Die Termine bleiben zusätzlich in Anchor gespeichert, erscheinen aber nur einmal.")
                    }
                }
            }
        }
        .navigationTitle("Apple-Kalender")
        .task { await apple.start() }
        .confirmationDialog("Termine in den Apple-Kalender kopieren?", isPresented: $confirmCopy, titleVisibility: .visible) {
            Button("Kopieren") { copied = apple.copyLocalAppointments() }
            Button("Abbrechen", role: .cancel) {}
        } message: { Text("Danach erinnert der Apple-Kalender an diese Termine, nicht mehr Anchor.") }
    }
}
