import SwiftUI
import UIKit

private enum KTab: String, CaseIterable {
    case today = "Heute"
    case tasks = "Aufgaben"
    case calendar = "Kalender"
    case thoughts = "Gedanken"
    var symbol: String {
        switch self {
        case .today: return "house.fill"
        case .tasks: return "checkmark.circle"
        case .calendar: return "calendar"
        case .thoughts: return "brain.head.profile"
        }
    }
}

// Die ursprüngliche TabView wird vollständig ersetzt. Alle vier Hauptbereiche besitzen
// eigene Screens statt bloß einen farbigen Rahmen um alte Listen.
struct KExperienceRoot: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var r1Motion = "lebendig"
    @AppStorage("kompass.k2.appearance.v1") private var appearance = "automatic"
    @AppStorage("kompass.rewards.enabled.v1") private var rewardsEnabled = true
    @AppStorage("kompass.rewards.haptics.v1") private var rewardHaptics = true
    @Namespace private var dockNamespace
    @State private var tab: KTab = .today
    @State private var showThought = false
    @State private var showNewTask = false
    @State private var showQuickAddChoices = false
    @State private var reward: KRewardMoment?
    private var world: KWorld { KWorld(state.settings.theme) }
    private var motion: Animation? { KR1Motion.spring(reduceMotion: reduceMotion, mode: r1Motion) }

    var body: some View {
        ZStack {
            KWorldBackground(world: world)
            NavigationStack {
                ZStack {
                    currentPage
                        .id(tab)
                        .transition(reduceMotion || r1Motion == "ruhig" ? .opacity : .asymmetric(
                            insertion: .opacity.combined(with: .offset(x: 27, y: 0)),
                            removal: .opacity.combined(with: .offset(x: -20, y: 0))
                        ))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toolbar(.hidden, for: .navigationBar)
            }
            .id(tab)
            .transition(reduceMotion || r1Motion == "ruhig" ? .opacity : .opacity.combined(with: .scale(scale: 0.984)))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                dock
            }
            if showQuickAddChoices { quickAddOverlay.transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom))) }
            if let reward {
                KCompletionBurst(world: world, title: reward.taskTitle)
                    .id(reward.id).transition(.opacity).zIndex(4)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kompassTaskCompleted)) { message in
            guard rewardsEnabled else { return }
            let name = message.userInfo?["taskTitle"] as? String ?? "Deine Aufgabe"
            if rewardHaptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            withAnimation(motion) { reward = KRewardMoment(taskTitle: name) }
        }
        .task(id: reward?.id) {
            guard reward != nil else { return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.22)) { reward = nil } }
        }
        .sheet(isPresented: $showThought) { QuickThoughtSheet() }
        .sheet(isPresented: $showNewTask) { AddTaskSheet() }
        .task {
            await KOMPASSReminders.syncAllAppointments(CalendarStore.shared.entries)
            await KOMPASSReminders.syncAllTasks(state.tasks)
        }
        .preferredColorScheme(appearance == "dark" ? .dark : (appearance == "light" ? .light : nil))
        .tint(world.accent)
        .background(KOMPASSKeyboardTapDismiss().frame(width: 0, height: 0))
    }

    @ViewBuilder private var currentPage: some View {
        switch tab {
        case .today: KExperienceHome()
        case .tasks: KExperienceTasks()
        case .calendar: KExperienceCalendar()
        case .thoughts: KExperienceMind()
        }
    }

    private var dock: some View {
        HStack(alignment: .center, spacing: 0) {
            dockButton(.today)
            dockButton(.tasks)
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(motion) { showQuickAddChoices.toggle() }
            } label: {
                ZStack {
                    Circle().fill(KR1Palette.violet.opacity(0.26)).frame(width: 74, height: 74).blur(radius: 10)
                    Circle().fill(KR1Palette.shine).frame(width: 59, height: 59)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.38)))
                        .shadow(color: KR1Palette.violet.opacity(0.52), radius: 14, y: 5)
                    Image(systemName: "plus")
                        .font(.system(size: 25, weight: .medium))
                        .foregroundStyle(.white)
                        .rotationEffect(.degrees(showQuickAddChoices ? 45 : 0))
                }
                .frame(width: 67, height: 64)
            }
            .buttonStyle(KR1PressStyle())
            .accessibilityLabel(showQuickAddChoices ? "Schnellaktion schließen" : "Schnell etwas hinzufügen")
            .frame(maxWidth: .infinity)
            .offset(y: -13)
            dockButton(.calendar)
            dockButton(.thoughts)
        }
        .padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 4)
        .background {
            RoundedRectangle(cornerRadius: 33, style: .continuous)
                .fill(world.dark ? KR1Palette.night.opacity(0.93) : Color.white.opacity(0.94))
                .overlay(KR1GradientBorder(corner: 33))
                .shadow(color: world.accent.opacity(0.21), radius: 22, y: -4)
        }
        .padding(.horizontal, 15)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .accessibilityElement(children: .contain)
    }

    private func dockButton(_ item: KTab) -> some View {
        Button {
            guard tab != item else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(motion) { tab = item; showQuickAddChoices = false }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    if tab == item {
                        Capsule()
                            .fill(world.accent.opacity(0.18))
                            .overlay(Capsule().strokeBorder(world.accent.opacity(0.22)))
                            .matchedGeometryEffect(id: "activeDock", in: dockNamespace)
                    }
                    Image(systemName: item.symbol)
                        .font(.system(size: 19, weight: tab == item ? .semibold : .regular))
                        .shadow(color: tab == item ? world.accent.opacity(0.48) : .clear, radius: 8)
                }
                .frame(width: 49, height: 32)
                Text(item.rawValue)
                    .font(.system(size: 10, weight: tab == item ? .bold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(tab == item ? world.accent : world.muted)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(KR1PressStyle())
        .accessibilityAddTraits(tab == item ? .isSelected : [])
        .accessibilityLabel(item.rawValue)
    }

    private var quickAddOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.46).ignoresSafeArea().onTapGesture { withAnimation(motion) { showQuickAddChoices = false } }
            VStack(alignment: .leading, spacing: 14) {
                KR1Brow(text: "Ein Gedanke genügt")
                Text("Was möchtest du festhalten?")
                    .font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(world.ink)
                Button { showQuickAddChoices = false; showThought = true } label: {
                    KActionTile(icon: "brain.head.profile", title: "Gedanke einfangen", subtitle: "Erst sammeln, später entscheiden", world: world)
                }
                Button { showQuickAddChoices = false; showNewTask = true } label: {
                    KActionTile(icon: "checkmark.circle", title: "Aufgabe anlegen", subtitle: "Eine Sache auf den Weg bringen", world: world)
                }
                Text("Alles bleibt unter deiner Kontrolle.")
                    .font(.caption).foregroundStyle(world.muted)
            }
            .buttonStyle(.plain)
            .padding(23)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 33, style: .continuous)
                    .fill(world.dark ? KR1Palette.midnight : Color.white)
                    .overlay(KR1GradientBorder(corner: 33))
                    .shadow(color: world.accent.opacity(0.34), radius: 30)
            }
            .padding(.horizontal, 16).padding(.bottom, 101)
        }
        .zIndex(2)
    }
}

struct KExperienceTasks: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var r1Motion = "lebendig"
    @Namespace private var categoryNamespace
    @State private var category: Category = .now
    @State private var showingAll = false
    @State private var addTask = false
    @State private var showHouseholdTimers = false
    @State private var editID: UUID?
    @State private var remindID: UUID?
    @State private var postponeID: UUID?
    @State private var skipID: UUID?
    @State private var immersiveTask: KFocusRequest?
    private var world: KWorld { KWorld(state.settings.theme) }
    private enum Category: String, CaseIterable { case now = "Heute", routines = "Routinen", completed = "Erledigt" }
    private var selected: [TaskItem] {
        switch category {
        case .now: return state.tasks.filter { $0.repeatEveryDays == nil && !$0.done }
        case .routines: return state.tasks.filter { $0.repeatEveryDays != nil }
        case .completed: return state.tasks.filter { $0.repeatEveryDays == nil && $0.done }
        }
    }
    private var displayed: [TaskItem] { showingAll ? selected : Array(selected.prefix(3)) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                KWorldHeader(kicker: "DEIN FLOW", title: "Ein Schritt reicht.", subtitle: "Du siehst zuerst nur drei Dinge. Der Rest wartet auf dich.", icon: "scope", world: world)
                    .r1Arrival(0.02)
                KR1HeroFrame {
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 9) {
                            KR1Brow(text: "DEIN PERSÖNLICHER WORKSPACE")
                            Text("Wähle deinen nächsten Move.")
                                .font(.system(size: 25, weight: .bold, design: .rounded))
                                .foregroundStyle(world.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Du bestimmst den Takt.")
                                .font(.caption).foregroundStyle(world.muted)
                        }
                        Spacer(minLength: 0)
                        KR1Emblem(size: 90, progress: 0.43)
                    }
                    Button { addTask = true } label: {
                        Label("Neuen Schritt anlegen", systemImage: "plus")
                    }
                    .buttonStyle(KLuminousButtonStyle(world: world))
                }
                HStack(spacing: 8) {
                    ForEach(Category.allCases, id: \.self) { item in
                        Button {
                            withAnimation(KR1Motion.spring(reduceMotion: reduceMotion, mode: r1Motion)) {
                                category = item
                                showingAll = false
                            }
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .foregroundStyle(category == item ? world.ink : world.muted)
                                .background {
                                    if category == item {
                                        Capsule().fill(world.accent.opacity(0.27))
                                            .overlay(Capsule().strokeBorder(world.accent.opacity(0.38)))
                                            .matchedGeometryEffect(id: "taskFilter", in: categoryNamespace)
                                    }
                                }
                        }.buttonStyle(KR1PressStyle())
                    }
                }
                .padding(6)
                .background(world.surface, in: Capsule())
                KSectionHeading(category.rawValue, detail: "\(selected.count) IM BEREICH")
                if selected.isEmpty {
                    KGlassCard(world: world) {
                        KR1Emblem(size: 79, progress: 0.9)
                        Text("Hier ist gerade Platz.").font(.title3.bold()).foregroundStyle(world.ink)
                        Text("Du musst nicht immer etwas erledigen.").font(.subheadline).foregroundStyle(world.muted)
                    }
                } else {
                    ForEach(displayed) { item in taskCard(item) }
                }
                if selected.count > 3 {
                    Button {
                        withAnimation(KR1Motion.spring(reduceMotion: reduceMotion, mode: r1Motion)) { showingAll.toggle() }
                    } label: {
                        Label(showingAll ? "Weniger anzeigen" : "Alle \(selected.count) anzeigen", systemImage: showingAll ? "chevron.up" : "chevron.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(world.accent)
                            .frame(maxWidth: .infinity).padding(.vertical, 13)
                    }
                    .buttonStyle(KR1PressStyle())
                }
                KSectionHeading("Mehr Möglichkeiten")
                Button { showHouseholdTimers = true } label: {
                    KActionTile(icon: "hourglass", title: "Haushaltstimer", subtitle: "Waschmaschine, Spülmaschine und mehr", world: world)
                }.buttonStyle(KR1PressStyle())
                KR1ZoomLink(motion: .expand) { TasksView() } label: {
                    KActionTile(icon: "slider.horizontal.3", title: "Alle Aufgaben verwalten", subtitle: "Planen, erinnern, bearbeiten", world: world)
                }.buttonStyle(KR1PressStyle())
            }
            .padding(.horizontal, 19).padding(.top, 11).padding(.bottom, 26)
            .frame(maxWidth: 650).frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $addTask) { AddTaskSheet() }
        .sheet(isPresented: $showHouseholdTimers) { KHouseholdTimerView() }
        .fullScreenCover(item: $immersiveTask) { request in KImmersiveFocusView(taskID: request.id) }
        .sheet(isPresented: Binding(get: { editID != nil }, set: { if !$0 { editID = nil } })) {
            if let id = editID { EditTaskSheet(taskID: id) }
        }
        .sheet(isPresented: Binding(get: { remindID != nil }, set: { if !$0 { remindID = nil } })) {
            if let id = remindID { TaskReminderSheet(taskID: id) }
        }
        .sheet(isPresented: Binding(get: { postponeID != nil }, set: { if !$0 { postponeID = nil } })) {
            if let id = postponeID { PostponeRoutineSheet(taskID: id) }
        }
        .confirmationDialog("Routinendurchgang überspringen?", isPresented: Binding(get: { skipID != nil }, set: { if !$0 { skipID = nil } })) {
            Button("Nur diesen Durchgang überspringen") { if let id = skipID { _ = state.skipRoutine(id: id) }; skipID = nil }
            Button("Abbrechen", role: .cancel) { skipID = nil }
        } message: { Text("Der nächste Durchgang wird neu geplant. Es wird nichts als erledigt gezählt.") }
    }

    private func taskCard(_ item: TaskItem) -> some View {
        KGlassCard(world: world) {
            HStack(alignment: .top, spacing: 15) {
                Button { state.completeTask(id: item.id) } label: {
                    Image(systemName: item.done ? "checkmark.circle.fill" : item.isAvailable ? "circle.dotted" : "lock.circle")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(item.isAvailable ? world.accent : world.muted)
                        .frame(width: 45, height: 45)
                        .background(world.accent.opacity(0.10), in: Circle())
                }
                .buttonStyle(KR1PressStyle())
                .disabled(!item.isAvailable && !item.done)
                .accessibilityLabel("\(item.title) \(item.done ? "erneut öffnen" : "erledigen")")
                VStack(alignment: .leading, spacing: 8) {
                    Text(item.title)
                        .font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(world.ink)
                        .strikethrough(item.done).fixedSize(horizontal: false, vertical: true)
                    if let first = item.firstStep, !first.isEmpty {
                        Text(first).font(.caption).foregroundStyle(world.muted).lineLimit(3)
                    }
                    if let days = item.repeatEveryDays {
                        KTag(text: days == 1 ? "Täglich" : "Alle \(days) Tage", symbol: "repeat", color: world.secondary)
                    }
                    if item.routinePaused { KTag(text: "Pausiert", symbol: "pause", color: world.secondary) }
                    if let due = item.nextDueDate, due > Date() {
                        Text("Nächster Durchgang \(due.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption2).foregroundStyle(world.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            Rectangle().fill(world.accent.opacity(0.15)).frame(height: 1)
            HStack(spacing: 12) {
                Button { immersiveTask = KFocusRequest(id: item.id) } label: {
                    Label("Fokus öffnen", systemImage: "arrow.up.right")
                        .font(.caption.weight(.bold)).foregroundStyle(world.accent)
                }.buttonStyle(KR1PressStyle())
                Spacer()
                Menu {
                    Button("Bearbeiten", systemImage: "pencil") { editID = item.id }
                    Button("Erinnerung", systemImage: "bell") { remindID = item.id }
                    if item.repeatEveryDays != nil {
                        Button("Verschieben", systemImage: "calendar.badge.clock") { postponeID = item.id }
                        Button("Durchgang überspringen", systemImage: "forward.end") { skipID = item.id }
                    }
                } label: {
                    Label("Optionen", systemImage: "ellipsis.circle")
                        .font(.caption.weight(.semibold)).foregroundStyle(world.muted)
                }
            }
        }
    }
}

struct KExperienceCalendar: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var calendar = CalendarStore.shared
    @State private var selected = Calendar.current.startOfDay(for: Date())
    @State private var adding = false
    @State private var importing = false
    private var world: KWorld { KWorld(state.settings.theme) }
    private var week: [Date] {
        let cal = Calendar.current
        let first = cal.dateInterval(of: .weekOfYear, for: selected)?.start ?? selected
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: first) }
    }
    private var forDay: [KAppointment] {
        calendar.entries.filter { Calendar.current.isDate($0.displayedStart, inSameDayAs: selected) }
            .sorted { $0.displayedStart < $1.displayedStart }
    }
    private var upcoming: [KAppointment] {
        calendar.entries.filter { $0.displayedStart >= Date() && !Calendar.current.isDate($0.displayedStart, inSameDayAs: selected) }
            .sorted { $0.displayedStart < $1.displayedStart }
    }
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                KWorldHeader(kicker: "DEINE ZEIT", title: "Zeit für dich.", subtitle: "Termine an einem Ort. Ohne ständige Synchronisation.", icon: "calendar", world: world)
                    .r1Arrival(0.02)
                KR1HeroFrame {
                    HStack {
                        KR1Brow(text: "DEINE ZEIT AUF EINEN BLICK")
                        Spacer()
                        Image(systemName: "sparkles").foregroundStyle(world.secondary)
                    }
                    monthSelector
                    weekStrip
                }
                HStack(spacing: 10) {
                    Button { adding = true } label: { calendarAction("Termin erstellen", "plus") }
                    Button { importing = true } label: { calendarAction("Apple importieren", "square.and.arrow.down") }
                }
                .buttonStyle(.plain)
                KSectionHeading(selected.formatted(.dateTime.weekday(.wide).day().month(.wide)), detail: "\(forDay.count) TERMINE")
                if forDay.isEmpty {
                    KGlassCard(world: world) {
                        Image(systemName: "moon.stars").font(.title2).foregroundStyle(world.accent)
                        Text("Hier ist noch Platz für dich.").font(.headline).foregroundStyle(world.ink)
                        Text("Für diesen Tag ist aktuell kein Termin gespeichert.")
                            .font(.subheadline).foregroundStyle(world.muted)
                    }
                } else {
                    KGlassCard(world: world, padding: 17) {
                        HStack(spacing: 11) {
                            Image(systemName: "clock.arrow.circlepath")
                                .foregroundStyle(world.accent)
                            Text("DEINE ZEITLEISTE")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .tracking(2.0)
                                .foregroundStyle(world.muted)
                        }
                        ForEach(forDay) { item in timelineEvent(item) }
                    }
                }
                if !upcoming.isEmpty {
                    KSectionHeading("Deine nächsten Termine")
                    ForEach(Array(upcoming.prefix(4))) { appointmentCard($0) }
                }
                KR1ZoomLink(motion: .glide) { CalendarView() } label: {
                    KActionTile(icon: "calendar.badge.plus", title: "Komplette Terminübersicht", subtitle: "Vergangene Termine, Details und Bearbeitung", world: world)
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 19).padding(.top, 10).padding(.bottom, 27)
        }
        .sheet(isPresented: $adding) { AppointmentEditSheet(existing: nil) }
        .sheet(isPresented: $importing) { AppleCalendarImportView() }
    }
    private var monthSelector: some View {
        HStack(spacing: 10) {
            Button { moveWeek(-1) } label: { Image(systemName: "chevron.left").frame(width: 40, height: 40) }
                .accessibilityLabel("Vorherige Woche")
            Spacer()
            Text(selected.formatted(.dateTime.month(.wide).year()))
                .font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(world.ink)
            Spacer()
            Button { moveWeek(1) } label: { Image(systemName: "chevron.right").frame(width: 40, height: 40) }
                .accessibilityLabel("Nächste Woche")
            Button { selected = Calendar.current.startOfDay(for: Date()) } label: {
                Image(systemName: "arrow.uturn.backward").frame(width: 36, height: 40)
            }.accessibilityLabel("Zu heute")
        }
        .foregroundStyle(world.accent)
        .buttonStyle(.plain)
    }
    private func moveWeek(_ value: Int) {
        if let date = Calendar.current.date(byAdding: .weekOfYear, value: value, to: selected) {
            withAnimation(.easeInOut(duration: 0.2)) { selected = date }
        }
    }
    private var weekStrip: some View {
        HStack(spacing: 5) {
            ForEach(week, id: \.self) { day in
                let active = Calendar.current.isDate(day, inSameDayAs: selected)
                Button { selected = day } label: {
                    VStack(spacing: 9) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated)))
                            .font(.system(size: 11, weight: .medium))
                        Text(day.formatted(.dateTime.day()))
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                        HStack(spacing: 2) {
                            Circle().fill(Calendar.current.isDateInToday(day) ? world.secondary : .clear)
                                .frame(width: 5, height: 5)
                            if calendar.entries.contains(where: { Calendar.current.isDate($0.displayedStart, inSameDayAs: day) }) {
                                Circle().fill(active ? (world.dark ? Color.black : Color.white) : world.accent)
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .frame(height: 5)
                    }
                    .foregroundStyle(active ? (world.dark ? Color.black : Color.white) : world.ink)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(active ? world.accent : world.surface, in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .contain)
    }
    private func calendarAction(_ title: String, _ icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.caption.weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(world.ink)
            .frame(maxWidth: .infinity).padding(.vertical, 14)
            .background(world.surface, in: RoundedRectangle(cornerRadius: 15))
    }
    private func timelineEvent(_ item: KAppointment) -> some View {
        KR1ZoomLink(motion: .glide) { KConstellationAppointmentDetail(id: item.id) } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(item.isAnnualBirthday ? "🎂" : item.displayedStart.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(world.accent)
                    .frame(width: 57, alignment: .trailing)
                    .padding(.top, 6)
                VStack(spacing: 2) {
                    Circle().fill(world.accent).frame(width: 10, height: 10)
                        .shadow(color: world.accent.opacity(0.65), radius: 7)
                    Rectangle().fill(world.accent.opacity(0.19))
                        .frame(width: 2, height: 48)
                }
                .padding(.top, 8)
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.title).font(.subheadline.weight(.bold))
                        .foregroundStyle(world.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(item.isAnnualBirthday ? "Jährlicher Geburtstag" : item.notes.isEmpty ? "Termin" : item.notes)
                        .font(.caption).foregroundStyle(world.muted).lineLimit(2)
                    if !item.taskIDs.isEmpty || !item.thoughtIDs.isEmpty {
                        Label("\(item.taskIDs.count) Aufgaben · \(item.thoughtIDs.count) Gedanken", systemImage: "link")
                            .font(.caption2).foregroundStyle(world.secondary)
                    }
                }
                .padding(.bottom, 15)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.caption2).foregroundStyle(world.muted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Termindetails anzeigen")
    }

    private func appointmentCard(_ item: KAppointment) -> some View {
        KR1ZoomLink(motion: .glide) { KConstellationAppointmentDetail(id: item.id) } label: {
            KGlassCard(world: world) {
                HStack(spacing: 14) {
                    VStack(spacing: 3) {
                        Text(item.displayedStart.formatted(.dateTime.day()))
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                        Text(item.displayedStart.formatted(.dateTime.month(.abbreviated)))
                            .font(.caption2.weight(.bold)).textCase(.uppercase)
                    }.foregroundStyle(world.accent).frame(width: 49)
                    Rectangle().fill(world.accent.opacity(0.65)).frame(width: 3, height: 50)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.isAnnualBirthday ? "🎂 \(item.title)" : item.title)
                            .font(.headline).foregroundStyle(world.ink)
                        Text(item.isAnnualBirthday ? "Jährlicher Geburtstag" : item.displayedStart.formatted(date: .omitted, time: .shortened))
                            .font(.caption).foregroundStyle(world.muted)
                        if !item.taskIDs.isEmpty || !item.thoughtIDs.isEmpty {
                            Text("\(item.taskIDs.count) Aufgaben · \(item.thoughtIDs.count) Gedanken")
                                .font(.caption2).foregroundStyle(world.muted)
                        }
                    }
                    Spacer(minLength: 3)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(world.muted)
                }
            }
        }.buttonStyle(.plain)
    }
}

struct KExperienceMind: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @State private var capture = false
    private var world: KWorld { KWorld(state.settings.theme) }
    private var unarchived: [CapturedThought] { thoughts.entries.filter { !$0.archived } }
    private var medical: [CapturedThought] { unarchived.filter { $0.forAppointment && !$0.discussed } }
    private var inbox: [CapturedThought] { unarchived.filter { !$0.forAppointment } }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 21) {
                KWorldHeader(kicker: "DEIN KOPF", title: "Alles darf raus.", subtitle: "Gedanken haben hier Platz – ohne sofort eine Aufgabe zu werden.", icon: "brain.head.profile", world: world)
                    .r1Arrival(0.02)
                KR1HeroFrame {
                    HStack(alignment: .center, spacing: 13) {
                        VStack(alignment: .leading, spacing: 11) {
                            KR1Brow(text: "GEDANKENFÄNGER")
                            Text("Raus aus dem Kopf. Rein in deinen Raum.")
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .foregroundStyle(world.ink)
                            Text("Hier muss noch nichts sortiert oder erledigt werden.")
                                .font(.subheadline).foregroundStyle(world.muted)
                        }
                        Spacer(minLength: 0)
                        ZStack {
                            KR1Pulse(active: true).frame(width: 82, height: 82)
                            Image(systemName: "brain.head.profile")
                                .font(.system(size: 38, weight: .ultraLight))
                                .foregroundStyle(KR1Palette.cyan)
                                .shadow(color: KR1Palette.violet.opacity(0.75), radius: 16)
                        }
                        .frame(width: 93, height: 107)
                    }
                    Button { capture = true } label: {
                        Label("Gedanken einfangen", systemImage: "plus")
                    }
                    .buttonStyle(KLuminousButtonStyle(world: world))
                }
                KR1ZoomLink(motion: .glide) { AppointmentModeView() } label: {
                    KGlassCard(world: world) {
                        HStack(spacing: 13) {
                            Image(systemName: "stethoscope")
                                .font(.title2).foregroundStyle(world.accent)
                                .frame(width: 49, height: 49)
                                .background(world.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Für deinen nächsten Arzttermin").font(.headline).foregroundStyle(world.ink)
                                Text("\(medical.count) offene Gesprächsthemen")
                                    .font(.caption).foregroundStyle(world.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(world.muted)
                        }
                    }
                }.buttonStyle(.plain)
                KSectionHeading("Dein Eingangskorb", detail: "\(inbox.count) GEDANKEN")
                if inbox.isEmpty {
                    KGlassCard(world: world) {
                        Text("Alles aufgefangen.").font(.headline).foregroundStyle(world.ink)
                        Text("Noch kein Gedanke im Eingangskorb – alles darf hier anfangen.")
                            .font(.subheadline).foregroundStyle(world.muted)
                    }
                } else {
                    ForEach(Array(inbox.prefix(5))) { item in
                        KR1ZoomLink(motion: .glide) { ThoughtEditorView(id: item.id) } label: {
                            KGlassCard(world: world) {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: "sparkle").foregroundStyle(world.accent).padding(.top, 3)
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(item.text).font(.subheadline.weight(.medium)).foregroundStyle(world.ink)
                                            .lineLimit(4)
                                        Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2).foregroundStyle(world.muted)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(world.muted)
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                }
                KSectionHeading("Unterstützung")
                KR1ZoomLink(motion: .glide) { LocalCompanionView() } label: {
                    KActionTile(icon: "bubble.left.and.text.bubble.right", title: "KI-Begleiter", subtitle: "Fragen stellen · Gedanken ordnen", world: world)
                }.buttonStyle(.plain)
                KR1ZoomLink(motion: .glide) { WellbeingView() } label: {
                    KActionTile(icon: "heart.text.square", title: "Wohlbefinden & Journal", subtitle: "So geht es dir wirklich", world: world)
                }.buttonStyle(.plain)
                KR1ZoomLink(motion: .glide) { ThoughtsView() } label: {
                    KActionTile(icon: "tray.full", title: "Alle Gedanken verwalten", subtitle: "Archivieren, sortieren und verknüpfen", world: world)
                }.buttonStyle(.plain)
                KR1ZoomLink(motion: .subtle) { KExperienceHub() } label: {
                    KActionTile(icon: "square.grid.2x2", title: "Mein Raum", subtitle: "Mehr Bereiche und Einstellungen", world: world)
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 19).padding(.top, 10).padding(.bottom, 28)
        }
        .sheet(isPresented: $capture) { QuickThoughtSheet() }
    }
}

struct KExperienceHub: View {
    @EnvironmentObject private var state: AppState
    private var world: KWorld { KWorld(state.settings.theme) }
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 19) {
                KWorldHeader(kicker: "DEIN UNIVERSUM", title: "Mein Raum.", subtitle: "Alles, was dich unterstützt – in deinem Rhythmus.", icon: "safari.fill", world: world)
                    .r1Arrival(0.02)
                KR1HeroFrame {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 7) {
                            KR1Brow(text: "DEINE DESIGNWELT")
                            Text(world.theme.title)
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(world.ink)
                            Text("Ein Raum, der sich nach dir anfühlt.")
                                .font(.subheadline).foregroundStyle(world.muted)
                        }
                        Spacer(minLength: 0)
                        KR1Emblem(size: 115, progress: 0.8)
                    }
                }
                KR1ZoomLink(motion: .subtle) { KOMPASSThemeGallery() } label: {
                    KActionTile(icon: "paintpalette.fill", title: "Theme-Studio", subtitle: "Design und Home-Bildschirm-Icon ändern", world: world)
                }.buttonStyle(.plain)
                KR1ZoomLink(motion: .subtle) { KVisualSettingsView() } label: {
                    KActionTile(icon: "party.popper.fill", title: "Effekte & Belohnungen", subtitle: "Konfetti, Haptik und lebendige Welten", world: world)
                }.buttonStyle(.plain)
                KSectionHeading("Deine Bereiche")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    KR1ZoomLink(motion: .glide) { ThoughtsView() } label: {
                        KR1AreaTile(icon: "brain.head.profile", title: "Gedanken", subtitle: "Einfach festhalten", world: world)
                    }
                    KR1ZoomLink(motion: .glide) { WellbeingView() } label: {
                        KR1AreaTile(icon: "heart.text.square", title: "Wohlbefinden", subtitle: "Raum zum Fühlen", world: world)
                    }
                    KR1ZoomLink(motion: .glide) { AppointmentModeView() } label: {
                        KR1AreaTile(icon: "stethoscope", title: "Arztgespräche", subtitle: "Gut vorbereitet", world: world)
                    }
                    KR1ZoomLink(motion: .glide) { LocalCompanionView() } label: {
                        KR1AreaTile(icon: "sparkles", title: "KI-Begleiter", subtitle: "Gedanken ordnen", world: world)
                    }
                    KR1ZoomLink(motion: .expand) { MedicationView() } label: {
                        KR1AreaTile(icon: "pills", title: "Medikation", subtitle: "Einnahme & Termine", world: world)
                    }
                    KR1ZoomLink(motion: .subtle) { KVisualSettingsView() } label: {
                        KR1AreaTile(icon: "waveform.path", title: "Erlebnis", subtitle: "Licht & Effekte", world: world)
                    }
                }
                .buttonStyle(KR1PressStyle())
                KSectionHeading("Organisation")
                hubLink("Aufgabenverwaltung", "Routinen, Bearbeiten & Erinnerungen", "checklist", destination: TasksView())
                hubLink("Termine", "Geburtstage & Apple-Kalender", "calendar", destination: CalendarView())
                hubLink("Einstellungen", "Darstellung & Datenschutz", "gearshape", destination: PreferencesView())
                hubLink("Vollständiges Backup", "Deine Daten sichern oder wiederherstellen", "externaldrive", destination: BackupView())
                Text("KOMPASS hilft beim Strukturieren deines Alltags. Medizinische Entscheidungen triffst du mit deinen Behandelnden.")
                    .font(.footnote).foregroundStyle(world.muted).padding(.top, 6)
            }.padding(.horizontal, 19).padding(.top, 12).padding(.bottom, 34)
        }
    }
    private func hubLink<Destination: View>(_ title: String, _ subtitle: String, _ icon: String, destination: Destination) -> some View {
        KR1ZoomLink(motion: .glide) { destination } label: {
            KActionTile(icon: icon, title: title, subtitle: subtitle, world: world)
        }.buttonStyle(.plain)
    }
}

// Gemeinsame Fokus-Auswahl mit dem vorhandenen 1.6.x Speicherformat.
struct KFocusChooser: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @AppStorage("kompass.today.manualFocus.v1") private var manual = false
    @AppStorage("kompass.today.focusIDs.v1") private var stored = ""
    private var world: KWorld { KWorld(state.settings.theme) }
    private var ids: [UUID] {
        stored.split(separator: ",").compactMap { UUID(uuidString: String($0)) }
    }
    private var open: [TaskItem] { state.tasks.filter { $0.isAvailable && $0.repeatEveryDays == nil } }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    Text("Wähle bis zu drei Aufgaben. Du kannst jederzeit zum automatischen Vorschlag zurückkehren.")
                        .font(.subheadline).foregroundStyle(world.muted)
                    ForEach(open) { item in
                        let selected = manual && ids.contains(item.id)
                        Button { toggle(item.id) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .font(.title2).foregroundStyle(world.accent)
                                Text(item.title).foregroundStyle(world.ink)
                                Spacer()
                            }
                            .padding(16)
                            .background(world.surface, in: RoundedRectangle(cornerRadius: 15))
                        }
                        .buttonStyle(.plain)
                        .disabled(!selected && manual && ids.count >= 3)
                    }
                    Button("Wieder automatisch auswählen") {
                        manual = false
                        stored = ""
                        dismiss()
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.top, 10)
                }
                .padding(19)
            }
            .background(KWorldBackground(world: world))
            .navigationTitle("Fokus auswählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
    private func toggle(_ id: UUID) {
        var chosen = manual ? ids : []
        if let index = chosen.firstIndex(of: id) { chosen.remove(at: index) }
        else if chosen.count < 3 { chosen.append(id) }
        stored = chosen.map(\.uuidString).joined(separator: ",")
        manual = true
    }
}
