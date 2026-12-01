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
struct KPixelFrame: Shape {
    var notch: CGFloat = 4
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let n = notch
        path.move(to: CGPoint(x: rect.minX + n, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - n, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - n, y: rect.minY + n))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + n))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - n))
        path.addLine(to: CGPoint(x: rect.maxX - n, y: rect.maxY - n))
        path.addLine(to: CGPoint(x: rect.maxX - n, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + n, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + n, y: rect.maxY - n))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - n))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + n))
        path.addLine(to: CGPoint(x: rect.minX + n, y: rect.minY + n))
        path.closeSubpath()
        return path
    }
}

/// Balken aus Bloecken. Kein Prozenttext, kein Druck.
struct KPixelBar: View {
    var progress: Double
    var segments = 12
    var tint: Color = KPal.orange
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<segments, id: \.self) { index in
                Rectangle()
                    .fill(Double(index) < progress * Double(segments) ? tint : KPal.night2)
                    .overlay(Rectangle().stroke(KPal.ink.opacity(0.55), lineWidth: 1))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

struct KPixelButton: View {
    var title: String
    var icon: String
    var filled = true
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10, weight: .black))
            Text(title).font(.system(size: 11, weight: .heavy, design: .monospaced)).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .foregroundStyle(filled ? KPal.ink : Color.white)
        .background(filled ? KPal.orange : KPal.night2, in: KPixelFrame(notch: 3))
        .overlay(KPixelFrame(notch: 3).stroke(filled ? KPal.yellow : KPal.blue.opacity(0.6), lineWidth: 1.5))
    }
}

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

/// Eine Gerätespalte: Sprite, Name, Zeit. Laufende Zeit zaehlt das System selbst.
struct KDeviceColumn: View {
    let device: String
    let timer: KWidgetTimer?
    let date: Date
    var spriteSize: CGFloat = 38
    var showBar = true

    var body: some View {
        let running = timer.map { $0.endsAt > date } ?? false
        let finished = timer.map { $0.endsAt <= date && date.timeIntervalSince($0.endsAt) < 2 * 3600 } ?? false
        VStack(spacing: 4) {
            KPixelSprite(kind: KPixelKind(device: device), frame: running ? Int(date.timeIntervalSince1970 / 2) : 0)
                .frame(width: spriteSize, height: spriteSize)
                .opacity(running || finished ? 1 : 0.5)
            Text(KPixelClock.short(device))
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .foregroundStyle(KPal.muted)
                .lineLimit(1).minimumScaleFactor(0.7)
            if running, let timer {
                Text(timerInterval: date...timer.endsAt, countsDown: true)
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if showBar { KPixelBar(progress: timer.progress(at: date), segments: 8) }
            } else if finished {
                Text("FERTIG")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .foregroundStyle(KPal.green)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if showBar { KPixelBar(progress: 1, segments: 8, tint: KPal.green) }
            } else {
                Text("FREI")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .foregroundStyle(KPal.muted)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if showBar { KPixelBar(progress: 0, segments: 8) }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct KWDevicesContent: View {
    let timers: [KWidgetTimer]
    let date: Date
    var layout: KWidgetLayout = .medium

    var body: some View {
        let devices = ["Waschmaschine", "Trockner", "Spülmaschine"]
        VStack(alignment: .leading, spacing: layout == .small ? 6 : 9) {
            HStack(spacing: 6) {
                KPixelSprite(kind: .compass).frame(width: 15, height: 15)
                Text("GERÄTE").font(.system(size: 11, weight: .heavy, design: .monospaced)).foregroundStyle(.white)
                Spacer()
                Text(runningCount(devices) == 0 ? "ALLES RUHIG" : "\(runningCount(devices)) LÄUFT")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .foregroundStyle(runningCount(devices) == 0 ? KPal.muted : KPal.orange)
            }
            HStack(alignment: .top, spacing: layout == .small ? 2 : 8) {
                ForEach(devices, id: \.self) { device in
                    KLink(destination: KWidgetLink.timer(device)) {
                        KDeviceColumn(device: device,
                                      timer: timers.first(where: { $0.id == "appliance." + device }),
                                      date: date,
                                      spriteSize: layout == .small ? 30 : 44,
                                      showBar: layout != .small)
                    }
                }
            }
            if layout != .small { Spacer(minLength: 0) }
        }
        .padding(layout == .small ? 11 : 14)
    }

    private func runningCount(_ devices: [String]) -> Int {
        devices.filter { device in timers.first(where: { $0.id == "appliance." + device }).map { $0.endsAt > date } ?? false }.count
    }
}

struct KWOverviewContent: View {
    let snapshot: KWidgetSnapshot?
    let timers: [KWidgetTimer]
    let date: Date
    var layout: KWidgetLayout = .medium

    var body: some View {
        let task = snapshot?.nextTask(at: date)
        let appointment = snapshot?.nextAppointment(at: date)
        let pending = snapshot?.medicationPending(at: date) == true
        VStack(alignment: .leading, spacing: layout == .large ? 11 : 7) {
            HStack(spacing: 6) {
                KPixelSprite(kind: .compass).frame(width: 17, height: 17)
                Text("KOMPASS").font(.system(size: 12, weight: .heavy, design: .monospaced)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                if layout != .small {
                    Text(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)).uppercased())
                        .font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundStyle(KPal.muted)
                        .lineLimit(1)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(task == nil ? "RUHIGER MOMENT" : "DEIN NÄCHSTER SCHRITT")
                    .font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundStyle(KPal.orange)
                Text(task?.title ?? (snapshot == nil ? "KOMPASS öffnen" : "Gerade nichts fällig"))
                    .font(.system(size: layout == .large ? 21 : (layout == .small ? 15 : 18), weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(layout == .small ? 3 : 2)
                    .minimumScaleFactor(0.8)
                if layout != .small, let step = task?.nextStep, !step.isEmpty {
                    Text("Anfangen mit: " + step)
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(KPal.muted)
                        .lineLimit(layout == .large ? 2 : 1)
                }
            }
            if layout != .small {
                HStack(spacing: 8) {
                    KLink(destination: KWidgetLink.calendar) {
                        chip(icon: "calendar", text: appointment.map {
                            $0.title + " · " + $0.date.formatted(date: .omitted, time: $0.birthday ? .omitted : .shortened)
                        } ?? "Kein Termin", hot: appointment != nil)
                    }
                    KLink(destination: KWidgetLink.medication) {
                        chip(icon: pending ? "pills.fill" : "checkmark",
                             text: snapshot == nil ? "App öffnen" : (pending ? "Offen" : "Erledigt"), hot: pending)
                            .frame(maxWidth: 104)
                    }
                }
            }
            if layout == .large {
                Rectangle().fill(KPal.blue.opacity(0.35)).frame(height: 2)
                HStack(alignment: .top, spacing: 6) {
                    ForEach(["Waschmaschine", "Trockner", "Spülmaschine"], id: \.self) { device in
                        KLink(destination: KWidgetLink.timer(device)) {
                            KDeviceColumn(device: device,
                                          timer: timers.first(where: { $0.id == "appliance." + device }),
                                          date: date, spriteSize: 34, showBar: false)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            if layout == .small {
                HStack(spacing: 5) {
                    Image(systemName: "play.fill").font(.system(size: 9, weight: .black))
                    Text("TIPPEN ZUM START").font(.system(size: 9, weight: .heavy, design: .monospaced)).lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(KPal.ink)
                .frame(maxWidth: .infinity).padding(.vertical, 6)
                .background(KPal.orange, in: KPixelFrame(notch: 3))
            }
            if layout != .small {
                HStack(spacing: 8) {
                    KLink(destination: task.map { KWidgetLink.focus($0.id) } ?? KWidgetLink.now) {
                        KPixelButton(title: "JETZT STARTEN", icon: "play.fill")
                    }
                    KLink(destination: KWidgetLink.thought) {
                        KPixelButton(title: "GEDANKE", icon: "square.and.pencil", filled: false)
                    }
                }
            }
        }
        .padding(layout == .small ? 11 : 14)
    }

    private func chip(icon: String, text: String, hot: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold))
                .foregroundStyle(hot ? KPal.orange : KPal.blue)
            Text(text).font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7).padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(KPal.night2, in: KPixelFrame(notch: 3))
    }
}

/// Hintergrund fuer alle KOMPASS-Widgets.
struct KWidgetBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [KPal.night2, KPal.night], startPoint: .top, endPoint: .bottom)
            GeometryReader { proxy in
                KPixelFrame(notch: 5)
                    .stroke(KPal.blue.opacity(0.55), lineWidth: 2)
                    .padding(4)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
    }
}
