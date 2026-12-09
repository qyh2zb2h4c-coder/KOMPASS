import SwiftUI

// 2.1: "Jetzt" als Buehne. Die Spielberg-Strecke fuellt die obere Haelfte, Himmel und
// Licht folgen der Tageszeit, Berge und Strecke bewegen sich beim Neigen deutlich.
// Jeder erledigte Schritt gibt dem Wagen einen Schub mit Funken.

@MainActor enum NStepActions {
    static func isOptional(_ step: CoachStep) -> Bool {
        KBathStep(id: step.id, text: step.text, optionalFlag: NStepFlags.optional(step.id)).isOptional
    }

    static func current(_ task: TaskItem, now: Date = Date()) -> CoachStep? {
        task.steps.first { !$0.done && !KStepWaitAvailability.isWaiting($0, among: task.steps, at: now) }
    }

    static func skipSet(_ task: TaskItem, from step: CoachStep) -> Set<UUID> {
        var skipped: Set<UUID> = [step.id]
        var frontier = [step.id]
        while let source = frontier.popLast() {
            for other in task.steps where other.waitsForStepID == source && !other.done && !skipped.contains(other.id) {
                skipped.insert(other.id)
                frontier.append(other.id)
            }
        }
        return skipped
    }

    /// "Heute nicht noetig": Schritt und alles, was darauf wartet, gilt als erledigt.
    /// Ist danach alles erledigt, wird die Aufgabe abgeschlossen (mit Zieleinfahrt).
    @discardableResult
    static func skipNext(_ state: AppState, taskID: UUID, now: Date = Date()) -> Bool {
        guard let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
              let step = current(state.tasks[ti], now: now) else { return false }
        var task = state.tasks[ti]
        let skipped = skipSet(task, from: step)
        for i in task.steps.indices where skipped.contains(task.steps[i].id) { task.steps[i].done = true }
        state.tasks[ti] = task
        if task.steps.allSatisfy(\.done) {
            state.completeTask(id: taskID)
            return true
        }
        return false
    }

    /// Hakt den naechsten freien Schritt ab und startet seine Einwirkzeit wie im Fokus.
    /// Gibt true zurueck, wenn die ganze Aufgabe dadurch fertig ist.
    @discardableResult
    static func completeNext(_ state: AppState, taskID: UUID, now: Date = Date()) -> Bool {
        guard let ti = state.tasks.firstIndex(where: { $0.id == taskID }) else { return false }
        let task = state.tasks[ti]
        if task.steps.isEmpty {
            state.completeTask(id: taskID)
            return true
        }
        guard let si = task.steps.firstIndex(where: { !$0.done && !KStepWaitAvailability.isWaiting($0, among: task.steps, at: now) }) else {
            return false
        }
        let step = task.steps[si]
        state.tasks[ti].steps[si].done = true
        if let minutes = step.waitMinutes, minutes > 0 {
            let steps = state.tasks[ti].steps
            let alreadyAvailable = Set(steps.filter {
                $0.waitsForStepID == step.id && !KStepWaitAvailability.isWaiting($0, among: steps, at: now)
            }.map(\.id))
            Task { @MainActor in
                _ = await KTimerStore.start(id: "step." + step.id.uuidString, title: "Einwirkzeit: " + step.text, minutes: minutes)
                guard let timer = KTimerStore.record("step." + step.id.uuidString),
                      let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
                      let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) else { return }
                var updated = state.tasks[ti]
                updated.steps[si].waitStartedAt = timer.endsAt.addingTimeInterval(-TimeInterval(timer.minutes * 60))
                for i in updated.steps.indices where alreadyAvailable.contains(updated.steps[i].id) {
                    updated.steps[i].manuallyReleased = true
                }
                state.tasks[ti] = updated
            }
        }
        if state.tasks[ti].steps.allSatisfy(\.done) {
            state.completeTask(id: taskID)
            return true
        }
        return false
    }
}

struct NBurst: View {
    @Environment(\.nMotion) private var motion
    let trigger: Date?
    var label = "Abschnitt geschafft"
    var body: some View {
        if let trigger, motion.any {
            TimelineView(.animation(minimumInterval: 1 / 40)) { context in
                let age = context.date.timeIntervalSince(trigger)
                if age < 1.4 {
                    ZStack {
                        Canvas { ctx, size in
                            let center = CGPoint(x: size.width / 2, y: size.height / 2)
                            let k = min(1, age / 0.9)
                            let ring = 30 + CGFloat(k) * 120
                            ctx.stroke(Path(ellipseIn: CGRect(x: center.x - ring / 2, y: center.y - ring / 2, width: ring, height: ring)),
                                       with: .color(nColor(0xFFD25E).opacity(max(0, 0.9 - k))), lineWidth: 3)
                            let colors = [nColor(0xFFD25E), nColor(0xFF8A2B), nColor(0x7FE0D0), .white]
                            for i in 0..<18 {
                                let a = Double(i) / 18 * .pi * 2 + 0.3
                                let dist = CGFloat(20 + k * 110) * CGFloat(0.7 + Double(i % 3) * 0.15)
                                let p = CGPoint(x: center.x + CGFloat(cos(a)) * dist, y: center.y + CGFloat(sin(a)) * dist * 0.6 + CGFloat(k * k) * 30)
                                ctx.fill(Path(roundedRect: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6), cornerRadius: 1.5),
                                         with: .color(colors[i % 4].opacity(max(0, 1 - k))))
                            }
                        }
                        Text(label)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(nColor(0x2A1A00))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(nColor(0xFFD25E), in: Capsule())
                            .scaleEffect(age < 0.25 ? 0.6 + age / 0.25 * 0.5 : 1.1 - min(0.1, (age - 0.25)))
                            .offset(y: -44 - CGFloat(max(0, age - 0.4)) * 30)
                            .opacity(age < 1 ? 1 : max(0, 1 - (age - 1) / 0.4))
                    }
                    .allowsHitTesting(false)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

extension View {
    /// Karten federn beim Erscheinen nacheinander herein.
    func nEntrance(_ index: Int) -> some View { modifier(NEntrance(index: index)) }
}

struct NEntrance: ViewModifier {
    @Environment(\.nMotion) private var motion
    let index: Int
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown || !motion.any ? 1 : 0)
            .offset(y: shown || !motion.any ? 0 : 26)
            .scaleEffect(shown || !motion.any ? 1 : 0.97)
            .onAppear {
                guard motion.any, !shown else { shown = true; return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.78).delay(0.06 * Double(index))) { shown = true }
            }
    }
}
