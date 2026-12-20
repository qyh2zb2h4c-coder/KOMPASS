import SwiftUI

// 2.1: Ein Ort fuer jede Aufgabe. Titel, Wiederholung, Erinnerung, Dauer und alle
// Schritte direkt bearbeiten: hinzufuegen, verschieben, Einwirkzeit, "wartet auf",
// "darf ausfallen" und "Sticker-Scan". Geschrieben wird in dieselben Felder wie bisher.

enum NStepFlags {
    private static let optionalKey = "kompass.n.optionalSteps.v1"
    private static let scanKey = "kompass.n.scanSteps.v1"
    private static func set(_ key: String) -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    private static func store(_ value: Set<String>, _ key: String) { UserDefaults.standard.set(Array(value), forKey: key) }

    static func optional(_ id: UUID) -> Bool { set(optionalKey).contains(id.uuidString) }
    static func scan(_ id: UUID) -> Bool { set(scanKey).contains(id.uuidString) }
    static func setOptional(_ id: UUID, _ on: Bool) {
        var value = set(optionalKey); if on { value.insert(id.uuidString) } else { value.remove(id.uuidString) }; store(value, optionalKey)
    }
    static func setScan(_ id: UUID, _ on: Bool) {
        var value = set(scanKey); if on { value.insert(id.uuidString) } else { value.remove(id.uuidString) }; store(value, scanKey)
    }
}

struct NTaskPage: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    let taskID: UUID
    let open: (NSession) -> Void
    @State private var dayPartRevision = 0
    @State private var ideas = false
    @State private var expanded: UUID?
    @State private var newStep = ""
    @State private var reminders = false
    @State private var advanced = false
    @State private var estimate = false
    @State private var confirmDelete = false
    @State private var flagsRevision = 0
    @State private var weekdays = false
    @State private var trip = false
    @FocusState private var addFocused: Bool

    private var index: Int? { state.tasks.firstIndex { $0.id == taskID } }

    private func tripText(_ t: TaskItem) -> String {
        let stops = t.tripStops ?? []
        if stops.isEmpty { return "Unterwegs?" }
        let names = stops.map(\.displayName).joined(separator: ", ")
        if let m = t.plannedMinute { return "\(TWTime.hm(m)) \(names)" }
        return names
    }
    private var task: TaskItem? { index.map { state.tasks[$0] } }

    var body: some View {
        NavigationStack {
            Group {
                if let task, let ti = index {
                    content(task, ti)
                } else {
                    Text("Diese Aufgabe gibt es nicht mehr.").foregroundStyle(p.sub)
                }
            }
            .scrollContentBackground(.hidden)
            .background(NBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(p.bg.opacity(0.94), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .fontDesign(.default)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button { advanced = true } label: { Label("Weitere Einstellungen", systemImage: "slider.horizontal.3") }
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Aufgabe löschen", systemImage: "trash") }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityLabel("Mehr")
                }
            }
            .sheet(isPresented: $reminders) { TaskReminderSheet(taskID: taskID).nSkin() }
            .sheet(isPresented: $advanced) { EditTaskSheet(taskID: taskID).nSkin() }
            .sheet(isPresented: $weekdays) { TWWeekdayRoutineSheet(taskID: taskID).nSkin() }
            .sheet(isPresented: $trip) { NTWTripSheet(taskID: taskID).nSkin() }
            .sheet(isPresented: $estimate) { if let task { NEstimateSheet(task: task).nSkin() } }
            .sheet(isPresented: $ideas) {
                if let task {
                    NStepIdeasSheet(title: task.title) { texts in
                        guard let i = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
                        state.tasks[i].steps.append(contentsOf: texts.map { CoachStep(text: $0) })
                        NSound.shared.play(.save)
                    }
                    .nSkin()
                }
            }
            .confirmationDialog("Aufgabe löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    state.tasks.removeAll { $0.id == taskID }
                    dismiss()
                }
                Button("Abbrechen", role: .cancel) {}
            } message: { Text("Die Aufgabe und alle Schritte werden entfernt.") }
        }
    }

    private func content(_ task: TaskItem, _ ti: Int) -> some View {
        List {
            Section {
                TextField("Titel", text: Binding(get: { state.tasks[safe: ti]?.title ?? "" },
                                                 set: { if state.tasks.indices.contains(ti) { state.tasks[ti].title = $0 } }),
                          axis: .vertical)
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(p.ink)
                    .listRowBackground(Color.clear)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Menu {
                            Button("Einmalig") { setRepeat(ti, nil) }
                            ForEach([1, 2, 3, 7, 14, 30], id: \.self) { days in
                                Button(days == 1 ? "Täglich" : "Alle \(days) Tage") { setRepeat(ti, days) }
                            }
                            Button { weekdays = true } label: { Label("An Wochentagen …", systemImage: "calendar") }
                        } label: { chip(repeatText(task), "repeat") }
                        Button { reminders = true } label: { chip(reminderText(task), "bell") }
                        Button { estimate = true } label: { chip(durationText(task), "hourglass") }
                        // 4.3: Unterwegs (Besorgung, Ausflug) und „wenn das Kind wach ist“
                        if !NVariante.freunde {
                            Button { trip = true } label: { chip(tripText(task), task.withKid == true ? "figure.and.child.holdinghands" : "car") }
                            if TWKidStore.shared.napperOn {
                                Button {
                                    state.tasks[ti].afterNap = task.afterNap == true ? nil : true
                                    if state.tasks[ti].afterNap == true { state.tasks[ti].plannedMinute = nil }
                                    NHaptic.tap()
                                } label: { chip(task.afterNap == true ? "Wenn \(TWKidStore.shared.kidLabel) wach ist" : "Nach dem Schlaf?", "moon.zzz") }
                            }
                        }
                        Menu {
                            Button("Egal wann") { NDayPart.set(taskID, nil); dayPartRevision += 1 }
                            ForEach(NDayPart.allCases) { part in
                                Button(part.label) { NDayPart.set(taskID, part); dayPartRevision += 1; NHaptic.tap() }
                            }
                        } label: { let _ = dayPartRevision; chip(NDayPart.of(taskID)?.label ?? "Egal wann", "sun.horizon") }
                    }
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
            }
            Section {
                ForEach(task.steps) { step in
                    stepRow(step, ti: ti, all: task.steps)
                }
                .onMove { from, to in state.tasks[ti].steps.move(fromOffsets: from, toOffset: to); NHaptic.tap() }
                .onDelete { offsets in deleteSteps(offsets, ti: ti) }
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill").foregroundStyle(p.accent2).font(.title3)
                    TextField("Schritt hinzufügen", text: $newStep)
                        .focused($addFocused)
                        .submitLabel(.next)
                        .onSubmit { addStep(ti) }
                }
                .listRowBackground(p.card)
                // 2.4: Schritte vorschlagen lassen
                Button { ideas = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles").foregroundStyle(p.warm).font(.title3)
                        Text(task.steps.isEmpty ? "Schritte vorschlagen lassen" : "Weitere Schritte vorschlagen")
                            .font(.system(size: 16, weight: .semibold)).foregroundStyle(p.ink)
                    }
                }
                .buttonStyle(.plain)
                .listRowBackground(p.card)
            } header: {
                Text(task.steps.isEmpty ? "Noch keine Schritte" : "\(task.steps.filter(\.done).count) von \(task.steps.count) Schritten")
            } footer: {
                Text("Halten und ziehen zum Verschieben. Antippen öffnet Einwirkzeit, Abhängigkeit und mehr.")
            }
            Section {
                HStack(spacing: 10) {
                    if NGamify.on {
                        Button("Loslegen in 8 Bit") { NStats.markStarted(taskID); dismiss(); open(.scene(taskID)) }
                            .buttonStyle(NPrimaryButtonStyle(height: 54))
                    }
                    Button("Fokus") { NStats.markStarted(taskID); dismiss(); open(.focus(taskID)) }
                        .buttonStyle(NQuietButtonStyle(height: 54)).frame(width: 100)
                }
                .disabled(!task.isAvailable)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                if !task.isAvailable, let next = task.nextDueDate {
                    Text("Wieder dran ab " + NFormat.relativeDay(next) + ".")
                }
            }
        }
        .environment(\.defaultMinListRowHeight, 44)
    }

    // MARK: Schritte

    private func stepRow(_ step: CoachStep, ti: Int, all: [CoachStep]) -> some View {
        let _ = flagsRevision
        let open = expanded == step.id
        let position = (all.firstIndex { $0.id == step.id } ?? 0) + 1
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    guard let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) else { return }
                    state.tasks[ti].steps[si].done.toggle()
                    if !state.tasks[ti].steps[si].done { KTimerStore.stop(id: "step." + step.id.uuidString); state.tasks[ti].steps[si].waitStartedAt = nil }
                    NHaptic.tap()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(p.accent2, lineWidth: 2)
                            .background(step.done ? p.accent2 : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        if step.done { Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(p.accentInk) }
                    }
                    .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(step.done ? "Schritt \(position) erledigt" : "Schritt \(position) abhaken")
                VStack(alignment: .leading, spacing: 5) {
                    TextField("Schritt", text: Binding(
                        get: { state.tasks[safe: ti]?.steps.first(where: { $0.id == step.id })?.text ?? "" },
                        set: { value in
                            if let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) { state.tasks[ti].steps[si].text = value }
                        }), axis: .vertical)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(step.done ? p.faint : p.ink)
                    let tags = tags(step, all: all)
                    if !tags.isEmpty {
                        HStack(spacing: 5) {
                            ForEach(tags, id: \.0) { text, color in
                                Text(text).font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 7).padding(.vertical, 3)
                                    .foregroundStyle(color).background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 7))
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
                Button { withAnimation(.easeOut(duration: 0.2)) { expanded = open ? nil : step.id } } label: {
                    Image(systemName: open ? "chevron.up" : "slider.horizontal.3")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(p.sub).frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(open ? "Optionen schließen" : "Optionen für Schritt \(position)")
            }
            if open { editor(step, ti: ti, all: all) }
        }
        .padding(.vertical, 4)
        .listRowBackground(open ? p.heroTop.opacity(0.14) : p.card)
    }

    private func tags(_ step: CoachStep, all: [CoachStep]) -> [(String, Color)] {
        var result: [(String, Color)] = []
        if let minutes = step.waitMinutes, minutes > 0 { result.append(("\(minutes) Min. einwirken", p.warm)) }
        if let source = step.waitsForStepID, let index = all.firstIndex(where: { $0.id == source }) {
            result.append(("wartet auf \(index + 1)", p.heroTop))
        }
        if NStepFlags.optional(step.id) { result.append(("darf ausfallen", p.good)) }
        if NStepFlags.scan(step.id) { result.append(("Sticker-Scan", p.accent2)) }
        return result
    }

    private func editor(_ step: CoachStep, ti: Int, all: [CoachStep]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Einwirkzeit").font(.system(size: 12, weight: .semibold)).foregroundStyle(p.sub)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach([0, 2, 5, 10, 15, 20, 30], id: \.self) { minutes in
                        let selected = (step.waitMinutes ?? 0) == minutes
                        Button {
                            update(step.id, ti) { $0.waitMinutes = minutes == 0 ? nil : minutes }
                        } label: { NChip(text: minutes == 0 ? "Keine" : "\(minutes) Min.", selected: selected) }
                        .buttonStyle(.plain)
                    }
                }
            }
            let earlier = all.filter { $0.id != step.id }
            Menu {
                Button("Wartet auf nichts") { update(step.id, ti) { $0.waitsForStepID = nil; $0.manuallyReleased = false } }
                ForEach(earlier) { other in
                    let number = (all.firstIndex { $0.id == other.id } ?? 0) + 1
                    Button("Schritt \(number): \(other.text)") { update(step.id, ti) { $0.waitsForStepID = other.id; $0.manuallyReleased = false } }
                }
            } label: {
                HStack {
                    Text("Wartet auf").foregroundStyle(p.ink)
                    Spacer()
                    Text(step.waitsForStepID.flatMap { id in all.firstIndex { $0.id == id }.map { "Schritt \($0 + 1)" } } ?? "nichts")
                        .foregroundStyle(p.warm).fontWeight(.bold)
                    Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(p.sub)
                }
                .font(.system(size: 15))
            }
            Toggle("Darf ausfallen („Heute nicht nötig“)", isOn: Binding(
                get: { NStepFlags.optional(step.id) }, set: { NStepFlags.setOptional(step.id, $0); flagsRevision += 1 }))
                .font(.system(size: 15))
            Toggle("Wartet auf Sticker-Scan", isOn: Binding(
                get: { NStepFlags.scan(step.id) }, set: { NStepFlags.setScan(step.id, $0); flagsRevision += 1 }))
                .font(.system(size: 15))
        }
        .tint(p.accent2)
        .padding(.leading, 38)
    }

    private func update(_ stepID: UUID, _ ti: Int, _ change: (inout CoachStep) -> Void) {
        guard state.tasks.indices.contains(ti), let si = state.tasks[ti].steps.firstIndex(where: { $0.id == stepID }) else { return }
        var task = state.tasks[ti]
        change(&task.steps[si])
        state.tasks[ti] = task
        NHaptic.tap()
    }

    private func addStep(_ ti: Int) {
        let text = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, state.tasks.indices.contains(ti) else { return }
        state.tasks[ti].steps.append(CoachStep(text: text))
        newStep = ""
        addFocused = true
        NSound.shared.play(.tick)
    }

    private func deleteSteps(_ offsets: IndexSet, ti: Int) {
        let removed = offsets.map { state.tasks[ti].steps[$0].id }
        for id in removed { KTimerStore.stop(id: "step." + id.uuidString) }
        var task = state.tasks[ti]
        task.steps.remove(atOffsets: offsets)
        for i in task.steps.indices where task.steps[i].waitsForStepID.map(removed.contains) ?? false {
            task.steps[i].waitsForStepID = nil
        }
        state.tasks[ti] = task
    }

    private func repeatText(_ task: TaskItem) -> String { task.repeatText ?? "Einmalig" }

    private func setRepeat(_ ti: Int, _ days: Int?) {
        guard state.tasks.indices.contains(ti) else { return }
        state.tasks[ti].routineWeekdays = nil
        state.tasks[ti].repeatEveryDays = days
        NHaptic.tap()
    }

    private func chip(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 11).padding(.vertical, 8)
            .foregroundStyle(p.ink)
            .background(p.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(p.cardBorder))
    }

    private func reminderText(_ task: TaskItem) -> String {
        if let hour = task.routineReminderHour {
            return String(format: "%02d:%02d", hour, task.routineReminderMinute ?? 0)
        }
        if let date = task.reminderAt { return NFormat.relativeDay(date) + " " + NFormat.time(date) }
        return "Erinnerung"
    }

    private func durationText(_ task: TaskItem) -> String {
        let guess = NStats.estimate(task.id), last = NStats.lastDuration(task.id)
        switch (guess, last) {
        case let (g?, l?): return "≈ \(g) Min., zuletzt \(l)"
        case let (g?, nil): return "≈ \(g) Min."
        case let (nil, l?): return "zuletzt \(l) Min."
        default: return "Dauer schätzen"
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
