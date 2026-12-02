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

struct NStage: View {
    @Environment(\.nMotion) private var motion
    @AppStorage(NPrefs.parallax) private var parallaxOn = true
    @ObservedObject private var parallax = NParallax.shared
    let done: Int
    let total: Int
    let boosts: [Date]
    var fixedDate: Date? = nil
    var height: CGFloat = 340

    var body: some View {
        Group {
            if motion.any && fixedDate == nil {
                TimelineView(.animation(minimumInterval: motion.full ? 1 / 40 : 1 / 15)) { context in
                    scene(context.date, moving: true)
                }
            } else {
                scene(fixedDate ?? Date(), moving: false)
            }
        }
        .frame(height: height)
        .clipped()
        .onAppear { if parallaxOn && motion.full { parallax.start() } }
        .onDisappear { if parallaxOn && motion.full { parallax.stop() } }
        .accessibilityElement()
        .accessibilityLabel("Rennstrecke Spielberg, \(done) von \(max(total, done)) Runden heute geschafft")
    }

    private func scene(_ date: Date, moving: Bool) -> some View {
        let shift = (parallaxOn && motion.full) ? parallax.offset : .zero
        let sky = NSky.at(date)
        let t = date.timeIntervalSinceReferenceDate
        return Canvas { context, size in
            // Himmel
            let bands = sky.bands.map { nColor($0) }
            context.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .linearGradient(Gradient(colors: bands), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.5)))
            if sky == .night || sky == .evening {
                for i in 0..<22 {
                    let x = CGFloat((i * 73 + 17) % 389) / 389 * size.width
                    let y = CGFloat((i * 41 + 9) % 140) + 30
                    let on = !moving || sin(t * 1.7 + Double(i) * 1.3) > -0.4
                    if on { context.fill(Path(CGRect(x: x, y: y, width: 2, height: 2)), with: .color(.white.opacity(0.85))) }
                }
                let moon = CGRect(x: size.width * 0.64 - shift.width * 4, y: 104, width: 20, height: 20)
                context.fill(Path(ellipseIn: moon.insetBy(dx: -10, dy: -10)), with: .color(nColor(0xFFE7A8, 0.12)))
                context.fill(Path(ellipseIn: moon), with: .color(nColor(0xFFE7A8)))
            } else {
                let sun = CGRect(x: size.width * 0.63 - shift.width * 4, y: 100, width: 26, height: 26)
                context.fill(Path(ellipseIn: sun.insetBy(dx: -14, dy: -14)), with: .color(nColor(0xFFD25E, 0.22)))
                context.fill(Path(ellipseIn: sun), with: .color(nColor(0xFFD25E)))
                let drift = CGFloat((t * 8).truncatingRemainder(dividingBy: Double(size.width + 120))) - 60
                for (dx, dy, w) in [(0.0, 92.0, 70.0), (180.0, 118.0, 54.0)] {
                    let x = (drift + CGFloat(dx)).truncatingRemainder(dividingBy: size.width + 120) - 40
                    context.fill(Path(roundedRect: CGRect(x: x, y: CGFloat(dy), width: CGFloat(w), height: 14), cornerRadius: 7), with: .color(.white.opacity(0.75)))
                }
            }
            // Berge, zwei Ebenen mit Parallax
            let far: [(CGFloat, CGFloat)] = [(0, 154), (0.12, 112), (0.24, 138), (0.38, 100), (0.5, 136), (0.62, 156), (0.74, 158), (0.86, 116), (1.06, 146)]
            let near: [(CGFloat, CGFloat)] = [(-0.05, 172), (0.1, 146), (0.3, 166), (0.44, 138), (0.6, 168), (0.76, 164), (0.94, 142), (1.1, 154)]
            for (layer, factor, color) in [(far, 10.0, nColor(sky.hills, 0.75)), (near, 18.0, nColor(sky.hills))] {
                var path = Path()
                path.move(to: CGPoint(x: -40, y: size.height))
                for (x, y) in layer {
                    path.addLine(to: CGPoint(x: x * size.width - shift.width * CGFloat(factor), y: y - shift.height * CGFloat(factor) * 0.4))
                }
                path.addLine(to: CGPoint(x: size.width + 40, y: size.height))
                context.fill(path, with: .color(color))
            }
            // Wiese
            context.fill(Path(CGRect(x: 0, y: 168, width: size.width, height: size.height - 168)),
                         with: .linearGradient(Gradient(colors: [nColor(sky.grass), nColor(sky.grass).opacity(0.85)]),
                                               startPoint: CGPoint(x: 0, y: 168), endPoint: CGPoint(x: 0, y: size.height)))
            // Strecke
            let area = CGRect(x: 18 + shift.width * 6, y: 172 + shift.height * 3, width: size.width - 36, height: size.height - 228)
            let rect = KTrack.fit(area.size, padding: 6).offsetBy(dx: area.minX, dy: area.minY)
            let track = KTrack.path(in: rect)
            let round = StrokeStyle(lineWidth: 20, lineCap: .round, lineJoin: .round)
            context.stroke(track, with: .color(.white), style: round)
            context.stroke(track, with: .color(nColor(0xE10600)), style: StrokeStyle(lineWidth: 20, lineCap: .butt, lineJoin: .round, dash: [6, 6]))
            context.stroke(track, with: .color(nColor(0x2B2B36)), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
            context.stroke(track, with: .color(nColor(0x6E78B8)), style: StrokeStyle(lineWidth: 1.2, dash: [6, 9]))
            // Start und Ziel
            let (start, startAngle) = KTrack.position(0, in: rect)
            var line = context
            line.translateBy(x: start.x, y: start.y)
            line.rotate(by: .radians(startAngle + .pi / 2))
            for k in 0..<4 {
                for j in 0..<2 {
                    line.fill(Path(CGRect(x: -8 + CGFloat(k) * 4, y: -3 + CGFloat(j) * 3, width: 4, height: 3)),
                              with: .color((k + j) % 2 == 0 ? .white : nColor(0x05061A)))
                }
            }
            // Runden-Punkte
            let count = max(1, min(max(total, done), 12))
            if total > 0 {
                for i in 0..<count {
                    let (p, _) = KTrack.position(Double(i) / Double(count) + 0.07, in: rect)
                    let next = i == done
                    let pulse = next && moving ? 1 + 0.35 * CGFloat(sin(t * 5) * 0.5 + 0.5) : 1
                    let color = i < done ? nColor(0xFF8A2B) : (next ? nColor(0xFFD25E) : nColor(0x3A4A86))
                    let d = 11 * pulse
                    context.fill(Path(ellipseIn: CGRect(x: p.x - d / 2 - 1.5, y: p.y - d / 2 - 1.5, width: d + 3, height: d + 3)), with: .color(nColor(0x05061A)))
                    context.fill(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(color))
                }
            }
            // Wagen mit Schub
            let lap = motion.full ? 9.0 : 16.0
            var fraction = moving ? t.truncatingRemainder(dividingBy: lap) / lap : 0.02
            var sparkle: Double = 0
            for boost in boosts {
                let age = date.timeIntervalSince(boost)
                guard age >= 0 else { continue }
                let k = min(1, age / 0.9)
                fraction += 0.12 * (1 - pow(1 - k, 3))
                if age < 0.7 { sparkle = max(sparkle, 1 - age / 0.7) }
            }
            let (car, angle) = KTrack.position(fraction, in: rect)
            var c = context
            c.translateBy(x: car.x, y: car.y)
            c.rotate(by: .radians(angle))
            if sparkle > 0 {
                for i in 0..<10 {
                    let a = Double(i) / 10 * .pi * 2 + t * 6
                    let r = CGFloat(8 + (1 - sparkle) * 26)
                    let colors = [nColor(0xFFD25E), nColor(0xFF8A2B), .white]
                    c.fill(Path(CGRect(x: -16 - r * CGFloat(abs(cos(a))), y: r * CGFloat(sin(a)) * 0.6, width: 3, height: 3)),
                           with: .color(colors[i % 3].opacity(sparkle)))
                }
            }
            let s: CGFloat = 1.9
            c.fill(Path(CGRect(x: -7 * s, y: -2.2 * s, width: 1.6 * s, height: 4.4 * s)), with: .color(.white))
            c.fill(Path(CGRect(x: -5 * s, y: -1.2 * s, width: 10 * s, height: 2.4 * s)), with: .color(nColor(0xFF8A2B)))
            c.fill(Path(CGRect(x: -1 * s, y: -0.7 * s, width: 1.6 * s, height: 1.4 * s)), with: .color(nColor(0x2747FF)))
            c.fill(Path(CGRect(x: 5 * s, y: -2.2 * s, width: 1.6 * s, height: 4.4 * s)), with: .color(.white))
            for (x, y) in [(-4.5, -2.6), (-4.5, 1.6), (2.8, -2.6), (2.8, 1.6)] {
                c.fill(Path(CGRect(x: CGFloat(x) * s, y: CGFloat(y) * s, width: 1.8 * s, height: 1 * s)), with: .color(nColor(0x05061A)))
            }
        }
    }
}

/// Funken, Ring und "Abschnitt geschafft" ueber einem Knopf.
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
