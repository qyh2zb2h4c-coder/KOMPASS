import SwiftUI

// 3.0 Anchor: gemeinsame Bausteine fuer "Eins nach dem anderen".
// Tagesleiste, Lichtpunkt (Orb), Wisch-Karte, dunkle Pillen-Taste, Anker-Zeichen.

enum NAnchorColor {
    static let ink = nColor(0x16181D)
    static let bg = nColor(0xEEF0F3)
    static let sub = nColor(0x5F6570)
    static let faint = nColor(0x9097A3)
    static let orangeA = nColor(0xFFB27A)
    static let orangeB = nColor(0xFF7A2A)
    static var orange: LinearGradient {
        LinearGradient(colors: [orangeA, orangeB], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Anker-Zeichen (2D, Linien wie im Entwurf, 120 x 150)

struct NAnchorShape: Shape {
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

/// Logo: Anker in Tinte, der Ring oben ist der orange Lichtpunkt.
struct NAnchorLogo: View {
    var size: CGFloat = 44
    var ink: Color = NAnchorColor.ink
    var body: some View {
        ZStack(alignment: .top) {
            NAnchorShape()
                .stroke(ink, style: StrokeStyle(lineWidth: max(2, size * 0.075), lineCap: .round, lineJoin: .round))
            NOrb(size: size * 0.24).offset(y: size * 0.1)
        }
        .frame(width: size * 0.8, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Lichtpunkt

struct NOrb: View {
    var size: CGFloat = 18
    var glow: Double = 1
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [nColor(0xFFF3E6), NAnchorColor.orangeA, NAnchorColor.orangeB],
                                 center: UnitPoint(x: 0.38, y: 0.35), startRadius: 0, endRadius: size * 0.62))
            .frame(width: size, height: size)
            .shadow(color: NAnchorColor.orangeB.opacity(0.55 * glow), radius: size * 0.45)
            .shadow(color: NAnchorColor.orangeA.opacity(0.4 * glow), radius: size * 0.9)
    }
}

/// Flug eines Lichtpunkts auf einem Bogen (quadratische Bezierkurve) mit Schweif.
struct NOrbFlight: Identifiable, Equatable {
    let id = UUID()
    let from: CGPoint
    let to: CGPoint
    var size: CGFloat = 26
    /// 3.3: Lichtpunkt aus dem Splash, landet in der Tagesleiste ohne etwas abzuhaken.
    var splash = false
}

extension Notification.Name {
    /// 3.3: Der Splash gibt seinen Lichtpunkt ab (object = CGPoint in globalen Koordinaten).
    static let nSplashOrb = Notification.Name("kompass.n.splashOrb")
    /// 3.3: Der Lichtpunkt aus dem Splash ist in der Tagesleiste gelandet.
    static let nSplashLanded = Notification.Name("kompass.n.splashLanded")
}

/// 3.3: Wohin der Lichtpunkt aus dem Splash fliegt (Mitte des aktuellen Felds der Tagesleiste, global).
enum NSplashHandoff {
    static var target: CGPoint?
}

private struct NOrbFlightModifier: ViewModifier, Animatable {
    var t: CGFloat
    let flight: NOrbFlight
    var animatableData: CGFloat { get { t } set { t = newValue } }

    func point(_ u: CGFloat) -> CGPoint {
        let a = flight.from, b = flight.to
        let c = CGPoint(x: (a.x + b.x) / 2 + (b.x - a.x) * 0.15, y: min(a.y, b.y) - 140)
        let v = 1 - u
        return CGPoint(x: v * v * a.x + 2 * v * u * c.x + u * u * b.x, y: v * v * a.y + 2 * v * u * c.y + u * u * b.y)
    }

    func body(content: Content) -> some View {
        ZStack {
            ForEach(1..<7, id: \.self) { k in
                let u = max(0, t - CGFloat(k) * 0.035)
                Circle().fill(NAnchorColor.orangeA.opacity(Double(0.5 - CGFloat(k) * 0.07)))
                    .frame(width: flight.size * (1 - CGFloat(k) * 0.12), height: flight.size * (1 - CGFloat(k) * 0.12))
                    .blur(radius: CGFloat(k))
                    .position(point(u))
                    .opacity(t > 0.02 && t < 0.98 ? 1 : 0)
            }
            content
                .scaleEffect(1 - t * 0.45)
                .position(point(t))
        }
    }
}

struct NOrbFlightView: View {
    let flight: NOrbFlight
    var duration: Double = 0.75
    let landed: () -> Void
    @State private var t: CGFloat = 0

    var body: some View {
        NOrb(size: flight.size)
            .modifier(NOrbFlightModifier(t: t, flight: flight))
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: duration)) { t = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + duration) { landed() }
            }
    }
}

// MARK: - Tagesleiste

struct NSlotFrameKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) { value.merge(nextValue()) { $1 } }
}

/// Ein Feld pro Aufgabe des Tages. Erledigte leuchten orange. "pulse" laesst ein Feld kurz aufleuchten.
struct NTagesleiste: View {
    let done: Int
    let total: Int
    var pulse: Int? = nil
    var space: String = "anchorHome"
    @Environment(\.nPalette) private var p

    var body: some View {
        let count = max(1, min(total, 12))
        let shown = min(done, count)
        HStack(spacing: 12) {
            HStack(spacing: 5) {
                ForEach(0..<count, id: \.self) { i in
                    ZStack {
                        Capsule().fill(p.dark ? Color.white.opacity(0.12) : nColor(0x16181D, 0.08))
                        if i < shown {
                            Capsule().fill(NAnchorColor.orange)
                                .shadow(color: NAnchorColor.orangeB.opacity(pulse == i ? 0.9 : 0.35), radius: pulse == i ? 10 : 4)
                                .transition(.scale(scale: 0.2).combined(with: .opacity))
                        }
                        if pulse == i {
                            Capsule().stroke(NAnchorColor.orangeA, lineWidth: 2).scaleEffect(1.6).opacity(0)
                                .transition(.identity)
                        }
                    }
                    .frame(height: 10)
                    .background(GeometryReader { g in
                        Color.clear.preference(key: NSlotFrameKey.self, value: [i: g.frame(in: .named(space))])
                    })
                }
            }
            Text("\(shown) von \(total)")
                .font(.system(size: 14, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(shown)))
                .foregroundStyle(p.sub)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(shown) von \(total) Aufgaben heute erledigt")
    }
}

// MARK: - Dunkle Pille mit weissem Pfeilkreis

struct NPillButton: View {
    let title: String
    var symbol: String = "arrow.right"
    /// nil = passend zur Darstellung: im Hellen dunkle Pille, im Dunkeln helle.
    var darkPill: Bool? = nil
    let action: () -> Void
    @Environment(\.nPalette) private var p
    private var dark: Bool { darkPill ?? !p.dark }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title).font(.system(size: 17, weight: .semibold))
                    .padding(.leading, 20)
                Spacer(minLength: 0)
                Image(systemName: symbol).font(.system(size: 16, weight: .bold))
                    .foregroundStyle(dark ? NAnchorColor.ink : .white)
                    .frame(width: 44, height: 44)
                    .background(dark ? Color.white : NAnchorColor.ink, in: Circle())
                    .padding(5)
            }
            .foregroundStyle(dark ? .white : NAnchorColor.ink)
            .frame(height: 54)
            .background(dark ? NAnchorColor.ink : Color.white, in: Capsule())
        }
        .buttonStyle(NPressStyle())
    }
}

struct NPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Wisch-Karte

/// Nach rechts wischen = erledigt (Karte kippt, wird orange, ein Haken waechst).
/// Nach links = spaeter. "locked" sperrt das Wischen (z. B. waehrend einer Einwirkzeit).
struct NSwipeCard<Content: View>: View {
    var locked = false
    let complete: (CGFloat) -> Void
    var later: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content
    // GestureState springt bei Abbruch (z. B. wenn die Liste scrollt) von selbst federnd zurueck.
    @GestureState(resetTransaction: Transaction(animation: .interpolatingSpring(stiffness: 260, damping: 22)))
    private var drag: CGFloat = 0
    @State private var exitX: CGFloat?

    private func shaped(_ x: CGFloat) -> CGFloat {
        if locked { return x > 0 ? pow(x, 0.6) : -pow(-x, 0.6) }
        if later == nil, x < 0 { return -pow(-x, 0.6) }
        return x
    }

    var body: some View {
        let dx = exitX ?? drag
        let progress = locked ? 0 : min(1, max(0, dx / 140))
        content()
            .overlay {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(NAnchorColor.orange).opacity(Double(progress) * 0.9)
                    .allowsHitTesting(false)
            }
            .overlay {
                Image(systemName: "checkmark")
                    .font(.system(size: 44, weight: .heavy))
                    .foregroundStyle(.white)
                    .scaleEffect(0.3 + progress * 0.9)
                    .opacity(Double(progress))
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .trailing) {
                if dx < -20 && later != nil {
                    Text("Später").font(.system(size: 15, weight: .bold)).foregroundStyle(NAnchorColor.sub)
                        .padding(.trailing, 24).opacity(Double(min(1, -dx / 120)))
                }
            }
            .offset(x: dx, y: abs(dx) * 0.05)
            .rotationEffect(.degrees(Double(dx / 22)), anchor: .bottom)
            .simultaneousGesture(
                DragGesture(minimumDistance: 15)
                    .updating($drag) { v, state, _ in
                        guard exitX == nil, abs(v.translation.width) > abs(v.translation.height) * 1.2 else { return }
                        state = shaped(v.translation.width)
                    }
                    .onEnded { v in
                        guard exitX == nil, abs(v.translation.width) > abs(v.translation.height) else { return }
                        let x = v.translation.width + (v.predictedEndTranslation.width - v.translation.width) * 0.25
                        if !locked, x > 130 {
                            NHaptic.success()
                            let start = shaped(v.translation.width)
                            exitX = start
                            withAnimation(.easeIn(duration: 0.25)) { exitX = 560 }
                            complete(start)
                        } else if !locked, let later, x < -150 {
                            NHaptic.tap()
                            exitX = v.translation.width
                            withAnimation(.easeIn(duration: 0.22)) { exitX = -560 }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { later(); exitX = nil }
                        } else if locked, x > 60 {
                            NHaptic.heavy()
                        }
                    }
            )
    }
}

// MARK: - Woerter nacheinander einblenden

struct NWordReveal: View {
    let text: String
    var font: Font = .system(size: 34, weight: .bold)
    var color: Color = NAnchorColor.ink
    @State private var shown = 0
    @Environment(\.nMotion) private var motion

    var body: some View {
        let words = text.split(separator: " ").map(String.init)
        NFlowText(words: words, shown: motion.any ? shown : words.count, font: font, color: color)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .task(id: text) {
                shown = 0
                guard motion.any else { shown = words.count; return }
                for i in 1...max(1, words.count) {
                    try? await Task.sleep(for: .milliseconds(70))
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { shown = i }
                }
            }
    }
}

private struct NFlowText: View {
    let words: [String]
    let shown: Int
    let font: Font
    let color: Color
    var body: some View {
        // Fliesstext bleibt ein Text (richtiger Umbruch); noch nicht sichtbare Woerter sind transparent.
        words.enumerated().reduce(Text("")) { acc, item in
            let w = Text(item.element + (item.offset < words.count - 1 ? " " : ""))
                .foregroundColor(item.offset < shown ? color : color.opacity(0))
            return acc + w
        }
        .font(font)
        .tracking(-0.6)
        .lineSpacing(1)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Raum-Zeichen nach Aufgabentitel

enum NRoomIcon {
    static func symbol(_ title: String) -> String {
        let t = title.lowercased()
        let map: [(String, String)] = [
            ("bad", "shower.fill"), ("dusch", "shower.fill"), ("wc", "toilet.fill"), ("klo", "toilet.fill"),
            ("küche", "fork.knife"), ("kueche", "fork.knife"), ("spül", "sink.fill"), ("geschirr", "sink.fill"), ("koch", "frying.pan.fill"),
            ("wäsche", "washer.fill"), ("wasch", "washer.fill"), ("bügel", "tshirt.fill"), ("kleid", "tshirt.fill"),
            ("saug", "wind"), ("wisch", "bubbles.and.sparkles.fill"), ("putz", "bubbles.and.sparkles.fill"), ("staub", "sparkles"),
            ("müll", "trash.fill"), ("muell", "trash.fill"), ("einkauf", "cart.fill"), ("post", "envelope.fill"), ("brief", "envelope.fill"),
            ("steuer", "doc.text.fill"), ("papier", "doc.text.fill"), ("rechnung", "eurosign.circle.fill"), ("bett", "bed.double.fill"),
            ("schlaf", "bed.double.fill"), ("pflanz", "leaf.fill"), ("blume", "leaf.fill"), ("auto", "car.fill"), ("arzt", "cross.case.fill"),
            ("medik", "pills.fill"), ("sport", "figure.run"), ("lauf", "figure.run"), ("hund", "pawprint.fill"), ("katze", "pawprint.fill"),
            ("anruf", "phone.fill"), ("telefon", "phone.fill"), ("mail", "envelope.fill"), ("kind", "figure.2.and.child.holdinghands"),
            ("fenster", "window.vertical.closed"), ("kühlschrank", "refrigerator.fill"), ("aufräum", "shippingbox.fill"), ("sortier", "tray.2.fill")]
        return map.first { t.contains($0.0) }?.1 ?? "circle.dotted"
    }
}
