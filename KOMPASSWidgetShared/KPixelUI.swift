import SwiftUI

// B222: 8-Bit-Bausteine fuer Widgets, Sperrbildschirm und das NFC-Popup.
// Reine Anzeige. Keine Daten, keine Aktionen.

enum KPal {
    static let night = Color(red: 0.055, green: 0.082, blue: 0.145)
    static let night2 = Color(red: 0.090, green: 0.130, blue: 0.225)
    static let blue = Color(red: 0.31, green: 0.64, blue: 1.0)
    static let orange = Color(red: 1.0, green: 0.48, blue: 0.12)
    static let yellow = Color(red: 1.0, green: 0.79, blue: 0.24)
    static let ink = Color(red: 0.04, green: 0.07, blue: 0.13)
    static let light = Color(red: 0.79, green: 0.84, blue: 0.92)
    static let shade = Color(red: 0.56, green: 0.64, blue: 0.77)
    static let muted = Color(red: 0.62, green: 0.68, blue: 0.80)
    static let green = Color(red: 0.36, green: 0.84, blue: 0.55)
}

enum KPixelKind: String {
    case washer, dryer, dishwasher, compass

    init(device: String) {
        switch device {
        case "Trockner": self = .dryer
        case "Spülmaschine": self = .dishwasher
        default: self = .washer
        }
    }

    var palette: [Character: Color] {
        var colors: [Character: Color] = [
            "o": KPal.ink, "b": KPal.light, "d": KPal.shade, "r": KPal.orange,
            "y": KPal.yellow, "g": KPal.blue, "h": Color(red: 0.75, green: 0.89, blue: 1.0),
            "w": .white
        ]
        if self == .dryer {
            colors["g"] = Color(red: 1.0, green: 0.60, blue: 0.24)
            colors["h"] = Color(red: 1.0, green: 0.86, blue: 0.55)
        }
        return colors
    }

    /// Zwei Bilder fuer die Bewegung (Waesche dreht sich, Dampf steigt).
    func rows(frame: Int) -> [String] {
        let alt = frame % 2 == 1
        switch self {
        case .washer, .dryer:
            let controls = self == .washer ? "obrrbbbbbbyybo" : "obyybbbbbbrrbo"
            let drum: [String] = alt
                ? ["obogggghhggobo", "obogyygggggobo", "obogggggrrgobo", "oboggggggggobo"]
                : ["obogghhggggobo", "oboggggyyggobo", "obogggrrrggobo", "oboggggggggobo"]
            return [
                "................",
                ".oooooooooooooo.",
                ".obbbbbbbbbbbbo.",
                "." + controls + ".",
                ".obbbbbbbbbbbbo.",
                ".obbboooooobbbo.",
                ".obboggggggobbo.",
                "." + drum[0] + ".",
                "." + drum[1] + ".",
                "." + drum[2] + ".",
                "." + drum[3] + ".",
                ".obboggggggobbo.",
                ".obbboooooobbbo.",
                ".obbbbbbbbbbbbo.",
                ".oooooooooooooo.",
                "..oo........oo.."
            ]
        case .dishwasher:
            let plates: [String] = alt
                ? ["obogghhgghhobo", "obogddggddgobo"]
                : ["obohhgghhggobo", "oboddggddggobo"]
            return [
                "................",
                ".oooooooooooooo.",
                ".obbbbbbbbbbbbo.",
                ".obbyybbbbbrrbo.",
                ".obbbbbbbbbbbbo.",
                ".oboooooooooobo.",
                ".oboggggggggobo.",
                "." + plates[0] + ".",
                "." + plates[1] + ".",
                ".oboggggggggobo.",
                ".oboooooooooobo.",
                ".obbbbbbbbbbbbo.",
                ".obbbddddddbbbo.",
                ".obbbbbbbbbbbbo.",
                ".oooooooooooooo.",
                "..oo........oo.."
            ]
        case .compass:
            return [
                "................",
                "....oooooooo....",
                "..ooobbbbbbooo..",
                ".oobbbbrrbbbboo.",
                ".obbbbbrrbbbbbo.",
                "obbbbbrrrrbbbbbo",
                "obbbbbrrrrbbbbbo",
                "obbbbbbrrbbbbbbo",
                "obbbbbbwwbbbbbbo",
                "obbbbbwwwwbbbbbo",
                "obbbbbwwwwbbbbbo",
                ".obbbbbwwbbbbbo.",
                ".oobbbbwwbbbboo.",
                "..ooobbbbbbooo..",
                "....oooooooo....",
                "................"
            ]
        }
    }
}

/// Zeichnet ein Pixelbild scharf, ohne Weichzeichnen und ohne Haarlinien.
struct KPixelSprite: View {
    let kind: KPixelKind
    var frame: Int = 0
    var body: some View {
        let rows = kind.rows(frame: frame)
        let palette = kind.palette
        Canvas { context, size in
            let columns = rows.map { $0.count }.max() ?? 16
            let cell = min(size.width / CGFloat(columns), size.height / CGFloat(rows.count))
            let offsetX = (size.width - cell * CGFloat(columns)) / 2
            let offsetY = (size.height - cell * CGFloat(rows.count)) / 2
            for (y, row) in rows.enumerated() {
                for (x, character) in row.enumerated() {
                    guard let color = palette[character] else { continue }
                    let x0 = (offsetX + CGFloat(x) * cell).rounded()
                    let x1 = (offsetX + CGFloat(x + 1) * cell).rounded()
                    let y0 = (offsetY + CGFloat(y) * cell).rounded()
                    let y1 = (offsetY + CGFloat(y + 1) * cell).rounded()
                    context.fill(Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)), with: .color(color))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Rahmen mit abgeschnittenen Ecken, wie ein Kasten im Pixelspiel.
enum KPixelClock {
    /// "1:40:00" oder "12:05", wie auf dem Geraet.
    static func text(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%02d:%02d", s / 60, s % 60)
    }
    static func short(_ device: String) -> String {
        switch device {
        case "Waschmaschine": return "WASCHEN"
        case "Trockner": return "TROCKNER"
        case "Spülmaschine": return "SPÜLEN"
        default: return device.uppercased()
        }
    }
}

// MARK: - Gemeinsame Widget-Inhalte (in der Extension und in der Pruefung nutzbar)

/// Link fuer Widgets. In der Bildpruefung (Mac) wird nur der Inhalt gezeichnet.
struct KLink<Content: View>: View {
    let destination: URL
    @ViewBuilder var content: Content
    var body: some View {
        #if KPIXEL_PREVIEW
        content
        #else
        Link(destination: destination) { content }
        #endif
    }
}

enum KWidgetLayout { case small, medium, large }

// MARK: - 3.3 Anchor-Inhalte fuer die Widgets

struct KWDevicesContent: View {
    let timers: [KWidgetTimer]
    let date: Date
    var layout: KWidgetLayout = .medium
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = AWInk(dark: scheme == .dark)
        let devices = ["Waschmaschine", "Trockner", "Spülmaschine"]
        let running = devices.filter { d in timers.first(where: { $0.id == "appliance." + d }).map { $0.endsAt > date } ?? false }.count
        VStack(alignment: .leading, spacing: layout == .small ? 8 : 12) {
            HStack(spacing: 6) {
                AWLogo(size: 15, color: ink.text)
                Text("Geräte").font(.system(size: 14, weight: .bold)).foregroundStyle(ink.text)
                Spacer(minLength: 2)
                Text(running == 0 ? "Alles ruhig" : "\(running) läuft")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(running == 0 ? ink.faint : AW.orangeB)
                    .lineLimit(1)
            }
            HStack(alignment: .top, spacing: layout == .small ? 4 : 10) {
                ForEach(devices, id: \.self) { device in
                    KLink(destination: KWidgetLink.timer(device)) {
                        AWDeviceRing(device: device, timer: timers.first(where: { $0.id == "appliance." + device }),
                                     date: date, ink: ink, size: layout == .small ? 34 : 50, showName: layout != .small)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(layout == .small ? 13 : 16)
    }
}

struct KWOverviewContent: View {
    let snapshot: KWidgetSnapshot?
    let timers: [KWidgetTimer]
    let date: Date
    var layout: KWidgetLayout = .medium
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = AWInk(dark: scheme == .dark)
        let task = snapshot?.nextTask(at: date)
        let appointment = snapshot?.nextAppointment(at: date)
        let pending = snapshot?.medicationPending(at: date) == true && snapshot?.medicationReminderEnabled == true
        let done = snapshot?.lapsDone ?? 0
        let total = max(snapshot?.lapsTotal ?? 0, done)
        VStack(alignment: .leading, spacing: layout == .large ? 12 : 8) {
            HStack(spacing: 6) {
                AWLogo(size: 16, color: ink.text)
                Text("Anchor").font(.system(size: 13, weight: .bold)).foregroundStyle(ink.text)
                Spacer(minLength: 2)
                if layout != .small {
                    Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE"))))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(ink.sub).lineLimit(1)
                }
            }
            if total > 0 { AWDayBar(done: done, total: total, ink: ink, height: layout == .small ? 6 : 7, showCount: layout != .small) }
            VStack(alignment: .leading, spacing: 3) {
                Text(task == nil ? (total > 0 && done >= total ? "Alles geschafft" : "Ruhiger Moment") : "Jetzt dran")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(AW.orangeB)
                Text(task?.title ?? (snapshot == nil ? "Anchor öffnen" : "Gerade nichts fällig"))
                    .font(.system(size: layout == .large ? 24 : (layout == .small ? 17 : 21), weight: .bold))
                    .tracking(-0.4)
                    .foregroundStyle(ink.text)
                    .lineLimit(layout == .small ? 3 : 2)
                    .minimumScaleFactor(0.75)
                if layout != .small, let step = task?.nextStep, !step.isEmpty {
                    Text("Anfangen mit: " + step)
                        .font(.system(size: 12)).foregroundStyle(ink.sub)
                        .lineLimit(layout == .large ? 2 : 1)
                }
            }
            if layout == .large {
                HStack(spacing: 8) {
                    KLink(destination: KWidgetLink.calendar) {
                        chip(icon: "calendar", text: appointment.map {
                            $0.title + " · " + $0.date.formatted(date: .omitted, time: $0.birthday ? .omitted : .shortened)
                        } ?? "Kein Termin", hot: appointment != nil, ink: ink)
                    }
                    if snapshot?.medicationReminderEnabled == true {
                        KLink(destination: KWidgetLink.medication) {
                            chip(icon: pending ? "pills.fill" : "checkmark", text: pending ? "Einnahme offen" : "Eingenommen", hot: pending, ink: ink)
                                .frame(maxWidth: 140)
                        }
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    ForEach(["Waschmaschine", "Trockner", "Spülmaschine"], id: \.self) { device in
                        KLink(destination: KWidgetLink.timer(device)) {
                            AWDeviceRing(device: device, timer: timers.first(where: { $0.id == "appliance." + device }),
                                         date: date, ink: ink, size: 40, showName: false)
                        }
                    }
                }
                .padding(.vertical, 10)
                .background(ink.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            Spacer(minLength: 0)
            if layout == .small {
                AWPill(title: task == nil ? "Öffnen" : "Los", symbol: "arrow.right", ink: ink, height: 34)
            } else {
                HStack(spacing: 8) {
                    KLink(destination: task.map { KWidgetLink.focus($0.id) } ?? KWidgetLink.now) {
                        AWPill(title: task == nil ? "Öffnen" : "Loslegen", symbol: "arrow.right", ink: ink, height: 38)
                    }
                    KLink(destination: KWidgetLink.thought) {
                        AWPill(title: "Gedanke", symbol: "plus", ink: ink, height: 38, filled: false)
                    }
                    .frame(maxWidth: 130)
                }
            }
        }
        .padding(layout == .small ? 13 : 16)
    }

    private func chip(icon: String, text: String, hot: Bool, ink: AWInk) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hot ? AW.orangeB : ink.faint)
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(ink.text).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(ink.card, in: Capsule())
    }
}

/// Hintergrund fuer alle Anchor-Widgets: hell #EEF0F3 oder Tinte, wie die App.
struct KWidgetBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        AWInk(dark: scheme == .dark).back
    }
}
