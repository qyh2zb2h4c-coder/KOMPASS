import SwiftUI
import UIKit

// KOMPASS 1.8 – Living Worlds. Das Designsystem ist reine Darstellung.
// Keine bestehenden Datenformate, Datenbank-Schlüssel oder KI-Einstellungen werden migriert.
struct KWorld {
    let theme: KOMPASSTheme
    init(_ name: String) { theme = KOMPASSTheme.named(name) }
    var dark: Bool { theme.colorScheme == .dark }
    var background: Color {
        switch theme.id {
        case "Zen": return Color(red: 0.965, green: 0.957, blue: 0.928)
        case "Lavender": return Color(red: 0.972, green: 0.956, blue: 0.995)
        case "Mono": return Color(red: 0.955, green: 0.958, blue: 0.959)
        case "Forest": return Color(red: 0.033, green: 0.096, blue: 0.094)
        case "Sunset": return Color(red: 0.102, green: 0.066, blue: 0.130)
        case "Noir": return Color(red: 0.040, green: 0.048, blue: 0.070)
        default: return Color(red: 0.055, green: 0.071, blue: 0.150)
        }
    }
    var surface: Color {
        dark ? Color(red: 0.16, green: 0.19, blue: 0.25).opacity(0.84) : .white.opacity(0.91)
    }
    var strongSurface: Color {
        dark ? Color(red: 0.19, green: 0.21, blue: 0.30) : .white
    }
    var ink: Color { dark ? .white : Color(red: 0.13, green: 0.15, blue: 0.19) }
    var muted: Color { dark ? Color.white.opacity(0.67) : Color.black.opacity(0.58) }
    var accent: Color { theme.accent }
    var secondary: Color { theme.secondary }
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
    var body: some View {
        Group {
            if world.theme.id == "Aurora" {
                KR1FluidField()
            } else {
                GeometryReader { proxy in
                    ZStack(alignment: .top) {
                        world.background
                        Image(world.artName).resizable().scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height * 0.77)
                            .clipped()
                            .opacity(world.dark ? 0.63 : 0.35)
                        LinearGradient(colors: [.clear, world.background.opacity(0.67), world.background], startPoint: .top, endPoint: .bottom)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                }.ignoresSafeArea()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct KGlassCard<Content: View>: View {
    let world: KWorld
    var padding: CGFloat = 19
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 13) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(world.dark ? Color(red: 0.091, green: 0.113, blue: 0.211).opacity(0.92) : Color.white.opacity(0.92))
                    .overlay {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(LinearGradient(colors: [world.accent.opacity(world.dark ? 0.13 : 0.05), .clear, world.secondary.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    .overlay {
                        if world.theme.id == "Aurora" { KR1GradientBorder(corner: 26) }
                        else { RoundedRectangle(cornerRadius: 26).strokeBorder(world.ink.opacity(0.095), lineWidth: 1) }
                    }
                    .shadow(color: world.dark ? world.accent.opacity(0.105) : .black.opacity(0.05), radius: 19, y: 9)
            }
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
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                KR1Brow(text: kicker)
                Text(title)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .tracking(-1.3).foregroundStyle(world.ink)
                    .minimumScaleFactor(0.80)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.subheadline).foregroundStyle(world.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 2)
            ZStack {
                Circle().fill(world.accent.opacity(0.16)).blur(radius: 14)
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(world.accent)
                    .shadow(color: world.accent.opacity(0.38), radius: 10)
            }
            .frame(width: 65, height: 65)
            .overlay(Circle().strokeBorder(world.accent.opacity(0.24)))
            .accessibilityHidden(true)
        }
        .padding(.top, 12).padding(.bottom, 11)
    }
}

struct KActionTile: View {
    let icon: String
    let title: String
    let subtitle: String
    let world: KWorld
    var body: some View {
        HStack(spacing: 15) {
            Image(systemName: icon)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(world.accent)
                .frame(width: 53, height: 53)
                .background(world.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(world.accent.opacity(0.18)))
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
        .background(world.surface.opacity(0.65), in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23).strokeBorder(world.accent.opacity(0.18), lineWidth: 1))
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
    @EnvironmentObject private var state: AppState
    func body(content: Content) -> some View {
        let world = KWorld(state.settings.theme)
        content
            .scrollContentBackground(.hidden)
            .background(KWorldBackground(world: world))
            .tint(world.accent)
    }
}

extension View {
    func kompassCanvas() -> some View { modifier(KDetailCanvasModifier()) }
}
