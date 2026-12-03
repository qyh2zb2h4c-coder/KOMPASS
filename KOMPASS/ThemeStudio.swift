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
