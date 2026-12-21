import SwiftUI

// 2.0: "Plan" – Heute, Woche, Alle und der Kalender. Bearbeiten nutzt die bewaehrten
// Formulare (Aufgabe, Schritte, Erinnerungen, Termin) unveraendert weiter.

enum NPlanSegment: String, CaseIterable, Identifiable {
    case heute = "Heute", woche = "Woche", alle = "Alle", kalender = "Kalender"
    var id: String { rawValue }
}

private struct NTaskSheet: Identifiable {
    enum Kind { case edit, steps, reminders, estimate }
    let kind: Kind
    let task: TaskItem
    var id: String { "\(kind)" + task.id.uuidString }
}

struct NPlanScreen: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var calendar = CalendarStore.shared
    @ObservedObject private var appleCalendar = NAppleCalendar.shared
    @ObservedObject private var workStore = TWStore.shared
    @Environment(\.nPalette) private var p
    @Binding var segment: NPlanSegment
    let open: (NSession) -> Void
    let showMe: () -> Void
    let openTask: (UUID) -> Void
    @State private var sheet: NTaskSheet?
    @State private var addTask = false
    @State private var addAppointment = false
    @State private var appointment: KAppointment?
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
    @State private var importApple = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                NHeader(title: "Plan", subtitle: "Was ansteht", onMe: showMe)
                segments
                // 4.4: Kalender ist jetzt eine Monatsübersicht im neuen Stil statt der alten Terminliste
                if segment != .kalender { weekStrip }
                NLaterBoxRow()
                content
                HStack(spacing: 10) {
                    Button { addTask = true } label: { Label("Aufgabe", systemImage: "plus") }
                        .buttonStyle(NQuietButtonStyle())
                    Button { addAppointment = true } label: { Label("Termin", systemImage: "calendar.badge.plus") }
                        .buttonStyle(NQuietButtonStyle())
                }
                if segment == .kalender && !appleCalendar.ready {
                    Button { importApple = true } label: { Label("Aus Apple-Kalender auswählen", systemImage: "calendar.badge.plus") }
                        .buttonStyle(NQuietButtonStyle())
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $importApple) { AppleCalendarImportView() }
        .sheet(item: $sheet) { item in
            switch item.kind {
            case .edit: EditTaskSheet(taskID: item.task.id)
            case .steps: NavigationStack { TaskCoachView(taskID: item.task.id) }
            case .reminders: TaskReminderSheet(taskID: item.task.id)
            case .estimate: NEstimateSheet(task: item.task)
            }
        }
        .sheet(isPresented: $addTask) { AddTaskSheet().nSkin() }
        .sheet(isPresented: $addAppointment) { NNewAppointmentSheet { addAppointment = false }.nSkin() }
        .sheet(item: $appointment) { item in NAppointmentSheet(item: item) { appointment = nil } }
    }

    private var segments: some View {
        HStack(spacing: 4) {
            ForEach(NPlanSegment.allCases) { item in
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { segment = item }
                    if item == .heute || item == .kalender {
                        day = Calendar.current.startOfDay(for: Date())
                        month = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
                    }
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                        .foregroundStyle(segment == item ? p.selectedInk : p.chipInk)
                        .background(segment == item ? p.selected : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(segment == item ? .isSelected : [])
            }
        }
        .padding(4)
        .background(p.chip, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Woche

    private var weekDays: [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = (cal.component(.weekday, from: today) + 5) % 7 // Montag = 0
        let monday = cal.date(byAdding: .day, value: -weekday, to: today) ?? today
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }

    private func hasSomething(_ date: Date) -> Bool {
        let cal = Calendar.current
        return state.tasks.contains { !$0.done && ($0.nextDueDate.map { cal.isDate($0, inSameDayAs: date) } ?? false) }
            || NCalendarMerge.entries.contains { cal.isDate($0.displayedStart, inSameDayAs: date) }
            || !workShifts(date).isEmpty
    }

    /// 4.3.1: Arbeitszeiten (Clocki-Schichten, Nebenjob) für den Tag, aus dem Tagwerk-Teil.
    private func workShifts(_ date: Date) -> [TWDayAnchor] {
        workStore.anchors(on: date).filter { $0.source == .work && !$0.hidden }
    }

    private var weekStrip: some View {
        HStack(spacing: 2) {
            ForEach(weekDays, id: \.self) { date in
                let selected = Calendar.current.isDate(date, inSameDayAs: day)
                Button {
                    day = date
                    if segment == .alle || segment == .heute { segment = .woche }
                    NHaptic.tap()
                } label: {
                    VStack(spacing: 4) {
                        Text(date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "de_DE"))))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(selected ? p.selectedInk.opacity(0.75) : p.sub)
                        Text("\(Calendar.current.component(.day, from: date))")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(selected ? p.selectedInk : p.ink)
                        Circle().fill(hasSomething(date) ? p.accent2 : .clear).frame(width: 5, height: 5)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(selected ? p.selected : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Monat (4.4)

    private var monthDays: [Date?] {
        let cal = Calendar.current
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let lead = (cal.component(.weekday, from: month) + 5) % 7 // Montag = 0
        var out: [Date?] = Array(repeating: nil, count: lead)
        for d in range { out.append(cal.date(byAdding: .day, value: d - 1, to: month)) }
        while out.count % 7 != 0 { out.append(nil) }
        return out
    }

    private func shiftMonth(_ by: Int) {
        let cal = Calendar.current
        guard let m = cal.date(byAdding: .month, value: by, to: month) else { return }
        withAnimation(.easeOut(duration: 0.18)) {
            month = m
            day = cal.isDate(m, equalTo: Date(), toGranularity: .month) ? cal.startOfDay(for: Date()) : m
        }
        NHaptic.tap()
    }

    private var monthGrid: some View {
        let de = Locale(identifier: "de_DE")
        let cols = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
        return VStack(spacing: 10) {
            HStack {
                Button { shiftMonth(-1) } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }
                    .accessibilityLabel("Monat davor")
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year().locale(de)))
                    .font(.system(size: 16, weight: .bold)).foregroundStyle(p.ink)
                Spacer()
                Button { shiftMonth(1) } label: { Image(systemName: "chevron.right").frame(width: 36, height: 36) }
                    .accessibilityLabel("Nächster Monat")
            }
            .buttonStyle(.plain).foregroundStyle(p.sub)
            LazyVGrid(columns: cols, spacing: 2) {
                ForEach(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"], id: \.self) { w in
                    Text(w).font(.system(size: 11, weight: .semibold)).foregroundStyle(p.sub)
                }
                ForEach(Array(monthDays.enumerated()), id: \.offset) { _, date in
                    if let date {
                        let cal = Calendar.current
                        let selected = cal.isDate(date, inSameDayAs: day)
                        let today = cal.isDateInToday(date)
                        Button { day = date; NHaptic.tap() } label: {
                            VStack(spacing: 3) {
                                Text("\(cal.component(.day, from: date))")
                                    .font(.system(size: 15, weight: today || selected ? .bold : .regular))
                                    .foregroundStyle(selected ? p.selectedInk : (today ? p.accent2 : p.ink))
                                Circle().fill(hasSomething(date) ? (selected ? p.selectedInk : p.accent2) : .clear).frame(width: 5, height: 5)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 7)
                            .background(selected ? p.selected : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(de)))
                    } else {
                        Color.clear.frame(height: 1)
                    }
                }
            }
        }
        .nCard(padding: 12)
    }

    // MARK: Listen

    @ViewBuilder private var content: some View {
        switch segment {
        case .heute: dayList(Calendar.current.startOfDay(for: Date()))
        case .woche: dayList(day)
        case .alle: allList
        case .kalender: VStack(spacing: 14) { monthGrid; dayList(day) }
        }
    }

    private func dayList(_ date: Date) -> some View {
        let cal = Calendar.current
        let isToday = cal.isDateInToday(date)
        let tasks: [TaskItem] = isToday ? NToday.available(state.tasks)
            : state.tasks.filter { !$0.done && ($0.nextDueDate.map { cal.isDate($0, inSameDayAs: date) } ?? false) }
        let doneToday = isToday ? state.tasks.filter { $0.lastCompletedDate.map { cal.isDateInToday($0) } ?? false } : []
        let dates = NCalendarMerge.entries.filter { cal.isDate($0.displayedStart, inSameDayAs: date) }.sorted { $0.displayedStart < $1.displayedStart }
        let shifts = workShifts(date)
        return VStack(spacing: 12) {
            NSectionLabel(text: isToday ? "Heute" : NFormat.relativeDay(date))
            if tasks.isEmpty && dates.isEmpty && doneToday.isEmpty && shifts.isEmpty {
                Text(isToday ? "Für heute steht nichts an." : "An diesem Tag steht nichts an.")
                    .font(.system(size: 15)).foregroundStyle(p.sub).nCard()
            }
            if !dates.isEmpty {
                VStack(spacing: 0) { ForEach(dates) { appointmentRow($0) } }.nCard(padding: 14)
            }
            if !shifts.isEmpty {
                VStack(spacing: 0) { ForEach(shifts) { shiftRow($0) } }.nCard(padding: 14)
            }
            if !tasks.isEmpty || !doneToday.isEmpty {
                VStack(spacing: 0) {
                    ForEach(tasks) { taskRow($0) }
                    ForEach(doneToday) { taskRow($0, completed: true) }
                }
                .nCard(padding: 14)
            }
        }
    }

    private var allList: some View {
        let open = state.tasks.filter { !$0.done && $0.repeatEveryDays == nil }
        let routines = state.tasks.filter { $0.repeatEveryDays != nil }
        let done = state.tasks.filter { $0.done }.sorted { ($0.lastCompletedDate ?? .distantPast) > ($1.lastCompletedDate ?? .distantPast) }
        return VStack(spacing: 12) {
            if !open.isEmpty {
                NSectionLabel(text: "Aufgaben, \(open.count)")
                VStack(spacing: 0) { ForEach(open) { taskRow($0) } }.nCard(padding: 14)
            }
            if !routines.isEmpty {
                NSectionLabel(text: "Routinen, \(routines.count)")
                VStack(spacing: 0) { ForEach(routines) { taskRow($0) } }.nCard(padding: 14)
            }
            if !done.isEmpty {
                NSectionLabel(text: "Erledigt")
                VStack(spacing: 0) { ForEach(done.prefix(15)) { taskRow($0, completed: true) } }.nCard(padding: 14)
            }
        }
    }

    private func shiftRow(_ a: TWDayAnchor) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "briefcase").foregroundStyle(p.heroTop).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(a.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(p.ink)
                Text(TWTime.hm(a.minute) + (a.duration > 0 ? " bis " + TWTime.hm(a.end) : "") + " · Arbeit")
                    .font(.system(size: 12)).foregroundStyle(p.sub)
            }
            Spacer()
        }
        .padding(.vertical, 9)
    }

    private func appointmentRow(_ item: KAppointment) -> some View {
        Button { appointment = item } label: {
            HStack(spacing: 12) {
                Image(systemName: item.isAnnualBirthday ? "gift" : "calendar").foregroundStyle(p.heroTop).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(p.ink)
                    Text(item.isAnnualBirthday ? "Geburtstag" : (NCalendarMerge.isAllDay(item) ? "Ganztägig" : NFormat.time(item.displayedStart)))
                        .font(.system(size: 12)).foregroundStyle(p.sub)
                }
                Spacer()
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func taskRow(_ task: TaskItem, completed: Bool = false) -> some View {
        let isDone = completed || task.done
        let routine = task.repeatText
        let detail: String = {
            var parts: [String] = []
            if let routine { parts.append(routine) }
            if !task.steps.isEmpty { parts.append("\(task.steps.filter(\.done).count) von \(task.steps.count) Schritten") }
            if task.routinePaused { parts.append("pausiert") }
            if let next = task.nextDueDate, next > Date(), !isDone { parts.append("ab " + NFormat.relativeDay(next)) }
            if let guess = NStats.estimate(task.id) { parts.append("≈ \(guess) Min.") }
            return parts.isEmpty ? "Aufgabe" : parts.joined(separator: " · ")
        }()
        return HStack(spacing: 12) {
            Button {
                guard !isDone || task.repeatEveryDays == nil else { return }
                state.completeTask(id: task.id)
                NHaptic.success()
                NSound.shared.play(.tick)
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(p.accent2, lineWidth: 2)
                        .background(isDone ? p.accent2 : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    if isDone { Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(p.accentInk) }
                }
                .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? "\(task.title), erledigt" : "\(task.title) abhaken")
            .disabled(isDone && task.repeatEveryDays != nil)
            Button { openTask(task.id) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title).font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isDone ? p.faint : p.ink).strikethrough(isDone && task.repeatEveryDays == nil)
                        .lineLimit(2)
                    Text(detail).font(.system(size: 12)).foregroundStyle(p.sub).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                if task.isAvailable {
                    if NGamify.on { Button { NStats.markStarted(task.id); open(.scene(task.id)) } label: { Label("In 8 Bit erledigen", systemImage: "gamecontroller") } }
                    Button { NStats.markStarted(task.id); open(.focus(task.id)) } label: { Label("Im Fokus", systemImage: "scope") }
                }
                Button { openTask(task.id) } label: { Label("Aufgabe und Schritte", systemImage: "list.number") }
                Button { sheet = NTaskSheet(kind: .reminders, task: task) } label: { Label("Erinnerungen", systemImage: "bell") }
                Button { sheet = NTaskSheet(kind: .estimate, task: task) } label: { Label("Dauer schätzen", systemImage: "hourglass") }
                Button { sheet = NTaskSheet(kind: .edit, task: task) } label: { Label("Bearbeiten", systemImage: "pencil") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold)).foregroundStyle(p.sub)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Mehr zu \(task.title)")
        }
        .padding(.vertical, 6)
    }
}
