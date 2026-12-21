import SwiftUI
import MapKit
import CoreLocation
import BackgroundTasks

// 4.3 Fusion Phase 4: Unterwegs aus Tagwerk.
// Besorgungen und Ausflüge mit Halten, Fahrzeit mit Verkehr (Apple Karten), Wetter (Open-Meteo, kostenlos,
// ohne Konto), Kleidung, „Habe ich alles?“ und Öffnungszeiten. Die Fahrzeit wird im Hintergrund aufgefrischt.
// Zuhause-Adresse und Orte stehen nur in deinen Daten, nie im Code.

struct TWPlaceHit: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var address: String
    var lat: Double
    var lon: Double
    var km: Double? = nil

    var distanceText: String? {
        guard let km else { return nil }
        return km < 1 ? "\(Int((km * 1000 / 50).rounded()) * 50) m" : String(format: "%.1f km", km).replacingOccurrences(of: ".", with: ",")
    }
}

// MARK: - Fahrzeit und Orte

@MainActor
final class TWTravel {
    static let shared = TWTravel()
    private let geocoder = CLGeocoder()
    private var placeCache: [String: CLLocationCoordinate2D] = [:]
    private let location = NLocation()

    func coordinate(for address: String) async -> CLLocationCoordinate2D? {
        let key = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        if let c = placeCache[key] { return c }
        if let c = try? await geocoder.geocodeAddressString(address).first?.location?.coordinate {
            placeCache[key] = c
            return c
        }
        if let hit = await search(address, near: nil).first {
            let c = CLLocationCoordinate2D(latitude: hit.lat, longitude: hit.lon)
            placeCache[key] = c
            return c
        }
        return nil
    }

    /// 4.4: Wo bin ich gerade? (nur abrufen, nichts speichern)
    func current() async -> CLLocationCoordinate2D? { await location.current() }

    /// Zuhause: eingetragene Adresse, sonst der aktuelle Standort.
    func home() async -> CLLocationCoordinate2D? {
        if let a = TWStore.shared.setup.prefs.homeAddress, !a.trimmingCharacters(in: .whitespaces).isEmpty,
           let c = await coordinate(for: a) { return c }
        return await location.current()
    }

    func search(_ query: String, near: CLLocationCoordinate2D?, radiusKm: Double = 30, limit: Int = 8) async -> [TWPlaceHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = q
        req.resultTypes = [.pointOfInterest, .address]
        if let near {
            req.region = MKCoordinateRegion(center: near, latitudinalMeters: radiusKm * 1000, longitudinalMeters: radiusKm * 1000)
        }
        guard let resp = try? await MKLocalSearch(request: req).start() else { return [] }
        var hits: [TWPlaceHit] = resp.mapItems.map { item in
            let c = item.placemark.coordinate
            var h = TWPlaceHit(name: item.name ?? q, address: item.placemark.title ?? "", lat: c.latitude, lon: c.longitude)
            if let near {
                h.km = CLLocation(latitude: c.latitude, longitude: c.longitude)
                    .distance(from: CLLocation(latitude: near.latitude, longitude: near.longitude)) / 1000
            }
            return h
        }
        if near != nil {
            hits = hits.filter { ($0.km ?? 0) <= radiusKm }
            hits.sort { ($0.km ?? 0) < ($1.km ?? 0) }
        }
        return Array(hits.prefix(limit))
    }

    /// Fahrzeit mit Verkehr in Minuten (aufgerundet).
    func drive(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D, departure: Date) async -> Int? {
        let req = MKDirections.Request()
        req.source = MKMapItem(placemark: MKPlacemark(coordinate: from))
        req.destination = MKMapItem(placemark: MKPlacemark(coordinate: to))
        req.transportType = .automobile
        req.departureDate = max(departure, Date())
        guard let eta = try? await MKDirections(request: req).calculateETA() else { return nil }
        return Int((eta.expectedTravelTime / 60).rounded(.up))
    }
}

// MARK: - Wetter

struct TWWeatherHour: Codable, Hashable {
    var time: Date
    var temp: Double
    var feels: Double
    var rainProb: Int
    var precip: Double
    var code: Int
    var wind: Double
}

@MainActor
final class TWWeather: ObservableObject {
    static let shared = TWWeather()
    private static let key = "kompass.n.tw.weather.v1"
    private static let atKey = "kompass.n.tw.weatherAt.v1"

    @Published var hours: [TWWeatherHour] = []
    @Published var updated: Date? = nil
    private var loading = false

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([TWWeatherHour].self, from: data) {
            hours = saved
            updated = UserDefaults.standard.object(forKey: Self.atKey) as? Date
        }
    }

    func refresh(force: Bool = false) async {
        if !force, let u = updated, Date().timeIntervalSince(u) < 1800, !hours.isEmpty { return }
        guard !loading, let c = await TWTravel.shared.home() else { return }
        loading = true
        defer { loading = false }
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        comps.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.3f", c.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.3f", c.longitude)),
            URLQueryItem(name: "hourly", value: "temperature_2m,apparent_temperature,precipitation_probability,precipitation,weather_code,wind_speed_10m"),
            URLQueryItem(name: "timezone", value: "Europe/Berlin"),
            URLQueryItem(name: "forecast_days", value: "3"),
            URLQueryItem(name: "wind_speed_unit", value: "kmh")
        ]
        guard let url = comps.url, let (data, resp) = try? await URLSession.shared.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let om = try? JSONDecoder().decode(TWOMResponse.self, from: data) else { return }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Berlin")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let h = om.hourly
        var list: [TWWeatherHour] = []
        for (i, s) in h.time.enumerated() {
            guard let d = f.date(from: s), i < h.temperature_2m.count, let t = h.temperature_2m[i] else { continue }
            func at<T>(_ a: [T?]?) -> T? { guard let a, i < a.count else { return nil }; return a[i] }
            list.append(TWWeatherHour(time: d, temp: t, feels: at(h.apparent_temperature) ?? t,
                                      rainProb: at(h.precipitation_probability) ?? 0, precip: at(h.precipitation) ?? 0,
                                      code: at(h.weather_code) ?? 3, wind: at(h.wind_speed_10m) ?? 0))
        }
        guard !list.isEmpty else { return }
        hours = list
        updated = Date()
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: Self.key)
            UserDefaults.standard.set(updated, forKey: Self.atKey)
        }
    }

    /// Wetter von from bis to (Minuten des Tages) an einem Tag.
    func summary(_ day: Date, from: Int, to: Int) -> TWWeatherSummary? {
        let cal = Calendar.twGerman
        let base = cal.startOfDay(for: day)
        let start = base.addingTimeInterval(TimeInterval(from * 60))
        let end = base.addingTimeInterval(TimeInterval(max(to, from + 60) * 60))
        let list = hours.filter { $0.time >= start.addingTimeInterval(-3599) && $0.time < end }
        guard let first = list.first else { return nil }
        let worst = list.max { TWWeatherText.severity($0.code) < TWWeatherText.severity($1.code) } ?? first
        return TWWeatherSummary(temp: first.temp, feels: list.map(\.feels).min() ?? first.feels,
                                rainProb: list.map(\.rainProb).max() ?? 0, precip: list.map(\.precip).max() ?? 0,
                                code: worst.code, wind: list.map(\.wind).max() ?? 0)
    }
}

private struct TWOMResponse: Decodable {
    struct Hourly: Decodable {
        var time: [String]
        var temperature_2m: [Double?]
        var apparent_temperature: [Double?]?
        var precipitation_probability: [Int?]?
        var precipitation: [Double?]?
        var weather_code: [Int?]?
        var wind_speed_10m: [Double?]?
    }
    var hourly: Hourly
}

// MARK: - Auffrischen (beim Öffnen und im Hintergrund)

@MainActor
enum TWUnterwegs {
    static let taskID = "de.kompass.privat.app.travel"
    private static var running = false

    static func tasks() -> [TaskItem] { KWidgetRuntimeState.current?.tasks ?? [] }

    /// Ausflüge und Besorgungen mit fester Ankunft werden zu Ankern des Tages.
    static func tripAnchors(on day: Date) -> [TWDayAnchor] {
        let cal = Calendar.current
        let cache = TWStore.shared.travelCache
        return tasks().compactMap { t -> TWDayAnchor? in
            guard t.isTrip, !t.done, let minute = t.plannedMinute, let d = t.plannedDay, cal.isDate(d, inSameDayAs: day),
                  let info = TWKidStore.tripInfo(t, arrive: minute),
                  let p = TWTripMath.plan(info, day: cal.startOfDay(for: day), cache: cache) else { return nil }
            var a = TWDayAnchor(id: "trip-" + t.id.uuidString, title: t.title, minute: minute,
                                travel: p.firstDrive + p.early + p.kidBuffer, duration: max(5, p.homeAt - minute), source: .termin)
            a.drive = p.firstDrive
            a.early = p.early + p.kidBuffer
            a.live = p.firstLive
            a.tripID = t.id
            a.key = "trip|\(t.id)|\(TWTime.dayKey(day))"
            return a
        }
    }

    static func plan(_ t: TaskItem) -> TWTripPlan? {
        guard let day = t.plannedDay, let info = TWKidStore.tripInfo(t, arrive: t.plannedMinute) else { return nil }
        return TWTripMath.plan(info, day: Calendar.twGerman.startOfDay(for: day), cache: TWStore.shared.travelCache)
    }

    /// Sucht für Halte ohne Ort die passende Stelle in Apple Karten, nahe am Halt davor.
    static func resolveStops(_ state: AppState) async {
        let home = await TWTravel.shared.home()
        // 4.4: Fahrzeit ab dem aktuellen Standort, wenn du gerade nicht zu Hause bist
        // (für Termine in den nächsten 3 Stunden; sonst ab Zuhause)
        let here = await TWTravel.shared.current()
        func origin(_ arrive: Date) -> CLLocationCoordinate2D? {
            guard let home else { return here }
            guard let here, arrive.timeIntervalSinceNow < 3 * 3600 else { return home }
            let away = CLLocation(latitude: here.latitude, longitude: here.longitude)
                .distance(from: CLLocation(latitude: home.latitude, longitude: home.longitude))
            return away > 300 ? here : home
        }
        for t in state.tasks where t.isTrip && !t.done {
            var stops = t.tripStops ?? []
            var near = home
            var changed = false
            for i in stops.indices {
                if stops[i].isResolved, let lat = stops[i].lat, let lon = stops[i].lon {
                    near = CLLocationCoordinate2D(latitude: lat, longitude: lon); continue
                }
                if let hit = await TWTravel.shared.search(stops[i].query, near: near, radiusKm: 60, limit: 1).first {
                    stops[i].address = hit.address
                    stops[i].lat = hit.lat
                    stops[i].lon = hit.lon
                    stops[i].mapName = hit.name
                    stops[i].resolvedFor = stops[i].place
                    near = CLLocationCoordinate2D(latitude: hit.lat, longitude: hit.lon)
                    changed = true
                }
            }
            if changed, let i = state.tasks.firstIndex(where: { $0.id == t.id }) { state.tasks[i].tripStops = stops }
        }
    }

    /// Fahrzeiten für Anker mit Adresse und für Ausflüge heute und morgen.
    static func refresh() async {
        guard !NVariante.freunde, !running else { return }
        running = true
        defer { running = false }
        let store = TWStore.shared
        var cache = store.travelCache
        let cal = Calendar.twGerman
        let today = cal.startOfDay(for: Date())
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today
        let home = await TWTravel.shared.home()
        if let state = KWidgetRuntimeState.current { await resolveStops(state) }
        for day in [today, tomorrow] {
            // Eigene Anker mit Adresse
            for a in store.setup.anchors where store.setup.applies(a, day) && !a.isHome {
                guard let addr = a.address, !addr.isEmpty, let dest = await TWTravel.shared.coordinate(for: addr) else { continue }
                let key = TWSetup.routineKey(a.id, day)
                let minute = store.setup.overrides[key]?.minute ?? a.minute(on: day)
                let arrive = day.addingTimeInterval(TimeInterval(minute * 60))
                guard arrive > Date(), let from = origin(arrive) else { continue }
                let depart = arrive.addingTimeInterval(-Double((cache[key] ?? a.travel) + (a.earlyMinutes ?? 5)) * 60)
                if let m = await TWTravel.shared.drive(from: from, to: dest, departure: depart) { cache[key] = m }
            }
            // 4.4: Arbeit und Nebenjob (auch Clocki-Schichten) mit Adresse bekommen jetzt auch Live-Fahrzeit
            for b in store.setup.bookings where cal.isDate(b.day, inSameDayAs: day) && !store.setup.isOff(on: day) {
                guard let q = store.setup.quotas.first(where: { $0.id == b.quotaID }),
                      let addr = q.address, !addr.isEmpty,
                      let dest = await TWTravel.shared.coordinate(for: addr) else { continue }
                let key = "job|\(b.id)"
                let minute = store.setup.overrides[key]?.minute ?? b.minute
                let arrive = day.addingTimeInterval(TimeInterval(minute * 60))
                guard arrive > Date(), let from = origin(arrive) else { continue }
                let depart = arrive.addingTimeInterval(-Double((cache[key] ?? q.travel) + 5) * 60)
                if let m = await TWTravel.shared.drive(from: from, to: dest, departure: depart) { cache[key] = m }
            }
            // Ausflüge und Besorgungen
            for t in tasks() where t.isTrip && !t.done && t.plannedMinute != nil && (t.plannedDay.map { cal.isDate($0, inSameDayAs: day) } ?? false) {
                guard let info = TWKidStore.tripInfo(t, arrive: t.plannedMinute),
                      let p = TWTripMath.plan(info, day: day, cache: cache) else { continue }
                let stops = info.stops
                func coord(_ s: TWTripStop) -> CLLocationCoordinate2D? {
                    guard let lat = s.lat, let lon = s.lon else { return nil }
                    return CLLocationCoordinate2D(latitude: lat, longitude: lon)
                }
                if let home, let first = coord(stops[0]) {
                    let depart = day.addingTimeInterval(TimeInterval(p.leaveHome * 60))
                    if depart > Date().addingTimeInterval(-600), let m = await TWTravel.shared.drive(from: home, to: first, departure: depart) {
                        cache[TWTripMath.key(t.id, 0, day)] = m
                    }
                }
                for i in stops.indices.dropFirst() {
                    guard let a = coord(stops[i - 1]), let b = coord(stops[i]) else { continue }
                    let depart = day.addingTimeInterval(TimeInterval(p.legs[i - 1].leave * 60))
                    if let m = await TWTravel.shared.drive(from: a, to: b, departure: depart) { cache[TWTripMath.key(t.id, i, day)] = m }
                }
                if let home, let last = stops.last.flatMap(coord) {
                    let depart = day.addingTimeInterval(TimeInterval(p.lastLeave * 60))
                    if let m = await TWTravel.shared.drive(from: last, to: home, departure: depart) { cache[TWTripMath.key(t.id, stops.count, day)] = m }
                }
            }
        }
        if cache != store.travelCache { store.travelCache = cache }
        NTWToday.syncNotes(tasks())
        NTWGeofence.shared.refresh()
        scheduleBackground()
    }

    // MARK: Hintergrund

    static func registerBackground() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
            Task { @MainActor in
                scheduleBackground()
                await refresh()
                task.setTaskCompleted(success: true)
            }
        }
    }

    /// Kurz vor dem nächsten Aufbruch nochmal rechnen. iOS entscheidet selbst, ob und wann.
    static func scheduleBackground() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
        guard let n = NTWToday.next(), let leave = n.leave else { return }
        let at = NTWToday.date(leave).addingTimeInterval(-45 * 60)
        let req = BGAppRefreshTaskRequest(identifier: taskID)
        req.earliestBeginDate = max(at, Date().addingTimeInterval(15 * 60))
        try? BGTaskScheduler.shared.submit(req)
    }
}

// MARK: - Unterwegs-Blatt einer Aufgabe

struct NTWTripSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = TWStore.shared
    @ObservedObject private var weather = TWWeather.shared
    @ObservedObject private var kid = TWKidStore.shared
    let taskID: UUID
    @State private var searchFor: TWStopRef?
    @State private var hours: [UUID: String] = [:]

    private var index: Int? { state.tasks.firstIndex { $0.id == taskID } }

    var body: some View {
        NavigationStack {
            Form {
                if let i = index { content(i) } else { Text("Diese Aufgabe gibt es nicht mehr.") }
            }
            .navigationTitle(index.map { (state.tasks[$0].withKid ?? false) ? "Ausflug" : "Unterwegs" } ?? "Unterwegs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .task { await weather.refresh() }
            .task(id: stopsKey) { await loadHours() }
            .sheet(item: $searchFor) { ref in
                NTWPlaceSearch(initial: ref.query, near: ref.near) { hit in pick(hit, stop: ref.id) }
            }
        }
    }

    private var task: TaskItem? { index.map { state.tasks[$0] } }
    private var stopsKey: String { (task?.tripStops ?? []).map { "\($0.place)|\($0.lat ?? 0)" }.joined() + "\(task?.plannedMinute ?? -1)" }

    @ViewBuilder private func content(_ i: Int) -> some View {
        let t = state.tasks[i]
        let kidName = kid.kidLabel
        Section("Wann") {
            DatePicker("Tag", selection: Binding(get: { t.plannedDay ?? Date() },
                                                 set: { state.tasks[i].plannedDay = Calendar.current.startOfDay(for: $0) }),
                       displayedComponents: .date)
            Toggle("Feste Ankunftszeit", isOn: Binding(get: { t.plannedMinute != nil }, set: { on in
                state.tasks[i].plannedMinute = on ? 10 * 60 : nil
                if on && state.tasks[i].plannedDay == nil { state.tasks[i].plannedDay = Calendar.current.startOfDay(for: Date()) }
                if on { state.tasks[i].afterNap = nil }
            }))
            if let m = t.plannedMinute {
                DatePicker("Ankunft am ersten Halt", selection: Binding(
                    get: { Calendar.current.startOfDay(for: Date()).addingTimeInterval(TimeInterval(m * 60)) },
                    set: { state.tasks[i].plannedMinute = TWTime.minuteOfDay($0) }), displayedComponents: .hourAndMinute)
            }
            if kid.napperOn {
                Toggle("Wenn \(kidName) wach ist", isOn: Binding(get: { t.afterNap == true }, set: { on in
                    state.tasks[i].afterNap = on ? true : nil
                    if on { state.tasks[i].plannedMinute = nil }
                }))
            }
        }

        Section {
            ForEach(Array((t.tripStops ?? []).enumerated()), id: \.element.id) { n, s in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(n + 1)").font(.caption.weight(.heavy)).frame(width: 22, height: 22)
                            .background(Color.orange.opacity(0.3), in: Circle())
                        TextField("Ort oder Adresse", text: stopBinding(i, s.id, \.place)).font(.body.weight(.semibold))
                        Button { searchFor = TWStopRef(id: s.id, query: s.place, near: n > 0 ? coord((t.tripStops ?? [])[n - 1]) : nil) } label: {
                            Image(systemName: "magnifyingglass")
                        }
                        .buttonStyle(.borderless)
                    }
                    if s.isResolved, let a = s.address, !a.isEmpty {
                        Label(a, systemImage: "mappin.and.ellipse").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    TextField("Was dort? z. B. Windeln kaufen", text: stopBinding(i, s.id, \.todo)).font(.subheadline)
                    Stepper("Dort etwa \(s.minutes) Min", value: stopBinding(i, s.id, \.minutes), in: 5...480, step: 5).font(.subheadline)
                    if let h = hours[s.id] { Text(h).font(.caption).foregroundStyle(.secondary) }
                }
            }
            .onDelete { offsets in
                var list = state.tasks[i].tripStops ?? []
                list.remove(atOffsets: offsets)
                state.tasks[i].tripStops = list.isEmpty ? nil : list
            }
            Button { state.tasks[i].tripStops = (t.tripStops ?? []) + [TWTripStop(place: "", minutes: 30)] } label: {
                Label((t.tripStops ?? []).isEmpty ? "Ort hinzufügen" : "Weiteren Halt hinzufügen", systemImage: "plus.circle.fill")
            }
            if t.isTrip {
                Toggle(isOn: Binding(get: { t.withKid ?? false }, set: { state.tasks[i].withKid = $0 ? true : nil })) {
                    Label("Ausflug mit \(kidName)", systemImage: "figure.and.child.holdinghands")
                }
                if t.withKid == true {
                    Picker("\(kidName) ist", selection: Binding(get: { t.kidRide ?? store.setup.prefs.kidRide ?? .wagen },
                                                                set: { state.tasks[i].kidRide = $0 })) {
                        ForEach(TWKidRide.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
        } header: {
            Text((t.tripStops ?? []).count > 1 ? "Wo? Halte in dieser Reihenfolge" : "Wo?")
        } footer: {
            Text("Mit Ort rechnet Anchor die Fahrzeit mit Verkehr und sagt dir, wann du los musst. Mehrere Halte werden eine Runde." + (t.withKid == true ? " Mit \(kidName) plant Anchor 10 Min Puffer je Halt ein." : ""))
        }

        if let p = UnterwegsPlan.of(t) {
            Section("Zeitplan") {
                LabeledContent("Losfahren", value: TWTime.hm(p.leaveHome))
                ForEach(p.legs) { leg in
                    LabeledContent("\(TWTime.hm(leg.arrive)) \(leg.stop.displayName)", value: "Fahrt \(leg.drive) Min" + (leg.live ? "" : " (geschätzt)"))
                }
                LabeledContent("Wieder zu Hause", value: TWTime.hm(p.homeAt))
            }
            if let day = t.plannedDay, let w = weather.summary(day, from: p.leaveHome, to: p.homeAt) {
                Section("Wetter") {
                    Label("\(w.text), \(w.tempText), \(w.feelsText)" + (w.rainProb >= 30 ? ", Regen \(w.rainProb) %" : ""), systemImage: w.symbol)
                    if t.withKid == true {
                        let advice = TWKidWear.advice(w, ride: t.kidRide ?? store.setup.prefs.kidRide ?? .wagen,
                                                      months: TWKidWear.months(store.setup.prefs.kidBirth))
                        Text("Für \(kidName): " + advice.layers.joined(separator: ", ")).font(.subheadline)
                        ForEach(Array(advice.tips.enumerated()), id: \.offset) { _, tip in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tip.0).font(.subheadline.weight(.semibold))
                                Text(tip.1).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            packSection(i, t, feels: t.plannedDay.flatMap { weather.summary($0, from: p.leaveHome, to: p.homeAt)?.feels })
        }
    }

    @ViewBuilder private func packSection(_ i: Int, _ t: TaskItem, feels: Double?) -> some View {
        if let info = TWKidStore.tripInfo(t, arrive: t.plannedMinute) {
            let groups = TWPackList.groups(for: info, prefs: store.setup.prefs, feels: feels,
                                           errands: info.stops.filter { !$0.todo.isEmpty }.count,
                                           memory: store.setup.learned.packMemory)
            ForEach(groups) { g in
                Section(g.title) {
                    ForEach(g.items) { item in
                        let on = (t.packed ?? []).contains(item.title)
                        Button {
                            var list = state.tasks[i].packed ?? []
                            if on { list.removeAll { $0 == item.title } } else { list.append(item.title) }
                            state.tasks[i].packed = list
                            NHaptic.tap()
                        } label: {
                            HStack(alignment: .top) {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.green : Color.secondary)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title).foregroundStyle(.primary)
                                    if !item.note.isEmpty { Text(item.note).font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func coord(_ s: TWTripStop) -> CLLocationCoordinate2D? {
        guard let lat = s.lat, let lon = s.lon else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    private func stopBinding<V>(_ i: Int, _ id: UUID, _ path: WritableKeyPath<TWTripStop, V>) -> Binding<V> {
        Binding(get: {
            let list = state.tasks.indices.contains(i) ? (state.tasks[i].tripStops ?? []) : []
            return (list.first { $0.id == id } ?? TWTripStop(place: ""))[keyPath: path]
        }, set: { value in
            guard state.tasks.indices.contains(i), var list = state.tasks[i].tripStops,
                  let n = list.firstIndex(where: { $0.id == id }) else { return }
            list[n][keyPath: path] = value
            state.tasks[i].tripStops = list
        })
    }

    private func pick(_ hit: TWPlaceHit, stop id: UUID) {
        guard let i = index, var list = state.tasks[i].tripStops, let n = list.firstIndex(where: { $0.id == id }) else { return }
        if list[n].place.trimmingCharacters(in: .whitespaces).isEmpty { list[n].place = hit.name }
        list[n].address = hit.address
        list[n].lat = hit.lat
        list[n].lon = hit.lon
        list[n].mapName = hit.name
        list[n].resolvedFor = list[n].place
        state.tasks[i].tripStops = list
        Task { await TWUnterwegs.refresh() }
    }

    /// Öffnungszeiten je Halt zur geplanten Ankunft (OpenStreetMap, sonst eigener Google-Schlüssel).
    private func loadHours() async {
        guard let t = task, let day = t.plannedDay, let p = UnterwegsPlan.of(t) else { return }
        var out: [UUID: String] = [:]
        for leg in p.legs {
            guard let lat = leg.stop.lat, let lon = leg.stop.lon else { continue }
            if let h = await TWOpeningHoursService.shared.hours(name: leg.stop.mapName ?? leg.stop.place, lat: lat, lon: lon) {
                out[leg.stop.id] = h.check(day, arrive: leg.arrive, stay: leg.stop.minutes).text
            }
        }
        hours = out
    }
}

private enum UnterwegsPlan {
    @MainActor static func of(_ t: TaskItem) -> TWTripPlan? { TWUnterwegs.plan(t) }
}

struct TWStopRef: Identifiable {
    var id: UUID
    var query: String
    var near: CLLocationCoordinate2D?
}

/// Ort in Apple Karten suchen.
struct NTWPlaceSearch: View {
    @Environment(\.dismiss) private var dismiss
    @State var initial: String
    var near: CLLocationCoordinate2D? = nil
    var onPick: (TWPlaceHit) -> Void
    @State private var hits: [TWPlaceHit] = []
    @State private var searching = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("z. B. dm, IKEA, Zoo", text: $initial)
                        .onSubmit { Task { await run() } }
                        .submitLabel(.search)
                }
                if searching { ProgressView() }
                ForEach(hits) { h in
                    Button {
                        onPick(h)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(h.name).foregroundStyle(.primary)
                            Text([h.address, h.distanceText ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Ort suchen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
            .task { await run() }
        }
    }

    private func run() async {
        searching = true
        let base: CLLocationCoordinate2D?
        if let near { base = near } else { base = await TWTravel.shared.home() }
        hits = await TWTravel.shared.search(initial, near: base)
        searching = false
    }
}
