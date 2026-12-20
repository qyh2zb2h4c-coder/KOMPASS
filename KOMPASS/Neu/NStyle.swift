import SwiftUI
import UIKit

// KOMPASS 2.0 – eine einzige Designsprache. Tag und Nacht wechseln mit der echten
// Tageszeit (Tag und Papaya / Mitternacht und Orange). Alle Schalter liegen unter "Ich".

enum NPrefs {
    static let motion = "kompass.n.motion.v1"            // lebendig | sanft | aus
    static let sounds = "kompass.n.sounds.v1"            // Bool, Standard an
    static let appearance = "kompass.n.appearance.v1"    // tageszeit | hell | dunkel | system
    static let parallax = "kompass.n.parallax.v1"        // Bool, Standard an
    static let morningLights = "kompass.n.morningLights.v1"
    static let splash = "kompass.n.splash.v1"            // Bool, Standard an
    static let morningLightsDay = "kompass.n.morningLightsDay.v1"
    static let hyperfocus = "kompass.n.hyperfocus.v1"
    static let transitions = "kompass.n.transitionHints.v1"
    static let notifyCap = "kompass.n.notifyCap.v1"      // Int, Standard 6
    static let quietFrom = "kompass.n.quietFrom.v1"      // Stunde, Standard 22
    static let quietTo = "kompass.n.quietTo.v1"          // Stunde, Standard 7
    static let medHours = "kompass.n.medHours.v1"        // Int, 0 = keine Wirkkurve
    static let medTakenAt = "kompass.n.medTakenAt.v1"    // Double, Zeitpunkt der Einnahme
    static let zentraleIntro = "kompass.n.zentraleIntro.v1"
    static let rewards = "kompass.rewards.enabled.v1"    // bestehender Schalter
    static let haptics = "kompass.rewards.haptics.v1"    // bestehender Schalter
    static let gamification = "kompass.n.gamification.v1" // 3.3: Zentrale, 8 Bit, Stufen, Jubel (Standard an)
    static let splashMode = "kompass.n.splashMode.v1"    // 3.4: immer | ersterTag (Standard immer)
    static let design = "kompass.n.design.v1"            // 4.2: anchor | papier (Standard anchor)

    static func bool(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }
}

/// 3.3: Ein Schalter fuer alles Spielerische (Zentrale, 8-Bit-Szenen, Stufen, Jubel).
/// Aus = die ruhige Anchor-App, wie sie spaeter auch Freunde bekommen.
enum NGamify {
    static var on: Bool { NVariante.freunde ? false : NPrefs.bool(NPrefs.gamification, default: true) }
}

/// Freunde-Version: eigener Build (Bedingung FREUNDE in project-freunde.yml) ohne Zentrale,
/// ohne Spiel-Elemente und ohne persoenliche Voreinstellungen, mit Einfuehrung beim ersten Start.
enum NVariante {
    #if FREUNDE
    static let freunde = true
    #else
    static let freunde = false
    #endif
    static let onboardedKey = "kompass.n.onboarded.v1"
}

func nColor(_ hex: UInt32, _ alpha: Double = 1) -> Color {
    Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
          blue: Double(hex & 0xFF) / 255, opacity: alpha)
}

struct NPalette {
    let dark: Bool
    let bg: Color, glow1: Color, glow2: Color
    let card: Color, cardBorder: Color
    let ink: Color, sub: Color, faint: Color
    let accent: Color, accent2: Color, accentInk: Color
    let heroTop: Color, heroBottom: Color, heroInk: Color, heroSub: Color
    let chip: Color, chipInk: Color, selected: Color, selectedInk: Color
    let tabBar: Color, line: Color, good: Color, warm: Color
    /// 4.2: Design „Papier und Tinte“: Linien statt Karten, Überschriften mit Serifen.
    var paper = false

    // 3.0 Anchor dunkel: Tinte statt Nachtblau, dieselben Formen und das Orange.
    static let night = NPalette(
        dark: true, bg: nColor(0x0F1115), glow1: nColor(0x2A2D35, 0.5), glow2: nColor(0xFF7A2A, 0.14),
        card: nColor(0x1A1D23), cardBorder: Color.white.opacity(0.06),
        ink: nColor(0xF2F3F5), sub: nColor(0xA3A9B4), faint: nColor(0x6E7480),
        accent: nColor(0xFFB27A), accent2: nColor(0xFF7A2A), accentInk: .white,
        heroTop: nColor(0xE0601A), heroBottom: nColor(0xB8461A), heroInk: .white, heroSub: nColor(0xC9CDD6),
        chip: Color.white.opacity(0.08), chipInk: nColor(0xD5D9E0), selected: nColor(0xF2F3F5), selectedInk: nColor(0x16181D),
        tabBar: nColor(0x16181D, 0.97), line: Color.white.opacity(0.07), good: nColor(0x5FD3B8), warm: nColor(0xFFB067))

    // 3.0 Anchor: hell, ruhig, weisse Karten, dunkle Pillen, orange Akzent.
    static let day = NPalette(
        dark: false, bg: nColor(0xEEF0F3), glow1: nColor(0xFFFFFF, 0.6), glow2: nColor(0xFFB27A, 0.18),
        card: Color.white, cardBorder: nColor(0x16181D, 0.06),
        ink: nColor(0x16181D), sub: nColor(0x5F6570), faint: nColor(0x9097A3),
        accent: nColor(0xFFB27A), accent2: nColor(0xFF7A2A), accentInk: .white,
        heroTop: nColor(0x16181D), heroBottom: nColor(0x2A2D35), heroInk: .white, heroSub: nColor(0xC9CDD6),
        chip: nColor(0xE3E6EB), chipInk: nColor(0x2A2D35), selected: nColor(0x16181D), selectedInk: .white,
        tabBar: nColor(0x16181D, 0.96), line: nColor(0x16181D, 0.07), good: nColor(0x0F8C73), warm: nColor(0xE0601A))

    // 4.2: Papier und Tinte. Papierton, Tinte, feine Linien, Orange als einzige Farbe.
    static let paperInk = NPalette(
        dark: false, bg: nColor(0xF7F2E8), glow1: nColor(0xF7F2E8), glow2: nColor(0xF7F2E8),
        card: nColor(0xF7F2E8), cardBorder: nColor(0x1F1B16),
        ink: nColor(0x1F1B16), sub: nColor(0x6B6257), faint: nColor(0x9C9284),
        accent: nColor(0xF08A4B), accent2: nColor(0xE8641F), accentInk: .white,
        heroTop: nColor(0x1F1B16), heroBottom: nColor(0x2B2620), heroInk: nColor(0xF7F2E8), heroSub: nColor(0xCBBFA9),
        chip: nColor(0xECE4D4), chipInk: nColor(0x1F1B16), selected: nColor(0x1F1B16), selectedInk: nColor(0xF7F2E8),
        tabBar: nColor(0x1F1B16, 0.97), line: nColor(0xDDD2BE), good: nColor(0x2F7D5B), warm: nColor(0xC24E14), paper: true)

    static var paperOn: Bool { !NVariante.freunde && UserDefaults.standard.string(forKey: NPrefs.design) == "papier" }

    /// Tag zwischen 7 und 19 Uhr, sonst Nacht. Mit Einstellung ueberschreibbar.
    /// 4.2: Mit dem Design „Papier und Tinte“ immer hell auf Papier.
    static func resolve(mode: String, system: ColorScheme, now: Date = Date(), design: String = "anchor") -> NPalette {
        if design == "papier" && !NVariante.freunde { return .paperInk }
        switch mode {
        case "hell": return .day
        case "dunkel": return .night
        case "system": return system == .dark ? .night : .day
        default:
            let hour = Calendar.current.component(.hour, from: now)
            return (7..<19).contains(hour) ? .day : .night
        }
    }
}

/// Wie viel sich bewegen darf. "Aus" und "Bewegung reduzieren" stoppen alles Dauerhafte.
struct NMotion {
    let level: String
    let reduce: Bool
    var any: Bool { level != "aus" && !reduce }
    var full: Bool { level == "lebendig" && !reduce && !ProcessInfo.processInfo.isLowPowerModeEnabled }
    var spring: Animation? { any ? .spring(response: 0.42, dampingFraction: 0.82) : nil }
}

private struct NPaletteKey: EnvironmentKey { static let defaultValue = NPalette.night }
private struct NMotionKey: EnvironmentKey { static let defaultValue = NMotion(level: "lebendig", reduce: false) }

extension EnvironmentValues {
    var nPalette: NPalette {
        get { self[NPaletteKey.self] }
        set { self[NPaletteKey.self] = newValue }
    }
    var nMotion: NMotion {
        get { self[NMotionKey.self] }
        set { self[NMotionKey.self] = newValue }
    }
}

// MARK: - Bausteine

struct NBackground: View {
    @Environment(\.nPalette) private var p
    var body: some View {
        ZStack {
            p.bg
            if p.paper { NPaperRuling() }
            RadialGradient(colors: [p.glow1, p.glow1.opacity(0)], center: UnitPoint(x: 0.12, y: -0.05),
                           startRadius: 0, endRadius: 420)
            RadialGradient(colors: [p.glow2, p.glow2.opacity(0)], center: UnitPoint(x: 1.1, y: 1.05),
                           startRadius: 0, endRadius: 380)
        }
        .ignoresSafeArea()
    }
}

struct NCardModifier: ViewModifier {
    @Environment(\.nPalette) private var p
    var radius: CGFloat = 22
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        if p.paper {
            // Papier und Tinte: keine Karte, eine Tintenlinie oben.
            content
                .padding(.vertical, padding * 0.85)
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Rectangle().fill(p.ink).frame(height: 1.5) }
        } else {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.card, in: RoundedRectangle(cornerRadius: max(radius, 24), style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: max(radius, 24), style: .continuous).strokeBorder(p.dark ? p.cardBorder : .clear))
            .shadow(color: .black.opacity(p.dark ? 0 : 0.05), radius: 12, y: 5)
        }
    }
}

/// Feine Linien wie auf Schreibpapier, alle 32 Punkte.
struct NPaperRuling: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 31
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Color(red: 70 / 255, green: 90 / 255, blue: 140 / 255).opacity(0.09)))
                y += 32
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

/// Überschrift: im Design „Papier und Tinte“ mit Serifen (Fraunces), sonst wie bisher.
struct NHeadlineFont: ViewModifier {
    @Environment(\.nPalette) private var p
    let size: CGFloat
    var weight: Font.Weight = .bold
    func body(content: Content) -> some View {
        if p.paper {
            content.font(.custom("Fraunces-SemiBold", size: size)).tracking(-0.3)
        } else {
            content.font(.system(size: size, weight: weight))
        }
    }
}

extension View {
    func nHeadline(_ size: CGFloat, weight: Font.Weight = .bold) -> some View { modifier(NHeadlineFont(size: size, weight: weight)) }

    func nCard(radius: CGFloat = 22, padding: CGFloat = 16) -> some View {
        modifier(NCardModifier(radius: radius, padding: padding))
    }
}

struct NPrimaryButtonStyle: ButtonStyle {
    @Environment(\.nPalette) private var p
    var height: CGFloat = 54
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(p.selectedInk)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(p.selected, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Sanftes Gluehen um den wichtigsten Knopf, nur bei voller Bewegung.
struct NGlow: ViewModifier {
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .shadow(color: p.accent2.opacity(on ? 0.6 : 0), radius: on ? 14 : 2)
            .onAppear {
                guard motion.full else { return }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { on = true }
            }
    }
}

extension View {
    func nGlow() -> some View { modifier(NGlow()) }
}

struct NQuietButtonStyle: ButtonStyle {
    @Environment(\.nPalette) private var p
    var height: CGFloat = 48
    var onHero = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(onHero ? Color.white : p.ink)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(onHero ? Color.white.opacity(0.17) : p.chip, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct NChip: View {
    @Environment(\.nPalette) private var p
    let text: String
    var selected = false
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 13).padding(.vertical, 8)
            .foregroundStyle(selected ? p.selectedInk : p.chipInk)
            .background(selected ? p.selected : p.chip, in: Capsule())
    }
}

struct NSectionLabel: View {
    @Environment(\.nPalette) private var p
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(p.sub)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }
}

/// Kopfzeile mit Titel, Datum und den Knoepfen Suchen und Ich.
struct NHeader: View {
    @Environment(\.nPalette) private var p
    let title: String
    let subtitle: String
    var onSearch: (() -> Void)?
    var onMe: (() -> Void)?
    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(subtitle).font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                Text(title).font(.system(size: 33, weight: .bold)).tracking(-0.8)
                    .foregroundStyle(p.ink).lineLimit(2).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 8)
            HStack(spacing: 8) {
                if let onSearch { iconButton("magnifyingglass", "Suchen", onSearch) }
                if let onMe { iconButton("person.crop.circle", "Ich: Einstellungen", onMe) }
            }
        }
    }
    private func iconButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(p.ink)
                .frame(width: 44, height: 44)
                .background(p.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(p.cardBorder))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Fortschrittsbalken mit laufendem Glanzstreifen, wenn Bewegung erlaubt ist.
struct NShimmerBar: View {
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    let progress: Double
    var tint: Color? = nil
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width * CGFloat(min(1, max(0, progress)))
            ZStack(alignment: .leading) {
                Capsule().fill(p.line.opacity(p.dark ? 1.4 : 1.2))
                Capsule().fill(tint ?? p.accent).frame(width: width)
                if motion.full && width > 12 {
                    TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                        let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
                        LinearGradient(colors: [.white.opacity(0), .white.opacity(0.65), .white.opacity(0)],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: 36)
                            .offset(x: -36 + (width + 36) * t)
                    }
                    .frame(width: width, alignment: .leading)
                    .clipShape(Capsule())
                }
            }
        }
        .frame(height: 7)
        .accessibilityHidden(true)
    }
}

enum NHaptic {
    static func tap() {
        guard NPrefs.bool(NPrefs.haptics, default: true) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func success() {
        guard NPrefs.bool(NPrefs.haptics, default: true) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func heavy() {
        guard NPrefs.bool(NPrefs.haptics, default: true) else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }
}

enum NFormat {
    static func greeting(_ date: Date = Date()) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<11: return "Guten Morgen."
        case 11..<17: return "Hallo."
        case 17..<23: return "Guten Abend."
        default: return "Noch wach?"
        }
    }
    static func dayLine(_ date: Date = Date()) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE")))
    }
    static func minutes(_ seconds: TimeInterval) -> String {
        let m = max(0, Int((seconds / 60).rounded(.up)))
        if m >= 60 { return "\(m / 60) Std. \(m % 60) Min." }
        return "\(m) Min."
    }
    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
    static func relativeDay(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Heute" }
        if cal.isDateInTomorrow(date) { return "Morgen" }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "de_DE")))
    }
}

// MARK: - 2.2 Huelle fuer die bewaehrten Formulare (Medikation, Kalender, Journal ...)

/// Gibt den bestehenden Bildschirmen das neue Aussehen: Hintergrund, runde Schrift,
/// Orange als Akzent, Karten passend zur Tageszeit. Inhalt und Daten bleiben gleich.
private struct NSkinnedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// true unter `.nSkin()`: alte Seiten lassen ihren eigenen Hintergrund weg.
    var nSkinned: Bool { get { self[NSkinnedKey.self] } set { self[NSkinnedKey.self] = newValue } }
}

struct NSkin: ViewModifier {
    @Environment(\.nPalette) private var p
    func body(content: Content) -> some View {
        content
            .environment(\.nSkinned, true)
            .scrollContentBackground(.hidden)
            .background(NBackground())
            .fontDesign(.default)
            .tint(p.accent2)
            .toolbarBackground(p.bg.opacity(0.92), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .preferredColorScheme(p.dark ? .dark : .light)
    }
}

extension View {
    func nSkin() -> some View { modifier(NSkin()) }
}

enum NAppearance {
    /// Runde, kraeftige Titel in allen Navigationsleisten.
    static func apply() {
        func rounded(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
            return UIFont(descriptor: descriptor, size: size)
        }
        let bar = UINavigationBar.appearance()
        _ = rounded
        bar.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 32, weight: .bold), .kern: -0.8]
        bar.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 17, weight: .semibold)]
        let ink = UIColor(red: 0.086, green: 0.094, blue: 0.114, alpha: 1)
        UISegmentedControl.appearance().selectedSegmentTintColor = UIColor { $0.userInterfaceStyle == .dark ? .white : ink }
        UISegmentedControl.appearance().setTitleTextAttributes([.foregroundColor: UIColor { $0.userInterfaceStyle == .dark ? ink : .white }], for: .selected)
    }
}
