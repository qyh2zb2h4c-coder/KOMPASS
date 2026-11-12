import SwiftUI
import UIKit

// R1: Gemeinsame, rein visuelle Sprache für NEON FLOW × LIQUID LIFE.
// Keine Migration und keinerlei Zugriff auf Daten-/KI- oder Backup-Schlüssel.
enum KR1Palette {
    static let night = Color(red: 0.106, green: 0.098, blue: 0.098)
    static let midnight = Color(red: 0.17, green: 0.157, blue: 0.153)
    static let violet = Color(red: 0.90, green: 0.41, blue: 0.12)
    static let electric = Color(red: 0.99, green: 0.65, blue: 0.39)
    static let cyan = Color(red: 0.97, green: 0.63, blue: 0.31)
    static let pink = Color(red: 0.96, green: 0.75, blue: 0.54)
    static let silver = Color(red: 0.97, green: 0.94, blue: 0.90)
    static var spectrum: [Color] { [violet, electric, cyan, violet, pink] }
    static var shine: LinearGradient {
        LinearGradient(colors: [violet, electric, cyan], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// Die Intensität wird nur für das neue R1-Design gespeichert.
// Alte Einstellungen/Backups werden nicht überschrieben.
enum KR1Motion {
    static let key = "kompass.r1.motion.v1"
    static func shouldAnimate(reduceMotion: Bool, mode: String) -> Bool {
        !reduceMotion && mode != "ruhig" && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }
    static func spring(reduceMotion: Bool, mode: String) -> Animation? {
        // "Ruhig" bedeutet leicht und flüssig, nicht abruptes Umschalten.
        // Aufwändige Dauereffekte bleiben durch shouldAnimate() weiterhin aus.
        guard !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled else { return nil }
        if mode == "ruhig" { return .easeInOut(duration: 0.19) }
        return .spring(response: mode == "wow" ? 0.48 : 0.38,
                       dampingFraction: mode == "wow" ? 0.73 : 0.85)
    }
}

// Glanzlauf nur über der tatsächlich gefüllten Balkenfläche.
// Aktiv = schneller, statisch = langsamer. Der Sweep wird berechnet statt nur einmalig animiert,
// damit der Schimmer im Wow-Modus jederzeit sichtbar bleibt.
struct KR1ShimmerBar: View {
    let progress: Double
    let tint: Color
    var height: CGFloat = 7
    var isActive = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @AppStorage(KR1Motion.key) private var motion = "lebendig"

    private var enabled: Bool {
        !reduceMotion && motion != "ruhig" && !ProcessInfo.processInfo.isLowPowerModeEnabled && phase == .active
    }
    var body: some View {
        GeometryReader { geometry in
            let filled = geometry.size.width * CGFloat(max(0, min(1, progress)))
            let streak = max(34, filled * (motion == "wow" ? 0.44 : 0.32))
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.16))
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.72), tint, tint.opacity(0.86)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: filled)
                    .overlay(alignment: .leading) {
                        if filled > 10 {
                            if enabled {
                                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !enabled)) { context in
                                    let cycle = isActive ? (motion == "wow" ? 0.95 : 1.35) : (motion == "wow" ? 2.0 : 2.7)
                                    let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle) / cycle
                                    let offset = (-streak) + (filled + streak * 1.45) * phase
                                    ZStack {
                                        LinearGradient(colors: [.clear, Color.white.opacity(motion == "wow" ? 0.92 : 0.58), .clear],
                                                       startPoint: .leading, endPoint: .trailing)
                                            .frame(width: streak)
                                            .offset(x: offset)
                                        if motion == "wow" {
                                            LinearGradient(colors: [.clear, tint.opacity(0.55), .clear],
                                                           startPoint: .leading, endPoint: .trailing)
                                                .frame(width: streak * 0.72)
                                                .offset(x: offset - streak * 0.24)
                                                .blendMode(.screen)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .clipShape(Capsule())
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fortschritt")
        .accessibilityValue("\(Int(max(0, min(1, progress)) * 100)) Prozent")
    }
}

// Native, mit ihrer Quellkachel verbundene Zoom-Navigation ab iOS 18.
// Im Wow-Modus darf die angetippte Kachel in die neue Seite übergehen und beim
// Zurücknavigieren wieder zu ihrer ursprünglichen Position schrumpfen.
// Ruhig, Reduce Motion und ältere iOS-Versionen benutzen unveränderte Navigation.
struct KR1ZoomLink<Destination: View, Label: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @Namespace private var zoomNamespace
    private let zoomID = "kompass.card.portal"
    private let destination: () -> Destination
    private let label: () -> Label

    init(@ViewBuilder destination: @escaping () -> Destination,
         @ViewBuilder label: @escaping () -> Label) {
        self.destination = destination
        self.label = label
    }

    @ViewBuilder var body: some View {
        if #available(iOS 18.0, *), motion == "wow",
           !reduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled {
            NavigationLink {
                destination()
                    .navigationTransition(.zoom(sourceID: zoomID, in: zoomNamespace))
            } label: {
                label().matchedTransitionSource(id: zoomID, in: zoomNamespace)
            }
        } else {
            NavigationLink { destination() } label: { label() }
        }
    }
}

// Für Bereichskacheln, die ein vorhandenes SwiftUI-Sheet statt einer
// Navigationsseite öffnen: Quellkachel und Sheet als zusammenhängender Übergang.
struct KR1ZoomSheetButton<Destination: View, Label: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @Namespace private var zoomNamespace
    @State private var presented = false
    private let zoomID = "kompass.sheet.portal"
    private let destination: () -> Destination
    private let label: () -> Label

    init(@ViewBuilder destination: @escaping () -> Destination,
         @ViewBuilder label: @escaping () -> Label) {
        self.destination = destination
        self.label = label
    }

    @ViewBuilder var body: some View {
        if #available(iOS 18.0, *), motion == "wow",
           !reduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled {
            Button { presented = true } label: { label() }
                .matchedTransitionSource(id: zoomID, in: zoomNamespace)
                .sheet(isPresented: $presented) {
                    destination().navigationTransition(.zoom(sourceID: zoomID, in: zoomNamespace))
                }
        } else {
            Button { presented = true } label: { label() }
                .sheet(isPresented: $presented) { destination() }
        }
    }
}

// Bewegte Lichtflächen für Karten, Kacheln und Buttons.
// Im Wow-Modus deutlich kräftiger, in Lebendig spürbar, in Ruhig komplett still.
// Helligkeitsbewegung nur INNERHALB der tatsächlichen Karten-/Buttonfläche.
// Besonders wichtig: SwiftUI-Overlays dürfen sich nicht nach der intrinsischen
// 150-190pt-Größe der Glow-Kreise richten, sonst übermalen sie Nachbarkarten.
struct KR1LiveSurface: View {
    let tint: Color
    var corner: CGFloat = 23
    var intensity: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @AppStorage(KR1Motion.key) private var motion = "lebendig"

    private var active: Bool {
        KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) && phase == .active
    }

    var body: some View {
        GeometryReader { proxy in
            let width = max(0, proxy.size.width)
            let height = max(0, proxy.size.height)
            TimelineView(.animation(minimumInterval: motion == "wow" ? 1.0 / 20.0 : 1.0 / 12.0,
                                    paused: !active)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let speed = motion == "wow" ? 1.15 : 0.62
                let travelX = CGFloat(cos(t * speed)) * 88 * intensity
                let travelY = CGFloat(sin(t * speed * 0.84)) * 56 * intensity
                let driftX = CGFloat(sin(t * speed * 0.63)) * 124 * intensity
                let driftY = CGFloat(cos(t * speed * 0.58)) * 86 * intensity
                let cycle = motion == "wow" ? 2.15 : 3.0
                let sweep = CGFloat(t.truncatingRemainder(dividingBy: cycle) / cycle)
                ZStack {
                    Color.clear
                    if active {
                        Circle()
                            .fill(tint.opacity(motion == "wow" ? 0.15 : 0.065))
                            .frame(width: 130, height: 130)
                            .blur(radius: 26)
                            .offset(x: travelX, y: travelY)
                        Circle()
                            .fill(Color.white.opacity(motion == "wow" ? 0.085 : 0.028))
                            .frame(width: 80, height: 80)
                            .blur(radius: 16)
                            .offset(x: driftX, y: driftY)
                        LinearGradient(
                            colors: [.clear,
                                     Color.white.opacity(motion == "wow" ? 0.15 : 0.055),
                                     .clear],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                        // The gradient MUST be sized to the host, not to its own
                        // infinitely flexible proposed layout.
                        .frame(width: width, height: height)
                        .offset(x: -width + sweep * (2 * width))
                        .blendMode(.screen)
                    }
                }
                .frame(width: width, height: height)
                .clipped()
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct KR1FluidField: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @AppStorage("kompass.visuals.liveWorlds.v1") private var liveWorlds = true
    @AppStorage("kompass.visuals.calm.v1") private var calm = false
    @State private var drift = false
    var body: some View {
        GeometryReader { geometry in
            let animated = KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) && liveWorlds && !calm && phase == .active
            ZStack {
                KR1Palette.night
                LinearGradient(colors: [KR1Palette.midnight.opacity(0.7), KR1Palette.night, KR1Palette.midnight.opacity(0.9)], startPoint: .topLeading, endPoint: .bottomTrailing)
                blob(KR1Palette.violet, w: geometry.size.width * 0.94, h: geometry.size.height * 0.48)
                    .offset(x: animated && drift ? 145 : -85, y: animated && drift ? -135 : -245)
                blob(KR1Palette.electric, w: geometry.size.width * 1.04, h: geometry.size.height * 0.43)
                    .offset(x: animated && drift ? -135 : 90, y: animated && drift ? geometry.size.height * 0.21 : geometry.size.height * 0.45)
                blob(KR1Palette.pink, w: geometry.size.width * 0.76, h: geometry.size.height * 0.34)
                    .offset(x: animated && drift ? 95 : -110, y: geometry.size.height * 0.57)
                LinearGradient(colors: [.clear, KR1Palette.night.opacity(0.45), KR1Palette.night.opacity(0.72)], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .onAppear { startIfNeeded(animated) }
            .onChange(of: animated) { _, newValue in startIfNeeded(newValue) }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
    private func startIfNeeded(_ animated: Bool) {
        guard animated, !drift else { return }
        withAnimation(.easeInOut(duration: 16).repeatForever(autoreverses: true)) { drift = true }
    }
    private func blob(_ color: Color, w: CGFloat, h: CGFloat) -> some View {
        Ellipse()
            .fill(RadialGradient(colors: [color.opacity(0.40), color.opacity(0.16), .clear], center: .center, startRadius: 0, endRadius: max(w, h) * 0.62))
            .frame(width: w, height: h)
            .blur(radius: 52)
    }
}

// Ein wiedererkennbarer Bildanker statt austauschbarer To-do-Kacheln.
struct KR1Emblem: View {
    var size: CGFloat = 88
    var progress: Double = 0.65
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @State private var turned = false
    var body: some View {
        let animates = KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion)
        ZStack {
            Circle().fill(KR1Palette.violet.opacity(0.22)).blur(radius: size * 0.20)
            Circle().stroke(KR1Palette.silver.opacity(0.12), lineWidth: 1.2).padding(size * 0.055)
            Circle().trim(from: 0, to: max(0.035, min(1, progress)))
                .stroke(AngularGradient(colors: [KR1Palette.cyan, KR1Palette.violet, KR1Palette.pink], center: .center), style: StrokeStyle(lineWidth: size * 0.055, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: KR1Palette.violet.opacity(0.65), radius: size * 0.095)
                .padding(size * 0.08)
            Circle().stroke(KR1Palette.cyan.opacity(0.24), style: StrokeStyle(lineWidth: 1, dash: [2, 6]))
                .padding(size * 0.17)
                .rotationEffect(.degrees(turned && animates ? 360 : 0))
            Image(systemName: "location.north.line.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(KR1Palette.cyan, KR1Palette.violet)
                .font(.system(size: size * 0.31, weight: .medium))
                .rotationEffect(.degrees(-24))
                .shadow(color: KR1Palette.cyan.opacity(0.42), radius: size * 0.09)
        }
        .frame(width: size, height: size)
        .onAppear {
            if animates && !turned { withAnimation(.linear(duration: 23).repeatForever(autoreverses: false)) { turned = true } }
        }
        .accessibilityHidden(true)
    }
}

struct KR1Brow: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .tracking(2.5)
            .foregroundStyle(KR1Palette.cyan)
    }
}

struct KR1GradientBorder: View {
    var corner: CGFloat = 25
    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .strokeBorder(LinearGradient(colors: [KR1Palette.cyan.opacity(0.42), KR1Palette.violet.opacity(0.24), Color.white.opacity(0.09)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
    }
}

struct KR1HeroFrame<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(23)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(LinearGradient(colors: [KR1Palette.violet.opacity(0.26), KR1Palette.midnight.opacity(0.95), KR1Palette.electric.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(KR1GradientBorder(corner: 34))
                    .shadow(color: KR1Palette.violet.opacity(0.22), radius: 30, y: 15)
            }
    }
}

struct KR1PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    private var isWow: Bool {
        motion == "wow" && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? (isWow ? 0.935 : 0.965) : 1)
            .rotation3DEffect(.degrees(configuration.isPressed && isWow ? 3.5 : 0), axis: (x: 1, y: 0, z: 0))
            .brightness(configuration.isPressed && isWow ? 0.055 : 0)
            .animation(reduceMotion ? nil : .spring(response: isWow ? 0.34 : 0.22,
                                                      dampingFraction: isWow ? 0.58 : 0.72), value: configuration.isPressed)
    }
}

struct KR1Pulse: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @State private var expanded = false
    var body: some View {
        Circle()
            .stroke(KR1Palette.cyan.opacity(active ? 0.35 : 0.13), lineWidth: 2)
            .scaleEffect(expanded ? 1.25 : 0.77)
            .opacity(expanded ? 0.02 : 0.8)
            .onAppear {
                if active && KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) {
                    withAnimation(.easeOut(duration: 2.4).repeatForever(autoreverses: false)) { expanded = true }
                }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

// Kompakter Bereichsanker: das Hub ist eine räumliche Auswahl, keine Linkliste.
struct KR1AreaTile: View {
    let icon: String
    let title: String
    let subtitle: String
    let world: KWorld
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    private var overdrive: Bool {
        KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) && motion == "wow" && phase == .active
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            ZStack {
                if overdrive { KR1Pulse(active: true).frame(width: 54, height: 54) }
                Image(systemName: icon)
                    .font(.system(size: 25, weight: .regular))
                    .foregroundStyle(world.accent)
                    .frame(width: 54, height: 54)
                    .background(world.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(world.accent.opacity(0.24)))
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(world.ink).lineLimit(2)
                Text(subtitle).font(.caption).foregroundStyle(world.muted)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.right")
                .font(.caption.weight(.semibold)).foregroundStyle(world.accent)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(17)
        .frame(maxWidth: .infinity, minHeight: 177, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(world.surface)
                .overlay(KR1LiveSurface(tint: world.accent, corner: 26, intensity: overdrive ? 1.05 : 0.72))
                .overlay(KR1GradientBorder(corner: 26))
        }
        .shadow(color: world.accent.opacity(overdrive ? 0.14 : 0.05), radius: overdrive ? 18 : 10, y: 8)
    }
}

// Kurze Auftrittschoreografie der großen Bereiche, ohne permanente Bewegung.
private struct KR1Arrival: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @State private var visible = false
    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible || reduceMotion || motion == "ruhig" ? 0 : 19)
            .onAppear {
                if reduceMotion || motion == "ruhig" { visible = true }
                else if !visible {
                    withAnimation(.spring(response: motion == "wow" ? 0.62 : 0.48,
                                          dampingFraction: 0.84).delay(delay)) { visible = true }
                }
            }
    }
}

extension View {
    func r1Arrival(_ delay: Double = 0) -> some View { modifier(KR1Arrival(delay: delay)) }
}

// Dezente Aufnahmeaktivität für die bereits vorhandene lokale Spracherkennung.
// Keine Audioanalyse oder zusätzliche Mikrofonverarbeitung.
struct KKlarNahVoiceWave: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @State private var active = false
    private let bars: [CGFloat] = [0.45, 0.78, 0.54, 1.0, 0.61, 0.85, 0.42]
    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            Image(systemName: "waveform")
                .foregroundStyle(KR1Palette.violet)
                .accessibilityHidden(true)
            ForEach(bars.indices, id: \.self) { i in
                Capsule()
                    .fill(KR1Palette.violet.opacity(i.isMultiple(of: 2) ? 0.92 : 0.58))
                    .frame(width: 4, height: 10 + bars[i] * (active ? 18 : 9))
                    .animation(.easeInOut(duration: 0.35 + Double(i % 3) * 0.15)
                        .repeatForever(autoreverses: true).delay(Double(i) * 0.045), value: active)
            }
            Text("Aufnahme läuft")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 6)
        }
        .frame(height: 35, alignment: .center)
        .onAppear { active = KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) }
        .onChange(of: reduceMotion) { _, _ in active = KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Spracheingabe läuft")
    }
}
