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
        .init(id: "Aurora", title: "Aurora", subtitle: "Polarlicht · elektrisch · lebendig", accent: Color(red: 0.48, green: 0.51, blue: 1), secondary: Color(red: 0.15, green: 0.88, blue: 0.84), colorScheme: .dark, symbol: "sparkles"),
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
    @State private var iconError: String?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Ein KOMPASS.\nSieben Welten.")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                    Text("Wähle, womit du dich wohlfühlst. Die Bedienung bleibt vertraut.")
                        .foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
                ForEach(KOMPASSTheme.all) { theme in
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) { state.settings.theme = theme.id }
                        updateHomeScreenIcon(for: theme)
                    } label: {
                        HStack(spacing: 16) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(LinearGradient(colors: [theme.accent, theme.secondary], startPoint: .topLeading, endPoint: .bottomTrailing))
                                Image(systemName: theme.symbol)
                                    .font(.system(size: 30)).foregroundStyle(.white)
                            }
                            .frame(width: 78, height: 78)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(theme.title).font(.headline)
                                Text(theme.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 3)
                            Image(systemName: KOMPASSTheme.named(state.settings.theme).id == theme.id ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(KOMPASSTheme.named(state.settings.theme).id == theme.id ? theme.accent : Color.secondary)
                                .font(.title2)
                        }
                        .padding(13)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Theme \(theme.title) auswählen")
                }
            }.padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Theme-Studio")
        .alert("App-Icon konnte nicht geändert werden", isPresented: Binding(
            get: { iconError != nil },
            set: { if !$0 { iconError = nil } }
        )) {
            Button("OK", role: .cancel) { iconError = nil }
        } message: {
            Text(iconError ?? "Unbekannter Fehler")
        }
    }

    private func updateHomeScreenIcon(for theme: KOMPASSTheme) {
        guard UIApplication.shared.supportsAlternateIcons else {
            iconError = "Diese iOS-Installation unterstützt alternative App-Icons nicht. Dein Theme wurde trotzdem gewechselt."
            return
        }
        let name: String? = theme.id == "Aurora" ? nil : "AppIcon\(theme.id)"
        guard UIApplication.shared.alternateIconName != name else { return }
        UIApplication.shared.setAlternateIconName(name) { error in
            if let error {
                DispatchQueue.main.async { iconError = error.localizedDescription }
            }
        }
    }
}
