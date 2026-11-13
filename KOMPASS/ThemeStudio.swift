import SwiftUI
import UIKit

// Drei statt sieben Designwelten. Alte IDs werden bei der Anzeige in
// KDesignWorld.resolve auf GLUT gemappt; es gibt keine destruktive Migration.
struct KOMPASSTheme: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let accent: Color
    let secondary: Color
    let symbol: String

    static let all: [KOMPASSTheme] = KDesignWorld.allCases.map { world in
        KOMPASSTheme(id: world.id, title: world.title, subtitle: world.subtitle,
                     accent: KDesignPalette.adaptive(world.id, .primary),
                     secondary: KDesignPalette.adaptive(world.id, .secondary), symbol: world.symbol)
    }

    static func named(_ name: String) -> KOMPASSTheme {
        all.first(where: { $0.id == KDesignWorld.resolve(name).id }) ?? all[0]
    }
}

struct KOMPASSHero: View {
    let themeName: String
    let focusCount: Int
    let routineCount: Int
    @Environment(\.colorScheme) private var scheme
    private var theme: KOMPASSTheme { KOMPASSTheme.named(themeName) }
    private var colors: KDesignPalette { KDesignPalette(theme: theme.id, dark: scheme == .dark) }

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
                    .background(colors.primary.opacity(0.16), in: RoundedRectangle(cornerRadius: 19))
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
        .foregroundStyle(colors.text)
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 29)
                .fill(LinearGradient(colors: [colors.surface, colors.raised, colors.primarySoft],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(alignment: .topTrailing) {
                    Circle().fill(colors.secondary.opacity(0.14)).frame(width: 180)
                        .blur(radius: 32).offset(x: 70, y: -75)
                }
                .clipShape(RoundedRectangle(cornerRadius: 29))
        }
        .overlay(RoundedRectangle(cornerRadius: 29).strokeBorder(colors.line.opacity(0.65), lineWidth: 1))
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
        .background(colors.primary.opacity(0.12), in: Capsule())
    }
}

struct KOMPASSThemeGallery: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @AppStorage("kompass.k2.appearance.v1") private var appearance = "automatic"
    private var currentWorld: KWorld { KWorld(state.settings.theme) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                KWorldHeader(kicker: "DEIN DESIGN", title: "Drei Welten. Dein KOMPASS.",
                             subtitle: "Wähle deine Farbwelt. Hell und Dunkel funktionieren in jeder Variante.",
                             icon: "paintpalette.fill", world: currentWorld)
                ForEach(KOMPASSTheme.all) { theme in themeOption(theme) }
                KGlassCard(world: currentWorld) {
                    Label("Erscheinungsbild", systemImage: "circle.lefthalf.filled")
                        .font(.headline).foregroundStyle(currentWorld.ink)
                    Picker("Darstellung", selection: $appearance) {
                        Text("Wie iOS").tag("automatic")
                        Text("Hell").tag("light")
                        Text("Dunkel").tag("dark")
                    }.pickerStyle(.segmented)
                    Text("Die Auswahl gilt für alle drei Farbwelten. Das App-Icon bleibt unabhängig davon unverändert.")
                        .font(.caption).foregroundStyle(currentWorld.muted)
                }
            }.padding(.horizontal, 19).padding(.top, 14).padding(.bottom, 30)
        }
        .background(KWorldBackground(world: currentWorld))
        .navigationTitle("Designwelten")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func themeOption(_ theme: KOMPASSTheme) -> some View {
        let selected = KDesignWorld.resolve(state.settings.theme).id == theme.id
        let colors = KDesignPalette(theme: theme.id, dark: scheme == .dark)
        return Button {
            if reduceMotion {
                state.settings.theme = theme.id
            } else {
                withAnimation(.easeInOut(duration: 0.26)) { state.settings.theme = theme.id }
            }
            UserDefaults.standard.set(theme.id, forKey: KDesignPalette.mirrorKey)
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [colors.background, colors.surface, colors.raised],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    HStack(spacing: 13) {
                        Image(systemName: theme.symbol)
                            .font(.system(size: 29, weight: .medium)).foregroundStyle(colors.primary)
                            .frame(width: 65, height: 65)
                            .background(colors.primarySoft, in: RoundedRectangle(cornerRadius: 20))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(theme.title).font(.system(size: 23, weight: .bold, design: .rounded))
                                .foregroundStyle(colors.text)
                            Text(theme.subtitle).font(.caption).foregroundStyle(colors.secondaryText)
                            HStack(spacing: 6) {
                                Capsule().fill(colors.primary).frame(width: 28, height: 5)
                                Capsule().fill(colors.secondary).frame(width: 22, height: 5)
                                Capsule().fill(colors.tertiary).frame(width: 16, height: 5)
                            }.padding(.top, 5)
                        }
                        Spacer(minLength: 1)
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title2).foregroundStyle(colors.primary)
                    }.padding(17)
                }
                .frame(height: 132)
                Text(selected ? "Ausgewählt" : "Diese Farbwelt wählen")
                    .font(.caption.weight(.semibold)).foregroundStyle(currentWorld.muted)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(currentWorld.surface)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22)
                .strokeBorder(selected ? currentWorld.accent : currentWorld.muted.opacity(0.20),
                              lineWidth: selected ? 2 : 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(theme.title) auswählen\(selected ? ", derzeit aktiv" : "")")
    }
}
