import SwiftUI
import UIKit

// KLAR × NAH – R1–R3-Korrektur: sichtbarer Fokus-Kartenübergang und variable Erfolgsmomente.
// Kein neues Aufgaben-, Kalender-, Medikamenten- oder Backup-Datenmodell.
// Neue lokale Darstellungseinstellungen liegen bewusst in eigenen UserDefaults-Keys.
private enum K2Prefs {
    static let appearance = "kompass.k2.appearance.v1"  // automatic | light | dark
    static let favorites = "kompass.k2.favorites.v1"
}

// Der Ursprung des Fokus-Morphs wird im globalen Koordinatensystem ermittelt.
// Damit wird die Animation nicht von der Navigationsstack-Hierarchie abhängig.
private struct K2FocusHeroFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if !next.isEmpty { value = next }
    }
}

private struct K2Style {
    let dark: Bool
    let background: Color
    let surface: Color
    let secondarySurface: Color
    let ink: Color
    let secondaryInk: Color
    let accent: Color
    let secondaryAccent: Color
    let softAccent: Color
    let border: Color
    let actionInk: Color

    init(dark: Bool, theme: String) {
        self.dark = dark
        let palette = KDesignPalette(theme: theme, dark: dark)
        background = palette.background
        surface = palette.surface
        secondarySurface = palette.raised
        ink = palette.text
        secondaryInk = palette.secondaryText
        accent = palette.primary
        secondaryAccent = palette.secondary
        softAccent = palette.primarySoft
        border = palette.line.opacity(dark ? 0.47 : 0.65)
        actionInk = palette.actionText
    }
}

// R-02: Kompakter Einstieg in der tatsächlichen K2-Hauptoberfläche.
private struct K2SearchLaunchButton: View {
    let style: K2Style
    var compact = false
    @State private var presented = false

    var body: some View {
        Button { presented = true } label: {
            if compact {
                Image(systemName: "magnifyingglass")
                    .font(.title3)
                    .foregroundStyle(style.ink)
                    .frame(width: 47, height: 47)
                    .background(style.surface, in: Circle())
            } else {
                HStack(spacing: 11) {
                    Image(systemName: "magnifyingglass").foregroundStyle(style.accent)
                    Text("In KOMPASS suchen").foregroundStyle(style.ink)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(style.secondaryInk)
                }
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(style.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(style.border))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Alle Bereiche von KOMPASS durchsuchen")
        .sheet(isPresented: $presented) { KGlobalSearchView() }
    }
}

private struct K2Background: View {
    let style: K2Style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @AppStorage("kompass.visuals.calm.v1") private var calm = false
    @State private var drifting = false

    // Sehr langsame Bewegung ohne Timeline, Video-Decoder oder Frame-Schleife.
    private var ambientEnabled: Bool {
        motion == "wow" && !reduceMotion && !calm && scenePhase == .active &&
        !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                style.background
                LinearGradient(
                    colors: [style.secondaryAccent.opacity(style.dark ? 0.09 : 0.055),
                             .clear, style.background],
                    startPoint: .topTrailing, endPoint: .bottomLeading
                )
                Circle()
                    .fill(style.accent.opacity(style.dark ? 0.07 : 0.045))
                    .frame(width: 310, height: 310)
                    .blur(radius: 74)
                    .offset(x: 170, y: -240)

                // Der Ambient-Effekt sitzt hinter allen Karten und Interaktionen.
                if ambientEnabled {
                    Ellipse()
                        .fill(style.accent.opacity(style.dark ? 0.19 : 0.095))
                        .frame(width: min(geometry.size.width * 0.72, 285),
                               height: min(geometry.size.height * 0.30, 240))
                        .blur(radius: 52)
                        .offset(x: drifting ? geometry.size.width * 0.29 : -geometry.size.width * 0.29,
                                y: drifting ? -geometry.size.height * 0.22 : geometry.size.height * 0.24)
                    Ellipse()
                        .fill(style.secondaryAccent.opacity(style.dark ? 0.13 : 0.075))
                        .frame(width: min(geometry.size.width * 0.64, 250),
                               height: min(geometry.size.height * 0.27, 210))
                        .blur(radius: 48)
                        .offset(x: drifting ? -geometry.size.width * 0.23 : geometry.size.width * 0.28,
                                y: drifting ? geometry.size.height * 0.20 : -geometry.size.height * 0.26)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .onAppear { refreshAmbient() }
            .onChange(of: ambientEnabled) { _, _ in refreshAmbient() }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func refreshAmbient() {
        guard ambientEnabled else {
            drifting = false
            return
        }
        guard !drifting else { return }
        withAnimation(.easeInOut(duration: 19).repeatForever(autoreverses: true)) {
            drifting = true
        }
    }
}

private struct K2Card<Content: View>: View {
    let style: K2Style
    var padding: CGFloat = 18
    var live: Bool = false
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    private var overdrive: Bool {
        KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) && motion == "wow" && phase == .active
    }
    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .fill(style.surface)
                    .overlay(KR1LiveSurface(tint: style.accent, corner: 23,
                                            intensity: 0.70, allowsContinuousMotion: live))
            }
            .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(style.border, lineWidth: 0.7))
            .shadow(color: .black.opacity(style.dark ? 0.11 : 0.042), radius: 13, y: 6)
            .shadow(color: style.accent.opacity(overdrive ? 0.14 : 0.04), radius: overdrive ? 18 : 10, y: 8)
    }
}

private struct K2ActionButton: View {
    let title: String
    let icon: String
    let style: K2Style
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    private var overdrive: Bool {
        KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) && motion == "wow" && phase == .active
    }
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .foregroundStyle(style.actionInk)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(style.accent.gradient)
                        .overlay(KR1LiveSurface(tint: .white, corner: 16, intensity: 0.48))
                }
                .shadow(color: style.accent.opacity(overdrive ? 0.28 : 0.10), radius: overdrive ? 18 : 8, y: 5)
        }
        .buttonStyle(KR1PressStyle(reaction: .soft))
    }
}

private enum K2Tab: String, CaseIterable {
    case now = "Jetzt", tasks = "Aufgaben", calendar = "Kalender", areas = "Bereiche", zentrale = "Zentrale"
    var symbol: String {
        switch self {
        case .now: return "house"
        case .tasks: return "checkmark.circle"
        case .calendar: return "calendar"
        case .areas: return "square.grid.2x2"
        case .zentrale: return "bolt"
        }
    }
}

// Eine einzige, vollständige Bereichsliste – dieselben IDs werden für die Favoriten verwendet.
private enum K2Area: String, CaseIterable, Identifiable {
    case thoughts, wellbeing, medical, medication, household, tasks, calendar, settings, backup
    var id: String { rawValue }
    var title: String {
        switch self {
        case .thoughts: return "Gedankenfänger"
        case .wellbeing: return "Wohlbefinden"
        case .medical: return "Arztgespräche"
        case .medication: return "Medikation"
        case .household: return "Haushaltstimer"
        case .tasks: return "Aufgaben & Routinen"
        case .calendar: return "Kalender"
        case .settings: return "Einstellungen"
        case .backup: return "Daten & Backup"
        }
    }
    var subtitle: String {
        switch self {
        case .thoughts: return "Sprechen oder schreiben"
        case .wellbeing: return "Journal und Gefühle"
        case .medical: return "Themen und Termine"
        case .medication: return "Einnahme und Vorrat"
        case .household: return "Waschmaschine & mehr"
        case .tasks: return "Planen und beginnen"
        case .calendar: return "Deine Termine"
        case .settings: return "Darstellung anpassen"
        case .backup: return "Sicherungen verwalten"
        }
    }
    var symbol: String {
        switch self {
        case .thoughts: return "brain.head.profile"
        case .wellbeing: return "heart.text.square"
        case .medical: return "stethoscope"
        case .medication: return "pills"
        case .household: return "timer"
        case .tasks: return "checkmark.circle"
        case .calendar: return "calendar"
        case .settings: return "slider.horizontal.3"
        case .backup: return "externaldrive"
        }
    }
}

private enum K2QuickSheet: String, Identifiable {
    case thought, task, appointment, journal, timer
    var id: String { rawValue }
}

// Eigene Navigationsbasis: Das Dock ist ein SIBLING des Navigationsstacks, kein
// schwebendes Overlay über dem ScrollView. Damit kann Text unten erreicht werden.
struct K2ExperienceRoot: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("kompass.today.manualFocus.v1") private var widgetManualFocus = false
    @AppStorage("kompass.today.focusIDs.v1") private var widgetFocusIDs = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(K2Prefs.appearance) private var appearance = "automatic"
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @AppStorage("kompass.rewards.enabled.v1") private var rewardsEnabled = true
    @AppStorage("kompass.rewards.haptics.v1") private var rewardHaptics = true
    @State private var tab: K2Tab = .now
    @State private var quickOpen = false
    @State private var activeSheet: K2QuickSheet?
    @State private var widgetMedicationOpen = false
    @State private var reward: KRewardMoment?
    @State private var splashShown = true
    @State private var portalFocus: KFocusRequest?
    @State private var focusHeroFrame: CGRect = .zero
    @State private var rewardVariant = 0
    @Namespace private var focusNamespace
    @Namespace private var quickNamespace
    private var scheme: ColorScheme? {
        switch appearance { case "light": return .light; case "dark": return .dark; default: return nil }
    }
    private var style: K2Style { K2Style(dark: (scheme ?? systemScheme) == .dark, theme: state.settings.theme) }
    private var animation: Animation? { KR1Motion.spring(reduceMotion: reduceMotion, mode: motion) }

    var body: some View {
        ZStack {
            K2Background(style: style)
            VStack(spacing: 0) {
                NavigationStack {
                    Group {
                        switch tab {
                        case .now: K2HomeScreen(focus: $portalFocus, focusNamespace: focusNamespace, style: style)
                        case .tasks: K2TaskScreen(focus: $portalFocus, style: style)
                        case .calendar: K2CalendarScreen(style: style)
                        case .areas: K2AreasScreen(style: style)
                        case .zentrale: KZentraleScreen(style: style)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .toolbar(.hidden, for: .navigationBar)
                    .background(K2Background(style: style))
                }
                .id(tab)
                .transition(reduceMotion || motion == "ruhig"
                            ? .opacity
                            : .asymmetric(insertion: .opacity.combined(with: .offset(x: 20)),
                                          removal: .opacity.combined(with: .offset(x: -15))))
                // Die Tab-Leiste behält beim Morph ihren Platz. Dadurch springt die
                // Karte während der Animation nicht durch eine Layoutverschiebung.
                dock
                    .opacity(portalFocus == nil ? 1 : 0)
                    .allowsHitTesting(portalFocus == nil)
            }
            .accessibilityHidden(portalFocus != nil || quickOpen)
            if let request = portalFocus {
                K2FocusPortal(request: request, style: style,
                              heroFrame: tab == .now ? focusHeroFrame : .zero) {
                    portalFocus = nil
                }
                .zIndex(5)
            }
            if quickOpen {
                quickOverlay
                    .transition(reduceMotion || motion == "ruhig" ? .opacity : .opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)))
                    .zIndex(7)
            }
            if let reward, rewardsEnabled {
                // Nur ein kurzer Erledigt-Moment – kein eigenes Leistungs-Scoring.
                K2SuccessOverlay(title: reward.taskTitle, style: style, variant: rewardVariant)
                    .id(reward.id).transition(.opacity).zIndex(4)
                    .allowsHitTesting(false)
            }
            if splashShown { K2Splash(style: style).transition(.opacity).zIndex(8) }
        }
        .preferredColorScheme(scheme)
        .tint(style.accent)
        .onAppear {
            KWidgetRuntimeState.current = state
            publishWidgetSummary()
            UserDefaults.standard.set(KDesignWorld.resolve(state.settings.theme).id,
                                      forKey: KDesignPalette.mirrorKey)
        }
        .onChange(of: state.settings.theme) { _, selected in
            UserDefaults.standard.set(KDesignWorld.resolve(selected).id,
                                      forKey: KDesignPalette.mirrorKey)
        }
        .onPreferenceChange(K2FocusHeroFrameKey.self) { frame in
            if !frame.isEmpty { focusHeroFrame = frame }
        }
        .onOpenURL { url in handleWidgetURL(url) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { publishWidgetSummary() }
        }
        .onChange(of: widgetManualFocus) { _, _ in publishWidgetSummary() }
        .onChange(of: widgetFocusIDs) { _, _ in publishWidgetSummary() }
        .sheet(isPresented: $widgetMedicationOpen) {
            NavigationStack { MedicationView() }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .thought: QuickThoughtSheet()
            case .task: AddTaskSheet()
            case .appointment: AppointmentEditSheet(existing: nil)
            case .journal: K2JournalCompose(style: style)
            case .timer: KHouseholdTimerView()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kompassTaskCompleted)) { message in
            guard rewardsEnabled else { return }
            let title = message.userInfo?["taskTitle"] as? String ?? "Deine Aufgabe"
            if rewardHaptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            rewardVariant = (rewardVariant + 1) % 4
            withAnimation(reduceMotion ? nil : .easeOut(duration: motion == "ruhig" ? 0.16 : 0.25)) {
                reward = KRewardMoment(taskTitle: title)
            }
        }
        .task(id: reward?.id) {
            guard reward != nil else { return }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 1200 : (motion == "wow" ? 3100 : 1900)))
            if !Task.isCancelled {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) { reward = nil }
            }
        }
        .task {
            await KOMPASSReminders.syncAllAppointments(CalendarStore.shared.entries)
            await KOMPASSReminders.syncAllTasks(state.tasks)
        }
        .task {
            // Tatsächlich sichtbarer Einmal-Startmoment, kein endloser Loop.
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 250 : (motion == "wow" ? 3050 : (motion == "lebendig" ? 2550 : 1650))))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { splashShown = false }
        }
    }

    private func publishWidgetSummary() {
        KWidgetBridge.publish(tasks: state.tasks, settings: state.settings,
                              appointments: CalendarStore.shared.entries)
    }

    private func handleWidgetURL(_ url: URL) {
        guard url.scheme?.lowercased() == "kompass" else { return }
        splashShown = false
        quickOpen = false
        switch url.host?.lowercased() {
        case "now":
            tab = .now
        case "thought":
            tab = .now
            activeSheet = .thought
        case "calendar":
            tab = .calendar
        case "medication":
            tab = .now
            widgetMedicationOpen = true
        case "focus":
            tab = .now
            let rawID = url.pathComponents.dropFirst().first
            if let rawID, let id = UUID(uuidString: rawID),
               state.tasks.contains(where: { $0.id == id && $0.isAvailable }) {
                portalFocus = KFocusRequest(id: id)
            }
        case "zentrale":
            tab = .zentrale
        default:
            break
        }
    }

    private var dock: some View {
        HStack(spacing: 0) {
            dockTab(.now)
            dockTab(.tasks)
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(animation) { quickOpen = true }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 25, weight: .medium))
                    .frame(width: 53, height: 53)
                    .foregroundStyle(style.actionInk)
                    .background(style.accent.gradient, in: Circle())
                    .matchedGeometryEffect(id: "klarNah.quick.plus", in: quickNamespace, isSource: !quickOpen)
                    .shadow(color: style.accent.opacity(0.24), radius: 8, y: 3)
            }
            .buttonStyle(KR1PressStyle())
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Schnellerfassen")
            dockTab(.calendar)
            dockTab(.zentrale)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 5)
        .background(style.surface)
        .overlay(alignment: .top) { Rectangle().fill(style.border).frame(height: 0.6) }
    }

    private func dockTab(_ item: K2Tab) -> some View {
        Button {
            guard tab != item else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(animation) { tab = item }
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    if item == .zentrale {
                        // Pulsierender Halo für die Zentrale
                        K2ZentraleDockGlow(active: tab == item, accent: style.accent,
                                           reduceMotion: reduceMotion)
                    }
                    Image(systemName: tab == item ? item.symbol + ".fill" : item.symbol)
                        .font(.system(size: 21, weight: .medium))
                        .frame(height: 25)
                        .foregroundStyle(tab == item ? style.accent : style.secondaryInk)
                        .symbolEffect(.bounce, value: tab == item && item == .zentrale)
                }
                Text(item.rawValue)
                    .font(.system(size: 10, weight: tab == item ? .bold : .medium))
                    .foregroundStyle(tab == item ? style.accent : style.secondaryInk)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 49)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tab == item ? .isSelected : [])
    }

    // Separater Puls-Halo fürs Zentrale-Icon
    private var reduceMotion: Bool {
        // Liest den aktuellen Wert direkt aus der Accessibility-Umgebung.
        // Wir nutzen hier einen Fallback; der echte Wert kommt per @Environment im View.
        UIAccessibility.isReduceMotionEnabled
    }

    // Das zentrale Plus öffnet eine Ebene in derselben Ansicht; kein doppelter
    // Sheet-Wechsel. Die Ziel-Formulare bleiben unverändert.
    private var quickOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(style.dark ? 0.60 : 0.30)
                .ignoresSafeArea()
                .onTapGesture { withAnimation(animation) { quickOpen = false } }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 13) {
                    Image(systemName: "plus")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(style.actionInk)
                        .frame(width: 49, height: 49)
                        .background(style.accent.gradient, in: Circle())
                        .matchedGeometryEffect(id: "klarNah.quick.plus", in: quickNamespace, isSource: true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Schnell festhalten")
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .foregroundStyle(style.ink)
                        Text("Eine Sache reicht für den Anfang.")
                            .font(.caption).foregroundStyle(style.secondaryInk)
                    }
                    Spacer(minLength: 4)
                    Button {
                        withAnimation(animation) { quickOpen = false }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(style.secondaryInk)
                            .frame(width: 40, height: 40)
                            .background(style.secondarySurface, in: Circle())
                    }
                    .accessibilityLabel("Schnellaktionen schließen")
                }
                quickRow(.thought, label: "Gedanke einfangen", icon: "brain.head.profile")
                quickRow(.task, label: "Aufgabe anlegen", icon: "checkmark.circle")
                quickRow(.appointment, label: "Termin eintragen", icon: "calendar.badge.plus")
                quickRow(.journal, label: "Journal schreiben", icon: "heart.text.square")
                quickRow(.timer, label: "Haushaltstimer starten", icon: "timer")
            }
            .padding(18)
            .frame(maxWidth: 560)
            .background(style.surface, in: RoundedRectangle(cornerRadius: 27, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 27, style: .continuous)
                .strokeBorder(style.border, lineWidth: 0.8))
            .shadow(color: .black.opacity(0.20), radius: 25, y: 10)
            .padding(.horizontal, 13)
            .padding(.bottom, 12)
        }
    }

    private func quickRow(_ target: K2QuickSheet, label: String, icon: String) -> some View {
        Button {
            withAnimation(animation) { quickOpen = false }
            activeSheet = target
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 19))
                    .foregroundStyle(style.accent)
                    .frame(width: 34, height: 34)
                    .background(style.softAccent, in: RoundedRectangle(cornerRadius: 11))
                Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(style.ink)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.caption.weight(.semibold))
                    .foregroundStyle(style.secondaryInk)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(style.secondarySurface.opacity(style.dark ? 0.65 : 0.50), in: RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(KR1PressStyle())
        .accessibilityHint("Öffnet das vorhandene Formular")
    }

}

// Die Karte wird nicht per undurchsichtiger View-Überblendung ersetzt:
// Eine sichtbare Kopie der Kartenfläche fährt von der gemessenen Quellposition
// bis an die Displayränder; erst dann erscheint der unveränderte Fokusinhalt.
// Die umgekehrte Bewegung läuft beim Schließen – auch bei unverändertem Timer.
private struct K2FocusPortal: View {
    let request: KFocusRequest
    let style: K2Style
    let heroFrame: CGRect
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @State private var expanded = false
    @State private var contentVisible = false
    @State private var closing = false

    private var hasOrigin: Bool {
        !heroFrame.isEmpty && heroFrame.width > 80 && heroFrame.height > 80
    }
    private var canMorph: Bool { hasOrigin && !reduceMotion }
    private var morphDuration: Double {
        motion == "ruhig" ? 0.34 : (motion == "wow" ? 0.64 : 0.50)
    }
    private var morphAnimation: Animation {
        if motion == "ruhig" { return .easeInOut(duration: morphDuration) }
        return .spring(response: morphDuration, dampingFraction: motion == "wow" ? 0.78 : 0.88)
    }

    var body: some View {
        GeometryReader { geometry in
            let global = geometry.frame(in: .global)
            let origin = CGRect(x: heroFrame.minX - global.minX,
                                y: heroFrame.minY - global.minY,
                                width: heroFrame.width, height: heroFrame.height)
            let actual = canMorph && !expanded ? origin : CGRect(origin: .zero, size: geometry.size)

            ZStack {
                // Die Hauptseite bleibt während der Kartenvergrößerung sichtbar.
                // Erst im Vollbild schließt sich der Hintergrund nahtlos.
                style.background.ignoresSafeArea()
                    .opacity(contentVisible || !canMorph ? 1 : 0)
                RoundedRectangle(cornerRadius: actual.width < geometry.size.width - 1 ? 23 : 0,
                                 style: .continuous)
                    .fill(expanded || !canMorph ? style.background : style.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: actual.width < geometry.size.width - 1 ? 23 : 0,
                                         style: .continuous)
                            .strokeBorder(style.accent.opacity(expanded ? 0 : 0.20), lineWidth: 1)
                    }
                    .frame(width: actual.width, height: actual.height)
                    .position(x: actual.midX, y: actual.midY)
                    .shadow(color: .black.opacity(expanded ? 0 : 0.12), radius: expanded ? 0 : 16)
                    .accessibilityHidden(true)
                if motion == "wow" && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled {
                    K2MorphLightShow(expanded: expanded, accent: style.accent)
                        .opacity(contentVisible || closing ? 0 : 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                // Fokusinhalt bleibt in der iPhone-Safe-Area; nur das darunterliegende
                // Bühnenbild darf weiterhin in Notch/Dynamic Island hineinreichen.
                KImmersiveFocusView(taskID: request.id, onClose: dismissFocus)
                    .opacity(contentVisible ? 1 : 0)
                    .allowsHitTesting(contentVisible && !closing)
                    .accessibilityHidden(!contentVisible)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        // P0: Kein ignoresSafeArea auf dem gesamten Portal!
        // Sonst liegt die echte Schließen-Taste unter der Statusleiste.
        .task {
            guard canMorph else {
                expanded = true
                contentVisible = true
                return
            }
            // Eine echte Layout-Runde für die Anfangsposition zulassen.
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled else { return }
            withAnimation(morphAnimation) { expanded = true }
            try? await Task.sleep(for: .milliseconds(motion == "ruhig" ? 230 : (motion == "wow" ? 700 : 285)))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: motion == "ruhig" ? 0.18 : 0.29)) {
                contentVisible = true
            }
        }
    }

    private func dismissFocus() {
        guard !closing else { return }
        closing = true
        guard canMorph else { close(); return }
        withAnimation(.easeIn(duration: 0.14)) { contentVisible = false }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(170))
            guard !Task.isCancelled else { return }
            withAnimation(morphAnimation) { expanded = false }
            try? await Task.sleep(for: .milliseconds(Int(morphDuration * 1000) + 90))
            guard !Task.isCancelled else { return }
            close()
        }
    }
}

// Kurze, nicht interaktive Wow-Inszenierung beim Entfalten der Fokuskarte.
// Die Fachansicht/Schließen-Taste bleiben oberhalb dieses Effekts.
private struct K2MorphLightShow: View {
    let expanded: Bool
    let accent: Color
    var body: some View {
        GeometryReader { proxy in
            let span = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle()
                    .stroke(accent.opacity(expanded ? 0 : 0.78), lineWidth: 3)
                    .frame(width: span * 0.53, height: span * 0.53)
                    .scaleEffect(expanded ? 2.8 : 0.35)
                Circle()
                    .stroke(Color.white.opacity(expanded ? 0 : 0.55), lineWidth: 1.4)
                    .frame(width: span * 0.48, height: span * 0.48)
                    .scaleEffect(expanded ? 3.4 : 0.55)
                ForEach(0..<18, id: \.self) { index in
                    let angle = Double(index) * (Double.pi * 2 / 18)
                    Capsule()
                        .fill(index.isMultiple(of: 3) ? Color.white : accent)
                        .frame(width: index.isMultiple(of: 3) ? 5 : 3,
                               height: index.isMultiple(of: 3) ? 34 : 20)
                        .rotationEffect(.radians(angle + Double.pi / 2))
                        .offset(x: expanded ? CGFloat(cos(angle)) * span * 0.77 : 0,
                                y: expanded ? CGFloat(sin(angle)) * span * 0.98 : 0)
                        .opacity(expanded ? 0 : 0.9)
                }
                Image(systemName: "sparkle")
                    .font(.system(size: 41, weight: .ultraLight))
                    .foregroundStyle(Color.white.opacity(expanded ? 0 : 0.85))
                    .scaleEffect(expanded ? 3.2 : 0.25)
            }
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .allowsHitTesting(false)
    }
}

private struct K2Splash: View {
    let style: K2Style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @State private var ringProgress: CGFloat = 0
    @State private var emblemVisible = false
    @State private var revealedLetters = 0
    @State private var captionVisible = false
    @State private var lightSweep = false
    @State private var finale = false
    private let letters = Array("KOMPASS")

    // Das aufwändige Intro ist nur bei freiwillig aktiviertem WOW sichtbar.
    // Die Choreografie hat keinen unendlichen Timeline- oder Partikel-Loop.
    private var dramatic: Bool {
        motion == "wow" && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }
    private var canAnimate: Bool {
        !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        ZStack {
            K2Background(style: style)

            if dramatic {
                Circle()
                    .fill(style.accent.opacity(0.22))
                    .frame(width: 260, height: 260)
                    .blur(radius: 60)
                    .offset(x: -90, y: -100)
                    .scaleEffect(lightSweep ? 1.30 : 0.70)
                    .opacity(lightSweep ? 0.52 : 0.82)
                Circle()
                    .fill(style.secondaryAccent.opacity(0.18))
                    .frame(width: 230, height: 230)
                    .blur(radius: 58)
                    .offset(x: 100, y: 105)
                    .scaleEffect(lightSweep ? 1.22 : 0.75)
                    .opacity(lightSweep ? 0.49 : 0.78)
            }

            VStack(spacing: 18) {
                ZStack {
                    if dramatic {
                        Circle()
                            .stroke(style.secondaryAccent.opacity(0.34), lineWidth: 1)
                            .frame(width: 204, height: 204)
                            .scaleEffect(lightSweep ? 1 : 0.70)
                            .opacity(lightSweep ? 0.85 : 0)
                        Circle()
                            .stroke(style.accent.opacity(0.56),
                                    style: StrokeStyle(lineWidth: 1.4, dash: [3, 11]))
                            .frame(width: 180, height: 180)
                            .rotationEffect(.degrees(lightSweep ? 35 : -25))
                            .opacity(lightSweep ? 0.85 : 0)
                        ForEach(0..<8, id: \.self) { index in
                            Capsule()
                                .fill(index.isMultiple(of: 2) ? style.accent : style.secondaryAccent)
                                .frame(width: 2, height: finale ? 15 : 5)
                                .offset(y: -112)
                                .rotationEffect(.degrees(Double(index) * 45))
                                .opacity(finale ? 0.85 : 0)
                        }
                    }
                    Circle()
                        .stroke(style.accent.opacity(0.18), lineWidth: 3)
                        .frame(width: 142, height: 142)
                    Circle()
                        .trim(from: 0.01, to: max(0.015, ringProgress))
                        .stroke(style.accent.gradient,
                                style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .frame(width: 142, height: 142)
                        .rotationEffect(.degrees(-90))
                        .shadow(color: style.accent.opacity(dramatic ? 0.50 : 0.12),
                                radius: dramatic ? 13 : 3)
                    if dramatic {
                        Circle()
                            .trim(from: 0.02, to: 0.19)
                            .stroke(style.secondaryAccent.opacity(0.87),
                                    style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .frame(width: 157, height: 157)
                            .rotationEffect(.degrees(lightSweep ? 285 : -55))
                    }
                    Image(systemName: "safari")
                        .font(.system(size: 72, weight: .ultraLight))
                        .foregroundStyle(style.accent)
                        .scaleEffect(emblemVisible ? (finale && dramatic ? 1.06 : 1) : 0.48)
                        .rotationEffect(.degrees(dramatic && !emblemVisible ? -22 : 0))
                        .opacity(emblemVisible ? 1 : 0.06)
                        .shadow(color: style.secondaryAccent.opacity(dramatic && finale ? 0.32 : 0), radius: 14)
                }
                .frame(height: dramatic ? 224 : 170)

                HStack(spacing: 2) {
                    ForEach(letters.indices, id: \.self) { index in
                        Text(String(letters[index]))
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundStyle(style.ink)
                            .opacity(revealedLetters > index ? 1 : 0)
                            .offset(y: revealedLetters > index ? 0 : (dramatic ? 27 : 12))
                            .scaleEffect(revealedLetters > index ? 1 : 0.72)
                            .rotation3DEffect(.degrees(dramatic && revealedLetters <= index ? -38 : 0),
                                              axis: (x: 1, y: 0, z: 0))
                            .shadow(color: style.accent.opacity(dramatic && revealedLetters > index ? 0.24 : 0),
                                    radius: 8)
                    }
                }
                .minimumScaleFactor(0.75)
                .lineLimit(1)
                .accessibilityLabel("KOMPASS")

                ZStack {
                    Capsule().fill(style.accent.opacity(0.12)).frame(width: 144, height: 3)
                    Capsule()
                        .fill(LinearGradient(colors: [style.accent, style.secondaryAccent],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: lightSweep ? 144 : 4, height: 3)
                        .shadow(color: style.accent.opacity(dramatic ? 0.44 : 0), radius: 7)
                }
                .opacity(revealedLetters == letters.count ? 1 : 0)

                Text("Dein Alltag. Dein Tempo.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(style.secondaryInk)
                    .opacity(captionVisible ? 1 : 0)
                    .offset(y: captionVisible ? 0 : 11)
            }
            .padding(.horizontal, 22)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task {
            guard canAnimate else {
                ringProgress = 0.94
                emblemVisible = true
                revealedLetters = letters.count
                captionVisible = true
                lightSweep = true
                finale = true
                return
            }
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: motion == "ruhig" ? 0.35 : 0.72)) {
                ringProgress = 0.94
                emblemVisible = true
                lightSweep = true
            }
            try? await Task.sleep(for: .milliseconds(motion == "ruhig" ? 160 : 360))
            guard !Task.isCancelled else { return }
            for index in letters.indices {
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: dramatic ? 0.38 : 0.28, dampingFraction: 0.82)) {
                    revealedLetters = index + 1
                }
                try? await Task.sleep(for: .milliseconds(motion == "ruhig" ? 75 : (dramatic ? 135 : 105)))
            }
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.27)) {
                captionVisible = true
                finale = dramatic
            }
        }
    }
}

// Vier klar unterscheidbare, kurze Bestätigungen – kein Punktesystem, keine
// manipulativen Streaks. Ruhig reduziert Partikel auf null (kein Ruckeln),
// Lebendig/Wow bieten unterschiedliche Trajektorien und farbige Symbole.
// Vier klar unterscheidbare Abschluss-Choreografien ohne Leistungspunktesystem.
// Nur im opt-in-Wow-Modus mit Lichtwellen, Ringimpulsen und Partikelbahnen.
private struct K2SuccessOverlay: View {
    let title: String
    let style: K2Style
    let variant: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @AppStorage("kompass.visuals.calm.v1") private var calmWorlds = false
    @State private var burst = false
    @State private var halo = false
    @State private var arrived = false

    private var quiet: Bool {
        reduceMotion || calmWorlds || motion == "ruhig" || ProcessInfo.processInfo.isLowPowerModeEnabled
    }
    private var wow: Bool { motion == "wow" && !quiet }
    private var count: Int { wow ? 52 : 16 }
    private var headline: String {
        switch variant % 4 {
        case 0: return "Geschafft!"
        case 1: return "Ein Schritt geschafft!"
        case 2: return "Das ist erledigt!"
        default: return "Ein Haken mehr!"
        }
    }
    private var subtitle: String {
        switch variant % 4 {
        case 0: return "Du hast dir einen Moment verdient."
        case 1: return "Auch kleine Schritte zählen."
        case 2: return "Du kannst stolz auf diesen Schritt sein."
        default: return "Jetzt darf es auch einfach gut sein."
        }
    }
    private var symbol: String {
        switch variant % 4 {
        case 0: return "checkmark.seal.fill"
        case 1: return "sparkles"
        case 2: return "star.circle.fill"
        default: return "heart.circle.fill"
        }
    }
    private func particlePoint(_ index: Int) -> CGPoint {
        let angle = Double(index) * 2.3999632297 + Double(variant) * 0.58
        let range = wow ? 215.0 : 105.0
        switch variant % 4 {
        case 0: // Sternenexplosion nach außen
            return CGPoint(x: CGFloat(cos(angle) * range), y: CGFloat(sin(angle) * range * 0.90))
        case 1: // Goldregen nach oben
            return CGPoint(x: CGFloat(cos(angle) * range * 0.75), y: CGFloat(-80 - Double(index % 7) * (wow ? 22 : 12)))
        case 2: // Spiralbewegung
            let spiral = range * (0.35 + Double(index % 11) / 16)
            return CGPoint(x: CGFloat(cos(angle + 1) * spiral), y: CGFloat(sin(angle + 1) * spiral))
        default: // Seitliche Lichtflügel
            return CGPoint(x: CGFloat((index.isMultiple(of: 2) ? 1.0 : -1.0) * range * (0.4 + Double(index % 7) / 12)),
                           y: CGFloat(sin(angle) * range * 0.6))
        }
    }
    var body: some View {
        ZStack {
            if wow {
                // Zwei nacheinander expandierende Halo-Ringe sowie vertikale Lichtachse.
                Circle()
                    .stroke(style.accent.opacity(halo ? 0 : 0.75), lineWidth: halo ? 0.7 : 5)
                    .frame(width: 250, height: 250)
                    .scaleEffect(halo ? 2.75 : 0.18)
                Circle()
                    .stroke(Color.white.opacity(halo ? 0 : 0.68), lineWidth: 2)
                    .frame(width: 180, height: 180)
                    .scaleEffect(halo ? 3.6 : 0.35)
                Capsule()
                    .fill(LinearGradient(colors: [.clear, style.accent.opacity(0.23), .clear], startPoint: .top, endPoint: .bottom))
                    .frame(width: halo ? 4 : 70, height: halo ? 520 : 80)
                    .opacity(halo ? 0 : 0.9)
            }
            VStack(spacing: 10) {
                ZStack {
                    if !quiet {
                        ForEach(0..<count, id: \.self) { index in
                            let point = particlePoint(index)
                            Capsule(style: .continuous)
                                .fill(index.isMultiple(of: 3) ? style.accent :
                                      (index.isMultiple(of: 2) ? Color(red: 1, green: 0.89, blue: 0.68) : style.softAccent))
                                .frame(width: index.isMultiple(of: 4) ? 7 : 4,
                                       height: index.isMultiple(of: 3) ? 19 : 9)
                                .rotationEffect(.degrees(burst ? Double(index * 53 % 360) : 0))
                                .offset(x: burst ? point.x : 0,
                                        y: burst ? point.y : 0)
                                .scaleEffect(burst ? 0.38 : 1)
                                .opacity(burst ? 0 : 0.95)
                        }
                    }
                    if wow {
                        Circle()
                            .stroke(style.accent.opacity(halo ? 0 : 0.85), lineWidth: 4)
                            .frame(width: 68, height: 68)
                            .scaleEffect(halo ? 2.45 : 0.5)
                    }
                    Image(systemName: symbol)
                        .font(.system(size: quiet ? 43 : (wow ? 72 : 59), weight: .medium))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(style.accent, style.softAccent)
                        .scaleEffect(quiet ? 1 : (arrived ? 1 : 0.25))
                        .rotationEffect(.degrees(quiet ? 0 : (arrived ? 0 : -28)))
                        .shadow(color: style.accent.opacity(wow ? 0.60 : 0.12), radius: wow ? 18 : 4)
                }
                .frame(height: wow ? 101 : 84)
                Text(headline)
                    .font(.system(size: wow ? 26 : 23, weight: .bold, design: .rounded))
                    .foregroundStyle(style.ink)
                    .multilineTextAlignment(.center)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(style.secondaryInk)
                    .multilineTextAlignment(.center).lineLimit(2)
                if !quiet {
                    Text(subtitle)
                        .font(.caption.weight(wow ? .semibold : .regular))
                        .foregroundStyle(style.accent)
                        .multilineTextAlignment(.center)
                        .padding(.top, 3)
                }
            }
            .padding(.horizontal, 23)
            .padding(.vertical, quiet ? 17 : (wow ? 32 : 26))
            .frame(maxWidth: 330)
            .background(style.surface, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 25, style: .continuous)
                .strokeBorder(style.accent.opacity(quiet ? 0.12 : (wow ? 0.62 : 0.25)), lineWidth: wow ? 1.5 : 0.8))
            .shadow(color: style.accent.opacity(quiet ? 0.04 : (wow ? 0.38 : 0.23)), radius: quiet ? 3 : (wow ? 34 : 22), y: 9)
            .scaleEffect(quiet ? 1 : (arrived ? 1 : (wow ? 0.72 : 0.90)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .onAppear {
            guard !quiet else { burst = true; arrived = true; halo = true; return }
            withAnimation(.spring(response: wow ? 0.65 : 0.43, dampingFraction: wow ? 0.64 : 0.77)) {
                burst = true
                arrived = true
            }
            if wow {
                withAnimation(.easeOut(duration: 1.25)) { halo = true }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct K2PageHeading: View {
    let eyebrow: String
    let title: String
    let detail: String
    let style: K2Style
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(eyebrow.uppercased())
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .tracking(1.5).foregroundStyle(style.accent)
            Text(title)
                .font(.system(size: 33, weight: .bold, design: .rounded))
                .tracking(-0.8).foregroundStyle(style.ink)
                .minimumScaleFactor(0.8)
            Text(detail).font(.subheadline).foregroundStyle(style.secondaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 10)
        .r1Arrival(0.06)
    }
}

private struct K2AreaLink: View {
    let area: K2Area
    let style: K2Style
    var compact: Bool = false
    private var routeMotion: KR1RouteMotion {
        switch area {
        case .tasks, .medication: return .expand
        case .thoughts, .wellbeing, .medical, .calendar: return .glide
        case .settings, .backup, .household: return .subtle
        }
    }
    @ViewBuilder private var destination: some View {
        switch area {
        case .thoughts: K2ThoughtsScreen(style: style)
        case .wellbeing: WellbeingView()
        case .medical: AppointmentModeView()
        case .medication: MedicationView()
        case .household: KHouseholdTimerView()
        case .tasks: TasksView()
        case .calendar: CalendarView()
        case .settings: K2SettingsScreen(style: style)
        case .backup: BackupView()
        }
    }
    var body: some View {
        Group {
            if area == .household {
                KR1ZoomSheetButton { KHouseholdTimerView() } label: { tileContent }
            } else {
                KR1ZoomLink(motion: routeMotion) { destination } label: { tileContent }
            }
        }
        .buttonStyle(KR1PressStyle(reaction: routeMotion == .subtle ? .soft : .depth))
        .accessibilityLabel(area.title)
        .accessibilityHint("Bereich öffnen")
    }
    private var tileContent: some View {
            VStack(alignment: .leading, spacing: compact ? 6 : 14) {
                Image(systemName: area.symbol)
                    .font(.system(size: compact ? 23 : 27, weight: .regular))
                    .foregroundStyle(style.accent)
                    .frame(width: compact ? 34 : 48, height: compact ? 34 : 48)
                    .background(style.softAccent, in: RoundedRectangle(cornerRadius: 14))
                Text(compact ? area.title.replacingOccurrences(of: "fänger", with: "") : area.title)
                    .font(.system(size: compact ? 12 : 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(style.ink).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !compact {
                    Text(area.subtitle).font(.caption).foregroundStyle(style.secondaryInk)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: compact ? 91 : 145, alignment: .topLeading)
            .padding(compact ? 11 : 16)
            .background {
                RoundedRectangle(cornerRadius: compact ? 18 : 23, style: .continuous)
                    .fill(style.surface)
                    .overlay(KR1LiveSurface(tint: style.accent, corner: compact ? 18 : 23,
                                            intensity: compact ? 0.38 : 0.54))
            }
            .overlay(RoundedRectangle(cornerRadius: compact ? 18 : 23).strokeBorder(style.border, lineWidth: 0.7))
    }
}

private struct K2HomeScreen: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var calendar = CalendarStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @AppStorage(K2Prefs.favorites) private var favoritesString = "thoughts,household,wellbeing"
    @AppStorage("kompass.today.manualFocus.v1") private var manualFocus = false
    @AppStorage("kompass.today.focusIDs.v1") private var focusIDs = ""
    @Binding var focus: KFocusRequest?
    let focusNamespace: Namespace.ID
    @State private var editFavorites = false
    @State private var confirmMedication = false
    @State private var showActiveTimers = false
    @State private var timerChangeRevision = 0
    let style: K2Style

    private var favorites: [K2Area] {
        favoritesString.split(separator: ",").compactMap { K2Area(rawValue: String($0)) }
    }
    private var available: [TaskItem] {
        state.tasks.filter(\.isAvailable).sorted {
            let a = $0.nextDueDate ?? .distantFuture
            let b = $1.nextDueDate ?? .distantFuture
            if a != b { return a < b }
            return $0.created < $1.created
        }
    }
    private var nextTask: TaskItem? {
        if manualFocus {
            let manualIDs = focusIDs.split(separator: ",").compactMap { UUID(uuidString: String($0)) }
            if let chosen = manualIDs.compactMap({ id in available.first(where: { $0.id == id }) }).first {
                return chosen
            }
        }
        return available.first
    }
    private var nextStep: String? {
        guard let task = nextTask else { return nil }
        let now = Date()
        return task.steps.first(where: {
            !$0.done && !KStepWaitAvailability.isWaiting($0, among: task.steps, at: now)
        })?.text ?? (task.steps.isEmpty ? task.firstStep : nil)
    }
    private var nextAppointment: KAppointment? {
        calendar.entries.filter { $0.displayedStart >= Calendar.current.startOfDay(for: Date()) }
            .sorted { $0.displayedStart < $1.displayedStart }.first
    }
    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case ..<11: return "Guten Morgen"
        case ..<17: return "Guten Tag"
        default: return "Guten Abend"
        }
    }

    private var greetingSymbol: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case ..<11: return "☀️"
        case ..<17: return "🌤️"
        default: return "🌙"
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 19) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(greeting) \(greetingSymbol)")
                            .font(.subheadline).foregroundStyle(style.secondaryInk)
                        Text("Mein Jetzt")
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .tracking(-1.0).foregroundStyle(style.ink)
                    }
                    Spacer()
                    K2SearchLaunchButton(style: style, compact: true)
                    KR1ZoomLink(motion: .subtle) { K2SettingsScreen(style: style) } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.title3).foregroundStyle(style.ink)
                            .frame(width: 47, height: 47)
                            .background(style.surface, in: Circle())
                    }
                    .accessibilityLabel("Einstellungen öffnen")
                }
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.subheadline).foregroundStyle(style.secondaryInk)
                    .padding(.top, -14)

                K2Card(style: style, padding: 21) {
                    VStack(alignment: .leading, spacing: 13) {
                        Label("DEIN NÄCHSTER SCHRITT", systemImage: "scope")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .tracking(1.2).foregroundStyle(style.accent)
                        if let task = nextTask {
                            Text(task.title)
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .foregroundStyle(style.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            if let step = nextStep, !step.isEmpty {
                                Text("Anfangen mit: \(step)")
                                    .font(.subheadline).foregroundStyle(style.secondaryInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else {
                                Text("Du kannst ganz klein anfangen.")
                                    .font(.subheadline).foregroundStyle(style.secondaryInk)
                            }
                            K2ActionButton(title: "Jetzt starten", icon: "play.fill", style: style) {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(KR1Motion.spring(reduceMotion: reduceMotion, mode: motion)) {
                                    focus = KFocusRequest(id: task.id)
                                }
                            }
                        } else {
                            Text("Heute ist Platz für dich.")
                                .font(.title2.bold()).foregroundStyle(style.ink)
                            Text("Gerade gibt es keinen fälligen Schritt. Du kannst dir Zeit lassen.")
                                .font(.subheadline).foregroundStyle(style.secondaryInk)
                        }
                    }
                }
                .opacity(focus == nil ? 1 : 0)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: K2FocusHeroFrameKey.self,
                                               value: geometry.frame(in: .global))
                    }
                }

                // Der alte B5-Speicher bleibt die einzige Quelle für Gerätetimer
                // und Einwirkzeiten. TimelineView aktualisiert die Restzeit auch
                // ohne einen laufenden Hintergrund-Timer.
                activeTimersSection
                if !state.takenToday { medicationCard }
                else { medicationTakenCard }
                if let item = nextAppointment { appointmentCard(item) }
                HStack {
                    Text("Deine Favoriten")
                        .font(.title3.bold()).foregroundStyle(style.ink)
                    Spacer()
                    Button("Anpassen") { editFavorites = true }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(style.accent)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(favorites) { area in K2AreaLink(area: area, style: style, compact: true) }
                    if favorites.isEmpty {
                        Button { editFavorites = true } label: {
                            Label("Favorit hinzufügen", systemImage: "plus")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(style.accent)
                                .frame(maxWidth: .infinity, minHeight: 100)
                                .background(style.surface, in: RoundedRectangle(cornerRadius: 18))
                        }
                    }
                }
                Text("Alles Weitere findest du über „Bereiche“ unten.")
                    .font(.caption).foregroundStyle(style.secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(.horizontal, 19).padding(.top, 17).padding(.bottom, 28)
        }
        .sheet(isPresented: $editFavorites) { K2FavoritesEditor(style: style) }
        .sheet(isPresented: $showActiveTimers) { K2TimerOverview(style: style) }
        // Ein Start/Stop aus Timeransicht, Fokus oder NFC kann die Karte sofort
        // neu aufbauen; beim Zurückkehren aus der App wird der Speicher neu gelesen.
        .onReceive(NotificationCenter.default.publisher(for: KTimerStore.didChange)) { _ in
            timerChangeRevision += 1
        }
        .onAppear { timerChangeRevision += 1 }
        .confirmationDialog("Einnahme bestätigen?", isPresented: $confirmMedication, titleVisibility: .visible) {
            Button("Ja, ich habe \(state.settings.dailyDoseLabel) eingenommen") { _ = state.markTaken() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Nur bestätigen, wenn du das Medikament tatsächlich eingenommen hast. KOMPASS kann das nicht selbst überprüfen.")
        }
    }

    private var activeTimersSection: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            // Timerwechsel-Revision ist bewusst eine Abhängigkeit dieser Ansicht.
            let _ = timerChangeRevision
            let running = KTimerStore.records()
                .filter { $0.endsAt > context.date }
                .sorted { $0.endsAt < $1.endsAt }
            if !running.isEmpty {
                K2Card(style: style, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Aktive Timer", systemImage: "timer")
                                .font(.headline).foregroundStyle(style.ink)
                            Spacer()
                            Button("Alle ansehen") { showActiveTimers = true }
                                .font(.caption.weight(.semibold)).foregroundStyle(style.accent)
                        }
                        ForEach(running) { timer in
                            Button { showActiveTimers = true } label: {
                                K2TimerRow(record: timer, now: context.date, style: style)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Öffnet die Timerverwaltung")
                        }
                    }
                }
            }
        }
    }

    private var medicationTakenCard: some View {
        K2Card(style: style, padding: 12) {
            KR1ZoomLink { MedicationView() } label: {
                HStack(spacing: 9) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(style.accent)
                    Text("Einnahme heute erfasst")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(style.ink)
                    Spacer()
                    Text("Vorrat: \(state.settings.stock)")
                        .font(.caption.monospacedDigit()).foregroundStyle(style.secondaryInk)
                    Image(systemName: "chevron.right")
                        .font(.caption).foregroundStyle(style.secondaryInk)
                }
            }
        }
    }

    private var medicationCard: some View {
        K2Card(style: style, padding: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "pills")
                    .font(.title2).foregroundStyle(style.accent)
                    .frame(width: 43, height: 43)
                    .background(style.softAccent, in: RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 6) {
                    Text("Medikament noch offen")
                        .font(.headline).foregroundStyle(style.ink)
                    Text(state.settings.dailyDoseLabel)
                        .font(.subheadline).foregroundStyle(style.secondaryInk)
                    Text("Vorrat: \(state.settings.stock) Einheiten")
                        .font(.caption.monospacedDigit()).foregroundStyle(style.secondaryInk)
                    if state.settings.stock > 0 {
                        Button { confirmMedication = true } label: {
                            Label("Einnahme erfassen", systemImage: "checkmark.circle")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(style.accent)
                        }
                        .padding(.top, 2)
                    } else {
                        KR1ZoomLink { MedicationView() } label: {
                            Label("Vorrat prüfen", systemImage: "exclamationmark.triangle")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(style.accent)
                        }
                        Text("Kein Vorrat hinterlegt – keine Einnahmebuchung möglich.")
                            .font(.caption).foregroundStyle(style.secondaryInk)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func appointmentCard(_ item: KAppointment) -> some View {
        KR1ZoomLink(motion: .glide) { KConstellationAppointmentDetail(id: item.id) } label: {
            K2Card(style: style, padding: 16) {
                HStack(spacing: 13) {
                    Image(systemName: item.isAnnualBirthday ? "gift" : "calendar")
                        .font(.title2).foregroundStyle(style.accent)
                        .frame(width: 42, height: 42)
                        .background(style.softAccent, in: RoundedRectangle(cornerRadius: 13))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Nächster Termin").font(.caption.weight(.semibold)).foregroundStyle(style.accent)
                        Text(item.title).font(.headline).foregroundStyle(style.ink)
                            .lineLimit(2)
                        Text(item.displayedStart.formatted(date: .abbreviated, time: item.isAnnualBirthday ? .omitted : .shortened))
                            .font(.caption).foregroundStyle(style.secondaryInk)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(style.secondaryInk)
                }
            }
        }.buttonStyle(.plain)
    }
}

// Aktive Timer auf „Mein Jetzt“: dieselben Daten und Endzeiten wie B5.
// Der Countdown ist eine Anzeige, kein zweiter Timer und kein zweiter Reminder.
private struct K2TimerRow: View {
    let record: KTimerRecord
    let now: Date
    let style: K2Style

    var body: some View {
        let seconds = max(0, Int(ceil(record.endsAt.timeIntervalSince(now))))
        let total = max(1, record.minutes * 60)
        let progress = max(0, min(1, 1 - Double(seconds) / Double(total)))
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: record.id.hasPrefix("appliance.") ? "washer" : "hourglass")
                    .foregroundStyle(style.accent)
                    .frame(width: 27)
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.title).font(.subheadline.weight(.semibold))
                        .foregroundStyle(style.ink).lineLimit(2)
                    Text("Fertig um " + record.endsAt.formatted(date: .omitted, time: .shortened))
                        .font(.caption2).foregroundStyle(style.secondaryInk)
                }
                Spacer(minLength: 5)
                Text(String(format: "%02d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60))
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .monospacedDigit().contentTransition(.numericText())
                    .foregroundStyle(style.ink)
            }
            KR1ShimmerBar(progress: progress, tint: style.accent, height: 7, isActive: seconds > 0)
        }
        .padding(11)
        .background(style.secondarySurface, in: RoundedRectangle(cornerRadius: 14))
    }
}

// Beide Timerarten zusammen anzeigen. Gerätetimer führen zur bestehenden
// Timerverwaltung, Einwirkzeiten zur zugehörigen Aufgabe im Fokusmodus.
private struct K2TimerOverview: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var showApplianceTimers = false
    @State private var stepFocus: KFocusRequest?
    @State private var timerChangeRevision = 0
    let style: K2Style

    var body: some View {
        NavigationStack {
            ScrollView {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let _ = timerChangeRevision
                    let running = KTimerStore.records()
                        .filter { $0.endsAt > context.date }
                        .sorted { $0.endsAt < $1.endsAt }
                    VStack(alignment: .leading, spacing: 12) {
                        if running.isEmpty {
                            K2Card(style: style) {
                                Text("Gerade läuft kein Timer.")
                                    .foregroundStyle(style.secondaryInk)
                            }
                        }
                        ForEach(running) { timer in
                            Button { open(timer) } label: {
                                K2Card(style: style, padding: 12) {
                                    K2TimerRow(record: timer, now: context.date, style: style)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        Button { showApplianceTimers = true } label: {
                            Label("Haushaltstimer verwalten", systemImage: "washer")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(style.accent)
                        }
                        .padding(.top, 8)
                    }
                    .padding(18)
                }
            }
            .background(K2Background(style: style))
            .navigationTitle("Laufende Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Schließen") { dismiss() } } }
        }
        .onReceive(NotificationCenter.default.publisher(for: KTimerStore.didChange)) { _ in
            timerChangeRevision += 1
        }
        .sheet(isPresented: $showApplianceTimers) { KHouseholdTimerView() }
        .fullScreenCover(item: $stepFocus) { request in
            KImmersiveFocusView(taskID: request.id)
        }
    }

    private func open(_ timer: KTimerRecord) {
        if timer.id.hasPrefix("step."),
           let task = state.tasks.first(where: {
               $0.steps.contains(where: { "step." + $0.id.uuidString == timer.id })
           }) {
            stepFocus = KFocusRequest(id: task.id)
        } else {
            showApplianceTimers = true
        }
    }
}

private struct K2FavoritesEditor: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(K2Prefs.favorites) private var favoritesString = "thoughts,household,wellbeing"
    let style: K2Style
    // Historische Favoriten-ID "ai" wird ausgeblendet, aber nicht blind gelöscht.
    private var selected: [String] {
        favoritesString.split(separator: ",").map(String.init)
            .filter { K2Area(rawValue: $0) != nil }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Wähle bis zu vier Schnellzugriffe für „Mein Jetzt“.")
                        .font(.subheadline).foregroundStyle(style.secondaryInk)
                        .padding(.bottom, 8)
                    ForEach(K2Area.allCases) { area in
                        let isSelected = selected.contains(area.rawValue)
                        Button { toggle(area) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: area.symbol).frame(width: 26)
                                    .foregroundStyle(style.accent)
                                Text(area.title).foregroundStyle(style.ink)
                                Spacer()
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isSelected ? style.accent : style.secondaryInk)
                            }
                            .font(.subheadline)
                            .padding(15)
                            .background(style.surface, in: RoundedRectangle(cornerRadius: 15))
                        }
                        .buttonStyle(.plain)
                        .disabled(!isSelected && selected.count >= 4)
                    }
                }.padding(20)
            }
            .background(K2Background(style: style))
            .navigationTitle("Meine Favoriten")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
    private func toggle(_ area: K2Area) {
        var list = selected
        if let index = list.firstIndex(of: area.rawValue) { list.remove(at: index) }
        else if list.count < 4 { list.append(area.rawValue) }
        favoritesString = list.joined(separator: ",")
    }
}

private struct K2AreasScreen: View {
    @EnvironmentObject private var state: AppState
    let style: K2Style
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                K2PageHeading(eyebrow: "Alles an einem Ort", title: "Deine Bereiche", detail: "Direkt zum richtigen Platz – ohne Umwege.", style: style)
                K2SearchLaunchButton(style: style)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(K2Area.allCases) { area in K2AreaLink(area: area, style: style) }
                }
                Text("Die Kacheln führen zu deinen vorhandenen KOMPASS-Funktionen. Deine Daten bleiben dabei dieselben.")
                    .font(.footnote).foregroundStyle(style.secondaryInk)
            }.padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 30)
        }
    }
}

private enum K2TaskFilter: String, CaseIterable {
    case open = "Offen", routines = "Routinen", completed = "Erledigt"
}

private struct K2TaskScreen: View {
    @EnvironmentObject private var state: AppState
    @State private var filter: K2TaskFilter = .open
    @State private var addTask = false
    @State private var editTaskID: UUID?
    @Binding var focus: KFocusRequest?
    @State private var showCoachPicker = false
    @State private var planTaskID: UUID?
    @State private var postponeRoutineID: UUID?
    @State private var skipRoutineID: UUID?
    let style: K2Style
    private var filtered: [TaskItem] {
        switch filter {
        case .open: return state.tasks.filter { $0.repeatEveryDays == nil && !$0.done }
        case .routines: return state.tasks.filter { $0.repeatEveryDays != nil }
        case .completed: return state.tasks.filter { $0.done }
        }
    }
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                K2PageHeading(eyebrow: "Machbar statt überwältigend", title: "Deine Schritte", detail: "Was du brauchst, ist direkt erreichbar.", style: style)
                K2SearchLaunchButton(style: style)
                HStack(spacing: 8) {
                    ForEach(K2TaskFilter.allCases, id: \.self) { item in
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { filter = item }
                        } label: {
                            Text(item.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(filter == item ? (style.dark ? Color.black : Color.white) : style.secondaryInk)
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .background(filter == item ? style.accent : style.surface, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
                K2Card(style: style, padding: 16, live: true) {
                    HStack(alignment: .center, spacing: 13) {
                        Image(systemName: "sparkles.rectangle.stack")
                            .font(.title2).foregroundStyle(style.accent)
                            .frame(width: 45, height: 45)
                            .background(style.softAccent, in: RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Schritte planen")
                                .font(.headline).foregroundStyle(style.ink)
                            Text("Reihenfolge, Einwirkzeiten und Abhängigkeiten ändern.")
                                .font(.caption).foregroundStyle(style.secondaryInk)
                        }
                        Spacer(minLength: 3)
                        Button { showCoachPicker = true } label: {
                            Image(systemName: "arrow.right.circle.fill")
                                .font(.title).foregroundStyle(style.accent)
                        }
                        .accessibilityLabel("Schrittplanung öffnen")
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { showCoachPicker = true }
                }
                if filter == .routines {
                    K2Card(style: style, padding: 13) {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .foregroundStyle(style.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Dein Rhythmus darf flexibel bleiben")
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(style.ink)
                                Text("Du kannst verschieben, nachholen oder einen Durchgang auslassen. Ein Zeitpuffer macht verspätete Routinen weniger drängend; deine Erinnerungen bleiben wie eingestellt.")
                                    .font(.caption).foregroundStyle(style.secondaryInk)
                            }
                        }
                    }
                }
                if filtered.isEmpty {
                    K2Card(style: style) {
                        VStack(alignment: .leading, spacing: 7) {
                            Label("Hier ist gerade nichts offen.", systemImage: "checkmark.circle")
                                .font(.headline).foregroundStyle(style.ink)
                            Text("Du kannst jederzeit etwas hinzufügen oder den Filter wechseln.")
                                .font(.subheadline).foregroundStyle(style.secondaryInk)
                        }
                    }
                } else {
                    ForEach(filtered) { task in
                        K2Card(style: style, padding: 15) {
                            HStack(alignment: .top, spacing: 12) {
                                Button {
                                    state.completeTask(id: task.id)
                                } label: {
                                    Image(systemName: task.done ? "checkmark.circle.fill" : task.routinePaused ? "pause.circle" : "circle")
                                        .foregroundStyle(style.accent)
                                        .font(.title2)
                                        .frame(width: 31, height: 39)
                                }
                                .buttonStyle(.plain)
                                .disabled(!task.done && !task.isAvailable)
                                .accessibilityLabel(task.done ? "Erledigung rückgängig machen" : "Aufgabe erledigen")
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(task.title)
                                        .font(.headline).foregroundStyle(style.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let step = task.steps.first(where: { !$0.done })?.text ?? task.firstStep, !step.isEmpty {
                                        Text(step).font(.caption).foregroundStyle(style.secondaryInk).lineLimit(2)
                                    }
                                    if let days = task.repeatEveryDays {
                                        Text(days == 1 ? "Tägliche Routine" : "Alle \(days) Tage")
                                            .font(.caption2).foregroundStyle(style.accent)
                                    }
                                    if let due = task.nextDueDate {
                                        Text(task.repeatEveryDays != nil
                                             ? "Geplant: \(due.formatted(date: .abbreviated, time: .omitted))"
                                             : due.formatted(date: .abbreviated, time: .omitted))
                                            .font(.caption2).foregroundStyle(style.secondaryInk)
                                    }
                                    if task.repeatEveryDays != nil {
                                        switch KRoutineBufferPolicy.status(nextDueDate: task.nextDueDate,
                                            bufferDays: task.routineBufferDays, paused: task.routinePaused) {
                                        case .inBuffer:
                                            if let end = KRoutineBufferPolicy.bufferEndDate(
                                                nextDueDate: task.nextDueDate, bufferDays: task.routineBufferDays) {
                                                Text("Im Puffer – bis \(end.formatted(date: .abbreviated, time: .omitted))")
                                                    .font(.caption2).foregroundStyle(style.accent)
                                            }
                                        case .overdue:
                                            Text("Weiterhin offen – jederzeit nachholbar")
                                                .font(.caption2).foregroundStyle(style.accent)
                                        default:
                                            EmptyView()
                                        }
                                        if task.isAvailable, let due = task.nextDueDate,
                                           Calendar.current.startOfDay(for: due) < Calendar.current.startOfDay(for: Date()) {
                                            Button {
                                                focus = KFocusRequest(id: task.id)
                                            } label: {
                                                Label("Jetzt nachholen", systemImage: "play.circle.fill")
                                                    .font(.caption.weight(.semibold))
                                                    .foregroundStyle(style.accent)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                Spacer(minLength: 0)
                                Menu {
                                    if !task.done && task.isAvailable {
                                        Button("Fokus starten", systemImage: "play.circle") {
                                            focus = KFocusRequest(id: task.id)
                                        }
                                    }
                                    Button("Aufgabe bearbeiten", systemImage: "pencil") {
                                        editTaskID = task.id
                                    }
                                    Button("Schritte planen", systemImage: "list.bullet.rectangle") {
                                        planTaskID = task.id
                                    }
                                    if task.repeatEveryDays != nil {
                                        if !task.routinePaused {
                                            Button("Auf morgen verschieben", systemImage: "calendar.badge.clock") {
                                                if let tomorrow = Calendar.current.date(byAdding: .day, value: 1,
                                                   to: Calendar.current.startOfDay(for: Date())) {
                                                    _ = state.postponeRoutine(id: task.id, to: tomorrow)
                                                }
                                            }
                                            Button("Anderen Tag auswählen", systemImage: "calendar") {
                                                postponeRoutineID = task.id
                                            }
                                            if task.isAvailable {
                                                Button("Diesen Durchgang auslassen", systemImage: "forward.end") {
                                                    skipRoutineID = task.id
                                                }
                                            }
                                        }
                                        Button("Routine bearbeiten / pausieren", systemImage: "pause.circle") {
                                            editTaskID = task.id
                                        }
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .font(.title3).foregroundStyle(style.secondaryInk)
                                        .frame(width: 36, height: 36)
                                }
                                .accessibilityLabel("Weitere Aktionen für \(task.title)")
                            }
                        }
                    }
                }
                Button { addTask = true } label: {
                    Label("Neue Aufgabe", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity).padding(14)
                        .foregroundStyle(style.accent)
                        .background(style.surface, in: RoundedRectangle(cornerRadius: 14))
                }
            }.padding(.horizontal, 19).padding(.top, 8).padding(.bottom, 30)
        }
        .sheet(isPresented: Binding(get: { postponeRoutineID != nil }, set: { if !$0 { postponeRoutineID = nil } })) {
            if let id = postponeRoutineID { PostponeRoutineSheet(taskID: id) }
        }
        .confirmationDialog("Diesen Routinedurchgang auslassen?", isPresented: Binding(
            get: { skipRoutineID != nil }, set: { if !$0 { skipRoutineID = nil } }
        ), titleVisibility: .visible) {
            Button("Durchgang auslassen") {
                if let id = skipRoutineID { _ = state.skipRoutine(id: id) }
                skipRoutineID = nil
            }
            Button("Abbrechen", role: .cancel) { skipRoutineID = nil }
        } message: {
            Text("Der nächste Durchgang wird eingeplant. Es wird nichts als erledigt gezählt.")
        }
        .sheet(isPresented: $addTask) { AddTaskSheet() }
        .sheet(isPresented: $showCoachPicker) { K2CoachPicker(style: style) }
        .sheet(isPresented: Binding(get: { planTaskID != nil }, set: { if !$0 { planTaskID = nil } })) {
            if let id = planTaskID {
                NavigationStack { TaskCoachView(taskID: id) }
            }
        }
        .sheet(isPresented: Binding(get: { editTaskID != nil }, set: { if !$0 { editTaskID = nil } })) {
            if let id = editTaskID { EditTaskSheet(taskID: id) }
        }
    }
}

// Die Schrittplanung ist über die Aufgabenübersicht und das Aufgabenmenü erreichbar.
// Der Fokusmodus bleibt separat im Aufgabenmenü.
private struct K2CoachPicker: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let style: K2Style
    private var available: [TaskItem] {
        state.tasks.sorted { ($0.nextDueDate ?? .distantFuture) < ($1.nextDueDate ?? .distantFuture) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    Text("Welche Aufgabe möchtest du planen?")
                        .font(.title2.bold()).foregroundStyle(style.ink)
                        .padding(.bottom, 5)
                    if available.isEmpty {
                        K2Card(style: style) {
                            Text("Noch keine Aufgaben vorhanden.")
                                .foregroundStyle(style.secondaryInk)
                        }
                    }
                    ForEach(available) { task in
                        KR1ZoomLink {
                            TaskCoachView(taskID: task.id)
                        } label: {
                            K2Card(style: style, padding: 16) {
                                HStack(spacing: 13) {
                                    Image(systemName: "scope")
                                        .foregroundStyle(style.accent)
                                    Text(task.title)
                                        .font(.subheadline.weight(.semibold)).foregroundStyle(style.ink)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundStyle(style.secondaryInk)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                }.padding(19)
            }
            .background(K2Background(style: style))
            .navigationTitle("Schritte planen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Schließen") { dismiss() }
                }
            }
        }
    }
}

private struct K2CalendarScreen: View {
    @ObservedObject private var calendar = CalendarStore.shared
    @State private var newAppointment = false
    @State private var showAll = false
    let style: K2Style
    private var upcoming: [KAppointment] {
        calendar.entries.filter { $0.displayedStart >= Calendar.current.startOfDay(for: Date()) }
            .sorted { $0.displayedStart < $1.displayedStart }
    }
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 17) {
                K2PageHeading(eyebrow: "Dein Zeitgefühl", title: "Kalender", detail: "Das Nächste zuerst. Alles andere bei Bedarf.", style: style)
                K2SearchLaunchButton(style: style)
                HStack(spacing: 10) {
                    Button { newAppointment = true } label: {
                        Label("Termin hinzufügen", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(style.actionInk)
                            .padding(13).background(style.accent, in: Capsule())
                    }
                    KR1ZoomLink(motion: .glide) { CalendarView() } label: {
                        Label("Alle Termine", systemImage: "calendar")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(style.ink)
                            .padding(13).background(style.surface, in: Capsule())
                    }
                }
                Text("Anstehend").font(.title3.bold()).foregroundStyle(style.ink)
                    .padding(.top, 4)
                if upcoming.isEmpty {
                    K2Card(style: style) {
                        Label("Gerade keine anstehenden Termine", systemImage: "calendar.badge.checkmark")
                            .font(.subheadline).foregroundStyle(style.secondaryInk)
                    }
                }
                ForEach(showAll ? upcoming : Array(upcoming.prefix(5))) { item in
                    KR1ZoomLink(motion: .glide) { KConstellationAppointmentDetail(id: item.id) } label: {
                        K2Card(style: style, padding: 16) {
                            HStack(spacing: 15) {
                                VStack(spacing: 4) {
                                    Text(item.displayedStart.formatted(.dateTime.day()))
                                        .font(.system(size: 27, weight: .bold, design: .rounded))
                                    Text(item.displayedStart.formatted(.dateTime.month(.abbreviated)))
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(style.accent)
                                .frame(width: 45)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(item.title).font(.headline).foregroundStyle(style.ink).lineLimit(2)
                                    Text(item.displayedStart.formatted(date: .abbreviated, time: item.isAnnualBirthday ? .omitted : .shortened))
                                        .font(.caption).foregroundStyle(style.secondaryInk)
                                    if !item.taskIDs.isEmpty || !item.thoughtIDs.isEmpty {
                                        Label("Mit Aufgaben oder Gedanken verknüpft", systemImage: "link")
                                            .font(.caption2).foregroundStyle(style.accent)
                                    }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(style.secondaryInk)
                            }
                        }
                    }.buttonStyle(.plain)
                }
                if upcoming.count > 5 {
                    Button(showAll ? "Weniger anzeigen" : "Alle \(upcoming.count) Termine anzeigen") {
                        showAll.toggle()
                    }.font(.subheadline.weight(.semibold)).foregroundStyle(style.accent)
                }
            }.padding(.horizontal, 19).padding(.top, 8).padding(.bottom, 30)
        }
        .sheet(isPresented: $newAppointment) { AppointmentEditSheet(existing: nil) }
    }
}

private struct K2ThoughtsScreen: View {
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @State private var capture = false
    let style: K2Style
    private var inbox: [CapturedThought] { thoughts.entries.filter { !$0.archived } }
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 17) {
                K2PageHeading(eyebrow: "Raus aus dem Kopf", title: "Gedanken", detail: "Noch nichts sortieren müssen.", style: style)
                K2Card(style: style, live: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Was beschäftigt dich?")
                            .font(.title3.bold()).foregroundStyle(style.ink)
                        Text("Ein Gedanke darf einfach erst einmal hier sein.")
                            .font(.subheadline).foregroundStyle(style.secondaryInk)
                        K2ActionButton(title: "Sprechen oder schreiben", icon: "mic", style: style) { capture = true }
                    }
                }
                Text("Dein Eingangskorb").font(.title3.bold()).foregroundStyle(style.ink)
                if inbox.isEmpty {
                    Text("Noch kein Gedanke vorhanden.")
                        .foregroundStyle(style.secondaryInk).font(.subheadline)
                }
                ForEach(inbox.prefix(6)) { item in
                    KR1ZoomLink(motion: .glide) { ThoughtEditorView(id: item.id) } label: {
                        K2Card(style: style, padding: 15) {
                            HStack {
                                Text(item.text).font(.subheadline).foregroundStyle(style.ink)
                                    .lineLimit(3)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(style.secondaryInk)
                            }
                        }
                    }.buttonStyle(.plain)
                }
                KR1ZoomLink(motion: .glide) { ThoughtsView() } label: {
                    Label("Alle Gedanken verwalten", systemImage: "tray.full")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(style.accent)
                }
            }.padding(.horizontal, 19).padding(.top, 8).padding(.bottom, 30)
        }
        .sheet(isPresented: $capture) { QuickThoughtSheet() }
    }
}

private struct K2SettingsScreen: View {
    @EnvironmentObject private var state: AppState
    @AppStorage("kompass.widget.lockTitles.v1") private var widgetLockTitles = false
    private var styleWorld: String { state.settings.theme }
    @AppStorage(K2Prefs.appearance) private var appearance = "automatic"
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @State private var iconError: String?
    let style: K2Style
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                K2PageHeading(eyebrow: "Du bestimmst", title: "Dein KOMPASS", detail: "So, wie sich die App für dich gut anfühlt.", style: style)
                K2Card(style: style) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("Darstellung", systemImage: "circle.lefthalf.filled")
                            .font(.headline).foregroundStyle(style.ink)
                        Picker("Erscheinungsbild", selection: $appearance) {
                            Text("Wie iOS").tag("automatic")
                            Text("Hell").tag("light")
                            Text("Dunkel").tag("dark")
                        }.pickerStyle(.segmented)
                        Text("Jede der drei Farbwelten bietet Hell, Dunkel und automatische iOS-Umschaltung.")
                            .font(.caption).foregroundStyle(style.secondaryInk)
                    }
                }
                K2Card(style: style) {
                    VStack(alignment: .leading, spacing: 9) {
                        Label("Widgets & Datenschutz", systemImage: "rectangle.on.rectangle")
                            .font(.headline).foregroundStyle(style.ink)
                        Toggle("Aufgabentitel auf dem Sperrbildschirm zeigen", isOn: $widgetLockTitles)
                            .tint(style.accent)
                        Text("Standardmäßig zeigt das Sperrbildschirm-Widget nur neutrale Hinweise. Die Home-Screen-Übersicht enthält Aufgabentitel und Termin. Gedanken und Medikamentenname werden nicht geteilt.")
                            .font(.caption).foregroundStyle(style.secondaryInk)
                    }
                }
                .onChange(of: widgetLockTitles) { _, _ in
                    KWidgetBridge.publish(tasks: state.tasks, settings: state.settings,
                                          appointments: CalendarStore.shared.entries)
                }
                KR1ZoomLink(motion: .subtle) { KOMPASSThemeGallery() } label: {
                    K2Card(style: style) {
                        HStack(spacing: 12) {
                            Image(systemName: KDesignWorld.resolve(styleWorld).symbol)
                                .font(.title2).foregroundStyle(style.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Farbwelt").font(.headline).foregroundStyle(style.ink)
                                Text(KDesignWorld.resolve(styleWorld).title)
                                    .font(.caption).foregroundStyle(style.secondaryInk)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(style.secondaryInk)
                        }
                    }
                }.buttonStyle(.plain)
                K2Card(style: style) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("Animationen", systemImage: "sparkles")
                            .font(.headline).foregroundStyle(style.ink)
                        Picker("Bewegung", selection: $motion) {
                            Text("Ruhig").tag("ruhig")
                            Text("Lebendig").tag("lebendig")
                            Text("Wow").tag("wow")
                        }.pickerStyle(.segmented)
                        Text("„Bewegung reduzieren“ in iOS und der Stromsparmodus gehen vor.")
                            .font(.caption).foregroundStyle(style.secondaryInk)
                    }
                }
                K2Card(style: style) {
                    VStack(alignment: .leading, spacing: 13) {
                        Label("KOMPASS-Identität", systemImage: "app.badge")
                            .font(.headline).foregroundStyle(style.ink)
                        HStack(spacing: 14) {
                            Image("KlarNahBrand")
                                .resizable().interpolation(.high)
                                .frame(width: 72, height: 72)
                                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("KOMPASS – Deine Identität")
                                    .font(.subheadline.weight(.bold)).foregroundStyle(style.ink)
                                Text("Ein eigener Weg statt eines klassischen Kompass-Symbols.")
                                    .font(.caption).foregroundStyle(style.secondaryInk)
                            }
                        }
                        Button {
                            guard UIApplication.shared.supportsAlternateIcons else {
                                iconError = "Diese Installation unterstützt alternative App-Icons nicht. Dein bisheriges Icon bleibt unverändert."
                                return
                            }
                            UIApplication.shared.setAlternateIconName("AppIconKlarNah") { error in
                                if let error { DispatchQueue.main.async { iconError = error.localizedDescription } }
                            }
                        } label: {
                            Label("Neues Icon freiwillig auswählen", systemImage: "app.fill")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(style.accent)
                        }
                        Text("Das aktuelle Icon wird nicht automatisch ersetzt. Der Wechsel kann eine iOS-Systemmeldung zeigen.")
                            .font(.caption).foregroundStyle(style.secondaryInk)
                    }
                }
                KR1ZoomLink(motion: .subtle) { PreferencesView() } label: {
                    K2Card(style: style) {
                        Label("Weitere Einstellungen", systemImage: "gearshape")
                            .foregroundStyle(style.ink).font(.headline)
                    }
                }.buttonStyle(.plain)
                KR1ZoomLink(motion: .subtle) { BackupView() } label: {
                    K2Card(style: style) {
                        Label("Daten & Backup", systemImage: "externaldrive")
                            .foregroundStyle(style.ink).font(.headline)
                    }
                }.buttonStyle(.plain)
            }.padding(.horizontal, 19).padding(.top, 8).padding(.bottom, 30)
        }
        .alert("App-Icon konnte nicht geändert werden", isPresented: Binding(
            get: { iconError != nil }, set: { if !$0 { iconError = nil } }
        )) { Button("OK", role: .cancel) { iconError = nil } }
          message: { Text(iconError ?? "Unbekannter Fehler") }
    }
}

private struct K2JournalCompose: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var bodyText = ""
    @State private var mood: Int?
    let style: K2Style
    var body: some View {
        NavigationStack {
            Form {
                Section("Dein Eintrag") {
                    TextField("Überschrift (optional)", text: $title)
                    TextField("Was möchtest du festhalten?", text: $bodyText, axis: .vertical)
                        .lineLimit(4...12)
                }
                Section("Stimmung – freiwillig") {
                    HStack {
                        ForEach(1...5, id: \.self) { n in
                            Button { mood = mood == n ? nil : n } label: {
                                Text(["😞", "😕", "😐", "🙂", "😊"][n - 1])
                                    .font(.title2)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(mood == n ? style.softAccent : .clear, in: RoundedRectangle(cornerRadius: 10))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Neuer Journaleintrag")
            .kompassCanvas()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        let value = JournalEntry(mood: mood,
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            body: bodyText.trimmingCharacters(in: .whitespacesAndNewlines))
                        state.journal.insert(value, at: 0)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: – Zentrale Dock-Halo

private struct K2ZentraleDockGlow: View {
    let active: Bool
    let accent: Color
    let reduceMotion: Bool
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(accent.opacity(active ? 0.25 : 0.10))
            .frame(width: 36, height: 36)
            .scaleEffect(pulse ? 1.5 : 1.0)
            .opacity(pulse ? 0 : 0.7)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) {
                    pulse = true
                }
            }
    }
}

// MARK: – HomeScreen Entrance-Animation

extension K2HomeScreen {
    // Bestehende Routine-Karten bekommen über den vorhandenen KRoutineBufferPolicy-Status
    // eine sichtbare Puffer-Anzeige. Diese Erweiterung fügt nur eine kleine
    // Hilfsfunktion hinzu; die eigentliche Policy-Logik bleibt in KRoutineBufferPolicy.
    static func bufferLabel(for task: TaskItem, at now: Date = Date()) -> String? {
        guard task.isRepeating, !task.routinePaused else { return nil }
        let bufferDays = task.routineBufferDays
        let status = KRoutineBufferPolicy.status(
            nextDueDate: task.nextDueDate,
            bufferDays: bufferDays,
            paused: task.routinePaused,
            at: now
        )
        switch status {
        case .inBuffer(let remaining):
            return remaining == 0 ? "Im Puffer · letzter Tag" : "Im Puffer · noch \(remaining) Tag\(remaining == 1 ? "" : "e")"
        case .overdue:
            return "Jederzeit nachholbar"
        default:
            return nil
        }
    }
}
