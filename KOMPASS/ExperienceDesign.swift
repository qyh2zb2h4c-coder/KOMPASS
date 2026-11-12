import SwiftUI
import UIKit

// KOMPASS 1.8 – Living Worlds. Das Designsystem ist reine Darstellung.
// Keine bestehenden Datenformate, Datenbank-Schlüssel oder KI-Einstellungen werden migriert.
struct KWorld {
    let theme: KOMPASSTheme
    init(_ name: String) { theme = KOMPASSTheme.named(name) }
    // R1.2: bestehende Inhalte übernehmen nun die KLAR × NAH-Farben.
    // Die gespeicherte historische Theme-Wahl wird nicht verändert; die neue
    // Darstellung ist über kompass.k2.appearance.v1 steuerbar.
    var dark: Bool {
        switch UserDefaults.standard.string(forKey: "kompass.k2.appearance.v1") ?? "automatic" {
        case "dark": return true
        case "light": return false
        default: return UITraitCollection.current.userInterfaceStyle == .dark
        }
    }
    var background: Color {
        dark ? Color(red: 0.106, green: 0.098, blue: 0.098)
             : Color(red: 0.994, green: 0.972, blue: 0.948)
    }
    var surface: Color {
        dark ? Color(red: 0.17, green: 0.157, blue: 0.153) : .white
    }
    var strongSurface: Color { surface }
    var ink: Color {
        dark ? Color(red: 0.97, green: 0.941, blue: 0.906)
             : Color(red: 0.19, green: 0.20, blue: 0.22)
    }
    var muted: Color {
        dark ? Color(red: 0.73, green: 0.70, blue: 0.67)
             : Color(red: 0.43, green: 0.42, blue: 0.42)
    }
    var accent: Color {
        dark ? Color(red: 0.99, green: 0.65, blue: 0.39)
             : Color(red: 0.90, green: 0.41, blue: 0.12)
    }
    var secondary: Color { Color(red: 0.98, green: 0.72, blue: 0.48) }
    var artName: String { "World\(theme.id)" }
    var headline: String {
        switch theme.id {
        case "Zen": return "Ein ruhiger Anfang."
        case "Noir": return "Klarheit im Moment."
        case "Sunset": return "Heute ist dein Tag."
        case "Forest": return "Wachse in deinem Tempo."
        case "Lavender": return "Mach es dir leicht."
        case "Mono": return "Weniger. Aber besser."
        default: return "Dein Weg. Dein Tempo."
        }
    }
    var motivation: String {
        switch theme.id {
        case "Noir", "Mono": return "Nur der nächste Schritt zählt."
        case "Zen", "Lavender": return "Es darf heute leicht sein."
        default: return "Du musst nicht alles auf einmal schaffen."
        }
    }
}

struct KWorldBackground: View {
    let world: KWorld
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        // Auch alte Unteransichten bekommen denselben zurückhaltenden Hintergrund
        // wie Mein Jetzt – ohne animierte alte Weltbilder und Neon-Leuchteffekte.
        ZStack {
            let dark = scheme == .dark
            let base = dark ? Color(red: 0.106, green: 0.098, blue: 0.098)
                            : Color(red: 0.994, green: 0.972, blue: 0.948)
            base
            LinearGradient(
                colors: [Color(red: 0.97, green: 0.66, blue: 0.40).opacity(dark ? 0.10 : 0.13), .clear, base],
                startPoint: .topTrailing,
                endPoint: .bottomLeading
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct KGlassCard<Content: View>: View {
    let world: KWorld
    var padding: CGFloat = 19
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    private var overdrive: Bool {
        KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) && motion == "wow" && phase == .active
    }
    var body: some View {
        let dark = scheme == .dark
        let surface = dark ? Color(red: 0.17, green: 0.157, blue: 0.153) : Color.white
        VStack(alignment: .leading, spacing: 13) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .fill(surface)
                    .overlay(KR1LiveSurface(tint: world.accent, corner: 23, intensity: overdrive ? 1.0 : 0.7))
            }
            .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous)
                .strokeBorder(Color(red: 0.78, green: 0.64, blue: 0.51).opacity(dark ? 0.24 : 0.20), lineWidth: 0.8))
            .shadow(color: .black.opacity(dark ? 0.11 : 0.04), radius: 13, y: 6)
            .shadow(color: world.accent.opacity(overdrive ? 0.12 : 0.04), radius: overdrive ? 20 : 10, y: 8)
    }
}

struct KSectionHeading: View {
    let name: String
    let detail: String?
    init(_ name: String, detail: String? = nil) { self.name = name; self.detail = detail }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(.system(.title3, design: .rounded, weight: .bold))
            Spacer()
            if let detail { Text(detail).font(.caption.weight(.medium)).foregroundStyle(.secondary) }
        }
    }
}

struct KTag: View {
    let text: String
    let symbol: String
    let color: Color
    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 11).padding(.vertical, 8)
            .background(color.opacity(0.15), in: Capsule())
    }
}

struct KWorldHeader: View {
    let kicker: String
    let title: String
    let subtitle: String
    let icon: String
    let world: KWorld
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        let ink = dark ? Color(red: 0.97, green: 0.94, blue: 0.91)
                       : Color(red: 0.19, green: 0.20, blue: 0.22)
        let muted = dark ? Color(red: 0.73, green: 0.70, blue: 0.67)
                         : Color(red: 0.43, green: 0.42, blue: 0.42)
        let orange = dark ? Color(red: 0.99, green: 0.65, blue: 0.39)
                          : Color(red: 0.90, green: 0.41, blue: 0.12)
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 9) {
                Text(kicker.uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .tracking(1.6).foregroundStyle(orange)
                Text(title)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .tracking(-0.9).foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.subheadline).foregroundStyle(muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 2)
            Image(systemName: icon)
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(orange)
                .frame(width: 57, height: 57)
                .background(orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 17))
                .accessibilityHidden(true)
        }
        .padding(.top, 12).padding(.bottom, 11)
    }
}

// R1.2 Buildfix: Diese von mehreren Bestandsansichten verwendete Kachel
// muss beim Wechsel zum neuen gemeinsamen Designsystem erhalten bleiben.
struct KActionTile: View {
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
        HStack(spacing: 15) {
            ZStack {
                if overdrive { KR1Pulse(active: true).frame(width: 53, height: 53) }
                Image(systemName: icon)
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(world.accent)
                    .frame(width: 53, height: 53)
                    .background(world.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(world.accent.opacity(0.18)))
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(world.ink)
                Text(subtitle).font(.caption).foregroundStyle(world.muted).lineLimit(2)
            }
            Spacer(minLength: 3)
            Image(systemName: "arrow.up.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(world.accent)
                .frame(width: 30, height: 30)
                .background(world.accent.opacity(0.10), in: Circle())
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 23, style: .continuous)
                .fill(world.surface.opacity(0.65))
                .overlay(KR1LiveSurface(tint: world.accent, corner: 23, intensity: overdrive ? 1.0 : 0.72))
        }
        .overlay(RoundedRectangle(cornerRadius: 23).strokeBorder(world.accent.opacity(0.18), lineWidth: 1))
        .shadow(color: world.accent.opacity(overdrive ? 0.12 : 0.04), radius: overdrive ? 18 : 8, y: 7)
    }
}

// Das kurz sichtbare Markenerlebnis ersetzt NICHT den statischen iOS-Launchscreen.
struct KOpening: View {
    let world: KWorld
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    var body: some View {
        ZStack {
            KWorldBackground(world: world)
            VStack(spacing: 19) {
                KR1Emblem(size: 125, progress: 0.84)
                    .scaleEffect(appeared ? 1 : 0.82)
                    .accessibilityHidden(true)
                Text("KOMPASS").font(.system(size: 32, weight: .bold, design: .rounded))
                    .tracking(6).foregroundStyle(world.ink)
                Text("Ein Schritt reicht für den Anfang.")
                    .font(.subheadline).foregroundStyle(world.muted)
            }
            .opacity(appeared ? 1 : 0)
            VStack {
                Spacer()
                Button("Direkt loslegen") { done() }
                    .font(.caption.weight(.medium)).foregroundStyle(world.muted)
                    .padding(.bottom, 27)
            }
        }
        .onAppear {
            if reduceMotion { appeared = true } else {
                withAnimation(.spring(response: 0.65, dampingFraction: 0.78)) { appeared = true }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

// Die bestehenden detaillierten Editoren und Formulare werden ebenfalls in die
// neue Farb- und Hintergrundwelt integriert. Ihre Fachlogik bleibt unangetastet.
private struct KDetailCanvasModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let dark = scheme == .dark
        let orange = dark ? Color(red: 0.99, green: 0.65, blue: 0.39)
                          : Color(red: 0.90, green: 0.41, blue: 0.12)
        let base = dark ? Color(red: 0.106, green: 0.098, blue: 0.098)
                        : Color(red: 0.994, green: 0.972, blue: 0.948)
        content
            .scrollContentBackground(.hidden)
            .background(base.ignoresSafeArea())
            .tint(orange)
    }
}

extension View {
    func kompassCanvas() -> some View { modifier(KDetailCanvasModifier()) }
}
