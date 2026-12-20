import SwiftUI

// 3.0 Anchor: "Eins nach dem anderen". Oben Datum und Gruss, darunter die Tagesleiste,
// dann die eine Aufgabe als grosse Karte (dahinter der Stapel) und "Danach".
// Wischen nach rechts erledigt die Aufgabe: Die Karte wird zum Lichtpunkt und fliegt in die Leiste.

struct NAnchorDay: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    @AppStorage("kompass.today.energy.v1") private var energy = ""
    @AppStorage("kompass.today.energyDay.v1") private var energyDay = ""
    let open: (NSession) -> Void
    let openTask: (UUID) -> Void
    let showSearch: () -> Void
    let showMe: () -> Void
    let capture: () -> Void
    var shotDate: Date? = nil

    @State private var slots: [Int: CGRect] = [:]
    @State private var cardFrame: CGRect = .zero
    @State private var flights: [NOrbFlight] = []
    @State private var inFlight = 0
    @State private var ownPending = 0
    @State private var pulse: Int?
    @State private var story = false
    @State private var homeOrigin: CGPoint = .zero
    @State private var stuck: NTaskRef?
    @State private var wordmarkFrame: CGRect = .zero
    @State private var resetOpen = false
    @Environment(\.openURL) private var openURL

    private var activeEnergy: String { energyDay == AppState.dayString(Date()) ? energy : "" }
    private var deck: [TaskItem] {
        let open = NToday.available(state.tasks)
        guard let first = NToday.next(state.tasks, energy: activeEnergy) else { return [] }
        return [first] + open.filter { $0.id != first.id }
    }
    private var doneToday: Int { NToday.lapsDone(state.tasks) }
    private var total: Int { doneToday + NToday.available(state.tasks).count }

    var body: some View {
        let cards = deck
        VStack(alignment: .leading, spacing: 18) {
            header
            if !NVariante.freunde {
                // 4.2 Fusion: Restzeit bis zum naechsten Anker und die Planung aus Tagwerk
                NTWRingCard(shotDate: shotDate,
                            openLeave: { openURL(URL(string: "\(KWidgetConstants.scheme)://aufbruch")!) },
                            openPlan: { openURL(URL(string: "\(KWidgetConstants.scheme)://plan")!) })
                NTWPlanCard(openMorning: { openURL(URL(string: "\(KWidgetConstants.scheme)://morgenplanung")!) },
                            openEvening: { openURL(URL(string: "\(KWidgetConstants.scheme)://abendplanung")!) })
                NTWPhaseCard()
                NTWKidCard()
            }
            NTagesleiste(done: max(0, doneToday - inFlight), total: max(total, 1), pulse: pulse)
                .animation(.spring(response: 0.45, dampingFraction: 0.7), value: doneToday - inFlight)
            stack(cards)
            // 4.2: "Dein Tag" aus dem Tagesplaner: Anker, Aufbruch, freie Fenster mit Aufgaben.
            if NVariante.freunde {
                NThreadView(current: cards.first, next: Array(cards.dropFirst()), openTask: openTask)
            } else {
                NTWDayView(openTask: openTask, reset: { resetOpen = true })
                NTWFreeCard()
            }
        }
        .coordinateSpace(name: "anchorHome")
        .background(GeometryReader { g in
            Color.clear.onAppear { homeOrigin = g.frame(in: .global).origin }
                .onChange(of: g.frame(in: .global).origin) { _, o in homeOrigin = o }
        })
        .onPreferenceChange(NSlotFrameKey.self) { slots = $0 }
        .onChange(of: wordmarkFrame) { _, _ in updateHandoff() }
        .onChange(of: homeOrigin) { _, _ in updateHandoff() }
        .onChange(of: doneToday) { _, _ in updateHandoff() }
        .onAppear { updateHandoff() }
        .onDisappear { NSplashHandoff.target = nil }
        .onReceive(NotificationCenter.default.publisher(for: .nSplashLanded)) { _ in
            let count = max(1, min(max(total, 1), 12))
            NHaptic.tap()
            flash(min(max(0, doneToday), count - 1))
        }
        .overlay {
            ForEach(flights) { flight in
                NOrbFlightView(flight: flight, duration: motion.any ? 0.75 : 0.01) { land(flight) }
            }
        }
        .onChange(of: doneToday) { old, new in
            guard new > old else { return }
            if ownPending > 0 { ownPending -= 1; return }
            // Im Fokus erledigt: Feld kurz aufleuchten lassen.
            flash(min(new - 1, 11))
        }
        .sheet(isPresented: $resetOpen) { NTWResetSheet().environment(\.nPalette, p).presentationDetents([.large]) }
        .sheet(item: $stuck) { ref in NStuckSheet(taskID: ref.id, openTask: openTask).environment(\.nPalette, p) }
        .fullScreenCover(isPresented: $story) { NDayStory { story = false }.environment(\.nMotion, motion) }
    }

    // MARK: Kopf

    private var header: some View {
        HStack(alignment: .top) {
            // 4.2: Kleiner Schriftzug, in dessen Ring der Lichtpunkt aus dem Splash fliegt.
            NWordmark(size: 22, ink: p.ink)
                .background(GeometryReader { g in
                    Color.clear.onAppear { wordmarkFrame = g.frame(in: .global) }
                        .onChange(of: g.frame(in: .global)) { _, f in wordmarkFrame = f }
                })
                .padding(.top, 8)
                .accessibilityLabel("Anchor. " + NFormat.greeting(shotDate ?? Date()))
            Spacer()
            HStack(spacing: 8) {
                Menu {
                    ForEach([("low", "Sanft"), ("normal", "Normal"), ("high", "Schwung")], id: \.0) { value, label in
                        Button(label) { energy = value; energyDay = AppState.dayString(Date()); NHaptic.tap() }
                    }
                } label: { roundIcon(activeEnergy == "low" ? "leaf.fill" : (activeEnergy == "high" ? "bolt.fill" : "bolt")) }
                .accessibilityLabel("Energie heute")
                Button { story = true } label: { roundIcon("sparkles") }
                    .accessibilityLabel("Tagesrückblick")
                Button { showMe() } label: { roundIcon("person.fill") }
                    .accessibilityLabel("Ich")
            }
            .buttonStyle(NPressStyle())
        }
    }

    private func roundIcon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
            .foregroundStyle(p.ink)
            .frame(width: 42, height: 42)
            .background(p.card, in: Circle())
            .overlay(Circle().strokeBorder(p.cardBorder))
    }

    // MARK: Stapel

    @ViewBuilder private func stack(_ cards: [TaskItem]) -> some View {
        if let first = cards.first {
            ZStack(alignment: .top) {
                let top = Array(cards.prefix(3))
                ForEach(top.reversed()) { task in
                    let index = top.firstIndex { $0.id == task.id } ?? 0
                    if index == 0 {
                        NSwipeCard(complete: { dx in complete(task, dx: dx) },
                                   later: cards.count > 1 ? { later(task, next: cards[1]) } : nil) {
                            card(task)
                        }
                        .background(GeometryReader { g in
                            Color.clear.onAppear { cardFrame = g.frame(in: .named("anchorHome")) }
                                .onChange(of: g.frame(in: .named("anchorHome"))) { _, f in cardFrame = f }
                        })
                        .contextMenu { menu(task) }
                        .zIndex(3)
                        .transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .offset(y: 16)), removal: .identity))
                    } else {
                        RoundedRectangle(cornerRadius: 30, style: .continuous)
                            .fill(p.card)
                            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(p.cardBorder))
                            .frame(height: 360)
                            .scaleEffect(1 - CGFloat(index) * 0.05, anchor: .top)
                            .offset(y: CGFloat(index) * 14)
                            .opacity(1 - Double(index) * 0.25)
                            .shadow(color: .black.opacity(0.05), radius: 10, y: 6)
                            .zIndex(Double(3 - index))
                    }
                }
            }
            .padding(.bottom, CGFloat(min(2, cards.count - 1)) * 14)
            .animation(.spring(response: 0.5, dampingFraction: 0.72), value: first.id)
        } else {
            emptyCard
        }
    }

    private func card(_ task: TaskItem) -> some View {
        let steps = task.steps.count
        let doneSteps = task.steps.filter(\.done).count
        let minutes = NStats.estimate(task.id) ?? max(5, (steps - doneSteps) * 5)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                HStack(spacing: 7) {
                    NOrb(size: 9, glow: 0.6)
                    Text("Jetzt dran").font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(p.bg, in: Capsule())
                Spacer()
                // 3.4: Die Huerde senken: nur zwei Minuten anfangen, danach darf man aufhoeren.
                Button {
                    NStats.markStarted(task.id)
                    open(.twoMinutes(task.id))
                } label: {
                    Label("2 Min.", systemImage: "timer")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12).frame(height: 34)
                        .background(p.bg, in: Capsule())
                }
                .buttonStyle(NPressStyle())
                .accessibilityLabel("Nur 2 Minuten anfangen")
                Image(systemName: NRoomIcon.symbol(task.title))
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 48, height: 48)
                    .background(p.bg, in: Circle())
            }
            Spacer(minLength: 16)
            NWordReveal(text: task.title, font: .system(size: 34, weight: .bold), color: p.ink)
                .lineLimit(3)
            HStack(spacing: 14) {
                Label("ca. \(minutes) Min.", systemImage: "clock")
                if steps > 0 { Label("\(doneSteps)/\(steps) Schritte", systemImage: "list.bullet") }
                if let at = task.reminderAt, Calendar.current.isDateInToday(at) {
                    Label(NFormat.time(at), systemImage: "bell")
                }
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(p.sub)
            .padding(.top, 10)
            if NStuck.count(task.id) >= NStuck.threshold {
                Button { stuck = NTaskRef(id: task.id) } label: {
                    Label("Schon öfter verschoben. Was hilft?", systemImage: "arrow.uturn.left.circle")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(p.accent2)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            } else if steps > 0 {
                Text("Als Nächstes: " + NToday.nextStepText(task))
                    .font(.system(size: 15)).foregroundStyle(p.sub)
                    .lineLimit(2).padding(.top, 8)
            }
            Spacer(minLength: 16)
            HStack(spacing: 10) {
                NPillButton(title: steps > 0 ? "Fokus starten" : "Los geht's") {
                    NStats.markStarted(task.id)
                    NSound.shared.play(.go)
                    open(.focus(task.id))
                }
                Button { complete(task, dx: 0) } label: {
                    Image(systemName: "checkmark").font(.system(size: 20, weight: .bold))
                        .foregroundStyle(p.ink)
                        .frame(width: 54, height: 54)
                        .background(p.bg, in: Circle())
                }
                .buttonStyle(NPressStyle())
                .accessibilityLabel("Erledigt")
            }
        }
        .foregroundStyle(p.ink)
        .padding(22)
        .frame(height: 360)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.card, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: .black.opacity(p.dark ? 0 : 0.07), radius: 18, y: 8)
        .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .onTapGesture { openTask(task.id) }
        .accessibilityAction(named: "Erledigt") { complete(task, dx: 0) }
    }

    @ViewBuilder private func menu(_ task: TaskItem) -> some View {
        Button("Fokus starten", systemImage: "scope") { NStats.markStarted(task.id); open(.focus(task.id)) }
        if NGamify.on { Button("8-Bit-Szene", systemImage: "gamecontroller") { NStats.markStarted(task.id); open(.scene(task.id)) } }
        Button("Nur 2 Minuten", systemImage: "timer") { NStats.markStarted(task.id); open(.twoMinutes(task.id)) }
        Button("Details", systemImage: "info.circle") { openTask(task.id) }
        Button("Heute nicht", systemImage: "moon.zzz") { NTaskActions.later(state, task.id); NHaptic.tap() }
    }

    private var emptyCard: some View {
        VStack(spacing: 14) {
            NAnchorLogo(size: 64, ink: p.ink)
            Text(doneToday > 0 ? "Alles erledigt." : "Heute ist nichts dran.")
                .font(.system(size: 28, weight: .bold)).tracking(-0.6)
            Text(doneToday > 0 ? "Du hast \(doneToday) \(doneToday == 1 ? "Aufgabe" : "Aufgaben") geschafft." : "Halte fest, was dir einfällt.")
                .font(.system(size: 15)).foregroundStyle(p.sub)
            NPillButton(title: doneToday > 0 ? "Tagesrückblick" : "Etwas festhalten", symbol: doneToday > 0 ? "sparkles" : "plus") {
                if doneToday > 0 { story = true } else { capture() }
            }
            .padding(.top, 6)
        }
        .foregroundStyle(p.ink)
        .padding(26)
        .frame(maxWidth: .infinity)
        .frame(height: 360)
        .background(p.card, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 18, y: 8)
    }

    // MARK: Danach

    private func after(_ tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Danach").font(.system(size: 15, weight: .semibold)).foregroundStyle(p.sub).padding(.leading, 4)
            ForEach(tasks) { task in
                Button { openTask(task.id) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: NRoomIcon.symbol(task.title)).font(.system(size: 15, weight: .semibold))
                            .frame(width: 40, height: 40).background(p.bg, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(task.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                            Text(task.steps.isEmpty ? "Ohne Schritte" : "\(task.steps.count) Schritte · ca. \(NStats.estimate(task.id) ?? task.steps.count * 5) Min.")
                                .font(.system(size: 13)).foregroundStyle(p.sub)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(p.faint)
                    }
                    .foregroundStyle(p.ink)
                    .padding(12)
                    .background(p.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(NPressStyle())
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: tasks.map(\.id))
    }

    // MARK: Ablauf

    private func complete(_ task: TaskItem, dx: CGFloat) {
        let index = min(doneToday, 11)
        let from = CGPoint(x: cardFrame.midX + dx * 0.6, y: cardFrame.midY)
        let to = slots[index].map { CGPoint(x: $0.midX, y: $0.midY) } ?? CGPoint(x: from.x, y: 0)
        NSound.shared.play(.done)
        NStuck.reset(task.id)
        if dx == 0 { NHaptic.success() }
        flights.append(NOrbFlight(from: from, to: to, size: 30))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            inFlight += 1
            ownPending += 1
            withAnimation(.spring(response: 0.5, dampingFraction: 0.72)) { state.completeTask(id: task.id) }
        }
    }

    private func land(_ flight: NOrbFlight) {
        flights.removeAll { $0.id == flight.id }
        let index = max(0, min(doneToday - inFlight, 11))
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { inFlight = max(0, inFlight - 1) }
        NSound.shared.play(.tick)
        NHaptic.tap()
        flash(index)
    }

    private func updateHandoff() {
        guard wordmarkFrame != .zero else { NSplashHandoff.target = nil; return }
        let ring = NWordmark.ringCenter(size: 22)
        NSplashHandoff.target = CGPoint(x: wordmarkFrame.minX + ring.x, y: wordmarkFrame.minY + ring.y)
    }

    private func flash(_ index: Int) {
        withAnimation(.easeOut(duration: 0.2)) { pulse = index }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { withAnimation(.easeOut(duration: 0.4)) { if pulse == index { pulse = nil } } }
    }

    private func later(_ task: TaskItem, next: TaskItem) {
        NTaskActions.pick(next.id)
        // 3.4: An drei verschiedenen Tagen weggeschoben -> ruhig nachfragen, was hilft.
        if NStuck.bump(task.id) >= NStuck.threshold {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { stuck = NTaskRef(id: task.id) }
        }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { state.objectWillChange.send() }
    }
}
