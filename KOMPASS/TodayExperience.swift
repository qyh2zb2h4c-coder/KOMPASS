import SwiftUI
import UIKit

// KOMPASS 1.8.1 · HEUTE NEU
// Eine einzige Entscheidung pro Bildschirm: Fokus oder Überblick.
// Alle bestehenden Daten-/Kalender-/Fokus-APIs werden wiederverwendet.
struct KExperienceHome: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var calendar = CalendarStore.shared
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var r1Motion = "lebendig"
    @Namespace private var modeNamespace

    @AppStorage("kompass.today.energy.v1") private var energy = ""
    @AppStorage("kompass.today.energyDay.v1") private var energyDay = ""
    @AppStorage("kompass.today.manualFocus.v1") private var usesManualFocus = false
    @AppStorage("kompass.today.focusIDs.v1") private var savedFocusIDs = ""
    @AppStorage("kompass.today.homeMode.v1") private var homeMode = "focus"

    @State private var focusOffset = 0
    @State private var showFocusPicker = false
    @State private var showNewTask = false
    @State private var showThoughtCapture = false
    @State private var focusRequest: KFocusRequest?
    @State private var refreshToken = 0
    @State private var showAllTasks = false
    @State private var showAllRoutines = false
    @State private var planningFocusTaskID: UUID?
    @State private var showFocusPlanning = false
    @State private var showActiveTimers = false

    private var world: KWorld { KWorld(state.settings.theme) }
    private var day: Calendar { Calendar.current }
    private var activeEnergy: String { energyDay == AppState.dayString(Date()) ? energy : "" }
    private var availableTasks: [TaskItem] { state.tasks.filter { $0.isAvailable && $0.repeatEveryDays == nil } }
    private var availableRoutines: [TaskItem] { state.tasks.filter { $0.isAvailable && $0.repeatEveryDays != nil } }
    private var allAvailable: [TaskItem] { availableTasks + availableRoutines }
    // B2: Nur bereits vorhandene Informationen verwenden. Kein künstlicher Dringlichkeits-Score.
    // Eine manuelle Auswahl hat immer Vorrang und behält die vom Nutzer festgelegte Reihenfolge.
    private var suggestedTasks: [TaskItem] {
        allAvailable.sorted { lhs, rhs in
            let lhsDue = lhs.nextDueDate != nil && lhs.nextDueDate! <= Date()
            let rhsDue = rhs.nextDueDate != nil && rhs.nextDueDate! <= Date()
            if lhsDue != rhsDue { return lhsDue }
            let lhsHasStep = lhs.steps.contains(where: { !$0.done }) || !(lhs.firstStep ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let rhsHasStep = rhs.steps.contains(where: { !$0.done }) || !(rhs.firstStep ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if lhsHasStep != rhsHasStep { return lhsHasStep }
            if lhs.created != rhs.created { return lhs.created < rhs.created }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
    private var manualChoices: [TaskItem] {
        let ids = savedFocusIDs.split(separator: ",").compactMap { UUID(uuidString: String($0)) }
        return ids.compactMap { id in allAvailable.first(where: { $0.id == id }) }
    }
    private var chosenTasks: [TaskItem] {
        if usesManualFocus && !manualChoices.isEmpty { return manualChoices }
        return suggestedTasks
    }
    private var focusReason: String? {
        guard let task = currentTask else { return nil }
        if usesManualFocus && !manualChoices.isEmpty { return "Von dir für den Fokus ausgewählt" }
        if let due = task.nextDueDate, due <= Date() { return "Jetzt fällige Aufgabe oder Routine" }
        if task.steps.contains(where: { !$0.done }) || !(task.firstStep ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Mit einem konkreten ersten Schritt"
        }
        return "Verfügbare Aufgabe – du kannst jederzeit wechseln"
    }
    private var currentTask: TaskItem? {
        guard !chosenTasks.isEmpty else { return nil }
        return chosenTasks[focusOffset % chosenTasks.count]
    }
    private var previewTaskLimit: Int { activeEnergy == "low" ? 1 : 2 }
    private var previewRoutineLimit: Int { activeEnergy == "low" ? 1 : 2 }
    private var todayWins: Int {
        state.tasks.filter { item in
            item.lastCompletedDate.map { day.isDateInToday($0) } ?? false
        }.count
    }
    private var todayAppointments: [KAppointment] {
        calendar.entries.filter { day.isDateInToday($0.displayedStart) }
            .sorted { $0.displayedStart < $1.displayedStart }
    }
    private var nextAppointment: KAppointment? {
        calendar.entries.filter { $0.displayedStart >= Date() }
            .min { $0.displayedStart < $1.displayedStart }
    }
    private var unreadThoughtCount: Int { thoughts.entries.filter { !$0.archived }.count }
    private var timeGreeting: String {
        let hour = day.component(.hour, from: Date())
        if hour < 11 { return "Guten Morgen" }
        if hour < 17 { return "Guten Tag" }
        return "Guten Abend"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 19) {
                header.r1Arrival(0.02)
                activeTimersPreview
                modeSwitch.r1Arrival(0.08)
                if homeMode == "focus" {
                    focusContent.r1Arrival(0.13)
                } else {
                    overviewContent.r1Arrival(0.13)
                }
                footer
            }
            .frame(maxWidth: 650)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 19)
            .padding(.top, 8)
            .padding(.bottom, 34)
        }
        .sheet(isPresented: $showActiveTimers) { KHouseholdTimerView() }
        .sheet(isPresented: $showNewTask) { AddTaskSheet() }
        .sheet(isPresented: $showThoughtCapture) { QuickThoughtSheet() }
        .sheet(isPresented: $showFocusPicker) { KFocusChooser() }
        .sheet(isPresented: $showFocusPlanning) {
            if let id = planningFocusTaskID,
               let task = state.tasks.first(where: { $0.id == id }) {
                if task.repeatEveryDays == nil {
                    PlanOneTimeTaskSheet(taskID: id)
                } else {
                    PostponeRoutineSheet(taskID: id)
                }
            }
        }
        .fullScreenCover(item: $focusRequest) { request in
            KImmersiveFocusView(taskID: request.id)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            refreshToken += 1
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: homeMode)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.20), value: activeEnergy)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 12) {
                KR1Emblem(size: 48, progress: 0.72)
                VStack(alignment: .leading, spacing: 4) {
                    KR1Brow(text: "KOMPASS / MEIN JETZT")
                    Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(world.muted)
                }
                Spacer()
                NavigationLink { KExperienceHub() } label: {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(world.ink)
                        .frame(width: 48, height: 48)
                        .background(world.surface, in: Circle())
                        .overlay(Circle().strokeBorder(world.accent.opacity(0.24)))
                }
                .buttonStyle(KR1PressStyle())
                .accessibilityLabel("Mein Raum öffnen")
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("\(timeGreeting).")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .tracking(-1.5).foregroundStyle(world.ink)
                    .minimumScaleFactor(0.75)
                Text("Nicht alles. Nur das, was jetzt zählt.")
                    .font(.subheadline).foregroundStyle(world.muted)
            }
            if todayWins > 0 {
                Label("\(todayWins) heute geschafft", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(world.secondary)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(world.secondary.opacity(0.11), in: Capsule())
            }
        }
    }

    private var activeTimersPreview: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let _ = refreshToken
            let active = KTimerStore.records().filter { $0.endsAt > context.date }
            if !active.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Label("Aktive Timer", systemImage: "timer")
                            .font(.subheadline.weight(.bold)).foregroundStyle(world.ink)
                        Spacer()
                        Button("Alle anzeigen") { showActiveTimers = true }
                            .font(.caption.weight(.semibold))
                    }
                    ForEach(active.prefix(3)) { record in
                        Button {
                            if record.id.hasPrefix("appliance.") { showActiveTimers = true }
                            else if let task = state.tasks.first(where: { $0.steps.contains(where: { "step." + $0.id.uuidString == record.id }) }) {
                                focusRequest = KFocusRequest(id: task.id)
                            }
                        } label: {
                            HStack {
                                Text(record.title).lineLimit(1)
                                Spacer()
                                let secs = max(0, Int(ceil(record.endsAt.timeIntervalSince(context.date))))
                                Text(String(format: "%02d:%02d:%02d", secs / 3600, (secs % 3600) / 60, secs % 60))
                                    .monospacedDigit()
                            }
                            .font(.subheadline)
                            .foregroundStyle(world.ink)
                            .padding(11)
                            .background(world.surface, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                    if active.count > 3 {
                        Text("Weitere \(active.count - 3) Timer aktiv").font(.caption).foregroundStyle(world.muted)
                    }
                }
            }
        }
    }

    private var modeSwitch: some View {
        HStack(spacing: 5) {
            modeButton("focus", title: "Ein Schritt", icon: "scope")
            modeButton("overview", title: "Mein Überblick", icon: "square.grid.2x2")
        }
        .padding(6)
        .background(world.surface.opacity(0.78), in: Capsule())
        .overlay(Capsule().strokeBorder(world.accent.opacity(0.22)))
        .accessibilityElement(children: .contain)
    }

    private func modeButton(_ key: String, title: String, icon: String) -> some View {
        Button {
            withAnimation(KR1Motion.spring(reduceMotion: reduceMotion, mode: r1Motion)) { homeMode = key }
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity).padding(.vertical, 13)
                .foregroundStyle(homeMode == key ? world.ink : world.muted)
                .background {
                    if homeMode == key {
                        Capsule()
                            .fill(world.accent.opacity(world.dark ? 0.32 : 0.20))
                            .overlay(Capsule().strokeBorder(world.accent.opacity(0.45)))
                            .matchedGeometryEffect(id: "selectedMode", in: modeNamespace)
                    }
                }
        }
        .buttonStyle(KR1PressStyle())
        .accessibilityAddTraits(homeMode == key ? .isSelected : [])
    }

    private var focusContent: some View {
        VStack(alignment: .leading, spacing: 17) {
            heroMission
            energyStrip
            if let upcoming = nextAppointment { nextEvent(upcoming) }
            quickActions
            if todayWins > 0 { accomplishment }
        }
    }

    private var heroMission: some View {
        KR1HeroFrame {
            VStack(alignment: .leading, spacing: 19) {
                HStack(alignment: .center) {
                    KR1Brow(text: currentTask == nil ? "DEIN RAUM" : "NÄCHSTER SCHRITT")
                    Spacer()
                    Text("01 / JETZT")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(1.2).foregroundStyle(world.muted)
                }
                HStack(alignment: .center, spacing: 17) {
                    VStack(alignment: .leading, spacing: 11) {
                        Text(currentTask?.title ?? "Der Moment gehört dir.")
                            .font(.system(size: 29, weight: .bold, design: .rounded))
                            .tracking(-1.0).foregroundStyle(world.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .minimumScaleFactor(0.80)
                        Text(currentTask == nil ? "Heute darf auch Raum zum Atmen sein." : "Ein Anfang reicht. Alles Weitere kommt später.")
                            .font(.subheadline).foregroundStyle(world.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button { if currentTask != nil { beginFocus() } } label: {
                        KR1Emblem(size: 119, progress: focusProgress)
                    }
                    .buttonStyle(KR1PressStyle())
                    .disabled(currentTask == nil)
                    .accessibilityLabel("Fokus auf aktuelle Aufgabe beginnen")
                }
                if let task = currentTask, let first = suggestedFirstStep(for: task),
                   !first.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "arrow.turn.down.right")
                            .font(.system(size: 18, weight: .medium)).foregroundStyle(KR1Palette.cyan)
                        VStack(alignment: .leading, spacing: 5) {
                            KR1Brow(text: "SO KÖNNTE ES LOSGEHEN")
                            Text(first).font(.subheadline.weight(.semibold)).foregroundStyle(world.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(15)
                    .background(world.background.opacity(0.45), in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(world.accent.opacity(0.20)))
                }
                if currentTask != nil {
                    HStack(spacing: 11) {
                        Button { beginFocus() } label: {
                            Label("In den Fokus", systemImage: "arrow.up.right")
                        }
                        .buttonStyle(KLuminousButtonStyle(world: world))
                        Button {
                            if let task = currentTask { state.completeTask(id: task.id) }
                        } label: {
                            Image(systemName: "checkmark")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(world.ink)
                                .frame(width: 53, height: 53)
                                .background(world.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 18))
                                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(world.accent.opacity(0.34)))
                        }
                        .buttonStyle(KR1PressStyle())
                        .accessibilityLabel("Aktuelle Aufgabe als erledigt markieren")
                    }
                    HStack(spacing: 13) {
                        Button {
                            if let task = currentTask {
                                planningFocusTaskID = task.id
                                showFocusPlanning = true
                            }
                        } label: {
                            Label("Verschieben", systemImage: "calendar.badge.clock")
                        }
                        if chosenTasks.count > 1 {
                            Button { chooseAnother() } label: {
                                Label("Wechseln", systemImage: "shuffle")
                            }
                        }
                        Spacer(minLength: 0)
                        Button { showFocusPicker = true } label: {
                            Image(systemName: "slider.horizontal.3")
                        }
                        .accessibilityLabel("Eigenen Fokus wählen")
                    }
                    .font(.caption.weight(.semibold)).foregroundStyle(world.muted)
                    .buttonStyle(.plain)
                } else {
                    Button { showNewTask = true } label: {
                        Label("Etwas hinzufügen", systemImage: "plus")
                    }
                    .buttonStyle(KLuminousButtonStyle(world: world))
                }
                if let reason = focusReason {
                    Text(reason)
                        .font(.caption2).foregroundStyle(world.muted)
                        .accessibilityLabel("Warum vorgeschlagen: \(reason)")
                }
            }
        }
        .id(currentTask?.id)
        .transition(reduceMotion || r1Motion == "ruhig" ? .opacity : .opacity.combined(with: .scale(scale: 0.97)))
        .animation(KR1Motion.spring(reduceMotion: reduceMotion, mode: r1Motion), value: focusOffset)
    }

    // Nur tatsächlich ausführbare Schritte als Einstieg anzeigen. Ein abhängiger
    // Schritt bleibt während der Einwirkzeit gesperrt, andere Schritte bleiben verfügbar.
    private func suggestedFirstStep(for task: TaskItem) -> String? {
        let now = Date()
        for step in task.steps where !step.done {
            if KStepWaitAvailability.isWaiting(step, among: task.steps, at: now) { continue }
            if let timer = KTimerStore.record("step." + step.id.uuidString), timer.endsAt > now {
                continue
            }
            return step.text
        }
        return task.steps.isEmpty ? task.firstStep : nil
    }

    private var focusProgress: Double {
        guard let task = currentTask, !task.steps.isEmpty else { return 0 }
        return Double(task.steps.filter(\.done).count) / Double(task.steps.count)
    }

    private var energyStrip: some View {
        HStack(spacing: 9) {
            Image(systemName: "waveform.path")
                .foregroundStyle(world.accent)
                .frame(width: 23)
            Text("Mein Tempo")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(world.ink)
            Spacer(minLength: 0)
            energyChip("low", "Sanft", "leaf")
            energyChip("normal", "Normal", "circle")
            energyChip("high", "Schwung", "bolt")
        }
        .padding(.horizontal, 12).padding(.vertical, 11)
        .background(world.surface, in: RoundedRectangle(cornerRadius: 19))
        .accessibilityElement(children: .contain)
    }

    private func energyChip(_ value: String, _ text: String, _ symbol: String) -> some View {
        Button {
            // Erneutes Antippen hebt die Auswahl auf: keine Tagesform ist Pflicht.
            energy = activeEnergy == value ? "" : value
            energyDay = AppState.dayString(Date())
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            Label(text, systemImage: symbol)
                .font(.system(size: 10, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 8).padding(.vertical, 8)
                .foregroundStyle(activeEnergy == value ? (world.dark ? Color.black : Color.white) : world.muted)
                .background(activeEnergy == value ? world.accent : world.ink.opacity(0.045), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tagesform: \(text)")
        .accessibilityAddTraits(activeEnergy == value ? .isSelected : [])
    }

    private var quickActions: some View {
        HStack(spacing: 11) {
            Button { showThoughtCapture = true } label: {
                todayQuickAction("Gedanke", "brain.head.profile")
            }
            Button { showNewTask = true } label: {
                todayQuickAction("Aufgabe", "plus.circle")
            }
        }
        .buttonStyle(.plain)
    }

    private func todayQuickAction(_ title: String, _ icon: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon).foregroundStyle(world.accent)
            Text(title).foregroundStyle(world.ink)
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.right").font(.system(size: 10)).foregroundStyle(world.muted)
        }
        .font(.system(size: 13, weight: .semibold))
        .padding(15)
        .frame(maxWidth: .infinity)
        .background(world.surface, in: RoundedRectangle(cornerRadius: 17))
    }

    private func nextEvent(_ item: KAppointment) -> some View {
        NavigationLink { KConstellationAppointmentDetail(id: item.id) } label: {
            HStack(spacing: 12) {
                Image(systemName: item.isAnnualBirthday ? "gift.fill" : "calendar.badge.clock")
                    .font(.system(size: 19))
                    .foregroundStyle(world.secondary)
                    .frame(width: 43, height: 43)
                    .background(world.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text("ALS NÄCHSTES IM KALENDER")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .tracking(1.1).foregroundStyle(world.muted)
                    Text(item.title).font(.subheadline.weight(.bold)).foregroundStyle(world.ink)
                        .lineLimit(2)
                    Text(item.displayedStart.formatted(date: .abbreviated, time: item.isAnnualBirthday ? .omitted : .shortened))
                        .font(.caption).foregroundStyle(world.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(world.muted)
            }
            .padding(15)
            .background(world.surface, in: RoundedRectangle(cornerRadius: 19))
        }
        .buttonStyle(.plain)
    }

    private var accomplishment: some View {
        HStack(spacing: 11) {
            Image(systemName: "sparkles")
                .foregroundStyle(world.accent)
                .font(.title3)
            Text("\(todayWins) \(todayWins == 1 ? "Sache" : "Sachen") heute geschafft. Das darf sich gut anfühlen.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(world.ink)
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(world.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 19))
    }

    private var overviewContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            overviewHeader
            quickActions
            if !todayAppointments.isEmpty {
                overviewSectionTitle("Termine", count: todayAppointments.count, icon: "calendar")
                ForEach(todayAppointments.prefix(3)) { item in
                    NavigationLink { KConstellationAppointmentDetail(id: item.id) } label: {
                        HStack(spacing: 11) {
                            Text(item.isAnnualBirthday ? "🎂" : item.displayedStart.formatted(.dateTime.hour().minute()))
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(world.accent)
                                .frame(width: 64, alignment: .leading)
                            Text(item.title).font(.subheadline.weight(.semibold))
                                .foregroundStyle(world.ink).lineLimit(2)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right").foregroundStyle(world.muted)
                        }
                        .padding(16)
                        .background(world.surface, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
            if !availableRoutines.isEmpty {
                overviewSectionTitle("Routinen", count: availableRoutines.count, icon: "arrow.triangle.2.circlepath")
                ForEach(showAllRoutines ? availableRoutines : Array(availableRoutines.prefix(previewRoutineLimit))) { item in
                    overviewTaskRow(item, isRoutine: true)
                }
                if availableRoutines.count > previewRoutineLimit {
                    revealButton(showAllRoutines ? "Weniger Routinen" : "Alle Routinen anzeigen", expanded: $showAllRoutines)
                }
            }
            if !availableTasks.isEmpty {
                overviewSectionTitle("Offene Aufgaben", count: availableTasks.count, icon: "checkmark.circle")
                ForEach(showAllTasks ? availableTasks : Array(availableTasks.prefix(previewTaskLimit))) { item in
                    overviewTaskRow(item, isRoutine: false)
                }
                if availableTasks.count > previewTaskLimit {
                    revealButton(showAllTasks ? "Weniger Aufgaben" : "Alle Aufgaben anzeigen", expanded: $showAllTasks)
                }
            }
            if todayAppointments.isEmpty && allAvailable.isEmpty {
                KGlassCard(world: world) {
                    Label("Heute ist Platz für Neues – oder fürs Nichtstun.", systemImage: "sparkles")
                        .font(.headline).foregroundStyle(world.ink)
                    Text("Es gibt gerade weder fällige Aufgaben noch Termine für heute.")
                        .font(.subheadline).foregroundStyle(world.muted)
                }
            }
            NavigationLink { KExperienceMind() } label: {
                HStack {
                    Image(systemName: "brain.head.profile").foregroundStyle(world.accent)
                    Text("Gedanken")
                    Spacer()
                    Text("\(unreadThoughtCount) gesammelt").foregroundStyle(world.muted)
                    Image(systemName: "chevron.right").foregroundStyle(world.muted)
                }
                .font(.subheadline.weight(.medium))
                .padding(16)
                .background(world.surface, in: RoundedRectangle(cornerRadius: 17))
            }
            .buttonStyle(.plain)
            energyStrip
            Button { showFocusPicker = true } label: {
                Label("Mein Jetzt selbst auswählen", systemImage: "scope")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(world.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.plain)
        }
    }

    private var overviewHeader: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("DEIN TAG AUF EINEN BLICK")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(1.8).foregroundStyle(world.accent)
            Text("Was heute wichtig ist")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(world.ink)
            Text("Termine, Routinen und Aufgaben – in deinem Tempo. Du kannst alles Weitere unten ansehen.")
                .font(.subheadline)
                .foregroundStyle(world.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(19)
        .background(world.surface, in: RoundedRectangle(cornerRadius: 24))
    }

    private func overviewSectionTitle(_ text: String, count: Int, icon: String) -> some View {
        HStack {
            Label(text, systemImage: icon)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(world.ink)
            Spacer()
            Text("\(count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(world.muted)
        }
        .padding(.top, 8)
    }

    private func overviewTaskRow(_ item: TaskItem, isRoutine: Bool) -> some View {
        HStack(spacing: 11) {
            Image(systemName: isRoutine ? "arrow.triangle.2.circlepath" : "circle.dotted")
                .foregroundStyle(world.accent)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.subheadline.weight(.semibold))
                    .foregroundStyle(world.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let step = item.steps.first(where: { !$0.done }) {
                    Text(step.text).font(.caption).foregroundStyle(world.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button { focusRequest = KFocusRequest(id: item.id) } label: {
                Image(systemName: "play.fill")
                    .foregroundStyle(world.accent)
                    .frame(width: 37, height: 37)
                    .background(world.accent.opacity(0.11), in: Circle())
            }
            .accessibilityLabel("Fokus starten: \(item.title)")
            Button { state.completeTask(id: item.id) } label: {
                Image(systemName: "checkmark")
                    .foregroundStyle(world.ink)
                    .frame(width: 37, height: 37)
                    .background(world.ink.opacity(0.07), in: Circle())
            }
            .accessibilityLabel("Erledigen: \(item.title)")
        }
        .buttonStyle(.plain)
        .padding(14)
        .background(world.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private func revealButton(_ title: String, expanded: Binding<Bool>) -> some View {
        Button {
            expanded.wrappedValue.toggle()
        } label: {
            Label(title, systemImage: expanded.wrappedValue ? "chevron.up" : "chevron.down")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(world.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        HStack {
            Text("DEIN TEMPO · DEINE RICHTUNG")
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .tracking(1.5)
                .foregroundStyle(world.muted)
            Spacer()
            NavigationLink { KExperienceHub() } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 22)).foregroundStyle(world.muted)
            }
            .accessibilityLabel("Weitere KOMPASS-Funktionen")
        }
        .padding(.horizontal, 4)
    }

    private func beginFocus() {
        guard let id = currentTask?.id else { return }
        focusRequest = KFocusRequest(id: id)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    private func chooseAnother() {
        guard chosenTasks.count > 1 else { return }
        focusOffset = (focusOffset + 1) % chosenTasks.count
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

// Freie Kompass-Illustration: Orientierung + Teilschritt-Fortschritt,
// kein künstlicher Produktivitäts-Score.
private struct KTodayCompass: View {
    let world: KWorld
    let progress: Double
    let enabled: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("kompass.visuals.liveWorlds.v1") private var liveWorlds = true
    @AppStorage("kompass.visuals.calm.v1") private var calm = false

    private var stopped: Bool {
        reduceMotion || calm || !liveWorlds || scenePhase != .active || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        Button(action: action) {
            TimelineView(.animation(minimumInterval: 1.0 / 10.0, paused: stopped)) { tick in
                let rotation = stopped ? 0.0 : tick.date.timeIntervalSinceReferenceDate * 5.0
                ZStack {
                    Circle().fill(world.accent.opacity(0.15)).frame(width: 111, height: 111)
                        .blur(radius: 12)
                    Circle().strokeBorder(world.accent.opacity(0.15), lineWidth: 1)
                        .frame(width: 119, height: 119)
                    Circle().trim(from: 0.05, to: 0.35)
                        .stroke(world.secondary.opacity(0.88), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .frame(width: 121, height: 121)
                        .rotationEffect(.degrees(rotation))
                    Circle().strokeBorder(world.accent.opacity(0.17), lineWidth: 9)
                        .frame(width: 102, height: 102)
                    Circle().trim(from: 0, to: max(0.012, min(progress, 1)))
                        .stroke(AngularGradient(colors: [world.accent, world.secondary, world.accent], center: .center), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .frame(width: 102, height: 102)
                        .rotationEffect(.degrees(-90))
                    ForEach(0..<16, id: \.self) { n in
                        Capsule().fill(n.isMultiple(of: 4) ? world.accent : world.muted.opacity(0.4))
                            .frame(width: n.isMultiple(of: 4) ? 2.1 : 1, height: n.isMultiple(of: 4) ? 7 : 3)
                            .offset(y: -41)
                            .rotationEffect(.degrees(Double(n) * 22.5))
                    }
                    Circle().fill(world.dark ? Color.black.opacity(0.5) : Color.white.opacity(0.7))
                        .frame(width: 65, height: 65)
                    Image(systemName: enabled ? "location.north.fill" : "sparkles")
                        .font(.system(size: 30, weight: .thin))
                        .foregroundStyle(world.accent)
                        .rotationEffect(.degrees(-18))
                        .shadow(color: world.accent.opacity(0.65), radius: 11)
                    Image(systemName: "sparkle")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(world.secondary)
                        .offset(x: 37, y: 42)
                }
                .frame(width: 123, height: 133)
            }
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(enabled ? "Interaktiver Kompass: Fokus starten" : "Kompass: Keine fällige Aufgabe")
    }
}
