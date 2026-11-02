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
    @State private var tab: KTab = .today
    @State private var showThought = false
    @State private var showNewTask = false
    @State private var showQuickAddChoices = false
    @State private var showOpening = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reward: KRewardMoment?
    @AppStorage("kompass.rewards.enabled.v1") private var rewardsEnabled = true
    @AppStorage("kompass.rewards.haptics.v1") private var rewardHaptics = true
    private var world: KWorld { KWorld(state.settings.theme) }

    var body: some View {
        ZStack {
            KWorldBackground(world: world)
            VStack(spacing: 0) {
                NavigationStack {
                    ZStack {
                        Color.clear
                        currentPage
                    }
                    .toolbar(.hidden, for: .navigationBar)
                }
                .id(tab)
                dock
            }
            if showQuickAddChoices {
                Color.black.opacity(0.12).ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { showQuickAddChoices = false } }
                    .zIndex(1)
                VStack {
                    Spacer()
                    VStack(spacing: 0) {
                        Button { showQuickAddChoices = false; showNewTask = true } label: {
                            Label("Neue Aufgabe", systemImage: "checkmark.circle")
                                .frame(maxWidth: .infinity, alignment: .leading).padding(15)
                        }
                        Divider()
                        Button { showQuickAddChoices = false; showThought = true } label: {
                            Label("Gedanke festhalten", systemImage: "brain.head.profile")
                                .frame(maxWidth: .infinity, alignment: .leading).padding(15)
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(world.ink)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                    .frame(width: 235)
                    .shadow(radius: 15)
                    .padding(.bottom, 94)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(1.5)
            }
            if showOpening {
                KOpening(world: world) { showOpening = false }
                    .transition(.opacity)
                    .zIndex(2)
            }
            if let reward {
                KCompletionBurst(world: world, title: reward.taskTitle)
                    .id(reward.id)
                    .transition(.opacity)
                    .zIndex(3)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kompassTaskCompleted)) { message in
            guard rewardsEnabled else { return }
            let title = message.userInfo?["taskTitle"] as? String ?? "Deine Aufgabe"
            if rewardHaptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            withAnimation(.easeInOut(duration: 0.18)) { reward = KRewardMoment(taskTitle: title) }
        }
        .task(id: reward?.id) {
            guard reward != nil else { return }
            try? await Task.sleep(nanoseconds: 2_100_000_000)
            if !Task.isCancelled {
                withAnimation(.easeOut(duration: 0.24)) { reward = nil }
            }
        }
        .preferredColorScheme(world.theme.colorScheme)
        .tint(world.accent)
        .sheet(isPresented: $showThought) { QuickThoughtSheet() }
        .sheet(isPresented: $showNewTask) { AddTaskSheet() }
        .task {
            await KOMPASSReminders.syncAllAppointments(CalendarStore.shared.entries)
            await KOMPASSReminders.syncAllTasks(state.tasks)
        }
        .task(id: showOpening) {
            if showOpening {
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                if !Task.isCancelled { withAnimation(.easeOut(duration: 0.3)) { showOpening = false } }
            }
        }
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
        HStack(alignment: .center, spacing: 1) {
            dockButton(.today)
            dockButton(.tasks)
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.84)) { showQuickAddChoices.toggle() }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(world.dark ? Color.black : Color.white)
                    .frame(width: 58, height: 58)
                    .background(LinearGradient(colors: [world.accent, world.secondary], startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                    .shadow(color: world.accent.opacity(0.38), radius: 18, y: 5)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Aufgabe oder Gedanken schnell hinzufügen")
            .frame(maxWidth: .infinity)
            .offset(y: -6)
            dockButton(.calendar)
            dockButton(.thoughts)
        }
        .padding(.horizontal, 12).padding(.top, 11).padding(.bottom, 4)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(world.ink.opacity(0.10), lineWidth: 1))
                .shadow(color: .black.opacity(world.dark ? 0.26 : 0.10), radius: 19, y: -6)
        }
        .padding(.horizontal, 13).padding(.bottom, 4)
        .accessibilityElement(children: .contain)
    }

    private func dockButton(_ item: KTab) -> some View {
        Button {
            if tab != item { UISelectionFeedbackGenerator().selectionChanged() }
            if reduceMotion { tab = item }
            else { withAnimation(.spring(response: 0.34, dampingFraction: 0.85)) { tab = item } }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: item.symbol)
                    .font(.system(size: 19, weight: tab == item ? .bold : .regular))
                    .frame(height: 23)
                    .shadow(color: tab == item ? world.accent.opacity(0.52) : .clear, radius: 9)
                Text(item.rawValue).font(.system(size: 10, weight: tab == item ? .bold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(tab == item ? world.accent : world.muted)
            .frame(maxWidth: .infinity).frame(height: 49)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tab == item ? .isSelected : [])
    }
}

// Die neue Today-Experience befindet sich vollständig in TodayExperience.swift.

struct KExperienceTasks: View {
    @EnvironmentObject private var state: AppState
    @State private var category: Category = .now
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
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 21) {
                KWorldHeader(kicker: "DEIN WORKSPACE", title: "Schritt für Schritt.", subtitle: "Nicht alles gleichzeitig. Nur das, was gerade passt.", icon: "checkmark.circle", world: world)
                HStack(spacing: 11) {
                    KGlassCard(world: world, padding: 18) {
                        Text("\(state.tasks.filter { $0.isAvailable }.count)")
                            .font(.system(size: 32, weight: .bold, design: .rounded)).foregroundStyle(world.accent)
                        Text("Aktuell machbar").font(.caption).foregroundStyle(world.muted)
                    }
                    KGlassCard(world: world, padding: 18) {
                        Text("\(state.tasks.filter { $0.repeatEveryDays != nil }.count)")
                            .font(.system(size: 32, weight: .bold, design: .rounded)).foregroundStyle(world.accent)
                        Text("Wiederkehrend").font(.caption).foregroundStyle(world.muted)
                    }
                }
                Button { showHouseholdTimers = true } label: {
                    Label("Haushaltstimer · Waschmaschine, Spülmaschine, Trockner", systemImage: "timer")
                        .font(.subheadline.weight(.medium))
                }
                Button { addTask = true } label: {
                    Label("Neue Aufgabe oder Routine", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity).padding(.vertical, 17)
                        .foregroundStyle(world.dark ? Color.black : Color.white)
                        .background(world.accent, in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                HStack(spacing: 8) {
                    ForEach(Category.allCases, id: \.self) { item in
                        Button { withAnimation(.easeOut(duration: 0.18)) { category = item } } label: {
                            Text(item.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 11)
                                .foregroundStyle(category == item ? (world.dark ? Color.black : Color.white) : world.ink)
                                .background(category == item ? world.accent : world.surface, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
                KSectionHeading(category.rawValue, detail: "\(selected.count) EINTRÄGE")
                if selected.isEmpty {
                    KGlassCard(world: world) {
                        Image(systemName: "sparkles").font(.largeTitle).foregroundStyle(world.accent)
                        Text("Hier ist gerade Platz.").font(.headline).foregroundStyle(world.ink)
                        Text("Du kannst später etwas ergänzen. Es ist kein Rückstand.")
                            .font(.subheadline).foregroundStyle(world.muted)
                    }
                } else {
                    ForEach(selected) { item in
                        taskCard(item)
                    }
                }
                NavigationLink { TasksView() } label: {
                    KActionTile(icon: "slider.horizontal.3", title: "Erweiterte Aufgabenverwaltung", subtitle: "Verschieben, Erinnerungen, Bearbeiten und Löschen", world: world)
                }
                .buttonStyle(.plain)
            }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 28)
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
            HStack(alignment: .top, spacing: 13) {
                Button {
                    state.completeTask(id: item.id)
                } label: {
                    Image(systemName: item.done ? "checkmark.circle.fill" : item.isAvailable ? "circle" : "clock")
                        .font(.system(size: 28, weight: .light)).foregroundStyle(world.accent)
                }
                .buttonStyle(.plain)
                .disabled(!item.isAvailable && !item.done)
                .accessibilityLabel("\(item.title) \(item.done ? "wieder öffnen" : "erledigen")")
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title).font(.headline).foregroundStyle(world.ink)
                        .strikethrough(item.done).fixedSize(horizontal: false, vertical: true)
                    if let first = item.firstStep, !first.isEmpty {
                        Text("Einstieg: \(first)").font(.caption).foregroundStyle(world.muted)
                    }
                    if let repeatDays = item.repeatEveryDays {
                        KTag(text: repeatDays == 1 ? "Täglich" : "Alle \(repeatDays) Tage", symbol: "repeat", color: world.secondary)
                    }
                    if item.routinePaused { KTag(text: "Pausiert", symbol: "pause", color: world.secondary) }
                    if let due = item.nextDueDate, due > Date() {
                        Text("Nächster Durchgang: \(due.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption2).foregroundStyle(world.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button { immersiveTask = KFocusRequest(id: item.id) } label: {
                    Label("Fokus", systemImage: "play.fill")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .foregroundStyle(world.dark ? Color.black : Color.white)
                        .background(world.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                Menu {
                    Button("Bearbeiten", systemImage: "pencil") { editID = item.id }
                    Button("Erinnerung", systemImage: "bell") { remindID = item.id }
                    if item.repeatEveryDays != nil {
                        Button("Verschieben", systemImage: "calendar.badge.clock") { postponeID = item.id }
                        Button("Durchgang überspringen", systemImage: "forward.end") { skipID = item.id }
                    }
                } label: {
                    Label("Optionen", systemImage: "ellipsis")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(world.ink)
                        .padding(.horizontal, 13).padding(.vertical, 10)
                        .background(world.background.opacity(0.56), in: Capsule())
                }
                Spacer(minLength: 0)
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
                monthSelector
                weekStrip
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
                NavigationLink { CalendarView() } label: {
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
        NavigationLink { KConstellationAppointmentDetail(id: item.id) } label: {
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
        NavigationLink { KConstellationAppointmentDetail(id: item.id) } label: {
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
                KGlassCard(world: world, padding: 23) {
                    Image(systemName: "quote.opening").font(.system(size: 34)).foregroundStyle(world.accent)
                    Text("Du musst dir nicht alles merken.")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(world.ink)
                    Text("Ein Gedanke genügt. Wir halten ihn für dich fest.")
                        .font(.subheadline).foregroundStyle(world.muted)
                    Button { capture = true } label: {
                        Label("Gedanken festhalten", systemImage: "plus")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(world.dark ? Color.black : Color.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(world.accent, in: Capsule())
                    }.buttonStyle(.plain)
                }
                NavigationLink { AppointmentModeView() } label: {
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
                        NavigationLink { ThoughtEditorView(id: item.id) } label: {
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
                NavigationLink { LocalCompanionView() } label: {
                    KActionTile(icon: "bubble.left.and.text.bubble.right", title: "KI-Begleiter", subtitle: "Fragen stellen · Gedanken ordnen", world: world)
                }.buttonStyle(.plain)
                NavigationLink { WellbeingView() } label: {
                    KActionTile(icon: "heart.text.square", title: "Wohlbefinden & Journal", subtitle: "So geht es dir wirklich", world: world)
                }.buttonStyle(.plain)
                NavigationLink { ThoughtsView() } label: {
                    KActionTile(icon: "tray.full", title: "Alle Gedanken verwalten", subtitle: "Archivieren, sortieren und verknüpfen", world: world)
                }.buttonStyle(.plain)
                NavigationLink { KExperienceHub() } label: {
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
                ZStack(alignment: .bottomLeading) {
                    Image(world.artName).resizable().scaledToFill().frame(height: 174).clipped()
                        .overlay(LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("DEIN DESIGN").font(.system(size: 10, weight: .bold)).tracking(2)
                        Text(world.theme.title).font(.system(size: 29, weight: .bold, design: .rounded))
                        Text("Sieben Welten. Ein KOMPASS.").font(.caption)
                    }
                    .foregroundStyle(.white).padding(20)
                }
                .clipShape(RoundedRectangle(cornerRadius: 24))
                NavigationLink { KOMPASSThemeGallery() } label: {
                    KActionTile(icon: "paintpalette.fill", title: "Theme-Studio", subtitle: "Design und Home-Bildschirm-Icon ändern", world: world)
                }.buttonStyle(.plain)
                NavigationLink { KVisualSettingsView() } label: {
                    KActionTile(icon: "party.popper.fill", title: "Effekte & Belohnungen", subtitle: "Konfetti, Haptik und lebendige Welten", world: world)
                }.buttonStyle(.plain)
                KSectionHeading("Deine Unterstützung")
                hubLink("KI-Begleiter", "Gedanken sortieren", "sparkles", destination: LocalCompanionView())
                hubLink("Arzttermin-Modus", "Notizen vorbereiten & besprechen", "stethoscope", destination: AppointmentModeView())
                hubLink("Gedankenfänger", "Eingang, Verknüpfungen, Archiv", "brain.head.profile", destination: ThoughtsView())
                hubLink("Wohlbefinden", "Stimmung & dein Journal", "heart", destination: WellbeingView())
                hubLink("Medikation", "Einnahme & Erinnerungen", "pills", destination: MedicationView())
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
        NavigationLink { destination } label: {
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
