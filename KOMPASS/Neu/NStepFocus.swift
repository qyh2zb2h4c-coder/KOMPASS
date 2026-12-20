import SwiftUI

// 3.0 Anchor: Fokus als Kartenstapel. Ein Schritt pro Karte, oben die Schrittleiste.
// Nach rechts wischen oder "Erledigt". Laeuft eine Einwirkzeit, ist die Karte gesperrt und zeigt
// einen Ring. Ist sie vorbei, meldet sich oben eine Insel mit Ton. Die 8-Bit-Ansicht bleibt im Menue.

struct NStepFocusView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nMotion) private var motion
    let taskID: UUID
    var onClose: () -> Void
    @State private var begin = Date()
    @State private var finished: TaskItem?
    @State private var retro = false
    @State private var classic = false
    @State private var tipsFor: CoachStep?
    @State private var island: String?
    @State private var tick = 0
    @State private var doneGlow = false

    private var task: TaskItem? { state.tasks.first { $0.id == taskID } }

    var body: some View {
        ZStack {
            NAnchorColor.bg.ignoresSafeArea()
            if let finished {
                doneView(finished)
            } else if let task {
                content(task)
            } else {
                doneView(nil)
            }
            if let island {
                islandView(island)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .transition(.move(edge: .top).combined(with: .scale(scale: 0.6, anchor: .top)).combined(with: .opacity))
                    .zIndex(5)
            }
        }
        .foregroundStyle(NAnchorColor.ink)
        .preferredColorScheme(.light)
        // 4.2: Stillstand-Nachfrage aus Tagwerk: fragt nach, wenn eine Weile kein Schritt abgehakt wurde.
        .nDriftCheck(title: task?.title ?? "", progress: task?.steps.filter(\.done).count ?? 0,
                     paused: waitEnd != nil || finished != nil || retro || classic) {
            if let task, let step = NStepActions.current(task) { tipsFor = step }
        }
        .fullScreenCover(isPresented: $retro) { NFocusView(taskID: taskID) { retro = false } }
        .fullScreenCover(isPresented: $classic) { KImmersiveFocusView(taskID: taskID) { classic = false } }
        .sheet(item: $tipsFor) { step in
            NStepTipsSheet(task: task?.title ?? "", step: step.text)
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(30)
        }
        .onAppear {
            begin = Date()
            NStats.markStarted(taskID)
        }
        .task(id: waitEnd.map { $0.timeIntervalSince1970 } ?? 0) {
            guard let end = waitEnd else { return }
            let delay = end.timeIntervalSinceNow
            if delay > 0 { try? await Task.sleep(for: .seconds(delay + 0.3)) }
            guard !Task.isCancelled else { return }
            tick += 1
            NSound.shared.play(.wait)
            NHaptic.success()
            showIsland("Einwirkzeit vorbei")
        }
    }

    // MARK: Inhalt

    private func content(_ task: TaskItem) -> some View {
        let steps = task.steps
        let current = NStepActions.current(task)
        let open = steps.filter { !$0.done }
        let waiting = current == nil && !open.isEmpty
        let _ = tick
        return VStack(spacing: 0) {
            HStack {
                Button { onClose() } label: { circle("xmark") }.accessibilityLabel("Fokus schließen")
                Spacer()
                VStack(spacing: 2) {
                    Text("Fokus").font(.system(size: 13, weight: .medium)).foregroundStyle(NAnchorColor.sub)
                    Text(task.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                }
                Spacer()
                Menu {
                    if NGamify.on { Button("8-Bit-Ansicht", systemImage: "gamecontroller") { retro = true } }
                    Button("Klassischer Fokus mit Timern", systemImage: "timer") { classic = true }
                } label: { circle("ellipsis") }
                .accessibilityLabel("Mehr")
            }
            .padding(.horizontal, 18).padding(.top, 8)

            if !steps.isEmpty {
                stepBar(steps).padding(.horizontal, 22).padding(.top, 18)
            }

            Spacer(minLength: 16)
            deck(task, current: current, waiting: waiting)
                .padding(.horizontal, 18)
            Spacer(minLength: 16)

            VStack(spacing: 10) {
                if waiting {
                    Button("Jetzt schon weiter") { release(task) }
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(NAnchorColor.sub)
                        .frame(height: 44)
                } else {
                    NPillButton(title: "Erledigt", symbol: "checkmark", darkPill: true) { completeStep(0) }
                    if current != nil, steps.count > 1 {
                        Button("Heute nicht nötig") { skip() }
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(NAnchorColor.sub)
                            .frame(height: 36)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 8)
        }
    }

    private func circle(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .bold))
            .frame(width: 44, height: 44)
            .background(Color.white, in: Circle())
    }

    private func stepBar(_ steps: [CoachStep]) -> some View {
        let done = steps.filter(\.done).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                ForEach(steps) { step in
                    Capsule().fill(step.done ? AnyShapeStyle(NAnchorColor.orange) : AnyShapeStyle(nColor(0x16181D, 0.1)))
                        .frame(height: 6)
                }
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.7), value: done)
            Text("Schritt \(min(done + 1, steps.count)) von \(steps.count)")
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(NAnchorColor.sub)
                .contentTransition(.numericText(value: Double(done)))
        }
    }

    @ViewBuilder private func deck(_ task: TaskItem, current: CoachStep?, waiting: Bool) -> some View {
        let upcoming = task.steps.filter { !$0.done && $0.id != current?.id }
        ZStack(alignment: .top) {
            ForEach(Array(stride(from: min(2, upcoming.count), through: 1, by: -1)), id: \.self) { index in
                RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Color.white)
                    .frame(height: 400)
                    .scaleEffect(1 - CGFloat(index) * 0.05, anchor: .top)
                    .offset(y: CGFloat(index) * 14)
                    .opacity(1 - Double(index) * 0.25)
                    .shadow(color: .black.opacity(0.04), radius: 8, y: 4)
            }
            if waiting {
                waitCard(task).id("wait")
                    .transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .opacity))
            } else {
                NSwipeCard(complete: { dx in completeStep(dx) }) {
                    stepCard(task, current: current)
                }
                .id(current?.id.uuidString ?? "task")
                .transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .offset(y: 18)), removal: .identity))
            }
        }
        .animation(motion.any ? .spring(response: 0.5, dampingFraction: 0.72) : nil, value: (current?.id.uuidString ?? "") + "\(waiting)")
    }

    private func stepCard(_ task: TaskItem, current: CoachStep?) -> some View {
        let text = current?.text ?? task.title
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                HStack(spacing: 7) {
                    NOrb(size: 9, glow: 0.6)
                    Text(task.steps.isEmpty ? "Eine Sache" : "Jetzt").font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(NAnchorColor.bg, in: Capsule())
                Spacer()
                if let current {
                    Button { tipsFor = current } label: {
                        Image(systemName: "lightbulb.fill").font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(NAnchorColor.orangeB)
                            .frame(width: 48, height: 48)
                            .background(NAnchorColor.bg, in: Circle())
                    }
                    .buttonStyle(NPressStyle())
                    .accessibilityLabel("Tipps zu diesem Schritt")
                }
            }
            Spacer(minLength: 20)
            NWordReveal(text: text, font: .system(size: 36, weight: .bold))
                .lineLimit(5).minimumScaleFactor(0.6)
            if let minutes = current?.waitMinutes, minutes > 0 {
                Label("Danach \(minutes) Min. einwirken lassen", systemImage: "hourglass")
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(NAnchorColor.sub)
                    .padding(.top, 12)
            }
            Spacer(minLength: 20)
            Text("Nach rechts wischen, wenn's erledigt ist")
                .font(.system(size: 13)).foregroundStyle(NAnchorColor.faint)
        }
        .padding(24)
        .frame(height: 400)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: .black.opacity(0.07), radius: 18, y: 8)
    }

    private func waitCard(_ task: TaskItem) -> some View {
        let end = waitEnd
        let total = waitTotal(task)
        let next = task.steps.first { !$0.done }
        return NSwipeCard(locked: true, complete: { _ in }) {
            VStack(spacing: 16) {
                Text("Einwirkzeit").font(.system(size: 15, weight: .semibold)).foregroundStyle(NAnchorColor.sub)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let left = max(0, (end ?? ctx.date).timeIntervalSince(ctx.date))
                    let frac = total > 0 ? 1 - left / total : 1
                    ZStack {
                        Circle().stroke(nColor(0x16181D, 0.08), lineWidth: 14)
                        Circle().trim(from: 0, to: frac)
                            .stroke(NAnchorColor.orange, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 1), value: frac)
                        VStack(spacing: 2) {
                            Text(String(format: "%d:%02d", Int(left) / 60, Int(left) % 60))
                                .font(.system(size: 44, weight: .bold)).monospacedDigit()
                            Text("Min. übrig").font(.system(size: 13)).foregroundStyle(NAnchorColor.sub)
                        }
                    }
                    .frame(width: 190, height: 190)
                }
                if let next {
                    Text("Danach: " + next.text).font(.system(size: 16, weight: .medium))
                        .multilineTextAlignment(.center).lineLimit(2).padding(.horizontal, 10)
                }
                Text("Ich melde mich mit einem Ton. Du kannst solange etwas anderes machen.")
                    .font(.system(size: 13)).foregroundStyle(NAnchorColor.sub).multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(height: 400)
            .frame(maxWidth: .infinity)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .shadow(color: .black.opacity(0.07), radius: 18, y: 8)
        }
    }

    // MARK: Geschafft

    private func doneView(_ task: TaskItem?) -> some View {
        let minutes = max(1, Int(Date().timeIntervalSince(begin) / 60))
        return VStack(spacing: 18) {
            Spacer()
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Circle().stroke(NAnchorColor.orangeA.opacity(0.5), lineWidth: 2)
                        .frame(width: 90, height: 90)
                        .scaleEffect(doneGlow ? 2.2 + CGFloat(i) * 0.5 : 0.6)
                        .opacity(doneGlow ? 0 : 0.8)
                        .animation(.easeOut(duration: 1.4).delay(Double(i) * 0.18), value: doneGlow)
                }
                NOrb(size: doneGlow ? 92 : 30)
                    .animation(.spring(response: 0.6, dampingFraction: 0.55), value: doneGlow)
            }
            .frame(height: 200)
            Text("Geschafft.").font(.system(size: 44, weight: .bold)).tracking(-1)
            if let task {
                Text(task.title).font(.system(size: 18, weight: .medium)).foregroundStyle(NAnchorColor.sub)
                    .multilineTextAlignment(.center)
            }
            Text("\(minutes) Min. im Fokus").font(.system(size: 15)).foregroundStyle(NAnchorColor.faint)
            Spacer()
            NPillButton(title: "Zurück zum Tag", symbol: "arrow.right", darkPill: true) { onClose() }
                .padding(.horizontal, 18).padding(.bottom, 8)
        }
        .padding(.horizontal, 24)
        .onAppear {
            NSound.shared.play(.lap)
            NHaptic.success()
            doneGlow = true
        }
    }

    private func islandView(_ text: String) -> some View {
        let next = task.flatMap { NStepActions.current($0) }
        return HStack(spacing: 12) {
            NOrb(size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(text).font(.system(size: 15, weight: .semibold))
                if let next { Text("Weiter mit: " + next.text).font(.system(size: 13)).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Color.black, in: Capsule())
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .onTapGesture { withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { island = nil } }
    }

    // MARK: Ablauf

    private var waitEnd: Date? {
        guard let task else { return nil }
        let now = Date()
        var ends: [Date] = []
        for step in task.steps where !step.done && KStepWaitAvailability.isWaiting(step, among: task.steps, at: now) {
            guard let sid = step.waitsForStepID, let source = task.steps.first(where: { $0.id == sid }),
                  let minutes = source.waitMinutes else { continue }
            if let started = source.waitStartedAt { ends.append(started.addingTimeInterval(TimeInterval(minutes * 60))) }
            else if let timer = KTimerStore.record("step." + source.id.uuidString) { ends.append(timer.endsAt) }
        }
        let timers = task.steps.filter(\.done).compactMap { KTimerStore.record("step." + $0.id.uuidString)?.endsAt }.filter { $0 > now }
        return (ends + timers).min()
    }

    private func waitTotal(_ task: TaskItem) -> TimeInterval {
        let minutes = task.steps.filter(\.done).compactMap { step -> Int? in
            guard let m = step.waitMinutes, let r = KTimerStore.record("step." + step.id.uuidString), r.endsAt > Date() else { return nil }
            return m
        }.max() ?? task.steps.compactMap(\.waitMinutes).max() ?? 1
        return TimeInterval(minutes * 60)
    }

    private func completeStep(_ dx: CGFloat) {
        guard let task else { return }
        let snapshot = task
        if dx == 0 { NHaptic.success() }
        NSound.shared.play(.tick)
        let delay = dx == 0 ? 0 : 0.18
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            let all = NStepActions.completeNext(state, taskID: taskID)
            if all { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { finished = snapshot } }
        }
    }

    private func skip() {
        guard let task else { return }
        let snapshot = task
        NHaptic.tap()
        withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
            if NStepActions.skipNext(state, taskID: taskID) { finished = snapshot }
        }
    }

    private func release(_ task: TaskItem) {
        guard let ti = state.tasks.firstIndex(where: { $0.id == task.id }) else { return }
        NHaptic.tap()
        var updated = state.tasks[ti]
        let now = Date()
        for i in updated.steps.indices where !updated.steps[i].done && KStepWaitAvailability.isWaiting(updated.steps[i], among: updated.steps, at: now) {
            updated.steps[i].manuallyReleased = true
        }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { state.tasks[ti] = updated }
    }

    private func showIsland(_ text: String) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) { island = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { if island == text { island = nil } }
        }
    }
}

// MARK: - Tipps pro Schritt

struct NStepTipsSheet: View {
    let task: String
    let step: String
    @AppStorage("kompass.n.houseProfile.v1") private var profile = ""
    @State private var answer: String?
    @State private var asking = false
    @State private var failed = false

    private var flags: Set<String> { Set(profile.split(separator: ",").map(String.init)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "lightbulb.fill").foregroundStyle(NAnchorColor.orangeB)
                    Text("Tipps").font(.system(size: 22, weight: .bold))
                }
                Text(step).font(.system(size: 16)).foregroundStyle(NAnchorColor.sub)
                ForEach(NStepTips.tips(task: task, step: step, flags: flags), id: \.self) { tip in
                    HStack(alignment: .top, spacing: 10) {
                        NOrb(size: 8, glow: 0.4).padding(.top, 7)
                        Text(tip).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 8) {
                    toggle("reizarm", "Reizarm")
                    toggle("kind", "Kind im Haushalt")
                }
                .padding(.top, 4)
                if let answer {
                    Text(answer).font(.system(size: 16)).padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(NAnchorColor.bg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                if failed {
                    Text("Die KI konnte gerade nicht antworten. Versuch es gleich noch einmal.")
                        .font(.system(size: 14)).foregroundStyle(NAnchorColor.sub)
                }
                if NAI.ready {
                    NPillButton(title: asking ? "Frage läuft …" : "Frag die KI", symbol: "sparkles", darkPill: true) { ask() }
                        .disabled(asking)
                } else {
                    Text("Für eigene Antworten die lokale KI unter Ich laden.")
                        .font(.system(size: 13)).foregroundStyle(NAnchorColor.faint)
                }
            }
            .padding(24)
        }
        .foregroundStyle(NAnchorColor.ink)
        .background(Color.white)
    }

    private func toggle(_ key: String, _ label: String) -> some View {
        let on = flags.contains(key)
        return Button {
            var f = flags
            if on { f.remove(key) } else { f.insert(key) }
            profile = f.sorted().joined(separator: ",")
            NHaptic.tap()
        } label: {
            Text(label).font(.system(size: 14, weight: .semibold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .foregroundStyle(on ? .white : NAnchorColor.ink)
                .background(on ? NAnchorColor.ink : NAnchorColor.bg, in: Capsule())
        }
        .buttonStyle(NPressStyle())
    }

    private func ask() {
        asking = true; failed = false
        var context = ""
        if flags.contains("reizarm") { context += " Die Person ist reizempfindlich (Geruch, Geräusch): bitte duftarme, leise Lösungen." }
        if flags.contains("kind") { context += " Im Haushalt lebt ein Kind: Sicherheit beachten." }
        let system = "Du hilfst einem Menschen mit ADHS im Haushalt. Antworte auf Deutsch mit höchstens drei kurzen, konkreten Tipps, je ein Satz, ohne Einleitung." + context
        let user = "Aufgabe: \(task). Schritt: \(step). Wie geht das am einfachsten?"
        Task {
            do {
                let text = try await NAI.ask(system, user, max: 260)
                await MainActor.run { answer = text.trimmingCharacters(in: .whitespacesAndNewlines); asking = false }
            } catch {
                await MainActor.run { failed = true; asking = false }
            }
        }
    }
}

enum NStepTips {
    static func tips(task: String, step: String, flags: Set<String>) -> [String] {
        let t = (task + " " + step).lowercased()
        let table: [([String], [String])] = [
            (["bad", "wc", "toilet", "klo", "dusch", "wanne", "waschbecken"],
             ["Reiniger zuerst überall auftragen. Während er einwirkt, machst du etwas anderes.",
              "Von oben nach unten: Spiegel, Waschbecken, dann Boden.",
              "Ein Tuch pro Bereich, so verteilst du nichts."]),
            (["spül", "geschirr", "abwasch"],
             ["Erst alles nach Art stapeln: Gläser, Teller, Besteck, Töpfe.",
              "Eingetrocknetes kurz einweichen und solange den Rest machen.",
              "Nur eine Sorte nach der anderen, nicht alles auf einmal."]),
            (["wäsche", "wasch", "trockn", "bügel"],
             ["Nur eine Maschine. Nicht den ganzen Berg.",
              "Gleich einen Wecker auf das Ende der Maschine stellen.",
              "Zusammenlegen direkt in den Korb pro Zimmer."]),
            (["saug", "staub", "wisch", "boden"],
             ["Erst Dinge vom Boden aufheben, dann saugen.",
              "Raum für Raum, immer zur Tür hin.",
              "Kopfhörer mit Lieblingsmusik machen es leichter."]),
            (["müll", "muell", "abfall", "flasch"],
             ["Alle Beutel auf einmal einsammeln, dann ein Weg nach draußen.",
              "Neue Beutel gleich einlegen, solange du dran bist."]),
            (["küche", "kueche", "herd", "arbeitsfläche", "kühlschrank"],
             ["Erst freiräumen, dann wischen.",
              "Abgelaufenes direkt in einen Beutel, nicht nachdenken."]),
            (["post", "papier", "brief", "rechnung", "steuer", "formular"],
             ["Drei Stapel: Wegwerfen, Erledigen, Ablegen.",
              "Nur öffnen und sortieren, noch nichts bearbeiten.",
              "Einen festen Ort für den Erledigen-Stapel."]),
            (["fenster", "spiegel", "glas"],
             ["Nicht in praller Sonne putzen, sonst gibt es Schlieren.",
              "Mit einem trockenen Mikrofasertuch nachreiben."]),
            (["bett", "bezug", "laken"],
             ["Erst den Bezug auf links drehen, dann die Ecken greifen und überstülpen.",
              "Frische Wäsche vorher bereitlegen."]),
            (["einkauf", "einkaufen"],
             ["Liste nach Gängen im Laden sortieren.",
              "Nur die Liste kaufen, nichts dazu."])]
        var result = table.first { entry in entry.0.contains { t.contains($0) } }?.1
            ?? ["Stell dir 5 Minuten. Danach darfst du aufhören, wenn du willst.",
                "Leg alles bereit, was du brauchst, bevor du anfängst.",
                "Sag dir laut, was du als Nächstes tust."]
        if flags.contains("reizarm") { result.append("Duftfreie Mittel nehmen und das Fenster öffnen.") }
        if flags.contains("kind") { result.append("Reiniger außer Reichweite stellen, solange er einwirkt.") }
        return result
    }
}
