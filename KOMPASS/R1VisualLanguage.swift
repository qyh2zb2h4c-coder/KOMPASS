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
// Aktiv = periodisch (Timer läuft), statisch = einmaliges Auftauchen;
// der echte Fortschritt wird ausschließlich vom aufrufenden View geliefert.
struct KR1ShimmerBar: View {
    let progress: Double
    let tint: Color
    var height: CGFloat = 7
    var isActive = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @State private var sweep = false

    private var enabled: Bool {
        !reduceMotion && motion != "ruhig" && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }
    var body: some View {
        GeometryReader { geometry in
            let filled = geometry.size.width * CGFloat(max(0, min(1, progress)))
            let streak = max(24, filled * 0.32)
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.15))
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.80), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: filled)
                    .overlay(alignment: .leading) {
                        if enabled && filled > 10 {
                            LinearGradient(colors: [.clear, Color.white.opacity(motion == "wow" ? 0.9 : 0.55), .clear],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: streak)
                                .offset(x: sweep ? filled : -streak)
                                .animation(isActive
                                    ? .linear(duration: motion == "wow" ? 1.0 : 1.35)
                                        .repeatForever(autoreverses: false).delay(1.6)
                                    : .easeOut(duration: 1.15), value: sweep)
                        }
                    }
                    .clipShape(Capsule())
            }
        }
        .frame(height: height)
        .onAppear { sweep = enabled }
        .onChange(of: enabled) { _, newValue in sweep = newValue }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fortschritt")
        .accessibilityValue("\(Int(max(0, min(1, progress)) * 100)) Prozent")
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
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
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
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Image(systemName: icon)
                .font(.system(size: 25, weight: .regular))
                .foregroundStyle(world.accent)
                .frame(width: 54, height: 54)
                .background(world.accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(world.accent.opacity(0.24)))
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
                .overlay(KR1GradientBorder(corner: 26))
        }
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
