import SwiftUI
import UIKit

// 1.7: visuelle Gestaltung ohne Migration der bestehenden Daten.
// Alte gespeicherte Namen bleiben als kompatible Aliase erhalten.
struct KOMPASSTheme: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let accent: Color
    let secondary: Color
    let colorScheme: ColorScheme
    let symbol: String

    static let all: [KOMPASSTheme] = [
        .init(id: "Aurora", title: "Neon Flow", subtitle: "Neon × Liquid · räumlich · lebendig", accent: Color(red: 0.63, green: 0.39, blue: 1), secondary: Color(red: 0.25, green: 0.90, blue: 0.94), colorScheme: .dark, symbol: "sparkles"),
        .init(id: "Zen", title: "Zen", subtitle: "Warm · hell · reizarm", accent: Color(red: 0.41, green: 0.53, blue: 0.38), secondary: Color(red: 0.79, green: 0.65, blue: 0.43), colorScheme: .light, symbol: "leaf"),
        .init(id: "Noir", title: "Noir", subtitle: "Kontrast · Tiefe · Präzision", accent: Color(red: 0.83, green: 0.85, blue: 0.92), secondary: Color(red: 0.44, green: 0.51, blue: 0.67), colorScheme: .dark, symbol: "moon.stars.fill"),
        .init(id: "Sunset", title: "Sunset", subtitle: "Sonnenlicht · Wärme · Energie", accent: Color(red: 1, green: 0.55, blue: 0.37), secondary: Color(red: 0.82, green: 0.35, blue: 0.73), colorScheme: .dark, symbol: "sun.horizon.fill"),
        .init(id: "Forest", title: "Forest", subtitle: "Wald · Erholung · Klarheit", accent: Color(red: 0.33, green: 0.81, blue: 0.64), secondary: Color(red: 0.20, green: 0.46, blue: 0.43), colorScheme: .dark, symbol: "tree.fill"),
        .init(id: "Lavender", title: "Lavender", subtitle: "Leicht · sanft · freundlich", accent: Color(red: 0.52, green: 0.42, blue: 0.91), secondary: Color(red: 0.84, green: 0.65, blue: 0.96), colorScheme: .light, symbol: "cloud.sun.fill"),
        .init(id: "Mono", title: "Mono", subtitle: "Reduziert · deutlich · ruhig", accent: Color(red: 0.19, green: 0.21, blue: 0.24), secondary: Color(red: 0.65, green: 0.66, blue: 0.68), colorScheme: .light, symbol: "circle.lefthalf.filled")
    ]

    static func named(_ name: String) -> KOMPASSTheme {
        if let result = all.first(where: { $0.id == name }) { return result }
        switch name {
        case "Salbei": return all[4]
        case "Sonnenaufgang": return all[3]
        default: return all[0]
        }
    }
}

struct KOMPASSHero: View {
    let themeName: String
    let focusCount: Int
    let routineCount: Int
    private var theme: KOMPASSTheme { KOMPASSTheme.named(themeName) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                        .font(.caption2.bold()).tracking(2).opacity(0.78)
                    Text("Dein Raum.\nDein Tempo.")
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Du musst heute nicht alles schaffen.")
                        .font(.subheadline).opacity(0.84)
                }
                Spacer(minLength: 4)
                Image(systemName: theme.symbol)
                    .font(.system(size: 27, weight: .medium))
                    .frame(width: 59, height: 59)
                    .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 19))
                    .accessibilityHidden(true)
            }
            HStack(spacing: 10) {
                heroStat(value: "\(focusCount)", label: "im Fokus", symbol: "scope")
                heroStat(value: "\(routineCount)", label: "Routinen", symbol: "arrow.triangle.2.circlepath")
                Spacer(minLength: 0)
                Image(systemName: "safari.fill")
                    .font(.title2).rotationEffect(.degrees(-25)).opacity(0.75)
            }
        }
        .foregroundStyle(theme.colorScheme == .dark ? Color.white : Color.black.opacity(0.85))
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 29)
                .fill(LinearGradient(colors: [theme.accent.opacity(theme.colorScheme == .dark ? 0.85 : 0.42), theme.secondary.opacity(0.63), theme.accent.opacity(0.36)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(alignment: .topTrailing) {
                    Circle().fill(.white.opacity(0.12)).frame(width: 210).blur(radius: 30).offset(x: 85, y: -90)
                        .clipShape(RoundedRectangle(cornerRadius: 29))
                }
        }
        .accessibilityElement(children: .contain)
    }

    private func heroStat(value: String, label: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            Text(value).fontWeight(.bold)
            Text(label)
        }
        .font(.caption)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(.white.opacity(0.14), in: Capsule())
    }
}

struct KOMPASSThemeGallery: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var iconError: String?
    private var world: KWorld { KWorld(state.settings.theme) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 19) {
                KWorldHeader(kicker: "KOMPASS DESIGN STUDIO", title: "Sieben Welten.", subtitle: "Du entscheidest jeden Tag neu, wie dein KOMPASS aussieht. Das App-Icon zieht mit.", icon: "paintpalette.fill", world: world)
                KGlassCard(world: world) {
                    Label("Dein aktueller Look", systemImage: "checkmark.seal.fill")
                        .font(.caption.weight(.bold)).foregroundStyle(world.accent)
                    Text(world.theme.title)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(world.ink)
                    Text("Wähle unten eine andere Welt. Die Änderung ist sofort sichtbar und bleibt gespeichert.")
                        .font(.subheadline).foregroundStyle(world.muted)
                }
                ForEach(KOMPASSTheme.all) { theme in
                    themeOption(theme)
                }
                Text("Der Wechsel des Home-Bildschirm-Icons wird von iOS gesteuert. Dabei kann eine Systembestätigung erscheinen. Bei nicht unterstützten Installationen bleibt deine neue App-Farbwelt trotzdem aktiv.")
                    .font(.caption).foregroundStyle(world.muted)
                    .padding(.horizontal, 2).padding(.bottom, 19)
            }.padding(.horizontal, 19).padding(.top, 12)
        }
        .background(KWorldBackground(world: world))
        .navigationTitle("Theme-Studio")
        .navigationBarTitleDisplayMode(.inline)
        .alert("App-Icon konnte nicht geändert werden", isPresented: Binding(
            get: { iconError != nil },
            set: { if !$0 { iconError = nil } }
        )) {
            Button("OK", role: .cancel) { iconError = nil }
        } message: {
            Text(iconError ?? "Unbekannter Fehler")
        }
    }

    private func themeOption(_ theme: KOMPASSTheme) -> some View {
        let active = world.theme.id == theme.id
        let preview = KWorld(theme.id)
        return Button {
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 0.32)) { state.settings.theme = theme.id }
            } else { state.settings.theme = theme.id }
            UISelectionFeedbackGenerator().selectionChanged()
            updateHomeScreenIcon(for: theme)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    Group {
                        if theme.id == "Aurora" {
                            KR1FluidField().frame(height: 152).clipped()
                        } else {
                            Image(preview.artName).resizable().scaledToFill()
                                .frame(height: 152).clipped()
                        }
                    }
                    .overlay(LinearGradient(colors: [.black.opacity(0.09), .black.opacity(0.74)], startPoint: .top, endPoint: .bottom))
                    HStack(alignment: .bottom, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(theme.title).font(.system(size: 27, weight: .bold, design: .rounded))
                            Text(theme.subtitle).font(.caption).lineLimit(2)
                        }
                        Spacer()
                        Image(systemName: active ? "checkmark.circle.fill" : "circle.dotted")
                            .font(.system(size: 27))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(.white).padding(17)
                }
                HStack(spacing: 9) {
                    Circle().fill(theme.accent).frame(width: 13, height: 13)
                    Circle().fill(theme.secondary).frame(width: 13, height: 13)
                    Text(active ? "Aktiv · Icon ausgewählt" : "Dieses Theme verwenden")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(world.ink)
                    Spacer()
                    Image(systemName: "app.fill").foregroundStyle(theme.accent)
                }
                .padding(.horizontal, 17).padding(.vertical, 14)
                .background(world.strongSurface)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(active ? theme.accent : world.ink.opacity(0.07), lineWidth: active ? 2.5 : 1))
            .shadow(color: .black.opacity(world.dark ? 0.14 : 0.05), radius: 11, y: 7)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Theme \(theme.title) auswählen\(active ? ", aktuell aktiv" : "")")
    }

    private func updateHomeScreenIcon(for theme: KOMPASSTheme) {
        guard UIApplication.shared.supportsAlternateIcons else {
            iconError = "Diese Installation unterstützt alternative App-Icons nicht. Das Theme wurde trotzdem gewechselt."
            return
        }
        let iconName: String? = theme.id == "Aurora" ? nil : "AppIcon\(theme.id)"
        guard UIApplication.shared.alternateIconName != iconName else { return }
        UIApplication.shared.setAlternateIconName(iconName) { error in
            if let error { DispatchQueue.main.async { iconError = error.localizedDescription } }
        }
    }
}
