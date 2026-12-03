import SwiftUI

// 2.0: "Jetzt" zeigt eine Sache: den naechsten Schritt. Darum herum nur, was gerade
// laeuft oder gleich kommt. Oben laeuft das Jump'n'Run: ein Level pro Aufgabe, zuletzt der Endboss.

enum NSession: Identifiable, Equatable {
    case scene(UUID), focus(UUID), twoMinutes(UUID), samples
    var id: String {
        switch self {
        case .scene(let id): return "scene." + id.uuidString
        case .focus(let id): return "focus." + id.uuidString
        case .twoMinutes(let id): return "two." + id.uuidString
        case .samples: return "samples"
        }
    }
}

struct NNowScreen: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var calendar = CalendarStore.shared
    @ObservedObject private var appleCalendar = NAppleCalendar.shared
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    @AppStorage("kompass.today.energy.v1") private var energy = ""
    @AppStorage("kompass.today.energyDay.v1") private var energyDay = ""
    let open: (NSession) -> Void
    let showSearch: () -> Void
    let showMe: () -> Void
    let capture: () -> Void
    let openTask: (UUID) -> Void
    var shotDate: Date? = nil
    var openVault: () -> Void = {}
    var zoom: Namespace.ID? = nil
    @State private var showTimers = false
    @State private var rolling = false
    @State private var pickRevision = 0
    @State private var toast: String?
    @State private var sweep: Date?
    @AppStorage(NStufe.xpKey) private var xp = 0
    @Environment(\.openURL) private var openURL
    @State private var zentraleSoon: NZentraleCache.Item? = NZentraleCache.soon()
    @State private var confirmMed = false
    @State private var estimateTask: TaskItem?
    @State private var appointment: KAppointment?
    @State private var timerRevision = 0
    @State private var boosts: [Date] = []
    @State private var burst: Date?

    private var activeEnergy: String { energyDay == AppState.dayString(Date()) ? energy : "" }
    private var energyLabel: String {
        switch activeEnergy { case "low": return "Sanft"; case "high": return "Schwung"; case "normal": return "Normal"; default: return "wählen" }
    }

    private var laps: (done: Int, total: Int) {
        let done = NToday.lapsDone(state.tasks)
        return (done, done + NToday.available(state.tasks).count)
    }

    /// Lebenspunkte des Endbosses: offene Schritte der letzten Aufgabe des Tages.
    private var bossHealth: (hp: Int, max: Int) {
        guard let task = NToday.next(state.tasks, energy: activeEnergy) else { return (1, 1) }
        let steps = task.steps.count
        return steps == 0 ? (1, 1) : (max(1, task.steps.filter { !$0.done }.count), steps)
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 0).id("top")
                ZStack(alignment: .top) {
                    NGameStage(done: laps.done, total: laps.total, boosts: boosts, bossHP: bossHealth.hp, bossMax: bossHealth.max, fixedDate: shotDate, height: 360)
                    stageHeader
                }
                VStack(spacing: 14) {
                    hero.padding(.top, -40).nEntrance(0)
                    transitionCard.nEntrance(1)
                    infoRow.nEntrance(2)
                    alsoToday.nEntrance(3)
                    forYouCard.nEntrance(4)
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .top)
        .onReceive(NotificationCenter.default.publisher(for: .nScrollTop)) { _ in
            withAnimation(motion.spring) { proxy.scrollTo("top", anchor: .top) }
        }
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast).font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(p.selectedInk).padding(.horizontal, 16).padding(.vertical, 10)
                    .background(p.selected, in: Capsule()).shadow(radius: 8, y: 3)
                    .padding(.top, 54).transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $showTimers) { NHaushaltView().nSkin() }
        .sheet(item: $estimateTask) { task in NEstimateSheet(task: task) }
        .sheet(item: $appointment) { item in NAppointmentSheet(item: item) { appointment = nil } }
        .onReceive(NotificationCenter.default.publisher(for: KTimerStore.didChange)) { _ in timerRevision += 1 }
        .onReceive(NotificationCenter.default.publisher(for: NZentraleCache.changed)) { _ in zentraleSoon = NZentraleCache.soon() }
        .task {
            await NZentraleCache.refreshIfNeeded()
            zentraleSoon = NZentraleCache.soon()
            NTravel.scheduleAll()
        }
        .confirmationDialog("Einnahme bestätigen?", isPresented: $confirmMed, titleVisibility: .visible) {
            Button("Ja, \(state.settings.dailyDoseLabel) eingenommen") {
                if state.markTaken() { NMedication.recordTaken(); NHaptic.success(); NSound.shared.play(.tick) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Nur bestätigen, wenn du es wirklich eingenommen hast.")
        }
    }

    // MARK: Kopf auf der Buehne

    private var stageHeader: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(NFormat.dayLine()).font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(nColor(0xDCE5FF))
                Text(NFormat.greeting(shotDate ?? Date())).font(.system(size: 34, weight: .heavy, design: .rounded)).tracking(-1)
                    .foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                Menu {
                    ForEach([("low", "Sanft"), ("normal", "Normal"), ("high", "Schwung")], id: \.0) { value, label in
                        Button(label) { energy = value; energyDay = AppState.dayString(Date()); NHaptic.tap() }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill").font(.system(size: 11, weight: .bold))
                        Text("Energie: \(energyLabel)")
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                    }
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Color.white.opacity(0.16), in: Capsule())
                }
                .padding(.top, 4)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 10) {
                HStack(spacing: 8) {
                    roundButton("magnifyingglass", "Suchen", showSearch)
                    roundButton("person.crop.circle", "Ich: Einstellungen", showMe)
                }
                Button(action: openVault) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(KJumpTheme.mode(level: laps.done, total: laps.total) == .boss ? "Endboss" : "Level").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(nColor(0xDCE5FF))
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text("\(min(laps.done + (laps.done < laps.total ? 1 : 0), max(laps.total, laps.done)))")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Text("/\(max(laps.total, laps.done))").font(.system(size: 18, weight: .bold, design: .rounded)).opacity(0.7)
                    }
                    .foregroundStyle(.white).monospacedDigit()
                    stufeBadge
                }
                .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stufe \(NStufe.level(xp).stufe). Öffnet deine Stufe und Freischaltungen.")
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 58)
    }

    /// 2.3.1: Stufe mit kleinem Erfahrungsbalken unter dem Tageslevel.
    private var stufeBadge: some View {
        let lv = NStufe.level(xp)
        return VStack(alignment: .trailing, spacing: 3) {
            Text("Stufe \(lv.stufe)").font(.system(size: 12, weight: .black, design: .monospaced)).foregroundStyle(nColor(0xFFD25E))
                .contentTransition(.numericText())
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22))
                Capsule().fill(nColor(0xFFD25E)).frame(width: max(3, 46 * Double(lv.into) / Double(lv.need)))
            }
            .frame(width: 46, height: 4)
        }
        .padding(.top, 2)
        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: xp)
    }

    private func roundButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Color.white.opacity(0.16), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Uebergang vor Terminen

    private var soon: KAppointment? {
        let now = Date()
        // 2.4: Sechs Stunden voraus, damit die Zeit sichtbar wird, bevor es knapp ist
        return NCalendarMerge.entries.filter { !$0.isAnnualBirthday && !NCalendarMerge.isAllDay($0) && $0.displayedStart > now.addingTimeInterval(-10 * 60) && $0.displayedStart < now.addingTimeInterval(6 * 3600) }
            .min { $0.displayedStart < $1.displayedStart }
    }

    @ViewBuilder private var transitionCard: some View {
        if let item = soon { NTimeCard(item: item, capture: capture) }
        if let event = zentraleSoon {
            NZentraleSoonCard(item: event) { openURL(URL(string: "kompass://zentrale")!) }
        }
    }

    // MARK: Naechster Schritt

    @ViewBuilder private var hero: some View {
        if let task = NToday.next(state.tasks, energy: activeEnergy) {
            NHeroCard(task: task, lap: laps.done + 1, burst: burst, sweep: sweep, rolling: rolling,
                      complete: { completeStep(task) },
                      skip: { skipStep(task) },
                      roll: { roll(task) },
                      later: { later(task) },
                      start: { NStats.markStarted(task.id); open(.scene(task.id)) },
                      twoMinutes: { NStats.markStarted(task.id); open(.twoMinutes(task.id)) },
                      focus: { NStats.markStarted(task.id); open(.focus(task.id)) },
                      details: { openTask(task.id) },
                      estimate: { estimateTask = task },
                      askAI: NAI.ready ? { askWhatNow() } : nil)
                .id(task.id.uuidString + "\(pickRevision)")
                .transition(.asymmetric(insertion: .scale(scale: 0.92).combined(with: .opacity), removal: .opacity))
                .nTilt()
                .nZoomSource("hero", zoom)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Gerade ist nichts offen.").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                Text("Wenn dir etwas einfällt: einfach festhalten.").font(.system(size: 15, design: .rounded)).foregroundStyle(p.sub)
                Button("Festhalten", action: capture).buttonStyle(NPrimaryButtonStyle(height: 50))
            }
            .nCard(radius: 26, padding: 20)
        }
    }

    private func say(_ text: String, seconds: Double = 2.2) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { toast = text }
        Task { try? await Task.sleep(for: .seconds(seconds)); withAnimation { if toast == text { toast = nil } } }
    }

    /// 2.7: Die KI auf dem iPhone waehlt, was jetzt passt, und sagt warum.
    private func askWhatNow() {
        say("Die KI überlegt …", seconds: 30)
        Task {
            do {
                if let (task, why) = try await NWhatNowAI.choose(state, energy: activeEnergy) {
                    NTaskActions.pick(task.id)
                    withAnimation(motion.spring) { pickRevision += 1 }
                    NHaptic.tap()
                    say("\(task.title): \(why)", seconds: 6)
                } else { say("Gerade ist nichts offen.") }
            } catch { say(error.localizedDescription, seconds: 4) }
        }
    }

    private func roll(_ task: TaskItem) {
        guard let pick = NTaskActions.roll(NToday.available(state.tasks), current: task.id, energy: activeEnergy) else {
            say("Gerade gibt es nichts anderes."); return
        }
        NHaptic.tap()
        NSound.shared.play(.light)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { rolling = true }
        Task {
            try? await Task.sleep(for: .milliseconds(motion.any ? 650 : 0))
            NTaskActions.pick(pick.id)
            withAnimation(motion.spring) { rolling = false; pickRevision += 1 }
            say("Gewürfelt: \(pick.title)")
        }
    }

    private func later(_ task: TaskItem) {
        NHaptic.tap()
        withAnimation(motion.spring) { NTaskActions.later(state, task.id); pickRevision += 1 }
        say("Ok, morgen wieder. Kein Problem.")
    }

    // MARK: Auch heute dran, Morgen

    @ViewBuilder private var alsoToday: some View {
        let current = NToday.next(state.tasks, energy: activeEnergy)
        let others = NToday.available(state.tasks).filter { $0.id != current?.id }
        let tomorrow = state.tasks.filter { NTaskActions.laterToday().contains($0.id) && !$0.done }
        if !others.isEmpty || !tomorrow.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if !others.isEmpty {
                    Text("Auch heute dran, \(others.count)").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(p.sub)
                        .padding(.bottom, 6)
                    ForEach(others) { task in
                        HStack(spacing: 8) {
                            Button { openTask(task.id) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(task.title).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink).lineLimit(1)
                                    Text(subline(task)).font(.system(size: 12, design: .rounded)).foregroundStyle(p.sub).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            smallButton("Jetzt") { NTaskActions.pick(task.id); withAnimation(motion.spring) { pickRevision += 1 }; NHaptic.tap() }
                            smallButton("8 Bit") { NStats.markStarted(task.id); open(.scene(task.id)) }
                            smallButton("Fokus") { NStats.markStarted(task.id); open(.focus(task.id)) }
                        }
                        .padding(.vertical, 9)
                        if task.id != others.last?.id { Divider().overlay(p.line) }
                    }
                }
                if !tomorrow.isEmpty {
                    Text("Morgen").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(p.sub)
                        .padding(.top, others.isEmpty ? 0 : 12).padding(.bottom, 6)
                    ForEach(tomorrow) { task in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(task.title).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(p.sub)
                                Text("Heute nicht, kein Problem").font(.system(size: 12, design: .rounded)).foregroundStyle(p.faint)
                            }
                            Spacer()
                            smallButton("Doch heute") { withAnimation(motion.spring) { NTaskActions.backToday(state, task.id); pickRevision += 1 } }
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
            .nCard(radius: 22, padding: 16)
        }
    }

    private func subline(_ task: TaskItem) -> String {
        var parts: [String] = []
        if let part = NDayPart.of(task.id) { parts.append(part.label) }
        parts.append(task.steps.isEmpty ? "Ein Schritt" : "\(task.steps.filter(\.done).count) von \(task.steps.count) Schritten")
        return parts.joined(separator: ", ")
    }

    private func smallButton(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(p.chipInk)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(p.chip, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func skipStep(_ task: TaskItem) {
        NStats.markStarted(task.id)
        if !NStepActions.skipNext(state, taskID: task.id) {
            NSound.shared.play(.tick)
            NHaptic.tap()
        }
    }

    private func completeStep(_ task: TaskItem) {
        NStats.markStarted(task.id)
        let finished = NStepActions.completeNext(state, taskID: task.id)
        sweep = Date()
        if !finished {
            boosts = Array((boosts + [Date()]).suffix(24))
            burst = Date()
            NSound.shared.play(.tick)
            NHaptic.success()
        }
    }

    // MARK: Drei kleine Infos

    // 2.6: Groessere Kacheln mit Symbol, Wert und Zusatzzeile. Termine mit Tag und Uhrzeit.
    private var infoRow: some View {
        let _ = timerRevision
        let running = KTimerStore.records().filter { $0.endsAt > Date() }.sorted { $0.endsAt < $1.endsAt }
        let next = nextAppointment
        let appointmentDay: String = next.map { NFormat.relativeDay($0.displayedStart) } ?? "Frei"
        let appointmentLine: String = next.map { item in
            item.isAnnualBirthday || NCalendarMerge.isAllDay(item) ? item.title : NFormat.time(item.displayedStart) + " · " + item.title
        } ?? "Kein Termin"
        return HStack(alignment: .top, spacing: 8) {
            infoChip(symbol: running.isEmpty ? "washer" : "timer", label: "Haushalt",
                     title: running.first.map { NFormat.minutes($0.endsAt.timeIntervalSinceNow) } ?? "Kein Timer",
                     subtitle: running.first.map { $0.title.replacingOccurrences(of: "Einwirkzeit: ", with: "") } ?? "Tippen für Timer",
                     accent: running.isEmpty ? nil : p.warm) { showTimers = true }
            infoChip(symbol: next?.isAnnualBirthday == true ? "gift.fill" : "calendar", label: "Termin",
                     title: appointmentDay, subtitle: appointmentLine, accent: nil) { if let next { appointment = next } }
            infoChip(symbol: "pills.fill", label: "Medikation",
                     title: state.takenToday ? (NMedication.progress().map { $0 < 1 ? "Wirkt" : "Vorbei" } ?? "Genommen") : "Offen",
                     subtitle: state.takenToday ? "Für heute erledigt" : "Noch nicht genommen", accent: state.takenToday ? p.good : nil) {
                if !state.takenToday && state.settings.stock > 0 { confirmMed = true }
            }
        }
    }

    private func infoChip(symbol: String, label: String, title: String, subtitle: String, accent: Color?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                    Text(label).font(.system(size: 12, weight: .semibold, design: .rounded)).lineLimit(1)
                }
                .foregroundStyle(accent ?? p.sub)
                Text(title).font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(accent ?? p.ink)
                    .lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
                Text(subtitle).font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(p.sub)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .nCard(radius: 20, padding: 13)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// 2.6: Ein Satz fuer dich, fuehrt ins Journal ("Fuer mich").
    private var forYouCard: some View {
        Button { openURL(URL(string: "kompass://journal")!) } label: {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "heart.text.square.fill").font(.system(size: 30)).foregroundStyle(.white.opacity(0.9))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Heute für dich").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.8))
                    Text(NSWContent.reminderOfDay()).font(.system(size: 17, weight: .semibold, design: .serif)).foregroundStyle(.white)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.7))
            }
            .padding(18)
            .background(LinearGradient(colors: [nColor(0xFF6B8A), nColor(0xB57BFF), nColor(0x5B8CFF)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Öffnet das Journal")
    }

    private var nextAppointment: KAppointment? {
        let start = Calendar.current.startOfDay(for: Date())
        return NCalendarMerge.entries.filter { $0.isAnnualBirthday || NCalendarMerge.isAllDay($0) ? $0.displayedStart >= start : $0.displayedStart >= Date() }
            .min { $0.displayedStart < $1.displayedStart }
    }
}

// MARK: - Grosse Karte mit dem naechsten Schritt

struct NHeroCard: View {
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    let task: TaskItem
    let lap: Int
    var burst: Date? = nil
    var sweep: Date? = nil
    var rolling = false
    let complete: () -> Void
    var skip: () -> Void = {}
    var roll: () -> Void = {}
    var later: () -> Void = {}
    let start: () -> Void
    let twoMinutes: () -> Void
    let focus: () -> Void
    let details: () -> Void
    let estimate: () -> Void
    var askAI: (() -> Void)? = nil

    private var stepsDone: Int { task.steps.filter(\.done).count }
    private var canComplete: Bool {
        task.steps.isEmpty || task.steps.contains { !$0.done && !KStepWaitAvailability.isWaiting($0, among: task.steps, at: Date()) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(task.steps.isEmpty ? "Level \(lap): einzelne Aufgabe" : "\(task.title) · Schritt \(min(stepsDone + 1, task.steps.count)) von \(task.steps.count)")
                    .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(p.heroSub).lineLimit(1)
                Spacer()
                Button(action: details) {
                    Text("Aufgabe").font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Color.white.opacity(0.17), in: Capsule())
                }
                .buttonStyle(.plain)
                Menu {
                    Button { focus() } label: { Label("Im Fokus öffnen", systemImage: "scope") }
                    Button { twoMinutes() } label: { Label("Nur 2 Minuten", systemImage: "timer") }
                    Button { estimate() } label: { Label("Dauer schätzen", systemImage: "hourglass") }
                    if let askAI { Button { askAI() } label: { Label("KI: Was passt jetzt?", systemImage: "sparkles") } }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white).frame(width: 32, height: 30)
                }
                .accessibilityLabel("Weitere Möglichkeiten")
            }
            Text(NToday.nextStepText(task))
                .font(.system(size: 27, weight: .heavy, design: .rounded)).tracking(-0.6)
                .foregroundStyle(p.heroInk).lineLimit(3).minimumScaleFactor(0.7)
                .padding(.top, 8)
                .contentTransition(.opacity)
                .animation(motion.spring, value: NToday.nextStepText(task))
            if let line = timeLine {
                Text(line).font(.system(size: 13, design: .rounded)).foregroundStyle(p.heroSub).padding(.top, 4)
            }
            if !task.steps.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(task.steps.prefix(16).enumerated()), id: \.offset) { _, step in
                        Capsule().fill(step.done ? Color.white : Color.white.opacity(0.25)).frame(height: 4)
                    }
                }
                .padding(.top, 12)
                .animation(motion.spring, value: stepsDone)
            }
            Button(task.steps.isEmpty ? "Erledigt" : "Schritt erledigt", action: complete)
                .buttonStyle(NPrimaryButtonStyle(height: 58))
                .nGlow()
                .disabled(!canComplete)
                .opacity(canComplete ? 1 : 0.55)
                .overlay { NBurst(trigger: burst) }
                .padding(.top, 16)
            if let step = NStepActions.current(task), NStepActions.isOptional(step) {
                Button(action: skip) {
                    Label(skipLabel(step), systemImage: "forward.end")
                }
                .buttonStyle(NQuietButtonStyle(height: 44, onHero: true))
                .padding(.top, 10)
            }
            HStack(spacing: 8) {
                Button(action: roll) {
                    Label("Würfeln", systemImage: "dice.fill")
                        .symbolEffect(.bounce, value: rolling)
                }
                .buttonStyle(NQuietButtonStyle(height: 44, onHero: true))
                Button("Heute nicht", action: later).buttonStyle(NQuietButtonStyle(height: 44, onHero: true))
                Button("In 8 Bit", action: start).buttonStyle(NQuietButtonStyle(height: 44, onHero: true))
            }
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.top, 10)
        }
        .padding(20)
        .background { NHeroBackground() }
        .overlay { NLightSweep(trigger: sweep).clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)) }
        .overlay {
            if rolling {
                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.ultraThinMaterial)
                    Image(systemName: "dice.fill").font(.system(size: 56, weight: .bold)).foregroundStyle(.white)
                        .rotationEffect(.degrees(rolling ? 360 : 0))
                        .animation(.easeInOut(duration: 0.6), value: rolling)
                        .symbolEffect(.bounce, options: .repeating, value: rolling)
                }
                .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.white.opacity(0.16)))
        .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
    }

    private func skipLabel(_ step: CoachStep) -> String {
        let skipped = NStepActions.skipSet(task, from: step)
        let rest = task.steps.filter { !$0.done && !skipped.contains($0.id) }
        return rest.isEmpty ? "Heute nicht nötig, Aufgabe fertig" : "Heute nicht nötig"
    }

    private var timeLine: String? {
        if !canComplete && task.steps.contains(where: { !$0.done }) { return "Einwirkzeit läuft. Du musst nicht warten, schau in die Aufgabe." }
        if let last = NStats.lastDuration(task.id) { return "Letztes Mal \(last) Min." }
        if let guess = NStats.estimate(task.id) { return "Geschätzt \(guess) Min." }
        return nil
    }
}

/// Verlauf mit langsam wanderndem Lichtschimmer.
struct NHeroBackground: View {
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    var body: some View {
        if motion.full {
            TimelineView(.animation(minimumInterval: 1 / 20)) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 8) / 8
                ZStack {
                    LinearGradient(colors: [p.heroTop, p.heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                    LinearGradient(colors: [.white.opacity(0), .white.opacity(0.14), .white.opacity(0)],
                                   startPoint: UnitPoint(x: -0.6 + 2.2 * t, y: 0), endPoint: UnitPoint(x: -0.2 + 2.2 * t, y: 1))
                }
            }
        } else {
            LinearGradient(colors: [p.heroTop, p.heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

/// Ruhige Linie: Wirkung steigt, haelt, laesst nach. Der Punkt zeigt "jetzt".
struct NMedCurve: View {
    @Environment(\.nPalette) private var p
    let progress: Double
    var body: some View {
        Canvas { context, size in
            func y(_ x: Double) -> CGFloat {
                let rise = min(1, x / 0.15), fall = x > 0.7 ? max(0, 1 - (x - 0.7) / 0.3) : 1
                return size.height - 3 - CGFloat(rise * fall) * (size.height - 6)
            }
            var path = Path()
            for i in 0...60 {
                let x = Double(i) / 60
                let point = CGPoint(x: CGFloat(x) * size.width, y: y(x))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            context.stroke(path, with: .color(p.sub.opacity(0.4)), lineWidth: 2)
            var done = Path()
            let end = Int(progress * 60)
            for i in 0...max(0, end) {
                let x = Double(i) / 60
                let point = CGPoint(x: CGFloat(x) * size.width, y: y(x))
                if i == 0 { done.move(to: point) } else { done.addLine(to: point) }
            }
            context.stroke(done, with: .color(p.accent2), lineWidth: 2.5)
            let dot = CGPoint(x: CGFloat(progress) * size.width, y: y(progress))
            context.fill(Path(ellipseIn: CGRect(x: dot.x - 3.5, y: dot.y - 3.5, width: 7, height: 7)), with: .color(p.accent2))
        }
        .accessibilityLabel("Wirkkurve, \(Int(progress * 100)) Prozent der eingetragenen Wirkdauer")
    }
}

/// Dauer einer Aufgabe schaetzen. Nach dem Erledigen zeigt KOMPASS die echte Dauer daneben.
struct NEstimateSheet: View {
    @Environment(\.dismiss) private var dismiss
    let task: TaskItem
    @State private var minutes: Int = 10
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Geschätzte Dauer", selection: $minutes) {
                        ForEach([2, 5, 10, 15, 20, 30, 45, 60, 90, 120], id: \.self) { Text("\($0) Min.").tag($0) }
                    }
                    .pickerStyle(.wheel)
                } footer: {
                    Text(NStats.lastDuration(task.id).map { "Letztes Mal hat es \($0) Min. gedauert." } ??
                         "Wenn du über „Loslegen“ startest, misst KOMPASS die echte Dauer bis zum Abschluss.")
                }
            }
            .navigationTitle(task.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { NStats.setEstimate(task.id, minutes: minutes); dismiss() }
                }
            }
            .onAppear { minutes = NStats.estimate(task.id) ?? 10 }
        }
        .presentationDetents([.medium])
    }
}
