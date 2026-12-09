import SwiftUI

// 3.3 Anchor: Bausteine fuer Widgets, Sperrbildschirm, Live-Aktivitaeten und das NFC-Fenster.
// Gleiche Sprache wie die App: helle Flaeche oder Tinte, weisse Karten, dunkle Pillen,
// SF-Schrift und der orange Lichtpunkt. Reine Anzeige, keine Daten.

enum AW {
    static let ink = Color(red: 0x16 / 255, green: 0x18 / 255, blue: 0x1D / 255)
    static let ink2 = Color(red: 0x24 / 255, green: 0x27 / 255, blue: 0x2E / 255)
    static let bg = Color(red: 0xEE / 255, green: 0xF0 / 255, blue: 0xF3 / 255)
    static let sub = Color(red: 0x5F / 255, green: 0x65 / 255, blue: 0x70 / 255)
    static let faint = Color(red: 0x90 / 255, green: 0x97 / 255, blue: 0xA3 / 255)
    static let orangeA = Color(red: 1, green: 0xB2 / 255, blue: 0x7A / 255)
    static let orangeB = Color(red: 1, green: 0x7A / 255, blue: 0x2A / 255)
    static let green = Color(red: 0.30, green: 0.78, blue: 0.50)
    static var orange: LinearGradient {
        LinearGradient(colors: [orangeA, orangeB], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func symbol(device: String) -> String {
        switch device {
        case "Trockner": return "dryer.fill"
        case "Spülmaschine": return "dishwasher.fill"
        default: return "washer.fill"
        }
    }
    static func short(_ device: String) -> String {
        switch device {
        case "Waschmaschine": return "Waschen"
        case "Spülmaschine": return "Spülen"
        default: return device
        }
    }
}

/// Farben je nach Darstellung: hell = Flaeche #EEF0F3 mit Tinte, dunkel = Tinte mit Weiss.
struct AWInk {
    let dark: Bool
    var text: Color { dark ? .white : AW.ink }
    var sub: Color { dark ? Color.white.opacity(0.62) : AW.sub }
    var faint: Color { dark ? Color.white.opacity(0.38) : AW.faint }
    var track: Color { dark ? Color.white.opacity(0.12) : AW.ink.opacity(0.08) }
    var card: Color { dark ? AW.ink2 : .white }
    var back: Color { dark ? AW.ink : AW.bg }
}

// MARK: - Anker und Lichtpunkt

struct AWAnchorShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 120, sy = rect.height / 150
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var p = Path()
        p.move(to: pt(60, 40)); p.addLine(to: pt(60, 140))
        p.move(to: pt(36, 60)); p.addLine(to: pt(84, 60))
        p.move(to: pt(16, 104))
        p.addCurve(to: pt(60, 146), control1: pt(20, 140), control2: pt(48, 146))
        p.addCurve(to: pt(104, 104), control1: pt(72, 146), control2: pt(100, 140))
        p.move(to: pt(6, 114)); p.addLine(to: pt(16, 100)); p.addLine(to: pt(30, 110))
        p.move(to: pt(114, 114)); p.addLine(to: pt(104, 100)); p.addLine(to: pt(90, 110))
        return p
    }
}

struct AWOrb: View {
    var size: CGFloat = 14
    var glow = true
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [Color(red: 1, green: 0.95, blue: 0.9), AW.orangeA, AW.orangeB],
                                 center: UnitPoint(x: 0.38, y: 0.35), startRadius: 0, endRadius: size * 0.62))
            .frame(width: size, height: size)
            .shadow(color: AW.orangeB.opacity(glow ? 0.55 : 0), radius: size * 0.4)
            .accessibilityHidden(true)
    }
}

/// Anker in Tinte (oder Weiss), der Ring ist der orange Lichtpunkt.
struct AWLogo: View {
    var size: CGFloat = 18
    var color: Color = AW.ink
    var orb = true
    var body: some View {
        ZStack(alignment: .top) {
            AWAnchorShape()
                .stroke(color, style: StrokeStyle(lineWidth: max(1.6, size * 0.085), lineCap: .round, lineJoin: .round))
            if orb {
                AWOrb(size: size * 0.27, glow: false).offset(y: size * 0.09)
            } else {
                Circle().stroke(color, lineWidth: max(1.4, size * 0.07)).frame(width: size * 0.22, height: size * 0.22).offset(y: size * 0.1)
            }
        }
        .frame(width: size * 0.8, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Tagesleiste (ein Feld pro Aufgabe)

struct AWDayBar: View {
    let done: Int
    let total: Int
    let ink: AWInk
    var height: CGFloat = 8
    var showCount = true

    var body: some View {
        let count = max(1, min(total, 12))
        let shown = min(done, count)
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule().fill(i < shown ? AnyShapeStyle(AW.orange) : AnyShapeStyle(ink.track))
                        .frame(height: height)
                }
            }
            if showCount {
                Text("\(shown) von \(max(total, shown))")
                    .font(.system(size: 12, weight: .bold)).monospacedDigit()
                    .foregroundStyle(ink.sub)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(shown) von \(total) Aufgaben heute erledigt")
    }
}

// MARK: - Dunkle Pille mit Pfeilkreis

struct AWPill: View {
    let title: String
    var symbol = "arrow.right"
    let ink: AWInk
    var height: CGFloat = 40
    var filled = true

    var body: some View {
        // Im Hellen dunkle Pille, im Dunkeln helle (wie in der App).
        let pill: Color = filled ? (ink.dark ? .white : AW.ink) : ink.card
        let text: Color = filled ? (ink.dark ? AW.ink : .white) : ink.text
        let circle: Color = filled ? (ink.dark ? AW.ink : .white) : (ink.dark ? .white : AW.ink)
        let arrow: Color = filled ? (ink.dark ? .white : AW.ink) : (ink.dark ? AW.ink : .white)
        HStack(spacing: 6) {
            Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.leading, 14)
            Spacer(minLength: 0)
            Image(systemName: symbol).font(.system(size: 12, weight: .bold))
                .foregroundStyle(arrow)
                .frame(width: height - 8, height: height - 8)
                .background(circle, in: Circle())
                .padding(4)
        }
        .foregroundStyle(text)
        .frame(height: height)
        .background(pill, in: Capsule())
    }
}

// MARK: - Geraet mit Ring

struct AWDeviceRing: View {
    let device: String
    let timer: KWidgetTimer?
    let date: Date
    let ink: AWInk
    var size: CGFloat = 52
    var showName = true

    var body: some View {
        let running = timer.map { $0.endsAt > date } ?? false
        let finished = timer.map { $0.endsAt <= date && date.timeIntervalSince($0.endsAt) < 2 * 3600 } ?? false
        let progress = running ? (timer?.progress(at: date) ?? 0) : (finished ? 1 : 0)
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(ink.track, lineWidth: 4)
                if progress > 0 {
                    Circle().trim(from: 0, to: progress)
                        .stroke(finished ? AnyShapeStyle(AW.green) : AnyShapeStyle(AW.orange),
                                style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: finished ? "checkmark" : AW.symbol(device: device))
                    .font(.system(size: size * 0.34, weight: .semibold))
                    .foregroundStyle(running ? ink.text : (finished ? AW.green : ink.faint))
            }
            .frame(width: size, height: size)
            if showName {
                Text(AW.short(device)).font(.system(size: 11, weight: .semibold)).foregroundStyle(ink.sub).lineLimit(1)
            }
            Group {
                if running, let timer {
                    Text(timerInterval: date...timer.endsAt, countsDown: true)
                        .foregroundStyle(ink.text)
                } else if finished {
                    Text("Fertig").foregroundStyle(AW.green)
                } else {
                    Text("Frei").foregroundStyle(ink.faint)
                }
            }
            .font(.system(size: 13, weight: .bold)).monospacedDigit()
            .multilineTextAlignment(.center)
            .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Fortschrittsbalken im Orange-Verlauf (fuer Live-Aktivitaeten mit festem Ende).
struct AWTimerBar: View {
    let endsAt: Date
    let minutes: Int
    var body: some View {
        ProgressView(timerInterval: endsAt.addingTimeInterval(-TimeInterval(max(1, minutes) * 60))...endsAt,
                     countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            .progressViewStyle(.linear)
            .tint(AW.orangeB)
    }
}
