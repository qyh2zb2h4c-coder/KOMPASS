import SwiftUI
import ImageIO
import UniformTypeIdentifiers

// Stand-ins fuer Teile der App, die nur auf dem iPhone laufen.
struct KTimerRecord: Codable, Identifiable { var id: String; var title: String; var endsAt: Date; var minutes: Int }
enum KTimerStore {
    static let didChange = Notification.Name("kompass.b5.timers.changed")
    static let appliances = ["Waschmaschine", "Spülmaschine", "Trockner"]
    nonisolated(unsafe) static var fake: [String: KTimerRecord] = [:]
    static func record(_ id: String) -> KTimerRecord? { fake[id] }
    static func defaultMinutes(_ device: String) -> Int { device == "Waschmaschine" ? 60 : (device == "Trockner" ? 100 : 65) }
    static func start(id: String, title: String, minutes: Int) async -> Bool { true }
    static func stop(id: String) {}
}
struct KHouseholdTimerView: View { var body: some View { Text("") } }

let out = URL(fileURLWithPath: CommandLine.arguments[1])
var failures = 0
func check(_ ok: Bool, _ name: String) { print((ok ? "ok      " : "FEHLER  ") + name); if !ok { failures += 1 } }

@MainActor func save<V: View>(_ view: V, size: CGSize, name: String) {
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
    renderer.scale = 3
    guard let image = renderer.cgImage else { check(false, "gerendert " + name); return }
    let url = out.appendingPathComponent(name + ".png")
    guard let target = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(target, image, nil)
    check(CGImageDestinationFinalize(target), "gespeichert " + name)
}

@MainActor func widgetCard<V: View>(_ content: V, size: CGSize) -> some View {
    ZStack { KWidgetBackdrop(); content }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .padding(14)
        .background(Color(red: 0.18, green: 0.2, blue: 0.26))
}

@MainActor func run() {
    let now = Date()
    let task = KWidgetTask(id: UUID(), title: "Badezimmer putzen", nextStep: "Blauen WC Reiniger unter den Rand", dueDate: nil, created: now)
    let appt = KWidgetAppointment(id: UUID(), title: "Zahnarzt", date: now.addingTimeInterval(3 * 3600), birthday: false)
    let snap = KWidgetSnapshot(generatedAt: now, tasks: [task], preferredTaskID: nil, appointments: [appt],
                               lastTakenDay: "1970-01-01", medicationReminderEnabled: true,
                               medicationStockAvailable: true, lockShowsTitles: false)
    let timers = [
        KWidgetTimer(id: "appliance.Waschmaschine", title: "Waschmaschine", endsAt: now.addingTimeInterval(41 * 60), minutes: 60),
        KWidgetTimer(id: "appliance.Trockner", title: "Trockner", endsAt: now.addingTimeInterval(-10 * 60), minutes: 100)
    ]
    check(timers[0].progress(at: now) > 0.3 && timers[0].progress(at: now) < 0.4, "Fortschritt Waschmaschine ca. 32 Prozent")
    check(KWidgetLink.timer("Spülmaschine").absoluteString.hasPrefix("kompass://timer/"), "Link Geraet")
    check(URLComponents(url: KWidgetLink.timer("Spülmaschine"), resolvingAgainstBaseURL: false)?.path.removingPercentEncoding == "/Spülmaschine", "Link Umlaut")

    let small = CGSize(width: 158, height: 158), medium = CGSize(width: 338, height: 158), large = CGSize(width: 338, height: 354)
    save(widgetCard(KWOverviewContent(snapshot: snap, timers: timers, date: now, layout: .small), size: small), size: CGSize(width: 186, height: 186), name: "jetzt-klein")
    save(widgetCard(KWOverviewContent(snapshot: snap, timers: timers, date: now, layout: .medium), size: medium), size: CGSize(width: 366, height: 186), name: "jetzt-mittel")
    save(widgetCard(KWOverviewContent(snapshot: snap, timers: timers, date: now, layout: .large), size: large), size: CGSize(width: 366, height: 382), name: "jetzt-gross")
    save(widgetCard(KWOverviewContent(snapshot: nil, timers: [], date: now, layout: .medium), size: medium), size: CGSize(width: 366, height: 186), name: "jetzt-leer")
    save(widgetCard(KWDevicesContent(timers: timers, date: now, layout: .small), size: small), size: CGSize(width: 186, height: 186), name: "geraete-klein")
    save(widgetCard(KWDevicesContent(timers: timers, date: now, layout: .medium), size: medium), size: CGSize(width: 366, height: 186), name: "geraete-mittel")

    KTimerStore.fake["appliance.Waschmaschine"] = KTimerRecord(id: "appliance.Waschmaschine", title: "Waschmaschine", endsAt: now.addingTimeInterval(59 * 60 + 40), minutes: 60)
    save(KApplianceScanView(scan: KApplianceScan(device: "Waschmaschine"), onClose: {}), size: CGSize(width: 390, height: 780), name: "popup-waschen")
    KTimerStore.fake["appliance.Trockner"] = KTimerRecord(id: "appliance.Trockner", title: "Trockner", endsAt: now.addingTimeInterval(95 * 60), minutes: 100)
    save(KApplianceScanView(scan: KApplianceScan(device: "Trockner", notificationsAllowed: false), onClose: {}), size: CGSize(width: 390, height: 780), name: "popup-trockner-ohne-mitteilung")
    save(KApplianceScanView(scan: KApplianceScan(device: "Spülmaschine"), onClose: {}), size: CGSize(width: 390, height: 780), name: "popup-spuelen-frei")
    // Alle Pixelbilder gross, zwei Bilder je Geraet
    let sheet = HStack(spacing: 12) {
        ForEach([KPixelKind.washer, .dryer, .dishwasher, .compass], id: \.rawValue) { kind in
            VStack { ForEach(0..<2, id: \.self) { f in KPixelSprite(kind: kind, frame: f).frame(width: 96, height: 96) } }
        }
    }.padding(16).background(KPix.night)
    save(sheet, size: CGSize(width: 480, height: 240), name: "pixelbilder")
    for kind in [KPixelKind.washer, .dryer, .dishwasher, .compass] {
        for f in 0..<2 {
            let rows = kind.rows(frame: f)
            check(rows.count == 16 && rows.allSatisfy { $0.count == 16 }, "Raster 16x16 \(kind.rawValue) \(f)")
        }
    }
}
MainActor.assumeIsolated { run() }
print(failures == 0 ? "ALLES OK" : "FEHLER: \(failures)")
exit(failures == 0 ? 0 : 1)
