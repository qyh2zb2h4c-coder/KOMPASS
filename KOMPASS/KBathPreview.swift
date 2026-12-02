import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// B221: Bad putzen Schritt fuer Schritt als Vorschau. Die Ansicht bekommt nur
// eine Kopie der Schritte und speichert nichts.

private func kBathColor(_ hex: UInt32) -> Color {
    Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
          blue: Double(hex & 0xFF) / 255, opacity: 1)
}

private struct KBathPixelText: View {
    let text: String
    var scale: CGFloat = 2
    var color: UInt32 = KPix.w

    var body: some View {
        let width = KPixelCanvas.wordWidth(text)
        var canvas = KPixelCanvas(width: width, height: 9)
        canvas.word(text, x: 0, y: 0, color: color)
        return Group {
            if let image = canvas.image() {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .aspectRatio(CGFloat(width) / 9, contentMode: .fit)
                    .frame(maxWidth: CGFloat(width) * scale, maxHeight: 9 * scale)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(text)
    }
}

private struct KBathIcon: View {
    let target: KBathTarget
    var color: UInt32 = KPix.w

    private var rows: [String] {
        switch target {
        case .wc: return ["......###.", "......###.", "......###.", "#########.", ".#######..", "..#####...", "...###....", "..#####..."]
        case .waschbecken, .spiegel: return ["...####...", "..#....#..", "..#....#..", "...####...", "..........", "....##....", ".########.", "..######.."]
        case .scheibe, .duscharmatur: return ["#####.....", "#...#.....", "....###...", "...#####..", "..........", "...#.#.#..", "..#.#.#...", "...#.#.#.."]
        case .abfluss: return ["..######..", ".#......#.", "#.#.##.#.#", "#.#.##.#.#", "#.#.##.#.#", "#.#.##.#.#", ".#......#.", "..######.."]
        case .trockner: return ["#########.", "#.##...##.", "#########.", "#..###..#.", "#.#...#.#.", "#.#...#.#.", "#..###..#.", "#########."]
        case .heizung: return [".#.#.#.#..", "#########.", ".#.#.#.#..", ".#.#.#.#..", ".#.#.#.#..", ".#.#.#.#..", "#########.", ".#.....#.."]
        case .regal: return ["#########.", "#.##.##.#.", "#########.", "#..###..#.", "#########.", "#.##.##.#.", "#########.", ".#.....#.."]
        case .waschmaschine, .waeschetrockner: return ["#########.", "#.#.....#.", "#########.", "#..###..#.", "#.#...#.#.", "#.#...#.#.", "#..###..#.", "#########."]
        case .spuelmaschine: return ["#########.", "#########.", "#.......#.", "#.#.#.#.#.", "#.......#.", "#.#.#.#.#.", "#.......#.", "#########."]
        case .muelleimer, .gelberSack: return ["..#####...", "#########.", ".#.#.#.#..", ".#.#.#.#..", ".#.#.#.#..", ".#.#.#.#..", ".#.#.#.#..", "..#####..."]
        case .aufgabe: return ["#########.", "#.......#.", "#.##....#.", "#.......#.", "#.####..#.", "#.......#.", "#.###...#.", "#########."]
        }
    }

    var body: some View {
        var canvas = KPixelCanvas(width: 10, height: 8)
        canvas.sprite(0, 0, rows.map { $0.replacingOccurrences(of: "#", with: "w") }, tint: color)
        return Group {
            if let image = canvas.image() {
                Image(decorative: image, scale: 1).interpolation(.none).resizable().frame(width: 20, height: 16)
            }
        }
        .accessibilityLabel(target.title)
    }
}

// Rahmen mit abgestuften Ecken wie in den Entwuerfen.
private struct KBathFrame: Shape {
    var step: CGFloat = 3
    func path(in rect: CGRect) -> Path {
        let s = step
        var path = Path()
        let points = [
            CGPoint(x: rect.minX + 2 * s, y: rect.minY), CGPoint(x: rect.maxX - 2 * s, y: rect.minY),
            CGPoint(x: rect.maxX - 2 * s, y: rect.minY + s), CGPoint(x: rect.maxX - s, y: rect.minY + s),
            CGPoint(x: rect.maxX - s, y: rect.minY + 2 * s), CGPoint(x: rect.maxX, y: rect.minY + 2 * s),
            CGPoint(x: rect.maxX, y: rect.maxY - 2 * s), CGPoint(x: rect.maxX - s, y: rect.maxY - 2 * s),
            CGPoint(x: rect.maxX - s, y: rect.maxY - s), CGPoint(x: rect.maxX - 2 * s, y: rect.maxY - s),
            CGPoint(x: rect.maxX - 2 * s, y: rect.maxY), CGPoint(x: rect.minX + 2 * s, y: rect.maxY),
            CGPoint(x: rect.minX + 2 * s, y: rect.maxY - s), CGPoint(x: rect.minX + s, y: rect.maxY - s),
            CGPoint(x: rect.minX + s, y: rect.maxY - 2 * s), CGPoint(x: rect.minX, y: rect.maxY - 2 * s),
            CGPoint(x: rect.minX, y: rect.minY + 2 * s), CGPoint(x: rect.minX + s, y: rect.minY + 2 * s),
            CGPoint(x: rect.minX + s, y: rect.minY + s), CGPoint(x: rect.minX + 2 * s, y: rect.minY + s)
        ]
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

private enum KBathButtonKind {
    case primary, blue, quiet
    var fill: UInt32 { self == .primary ? KPix.o : (self == .blue ? KPix.b : KPix.d) }
    var light: UInt32 { self == .primary ? KPix.a : (self == .blue ? KPix.l : KPix.b) }
    var dark: UInt32 { self == .primary ? KPix.r : (self == .blue ? KPix.d : KPix.K) }
}

private struct KBathButtonStyle: ButtonStyle {
    let kind: KBathButtonKind
    var height: CGFloat = 60
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                ZStack {
                    KBathFrame().fill(kBathColor(kind.fill))
                    VStack(spacing: 0) {
                        kBathColor(kind.light).frame(height: 4)
                        Spacer(minLength: 0)
                        kBathColor(kind.dark).frame(height: 5)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                }
            }
            .offset(y: configuration.isPressed ? 4 : 0)
            .background(alignment: .center) {
                KBathFrame().fill(kBathColor(KPix.K)).offset(y: 5)
            }
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
            .padding(.bottom, 5)
    }
}

// B223: Verbindung der Szene mit den echten Aufgaben. Nur in "Echte Zeit" wird sie genutzt.
struct KSceneSync {
    var initial: () -> (done: Set<UUID>, soak: [UUID: Date], released: Set<UUID>)
    var timers: () -> [KBathTarget: KBathExternal]
    var markDone: (UUID, Bool) -> Void
    var unmark: (UUID) -> Void
    var release: (UUID) -> Void
    var unrelease: (UUID) -> Void
    var complete: () -> Void
}

struct KBathPreview: View {
    let title: String
    let steps: [KBathStep]
    let isSample: Bool
    var room: KBathRoomKind = .bad
    var sync: KSceneSync? = nil
    /// 2.3: Echte Aufgaben starten direkt in echter Zeit. "Nur ansehen" schaltet auf Zeitraffer.
    var autoLive: Bool = false
    var animationsAllowed: Bool
    var hapticsAllowed: Bool
    var onClose: () -> Void
    private let fixedNow: Date?

    @State private var run: KBathRun?
    /// 2.3.1: Die Aufgabe wurde in dieser Szene bereits abgeschlossen. Nie ein zweites Mal
    /// abschliessen (bei einmaligen Aufgaben wuerde das den Abschluss wieder aufheben).
    @State private var completedHere = false
    @State private var stage: KBathStage

    init(title: String, steps: [KBathStep], isSample: Bool, room: KBathRoomKind = .bad, sync: KSceneSync? = nil,
         autoLive: Bool = false, animationsAllowed: Bool = true,
         hapticsAllowed: Bool = true, run: KBathRun? = nil, stage: KBathStage? = nil,
         fixedNow: Date? = nil, onClose: @escaping () -> Void) {
        self.title = title
        self.steps = steps
        self.isSample = isSample
        self.room = room
        self.sync = sync
        self.autoLive = autoLive
        self.animationsAllowed = animationsAllowed
        self.hapticsAllowed = hapticsAllowed
        self.onClose = onClose
        self.fixedNow = fixedNow
        _run = State(initialValue: run)
        _stage = State(initialValue: stage ?? KBathStage(from: KBathSpot.center, to: KBathSpot.center,
                                                         start: Date(), animated: animationsAllowed))
    }

    var body: some View {
        ZStack {
            kBathColor(KPix.n).ignoresSafeArea()
            VStack(spacing: 8) {
                header
                if let run {
                    running(run)
                } else {
                    intro
                }
            }
            .padding(.bottom, 8)
            .frame(maxWidth: 520)
        }
        .environment(\.colorScheme, .dark)
        .onAppear {
            if run == nil, autoLive, !isSample, sync != nil, fixedNow == nil { start(speed: 1) }
            keepAwake(run?.speed == 1)
        }
        .onDisappear { keepAwake(false) }
        .task { await autopilot() }
    }

    /// Nur im Simulator fuer die Pruefung: spielt die Szene in echter Zeit selbst durch.
    private func autopilot() async {
        #if targetEnvironment(simulator)
        guard UserDefaults.standard.bool(forKey: "NAuto"), !isSample else { return }
        try? await Task.sleep(for: .seconds(1.5))
        start(speed: 1)
        for _ in 0..<40 {
            try? await Task.sleep(for: .seconds(1.0))
            guard let r = run else { continue }
            if r.isFinished {
                completeOnce()
                onClose()
                return
            } else if r.currentID != nil {
                change { $0.finishCurrent(now: $1) }
            } else if !r.availableSteps(now: Date()).isEmpty {
                change { $0.pick(now: $1) }
            } else {
                change { $0.releaseNext(now: $1) }
            }
        }
        #endif
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: onClose) {
                KBathPixelText(text: "X", scale: 2.5)
                    .frame(width: 44, height: 40)
                    .background(KBathFrame().fill(kBathColor(KPix.d)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Vorschau schließen")
            Spacer(minLength: 0)
            KBathPixelText(text: String(title.prefix(18)), scale: 3)
            Spacer(minLength: 0)
            Color.clear.frame(width: 44, height: 40)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    private var writes: Bool { run?.speed == 1 && sync != nil }

    // In echter Zeit kommen die Geraetetimer aus der App, im Zeitraffer aus der Szene selbst.
    private func live(_ run: KBathRun) -> KBathRun {
        guard run.speed == 1, let sync else { return run }
        var copy = run
        copy.external = sync.timers()
        return copy
    }

    private func sceneImage(_ run: KBathRun, now: Date, idle: Bool) -> some View {
        let resting = !idle && run.currentID == nil && !run.isFinished && !stage.isWalking(now)
        let image = KBathScene.render(run: live(run), stage: stage, now: now, resting: resting, idle: idle)
        return Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .aspectRatio(CGFloat(KBathScene.viewWidth) / CGFloat(KBathScene.viewHeight), contentMode: .fit)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func scene(_ run: KBathRun, idle: Bool) -> some View {
        if let fixedNow {
            sceneImage(run, now: fixedNow, idle: idle)
        } else {
            TimelineView(.periodic(from: .now, by: animationsAllowed ? 0.05 : 1)) { context in
                sceneImage(run, now: context.date, idle: idle)
            }
        }
    }

    // MARK: - Start

    private var intro: some View {
        VStack(spacing: 10) {
            scene(KBathRun(steps: steps, speed: 1, room: room), idle: true)
            Spacer(minLength: 0)
            KBathPixelText(text: "\(steps.count) Schritte", scale: 3, color: KPix.y)
            Text(isSample
                 ? "Beispielschritte. Es gibt dazu keine echte Aufgabe, deshalb wird nichts abgehakt."
                 : "Zeitraffer: nur ansehen, nichts wird abgehakt. Echte Zeit: Die Szene hakt deine Schritte wirklich ab.")
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .foregroundStyle(kBathColor(KPix.q))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                Button { start(speed: 30) } label: { KBathPixelText(text: "Zeitraffer", scale: 3) }
                    .buttonStyle(KBathButtonStyle(kind: .primary))
                Button { start(speed: 1) } label: { KBathPixelText(text: "Echte Zeit", scale: 3) }
                    .buttonStyle(KBathButtonStyle(kind: .blue))
            }
            .padding(.horizontal, 24)
            Text(isSample ? "Nichts wird gespeichert."
                 : "Echte Zeit startet Einwirk-Timer wie im Fokus, mit den gewohnten Mitteilungen. Zurück nimmt einen Schritt wieder zurück.")
                .font(.footnote)
                .foregroundStyle(kBathColor(KPix.m))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
    }

    // MARK: - Ablauf

    private func running(_ run: KBathRun) -> some View {
        VStack(spacing: 8) {
            if let fixedNow {
                chips(run, now: fixedNow)
            } else {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in chips(run, now: context.date) }
            }
            scene(run, idle: false)
            progress(run)
            if let fixedNow {
                panel(run, now: fixedNow)
            } else {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in panel(run, now: context.date) }
            }
        }
        .task(id: run.currentID) {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                autoAdvance()
            }
        }
    }

    private func chips(_ source: KBathRun, now: Date) -> some View {
        let run = live(source)
        let soaks = run.soaks(now: now)
            .filter { $0.remaining > 0 || $0.hasOpenFollowUp }
            .sorted { $0.remaining < $1.remaining }
        return HStack(spacing: 6) {
            ForEach(soaks.prefix(4)) { soak in
                let ready = soak.remaining <= 0
                HStack(spacing: 6) {
                    KBathIcon(target: soak.target)
                    KBathPixelText(text: ready ? "Jetzt" : clock(soak.remaining), scale: 2)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(KBathFrame(step: 2).fill(kBathColor(ready ? KPix.o : KPix.d)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(soak.target.title): \(ready ? "fertig eingewirkt" : "noch " + clock(soak.remaining))")
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .padding(.horizontal, 14)
    }

    private func progress(_ run: KBathRun) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(run.steps.enumerated()), id: \.element.id) { index, _ in
                let filled = index < run.doneOrder.count
                Rectangle()
                    .fill(kBathColor(filled ? KPix.a : (index == run.doneOrder.count ? KPix.w : KPix.d)))
                    .frame(height: 6)
            }
        }
        .padding(.horizontal, 24)
        .accessibilityElement()
        .accessibilityLabel("\(run.doneOrder.count) von \(run.steps.count) Schritten erledigt")
    }

    private func panel(_ source: KBathRun, now: Date) -> some View {
        let run = live(source)
        return VStack(spacing: 6) {
            Spacer(minLength: 0)
            if run.isFinished {
                KBathPixelText(text: "Geschafft!", scale: 5, color: KPix.y)
                if completedHere {
                    message("✓ Aufgabe abgehakt", color: KPix.y)
                } else {
                    message(run.steps.count == 1 ? "Erledigt." : "\(run.steps.count) Schritte erledigt.", color: KPix.q)
                }
                if let note = openRinse(run) { hint(note, color: KPix.a) }
            } else if let step = run.current {
                KBathPixelText(text: "Schritt \(run.doneOrder.count + 1) von \(run.steps.count)", scale: 2, color: KPix.a)
                Text(step.text)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(5)
                    .minimumScaleFactor(0.55)
                    .padding(.horizontal, 20)
                if step.waitsForScan {
                    hint(run.speed == 1 && sync != nil
                         ? "Scanne den Sticker am Gerät. Der Schritt hakt sich ab, sobald der Timer läuft. Oder tippe auf „Erledigt“."
                         : "Im Zeitraffer wird der Scan gleich simuliert.", color: KPix.a)
                } else if run.isRunning(step.target, now: now) {
                    hint("\(step.target.title) läuft noch. Du musst nicht warten.", color: KPix.q)
                } else if let next = run.readyNext(now: now) {
                    hint("\(next.target.title) ist so weit und kommt als Nächstes.", color: KPix.a)
                } else if let minutes = step.waitMinutes, minutes > 0 {
                    hint("Mit „Erledigt“ starten \(minutes) Minuten Einwirkzeit.", color: KPix.q)
                } else {
                    hint(step.target.title, color: KPix.q)
                }
            } else {
                KBathPixelText(text: "Kurze Pause", scale: 3.5)
                if !run.availableSteps(now: now).isEmpty {
                    message("Jetzt geht es weiter.", color: KPix.a)
                } else if let soak = run.shortestWait(now: now) {
                    message("\(soak.target.title) wirkt noch \(clock(soak.remaining)).", color: KPix.q)
                } else {
                    message("Ein Schritt wartet noch auf einen anderen.", color: KPix.q)
                }
            }
            Spacer(minLength: 0)
            controls(run, now: now)
        }
        .frame(maxHeight: .infinity)
    }

    private func message(_ text: String, color: UInt32) -> some View {
        Text(text)
            .font(.system(size: 18, weight: .semibold, design: .rounded))
            .foregroundStyle(kBathColor(color))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
    }

    private func hint(_ text: String, color: UInt32) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .foregroundStyle(kBathColor(color))
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24)
    }

    private func controls(_ run: KBathRun, now: Date) -> some View {
        VStack(spacing: 8) {
            if run.isFinished {
                Button {
                    completeOnce()
                    onClose()
                } label: { KBathPixelText(text: "Fertig", scale: 3) }
                    .buttonStyle(KBathButtonStyle(kind: .primary))
            } else if run.currentID != nil {
                Button { change { $0.finishCurrent(now: $1) } } label: { KBathPixelText(text: "Erledigt", scale: 3) }
                    .buttonStyle(KBathButtonStyle(kind: .primary))
            } else if !run.availableSteps(now: now).isEmpty {
                Button { change { $0.pick(now: $1) } } label: { KBathPixelText(text: "Weiter", scale: 3) }
                    .buttonStyle(KBathButtonStyle(kind: .primary))
            } else {
                Button { change { $0.releaseNext(now: $1) } } label: { KBathPixelText(text: "Trotzdem weiter", scale: 2) }
                    .buttonStyle(KBathButtonStyle(kind: .blue))
            }
            if let step = run.current, step.isOptional {
                Button {
                    change { $0.skipCurrent(now: $1) }
                    // 2.2: Ist damit alles erledigt, schliesst die Aufgabe direkt ab (Zieleinfahrt).
                    if self.run?.isFinished == true && writes {
                        completeOnce()
                        onClose()
                    }
                } label: { KBathPixelText(text: "Heute nicht nötig", scale: 2, color: KPix.q) }
                    .buttonStyle(KBathButtonStyle(kind: .quiet, height: 42))
            }
            HStack(spacing: 12) {
                if run.isFinished {
                    if !writes {
                        Button { self.run = nil; restStage() } label: { KBathPixelText(text: "Nochmal", scale: 2, color: KPix.q) }
                            .buttonStyle(KBathButtonStyle(kind: .quiet, height: 42))
                    }
                } else {
                    if writes && run.doneOrder.isEmpty {
                        Button { start(speed: 30) } label: { KBathPixelText(text: "Nur ansehen", scale: 2, color: KPix.q) }
                            .buttonStyle(KBathButtonStyle(kind: .quiet, height: 42))
                            .accessibilityHint("Zeitraffer, nichts wird abgehakt")
                    }
                    Button { change { $0.postpone(now: $1) } } label: { KBathPixelText(text: "Später", scale: 2, color: KPix.q) }
                        .buttonStyle(KBathButtonStyle(kind: .quiet, height: 42))
                        .disabled(run.currentID == nil || !run.canPostpone(now: now))
                }
                if !(run.isFinished && completedHere) {
                    Button { change { run, _ in run.undo() } } label: { KBathPixelText(text: "Zurück", scale: 2, color: KPix.q) }
                        .buttonStyle(KBathButtonStyle(kind: .quiet, height: 42))
                        .disabled(!run.canUndo)
                }
            }
        }
        .padding(.horizontal, 24)
    }

    // Eingespruehtes, auf das kein weiterer Schritt wartet.
    private func openRinse(_ run: KBathRun) -> String? {
        let open = run.steps.filter { source in
            (source.waitMinutes ?? 0) > 0 && !run.steps.contains { $0.waitsFor == source.id }
        }
        var names: [String] = []
        for step in open where !names.contains(step.target.title) { names.append(step.target.title) }
        guard !names.isEmpty else { return nil }
        return "Nach dem Einwirken folgt hier kein Schritt: \(names.joined(separator: ", ")). Denk ans Abspülen."
    }

    // MARK: - Aktionen

    private func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func destination(_ run: KBathRun) -> Int {
        if run.isFinished { return KBathSpot.center }
        guard let step = run.current else { return KBathSpot.pause }
        return KBathSpot.of(step.target).stand
    }

    private func start(speed: Double) {
        let now = Date()
        var fresh = KBathRun(steps: steps, speed: speed, now: now, room: room)
        if speed == 1, let sync {
            let state = sync.initial()
            fresh = KBathRun(steps: steps, speed: speed, now: now, room: room,
                             done: state.done, soakStarts: state.soak, released: state.released)
        }
        stage = KBathStage(from: stage.position(now), to: destination(fresh), start: now, animated: animationsAllowed)
        run = fresh
        keepAwake(speed == 1)
        if speed == 1, sync != nil, fresh.isFinished, !fresh.steps.isEmpty { completeOnce() }
    }

    // NFC-Schritt: wartet auf den Scan. Im Zeitraffer wird er nach ein paar Sekunden gespielt.
    private func autoAdvance() {
        guard let current = run, let step = current.current, step.waitsForScan else { return }
        let now = Date()
        if current.speed == 1 {
            guard sync != nil, live(current).scanArrived(now: now) else { return }
            change { $0.finishCurrent(now: $1) }
        } else if now.timeIntervalSince(current.currentSince) > 4 {
            change { run, date in
                run.external[step.target] = KBathExternal(start: date, end: date.addingTimeInterval(150))
                run.finishCurrent(now: date)
            }
        }
    }

    private func restStage() {
        stage = KBathStage(from: KBathSpot.center, to: KBathSpot.center, start: Date(), animated: animationsAllowed)
    }

    private func change(_ edit: (inout KBathRun, Date) -> Void) {
        let now = Date()
        // Schutz vor versehentlichem Doppeltippen.
        guard var updated = run, now.timeIntervalSince(stage.start) > 0.35 else { return }
        let before = updated.doneOrder.count
        let doneBefore = Set(updated.doneOrder)
        let releasedBefore = updated.released
        edit(&updated, now)
        if writes, let sync {
            let doneAfter = Set(updated.doneOrder)
            for id in updated.doneOrder where !doneBefore.contains(id) { sync.markDone(id, updated.soakStart[id] != nil) }
            for id in doneBefore.subtracting(doneAfter) { sync.unmark(id) }
            for id in updated.released.subtracting(releasedBefore) { sync.release(id) }
            for id in releasedBefore.subtracting(updated.released) { sync.unrelease(id) }
        }
        let wasFinished = run?.isFinished == true
        stage = KBathStage(from: stage.position(now), to: destination(updated), start: now, animated: animationsAllowed)
        run = updated
        if hapticsAllowed && updated.doneOrder.count > before { buzz(finished: updated.isFinished) }
        // 2.3: In echter Zeit gilt die Aufgabe sofort als erledigt, sobald der letzte Schritt fertig ist.
        // Schliessen mit X verliert so nichts mehr.
        if updated.isFinished, !wasFinished { completeOnce() }
    }

    private func completeOnce() {
        guard writes, !completedHere else { return }
        completedHere = true
        sync?.complete()
    }

    private func buzz(finished: Bool) {
#if canImport(UIKit)
        if finished {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
#endif
    }

    private func keepAwake(_ on: Bool) {
#if canImport(UIKit)
        UIApplication.shared.isIdleTimerDisabled = on
#endif
    }
}
