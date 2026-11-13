import SwiftUI
import UIKit

// KOMPASS 2035 – leichte, anhaltbare Lichtbewegungen.
// Effekte sind rein visuell, haben keinen Zugriff auf Nutzerdaten oder KI-Verbindungen.
struct KLivingLight: View {
    let world: KWorld
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("kompass.visuals.liveWorlds.v1") private var liveWorlds = true
    @AppStorage("kompass.visuals.calm.v1") private var calm = false
    @AppStorage(KR1Motion.key) private var motion = "lebendig"

    private var paused: Bool {
        motion != "wow" || reduceMotion || !liveWorlds || calm || scenePhase != .active || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: paused)) { tick in
                let t = paused ? 0.0 : tick.date.timeIntervalSinceReferenceDate
                let w = proxy.size.width
                let h = proxy.size.height
                ZStack {
                    ambient(world.accent, diameter: max(270, w * 1.05), opacity: world.dark ? 0.32 : 0.18)
                        .position(x: w * (0.2 + 0.16 * sin(t / 11)), y: h * (0.18 + 0.09 * cos(t / 15)))
                    ambient(world.secondary, diameter: max(290, w * 1.15), opacity: world.dark ? 0.22 : 0.14)
                        .position(x: w * (0.78 + 0.17 * cos(t / 13)), y: h * (0.39 + 0.12 * sin(t / 17)))
                    ambient(world.accent, diameter: max(260, w * 0.80), opacity: world.dark ? 0.10 : 0.075)
                        .position(x: w * (0.42 + 0.24 * sin(t / 21)), y: h * (0.78 + 0.10 * cos(t / 14)))
                }
                .frame(width: w, height: h)
                .drawingGroup(opaque: false)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func ambient(_ color: Color, diameter: CGFloat, opacity: Double) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(opacity), color.opacity(opacity * 0.38), .clear], center: .center, startRadius: 6, endRadius: diameter * 0.5))
            .frame(width: diameter, height: diameter)
            .blur(radius: 13)
    }
}

// Generische, zugängliche Lichtkante für wichtige Aktionen.
struct KLuminousButtonStyle: ButtonStyle {
    let world: KWorld
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .foregroundStyle(KDesignPalette.adaptive(world.theme.id, .actionText))
            .background {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(LinearGradient(colors: [world.accent, world.secondary.opacity(0.94)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                    .shadow(color: world.accent.opacity(configuration.isPressed ? 0.12 : 0.32), radius: configuration.isPressed ? 5 : 17, y: 6)
            }
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

// Eine stilisierte Kompassrose. Durch Tippen wird die tatsächliche Fokusansicht geöffnet.
struct KOrbitalCompass: View {
    let world: KWorld
    let fraction: Double
    let label: String
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("kompass.visuals.liveWorlds.v1") private var liveWorlds = true
    @AppStorage("kompass.visuals.calm.v1") private var calm = false
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @Environment(\.scenePhase) private var scenePhase
    private var pauseOrbit: Bool {
        motion != "wow" || reduceMotion || !liveWorlds || calm || scenePhase != .active || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: pauseOrbit)) { tick in
                    let angle = pauseOrbit ? 0.0 : tick.date.timeIntervalSinceReferenceDate * 8.0
                    Circle()
                        .trim(from: 0.05, to: 0.27)
                        .stroke(world.secondary.opacity(0.63), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 155, height: 155)
                        .rotationEffect(.degrees(angle))
                        .shadow(color: world.secondary.opacity(0.45), radius: 7)
                }
                Circle()
                    .strokeBorder(world.accent.opacity(0.11), lineWidth: 14)
                    .frame(width: 136, height: 136)
                Circle()
                    .trim(from: 0, to: max(0.018, min(1, fraction)))
                    .stroke(AngularGradient(colors: [world.secondary, world.accent, world.secondary], center: .center), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .frame(width: 136, height: 136)
                    .rotationEffect(.degrees(-90))
                ForEach(0..<24, id: \.self) { index in
                    Capsule()
                        .fill(index.isMultiple(of: 3) ? world.accent.opacity(0.86) : world.muted.opacity(0.32))
                        .frame(width: index.isMultiple(of: 3) ? 2.5 : 1.2, height: index.isMultiple(of: 3) ? 10 : 5)
                        .offset(y: -57)
                        .rotationEffect(.degrees(Double(index) * 15))
                }
                Circle()
                    .fill(world.dark ? Color.black.opacity(0.38) : Color.white.opacity(0.65))
                    .frame(width: 85, height: 85)
                    .overlay(Circle().strokeBorder(world.accent.opacity(0.24), lineWidth: 1))
                Image(systemName: "location.north.fill")
                    .font(.system(size: 37, weight: .regular))
                    .rotationEffect(.degrees(-24))
                    .foregroundStyle(LinearGradient(colors: [world.accent, world.secondary], startPoint: .top, endPoint: .bottom))
                    .shadow(color: world.accent.opacity(0.55), radius: 13)
                Image(systemName: "sparkle")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(world.ink)
                    .offset(x: 32, y: 30)
            }
            .frame(width: 157, height: 157)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Kompass: \(label). Fokusmodus öffnen")
        .accessibilityHint("Startet den ruhigen Vollbildmodus für den nächsten Schritt")
    }
}

struct KDetailAtmosphere: View {
    let world: KWorld
    let kicker: String
    let title: String
    let subtitle: String
    let symbol: String
    var body: some View {
        KR1HeroFrame {
            HStack(spacing: 15) {
                VStack(alignment: .leading, spacing: 10) {
                    KR1Brow(text: kicker)
                    Text(title)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(world.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.subheadline).foregroundStyle(world.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: symbol)
                    .font(.system(size: 35, weight: .ultraLight))
                    .foregroundStyle(world.accent)
                    .shadow(color: world.accent.opacity(0.52), radius: 16)
            }
        }
    }
}
