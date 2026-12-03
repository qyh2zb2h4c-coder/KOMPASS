import SwiftUI

// 2.3: Neuer Fokus. Ein Schritt, gross. Die Figur laeuft unten mit.
// Der alte Fokus (mit Planer und allen Timern) bleibt ueber "Mehr" erreichbar.

struct NFocusView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nMotion) private var motion
    let taskID: UUID
    var onClose: () -> Void

    @State private var begin = Date()
    @State private var pausedAt: Date?
    @State private var pausedTotal: TimeInterval = 0
    @State private var engine = NGameEngine()
    @State private var stepPulse = 0
    @State private var classic = false
    @State private var showSteps = false
    // 2.4: Begleiter (Body Doubling). Die Figur macht mit und meldet sich ab und zu leise.
    @AppStorage("kompass.n.companion.v1") private var companion = true
    @State private var checkIn = false

    private var task: TaskItem? { state.tasks.first { $0.id == taskID } }

    var body: some View {
        ZStack {
            NLiveBackground()
            if let task {
                content(task)
            } else {
                VStack(spacing: 16) {
                    Text("Geschafft.").font(.system(size: 34, weight: .heavy, design: .rounded))
                    Button("Schließen") { onClose() }.buttonStyle(NPrimaryButtonStyle(height: 54)).frame(maxWidth: 260)
                }
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $classic) { KImmersiveFocusView(taskID: taskID) { classic = false } }
        .onAppear {
            begin = Date()
            NStats.markStarted(taskID)
        }
    }

    private func content(_ task: TaskItem) -> some View {
        let open = task.steps.filter { !$0.done }
        let current = NStepActions.current(task)
        let done = task.steps.count - open.count
        let estimate = NStats.estimate(taskID)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { onClose() } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .bold))
                        .frame(width: 42, height: 42).background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Fokus schließen")
                Spacer()
                Menu {
                    Button("Alle Schritte zeigen", systemImage: "list.bullet") { showSteps.toggle() }
                    Button("Klassischer Fokus mit Timern", systemImage: "timer") { classic = true }
                    Toggle("Begleiter", systemImage: "figure.2", isOn: $companion)
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold))
                        .frame(width: 42, height: 42).background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Mehr")
            }
            .padding(.horizontal, 18).padding(.top, 8)

            Text(task.title).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(nColor(0xC9D4FF))
                .lineLimit(1).padding(.horizontal, 22).padding(.top, 18)

            Spacer(minLength: 12)

            VStack(alignment: .leading, spacing: 10) {
                if !task.steps.isEmpty {
                    Text("Schritt \(min(done + 1, task.steps.count)) von \(task.steps.count)")
                        .font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(nColor(0xFFB067))
                }
                Text(current?.text ?? (open.isEmpty ? task.title : "Einwirkzeit läuft"))
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(5)
                    .id(stepPulse)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                if current == nil, !open.isEmpty, let wait = waitEnd(task) {
                    Text(timerInterval: Date()...max(Date(), wait), countsDown: true)
                        .font(.system(size: 22, weight: .bold, design: .monospaced)).foregroundStyle(nColor(0x47E0FF))
                }
            }
            .padding(.horizontal, 22)
            .animation(motion.any ? .spring(response: 0.45, dampingFraction: 0.82) : nil, value: stepPulse)

            if showSteps { stepList(task).padding(.horizontal, 22).padding(.top, 14) }

            Spacer(minLength: 12)

            clock(estimate).padding(.horizontal, 22)

            buddy(done: done, total: max(1, task.steps.count))
                .frame(height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(alignment: .topLeading) { if companion { bubble } }
                .padding(.horizontal, 16).padding(.top, 12)
                .accessibilityHidden(true)

            HStack(spacing: 10) {
                Button(pausedAt == nil ? "Pause" : "Weiter") { togglePause() }
                    .buttonStyle(NSecondaryFocusButton())
                    .frame(width: 104)
                Button(current == nil && !open.isEmpty ? "Warten" : "Erledigt") { complete() }
                    .buttonStyle(NPrimaryButtonStyle(height: 58))
                    .disabled(current == nil && !open.isEmpty)
            }
            .padding(.horizontal, 16).padding(.top, 12)
            if current != nil, task.steps.count > 1 {
                Button("Heute nicht nötig") { skip() }
                    .font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(nColor(0xA9B6E6))
                    .frame(maxWidth: .infinity).padding(.top, 10)
            }
            Spacer(minLength: 10)
        }
    }

    /// Sprechblase des Begleiters. Wechselt alle paar Minuten, beim Check-in fragt er nach.
    private var bubble: some View {
        TimelineView(.periodic(from: .now, by: 20)) { ctx in
            let minutes = Int(elapsed(at: ctx.date) / 60)
            let lines = ["Ich mach mit.", "Wir schaffen das zusammen.", "Ein Schritt nach dem anderen.", "Läuft bei uns.",
                         "Bin noch da.", "Kurz durchatmen, weiter geht's.", "Du bist dran, ich auch."]
            let text = checkIn ? "Noch dabei? Tipp auf Erledigt oder mach einfach weiter." : (pausedAt != nil ? "Pause. Ich warte hier." : lines[(minutes / 3) % lines.count])
            Text(text)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(nColor(0x101633))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    Rectangle().fill(Color.white).frame(width: 8, height: 8).rotationEffect(.degrees(45)).offset(x: 16, y: 4)
                }
                .padding(10)
                .id(text)
                .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                .animation(motion.any ? .spring(response: 0.4, dampingFraction: 0.7) : nil, value: text)
        }
        .task(id: companion) {
            // Alle zehn Minuten ein leiser Check-in, nie waehrend einer Pause
            while companion && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(600))
                guard !Task.isCancelled, pausedAt == nil else { continue }
                NHaptic.tap()
                withAnimation { checkIn = true }
                try? await Task.sleep(for: .seconds(12))
                withAnimation { checkIn = false }
            }
        }
    }

    private func waitEnd(_ task: TaskItem) -> Date? {
        task.steps.filter { $0.done }.compactMap { KTimerStore.record("step." + $0.id.uuidString)?.endsAt }.filter { $0 > Date() }.min()
    }

    private func stepList(_ task: TaskItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(task.steps) { step in
                HStack(spacing: 8) {
                    Image(systemName: step.done ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(step.done ? nColor(0x7BE07B) : nColor(0xA9B6E6))
                    Text(step.text).font(.system(size: 14, design: .rounded))
                        .foregroundStyle(step.done ? nColor(0xA9B6E6) : .white).strikethrough(step.done)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Zeit seit dem Start. Mit Schaetzung als Balken, sonst nur als Zahl.
    private func clock(_ estimate: Int?) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = elapsed(at: context.date)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(format(elapsed)).font(.system(size: 20, weight: .bold, design: .monospaced))
                    if pausedAt != nil { Text("Pause").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(nColor(0xFFB067)) }
                    Spacer()
                    if let estimate { Text("geplant \(estimate) Min.").font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(nColor(0xA9B6E6)) }
                }
                if let estimate, estimate > 0 {
                    GeometryReader { geo in
                        let f = min(1, elapsed / Double(estimate * 60))
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.12))
                            Capsule().fill(LinearGradient(colors: [nColor(0x47E0FF), nColor(0xFF8A2B)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(8, geo.size.width * f))
                        }
                    }
                    .frame(height: 8)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func buddy(done: Int, total: Int) -> some View {
        GeometryReader { geo in
            let w = Int((geo.size.width / 3).rounded(.up)), h = Int((geo.size.height / 3).rounded(.up))
            TimelineView(.animation(minimumInterval: motion.any ? 1 / 30 : 1, paused: pausedAt != nil)) { context in
                if let image = frame(context.date, w: w, h: h, done: done, total: total) {
                    Image(decorative: image, scale: 1).resizable().interpolation(.none)
                }
            }
        }
    }

    private func frame(_ date: Date, w: Int, h: Int, done: Int, total: Int) -> CGImage? {
        engine.motion = motion.any ? (motion.full ? .full : .soft) : .off
        engine.layout(w: w, gy: h - 8)
        engine.sync(done: done, total: total, boosts: [], bossHP: 1, bossMax: 1)
        engine.advance(to: date)
        return engine.render(h: h, hour: KJumpLight.hour(date), shift: 0)
    }

    private func elapsed(at now: Date) -> TimeInterval {
        let end = pausedAt ?? now
        return max(0, end.timeIntervalSince(begin) - pausedTotal)
    }

    private func format(_ t: TimeInterval) -> String {
        let s = Int(t)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
    }

    private func togglePause() {
        NHaptic.tap()
        if let p = pausedAt { pausedTotal += Date().timeIntervalSince(p); pausedAt = nil } else { pausedAt = Date() }
    }

    private func complete() {
        NHaptic.success()
        NSound.shared.play(.tick)
        let finished = NStepActions.completeNext(state, taskID: taskID)
        checkIn = false
        stepPulse += 1
        if finished { onClose() }
    }

    private func skip() {
        NHaptic.tap()
        let finished = NStepActions.skipNext(state, taskID: taskID)
        stepPulse += 1
        if finished { onClose() }
    }
}

struct NSecondaryFocusButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .frame(maxWidth: .infinity).frame(height: 58)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.18)))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}
