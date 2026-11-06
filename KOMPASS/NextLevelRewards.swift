import SwiftUI
import UIKit

// A single completion signal covers every screen that calls AppState.completeTask.
// No task data, counters, backups or AI provider settings are changed here.
extension Notification.Name {
    static let kompassTaskCompleted = Notification.Name("kompass.task.completed.v1")
}

struct KRewardMoment: Identifiable {
    let id = UUID()
    let taskTitle: String
}

// A deliberately brief, non-blocking positive moment. Nothing in this view is scored.
struct KCompletionBurst: View {
    let world: KWorld
    let title: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("kompass.visuals.calm.v1") private var calm = false
    @AppStorage(KR1Motion.key) private var r1Motion = "lebendig"
    @State private var launched = false

    private var quiet: Bool { reduceMotion || calm || r1Motion == "ruhig" }
    private var particleCount: Int { r1Motion == "wow" ? 88 : 48 }
    private var colors: [Color] { [world.accent, world.secondary, .white, .yellow, .mint, .pink] }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Keep the screen underneath visible, and never intercept interaction.
                if !quiet {
                    ForEach(0..<particleCount, id: \.self) { index in
                        let radians = Double(index) * 2.399963229728653
                        let radius = 110 + Double((index * 71) % (r1Motion == "wow" ? 310 : 215))
                        let dx = cos(radians) * radius
                        let dy = sin(radians) * radius * 1.12 - 23
                        Capsule(style: .continuous)
                            .fill(colors[index % colors.count])
                            .frame(width: index.isMultiple(of: 4) ? 7 : 5, height: index.isMultiple(of: 3) ? 16 : 10)
                            .rotationEffect(.degrees(Double((index * 47) % 360) + (launched ? 240 : 0)))
                            .offset(x: launched ? CGFloat(dx) : 0, y: launched ? CGFloat(dy) : 0)
                            .opacity(launched ? 0 : 0.95)
                            .position(x: geometry.size.width / 2, y: geometry.size.height * 0.45)
                    }
                }
                VStack(spacing: 9) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: quiet ? 33 : 53, weight: .light))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(world.accent, world.secondary.opacity(0.70))
                        .shadow(color: world.accent.opacity(quiet ? 0 : 0.7), radius: quiet ? 0 : 21)
                    Text("Geschafft!")
                        .font(.system(size: quiet ? 21 : 27, weight: .bold, design: .rounded))
                        .foregroundStyle(world.ink)
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(world.muted)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text("Ein schöner Schritt auf deinem Weg ✨")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(world.accent)
                }
                .padding(.horizontal, 23)
                .padding(.vertical, quiet ? 15 : 23)
                .frame(maxWidth: 300)
                .background {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(world.strongSurface.opacity(0.97))
                        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(world.accent.opacity(0.46), lineWidth: 1))
                        .shadow(color: world.accent.opacity(quiet ? 0.06 : 0.36), radius: quiet ? 6 : 35)
                }
                .scaleEffect(quiet ? 1 : (launched ? 1 : 0.78))
                .opacity(quiet || launched ? 1 : 0.70)
                .position(x: geometry.size.width / 2, y: geometry.size.height * 0.45)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Aufgabe abgeschlossen. Geschafft: \(title)")
        .onAppear {
            if !quiet {
                withAnimation(.easeOut(duration: 1.35)) { launched = true }
            } else { launched = true }
        }
    }
}

struct KVisualSettingsView: View {
    @EnvironmentObject private var state: AppState
    @AppStorage("kompass.visuals.liveWorlds.v1") private var liveWorlds = true
    @AppStorage("kompass.visuals.calm.v1") private var calmWorlds = false
    @AppStorage(KR1Motion.key) private var r1Motion = "lebendig"
    @AppStorage("kompass.rewards.enabled.v1") private var rewardsEnabled = true
    @AppStorage("kompass.rewards.haptics.v1") private var rewardHaptics = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var world: KWorld { KWorld(state.settings.theme) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                KDetailAtmosphere(world: world, kicker: "R1 · NEON FLOW", title: "Deine Welt. Dein Flow.", subtitle: "Du bestimmst, wie intensiv sich KOMPASS anfühlen soll.", symbol: "sparkles.rectangle.stack.fill")
                KGlassCard(world: world) {
                    Label("Lebendige Welten", systemImage: "waveform.path")
                        .font(.headline).foregroundStyle(world.ink)
                    Toggle("Sanfte Lichtbewegungen", isOn: $liveWorlds)
                    Toggle("Ruhige Darstellung", isOn: $calmWorlds)
                    Text("Bei Stromsparmodus, im Hintergrund und mit der iOS-Einstellung „Bewegung reduzieren“ pausieren die bewegten Lichter automatisch.")
                        .font(.caption).foregroundStyle(world.muted)
                }
                KGlassCard(world: world) {
                    Label("R1 · Bewegungsintensität", systemImage: "waveform.path.ecg")
                        .font(.headline).foregroundStyle(world.ink)
                    Picker("Animationsstil", selection: $r1Motion) {
                        Text("Ruhig").tag("ruhig")
                        Text("Lebendig").tag("lebendig")
                        Text("Wow").tag("wow")
                    }
                    .pickerStyle(.segmented)
                    Text("Animationen bei Navigation, Fokus und Erfolg. Die iOS-Einstellung „Bewegung reduzieren“ hat immer Vorrang.")
                        .font(.caption).foregroundStyle(world.muted)
                }
                KGlassCard(world: world) {
                    Label("Dein Erledigt-Moment", systemImage: "party.popper.fill")
                        .font(.headline).foregroundStyle(world.ink)
                    Toggle("Belohnung beim Abschließen", isOn: $rewardsEnabled)
                    Toggle("Haptisches Feedback", isOn: $rewardHaptics)
                        .disabled(!rewardsEnabled)
                    Text("Kurzes Konfetti, ein Lichtimpuls und auf Wunsch eine sanfte Vibration. Kein Punktezwang, keine Streaks, keine Strafen.")
                        .font(.caption).foregroundStyle(world.muted)
                    if rewardsEnabled {
                        Button {
                            NotificationCenter.default.post(name: .kompassTaskCompleted, object: nil, userInfo: ["taskTitle": "Dein kleiner Fortschritt"])
                        } label: {
                            Label("Belohnung ausprobieren", systemImage: "party.popper")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(world.accent)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Zeigt die Belohnung zur Vorschau, ohne eine Aufgabe zu verändern")
                    }
                }
                if reduceMotion {
                    Label("iOS hat „Bewegung reduzieren“ aktiviert. KOMPASS zeigt daher eine ruhige Bestätigung ohne fliegendes Konfetti.", systemImage: "accessibility")
                        .font(.footnote).foregroundStyle(world.muted)
                }
                NavigationLink { KOMPASSThemeGallery() } label: {
                    KActionTile(icon: "paintpalette", title: "Designwelt wechseln", subtitle: "Sieben Welten und passende App-Icons", world: world)
                }.buttonStyle(.plain)
            }
            .padding(20)
        }
        .background(KWorldBackground(world: world))
        .tint(world.accent)
        .navigationTitle("Erlebnis")
    }
}
