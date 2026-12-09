import SwiftUI

// 3.4 Anchor: Hilfen fuer typische Haenger.
// 1. Liegengebliebenes: Wird eine Aufgabe an drei verschiedenen Tagen weggeschoben, fragt
//    Anchor ruhig: kleiner machen, Hilfe holen, naechste Woche, streichen oder lassen.
// 2. Tages-Check: Passen die Aufgaben nicht zwischen die Termine, schlaegt Anchor vor,
//    was auf morgen kann.
// Gespeichert wird nur in kleinen Zusatzwerten unter "kompass.n.*".

// MARK: - Liegengebliebenes

enum NStuck {
    static let key = "kompass.n.stuck.v1"     // Aufgaben-ID -> "Anzahl|Tag"
    static let threshold = 3

    private static var map: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// Wie oft die Aufgabe an verschiedenen Tagen weggeschoben wurde.
    static func count(_ id: UUID) -> Int {
        guard let raw = map[id.uuidString], let n = Int(raw.split(separator: "|").first ?? "") else { return 0 }
        return n
    }

    /// Zaehlt hoechstens einmal pro Tag hoch. Gibt den neuen Stand zurueck.
    @discardableResult static func bump(_ id: UUID, now: Date = Date()) -> Int {
        let today = NTaskActions.dayKey(now)
        var m = map
        let parts = (m[id.uuidString] ?? "").split(separator: "|").map(String.init)
        let old = Int(parts.first ?? "") ?? 0
        if parts.count == 2, parts[1] == today { return old }
        m[id.uuidString] = "\(old + 1)|\(today)"
        map = m
        return old + 1
    }

    static func reset(_ id: UUID) {
        var m = map
        m.removeValue(forKey: id.uuidString)
        map = m
    }
}

struct NStuckSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    let taskID: UUID
    var openTask: (UUID) -> Void = { _ in }

    @State private var tiny = ""
    @State private var confirmDelete = false
    @FocusState private var typing: Bool

    private var task: TaskItem? { state.tasks.first { $0.id == taskID } }
    private var routine: Bool { (task?.repeatEveryDays ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        NAnchorLogo(size: 40, ink: p.ink)
                        Text("„\(task?.title ?? "Diese Aufgabe")“ schiebst du schon eine Weile vor dir her.")
                            .font(.system(size: 26, weight: .bold)).tracking(-0.5).foregroundStyle(p.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Das ist normal und kein Versagen. Oft ist die Aufgabe nur zu groß oder unklar. Such dir aus, was jetzt hilft.")
                            .font(.system(size: 15)).foregroundStyle(p.sub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, 6)

                    option("Kleiner machen", "Ein winziger erster Schritt, der höchstens zwei Minuten dauert.", "scissors") {
                        TextField("z. B. „Handschuhe hinlegen“", text: $tiny)
                            .focused($typing)
                            .submitLabel(.done)
                            .onSubmit(addTiny)
                            .padding(.horizontal, 14).frame(height: 46)
                            .background(p.bg, in: Capsule())
                        Button(action: addTiny) { Text("Als ersten Schritt einfügen") }
                            .buttonStyle(NPrimaryButtonStyle(height: 46))
                            .disabled(tiny.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    option("Hilfe holen", "Frag jemanden, ob ihr es zusammen macht oder ob er es übernimmt.", "person.2") {
                        ShareLink(item: "Hey, kannst du mir bei „\(task?.title ?? "etwas")“ helfen? Zusammen geht es leichter.") {
                            Text("Nachricht schicken")
                        }
                        .buttonStyle(NQuietButtonStyle(height: 46))
                        .simultaneousGesture(TapGesture().onEnded { NStuck.reset(taskID) })
                    }

                    option("Auf nächste Woche", "Bewusst verschoben ist etwas anderes als jeden Tag weggeschoben.", "calendar.badge.clock") {
                        Button("In einer Woche wieder zeigen", action: nextWeek)
                            .buttonStyle(NQuietButtonStyle(height: 46))
                    }

                    option(routine ? "Pausieren" : "Streichen",
                           routine ? "Die Routine ruht, bis du sie wieder einschaltest." : "Manches muss gar nicht sein. Streichen ist auch erledigt.",
                           routine ? "pause.circle" : "trash") {
                        Button(routine ? "Routine pausieren" : "Aufgabe streichen") { confirmDelete = true }
                            .buttonStyle(NQuietButtonStyle(height: 46))
                    }

                    Button {
                        NStuck.reset(taskID); dismiss()
                    } label: {
                        Text("Bleibt so, ich packe das noch").font(.system(size: 15, weight: .semibold)).foregroundStyle(p.sub)
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                }
                .padding(20)
            }
            .background(p.bg.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .confirmationDialog(routine ? "Routine pausieren?" : "Aufgabe streichen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(routine ? "Pausieren" : "Streichen", role: routine ? nil : .destructive, action: drop)
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text(routine ? "Du kannst sie in der Aufgabe jederzeit wieder einschalten." : "Die Aufgabe wird entfernt. Das lässt sich nicht rückgängig machen.")
            }
        }
        .presentationDetents([.large])
    }

    @ViewBuilder private func option<Content: View>(_ title: String, _ text: String, _ symbol: String,
                                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(p.accent2)
                    .frame(width: 36, height: 36)
                    .background(p.bg, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(p.ink)
                    Text(text).font(.system(size: 13)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
                }
            }
            content()
        }
        .nCard(radius: 24, padding: 16)
    }

    private func addTiny() {
        let text = tiny.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let i = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        let at = state.tasks[i].steps.firstIndex(where: { !$0.done }) ?? state.tasks[i].steps.count
        state.tasks[i].steps.insert(CoachStep(text: text), at: at)
        NStuck.reset(taskID)
        NHaptic.success()
        typing = false
        dismiss()
    }

    private func nextWeek() {
        guard let i = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        let today = Calendar.current.startOfDay(for: Date())
        guard let date = Calendar.current.date(byAdding: .day, value: 7, to: today) else { return }
        if routine {
            if !state.postponeRoutine(id: taskID, to: date) { state.tasks[i].nextDueDate = date }
        } else {
            state.tasks[i].nextDueDate = date
        }
        if NTaskActions.pickedID() == taskID { NTaskActions.clearPick() }
        NStuck.reset(taskID)
        NHaptic.tap()
        dismiss()
    }

    private func drop() {
        guard let i = state.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        if routine {
            state.tasks[i].routinePaused = true
        } else {
            state.tasks[i].steps.forEach { KTimerStore.stop(id: "step." + $0.id.uuidString) }
            state.tasks.removeAll { $0.id == taskID }
        }
        if NTaskActions.pickedID() == taskID { NTaskActions.clearPick() }
        NStuck.reset(taskID)
        NHaptic.tap()
        dismiss()
    }
}

// MARK: - Tages-Check

enum NDayCheck {
    static let dismissKey = "kompass.n.dayCheckDismissed.v1"   // Tag, an dem "Passt schon" gewaehlt wurde

    struct Result {
        let need: Int          // Minuten, die die offenen Aufgaben brauchen
        let usable: Int        // realistisch nutzbare Minuten bis zum Abend
        let suggest: [TaskItem]
        var overloaded: Bool { need > usable && !suggest.isEmpty }
    }

    static func minutes(_ task: TaskItem) -> Int { max(10, NToday.size(task)) }

    @MainActor static func compute(_ tasks: [TaskItem], now: Date = Date()) -> Result {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        // Der Tag endet mit der Ruhezeit unter Ich -> Mitteilungen (Standard 22 Uhr).
        let endHour = max(18, min(23, UserDefaults.standard.object(forKey: NPrefs.quietFrom) as? Int ?? 22))
        let dayStart = max(now, cal.date(bySettingHour: 7, minute: 0, second: 0, of: today) ?? now)
        let dayEnd = cal.date(bySettingHour: endHour, minute: 0, second: 0, of: today) ?? now
        let open = NToday.available(tasks, now: now)
        guard dayEnd > dayStart, open.count >= 2 else { return Result(need: 0, usable: 0, suggest: []) }

        // Belegte Zeit: Apple-Termine mit echter Dauer, eigene Termine mit einer Stunde, dazu die Wegzeit.
        var busy: Double = 0
        let apple = NAppleCalendar.shared
        let live = apple.ready ? apple.events.filter { !$0.allDay && !$0.isBirthday } : []
        for e in live where e.end > dayStart && e.start < dayEnd {
            busy += min(e.end, dayEnd).timeIntervalSince(max(e.start, dayStart))
            busy += Double(NTravel.minutes(e.id)) * 60
        }
        let liveIDs = Set(live.map(\.eventID))
        for a in CalendarStore.shared.entries where !a.isAnnualBirthday {
            if let ident = a.appleEventIdentifier, liveIDs.contains(ident) { continue }
            let s = a.displayedStart, e = s.addingTimeInterval(3600)
            guard e > dayStart, s < dayEnd else { continue }
            busy += min(e, dayEnd).timeIntervalSince(max(s, dayStart)) + Double(NTravel.minutes(a.id)) * 60
        }
        let free = max(0, dayEnd.timeIntervalSince(dayStart) - busy) / 60
        // Mit ADHS dauert fast alles laenger: nur zwei Drittel der freien Zeit fest einplanen.
        let usable = Int(free * 0.66)
        let need = open.reduce(0) { $0 + minutes($1) }
        guard need > usable else { return Result(need: need, usable: usable, suggest: []) }

        // Vorschlag: von hinten weg, aber nichts Angefangenes und nicht die aktuelle Aufgabe.
        let energy = UserDefaults.standard.string(forKey: "kompass.today.energyDay.v1") == AppState.dayString(now)
            ? (UserDefaults.standard.string(forKey: "kompass.today.energy.v1") ?? "") : ""
        let current = NToday.next(tasks, energy: energy, now: now)?.id
        var rest = need
        var pick: [TaskItem] = []
        for task in open.reversed() where rest > usable {
            if task.id == current || task.steps.contains(where: \.done) || NTaskActions.pickedID() == task.id { continue }
            pick.append(task)
            rest -= minutes(task)
        }
        return Result(need: need, usable: usable, suggest: pick)
    }

    static var dismissedToday: Bool {
        UserDefaults.standard.string(forKey: dismissKey) == NTaskActions.dayKey()
    }
    static func dismissToday() { UserDefaults.standard.set(NTaskActions.dayKey(), forKey: dismissKey) }

    /// Endet immer mit "Min." oder "Std.", der Punkt beendet also auch den Satz.
    static func text(_ minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60) Std.\(minutes % 60 > 0 ? " \(minutes % 60) Min." : "")" : "\(minutes) Min."
    }
}

/// Karte auf "Jetzt", nur wenn der Tag zu voll ist und sie heute nicht weggetippt wurde.
struct NDayCheckCard: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var apple = NAppleCalendar.shared
    @Environment(\.nPalette) private var p
    @State private var hidden = NDayCheck.dismissedToday
    @State private var sheet = false
    @State private var clock = Date()

    var body: some View {
        let result = NDayCheck.compute(state.tasks, now: clock)
        Group {
            if !hidden, result.overloaded {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "gauge.with.dots.needle.67percent")
                            .font(.system(size: 17, weight: .semibold)).foregroundStyle(p.accent2)
                            .frame(width: 38, height: 38).background(p.bg, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Heute ist mehr geplant, als reinpasst.")
                                .font(.system(size: 17, weight: .bold)).foregroundStyle(p.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Deine Aufgaben brauchen etwa \(NDayCheck.text(result.need)) Neben deinen Terminen bleiben realistisch \(NDayCheck.text(result.usable))")
                                .font(.system(size: 14)).foregroundStyle(p.sub)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    HStack(spacing: 10) {
                        NPillButton(title: "Vorschlag ansehen", symbol: "arrow.right") { sheet = true }
                        Button("Passt schon") {
                            NDayCheck.dismissToday()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { hidden = true }
                        }
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(p.sub)
                        .padding(.horizontal, 6)
                    }
                }
                .nCard(radius: 26, padding: 18)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }
        }
        .onReceive(Timer.publish(every: 300, on: .main, in: .common).autoconnect()) { clock = $0 }
        .sheet(isPresented: $sheet) {
            NDayCheckSheet(suggest: result.suggest, need: result.need, usable: result.usable) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { hidden = true }
            }
            .environment(\.nPalette, p)
        }
    }
}

struct NDayCheckSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    let suggest: [TaskItem]
    let need: Int
    let usable: Int
    var done: () -> Void
    @State private var chosen: Set<UUID> = []

    var body: some View {
        let saved = suggest.filter { chosen.contains($0.id) }.reduce(0) { $0 + NDayCheck.minutes($1) }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Was darf auf morgen?")
                        .font(.system(size: 28, weight: .bold)).tracking(-0.6).foregroundStyle(p.ink)
                    Text("Weniger planen und alles schaffen fühlt sich besser an als viel planen und hängen bleiben. Vorgeschlagen ist, was am wenigsten drängt.")
                        .font(.system(size: 15)).foregroundStyle(p.sub)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(suggest) { task in
                            Button {
                                if chosen.contains(task.id) { chosen.remove(task.id) } else { chosen.insert(task.id) }
                                NHaptic.tap()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: chosen.contains(task.id) ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 22)).foregroundStyle(chosen.contains(task.id) ? p.accent2 : p.faint)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(task.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(p.ink).lineLimit(2)
                                        Text("ca. \(NDayCheck.text(NDayCheck.minutes(task)))").font(.system(size: 13)).foregroundStyle(p.sub)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if task.id != suggest.last?.id { Divider().overlay(p.line) }
                        }
                    }
                    .nCard(radius: 24, padding: 16)
                    Text(need - saved <= usable
                         ? "Dann passt dein Tag. Aufgaben etwa \(NDayCheck.text(need - saved)), freie Zeit etwa \(NDayCheck.text(usable))"
                         : "Noch zu voll. Aufgaben etwa \(NDayCheck.text(need - saved)), freie Zeit etwa \(NDayCheck.text(usable))")
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(need - saved <= usable ? p.good : p.sub)
                        .contentTransition(.numericText())
                    Button {
                        for task in suggest where chosen.contains(task.id) { NTaskActions.later(state, task.id) }
                        NDayCheck.dismissToday()
                        NHaptic.success()
                        done()
                        dismiss()
                    } label: { Text(chosen.isEmpty ? "Nichts verschieben" : "\(chosen.count) auf morgen schieben") }
                    .buttonStyle(NPrimaryButtonStyle())
                    .padding(.top, 4)
                }
                .padding(20)
            }
            .background(p.bg.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
            .onAppear { chosen = Set(suggest.map(\.id)) }
        }
    }
}
