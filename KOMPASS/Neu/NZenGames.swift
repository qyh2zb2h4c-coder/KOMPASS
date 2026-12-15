import SwiftUI

// 3.2 Anchor: Spiele in der Zentrale. Kurz, mit Ende, satter Haptik.

// MARK: - Elfmeter

/// Schussarten: platziert (genau), Hammer (schnell, streut, Torwart kommt schwerer ran), Lupfer (hoher Bogen, langsam).
enum NShotKind: String, CaseIterable { case platziert = "Platziert", hammer = "Hammer", lupfer = "Lupfer" }

struct NPenaltyGame: View {
    let close: () -> Void
    @State private var aim = CGPoint(x: 0.5, y: 0.5)      // 0...1 im Tor, y = 0 oben
    @State private var aimed = false
    @State private var kind: NShotKind = .platziert
    @State private var shooting = false
    @State private var ballT: CGFloat = 0
    @State private var target = CGPoint(x: 0.5, y: 0.5)
    @State private var keeperCol: CGFloat = 0              // -1 links, 0 Mitte, 1 rechts
    @State private var keeperHigh = false
    @State private var keeperT: CGFloat = 0
    @State private var result: String?
    @State private var history: [Bool] = []
    @State private var net = false
    @State private var confetti = 0
    @AppStorage("kompass.n.elfmeterBest.v1") private var best = 0
    @State private var ambience = false
    @State private var goalSize = CGSize(width: 320, height: 210)
    private let round = 5
    private var goals: Int { history.filter { $0 }.count }

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [nColor(0x04130A), nColor(0x0B2E17)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("ELFMETER").font(.system(size: 30, weight: .black).width(.expanded)).italic().foregroundStyle(.white).padding(.top, 60)
                HStack(spacing: 6) {
                    ForEach(0..<round, id: \.self) { i in
                        Circle().fill(i < history.count ? (history[i] ? nColor(0x3FB950) : zRed) : zLine).frame(width: 14, height: 14)
                    }
                }
                GeometryReader { g in
                    let w = g.size.width, h = g.size.height
                    ZStack {
                        NNetShape().stroke(Color.white.opacity(0.18), lineWidth: 1)
                            .scaleEffect(x: net ? 1.03 : 1, y: net ? 1.07 : 1, anchor: .top)
                            .animation(.spring(response: 0.22, dampingFraction: 0.3), value: net)
                        // Zonen-Raster dezent, damit man sieht, wohin man zielen kann
                        Path { p in
                            p.move(to: CGPoint(x: w / 3, y: 0)); p.addLine(to: CGPoint(x: w / 3, y: h))
                            p.move(to: CGPoint(x: 2 * w / 3, y: 0)); p.addLine(to: CGPoint(x: 2 * w / 3, y: h))
                            p.move(to: CGPoint(x: 0, y: h / 2)); p.addLine(to: CGPoint(x: w, y: h / 2))
                        }
                        .stroke(Color.white.opacity(0.06), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
                        Path { p in p.move(to: CGPoint(x: 0, y: h)); p.addLine(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: w, y: h)) }
                            .stroke(Color.white, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        if aimed && !shooting {
                            ZStack {
                                Circle().stroke(zPapaya, lineWidth: 3).frame(width: 34, height: 34)
                                Rectangle().fill(zPapaya).frame(width: 2, height: 46)
                                Rectangle().fill(zPapaya).frame(width: 46, height: 2)
                            }
                            .shadow(color: zPapaya, radius: 8)
                            .position(x: aim.x * w, y: aim.y * h)
                            .transition(.scale.combined(with: .opacity))
                        }
                        keeper(w: w, h: h)
                        if shooting { ball(w: w, h: h) }
                    }
                    .contentShape(Rectangle())
                    .onAppear { goalSize = g.size }
                    .onChange(of: g.size) { _, v in goalSize = v }
                    .onTapGesture { loc in
                        guard !shooting, history.count < round else { return }
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
                            aim = CGPoint(x: min(1.1, max(-0.1, loc.x / w)), y: min(1, max(-0.15, loc.y / h))); aimed = true
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                }
                .frame(height: 210)
                .padding(.horizontal, 26)
                Text(result ?? (aimed ? "Schussart wählen und schießen." : "Tippe ins Tor, wohin du schießen willst."))
                    .font(.system(size: result == nil ? 15 : 26, weight: .black)).italic()
                    .foregroundStyle(result == "TOOOR!" ? zPapaya : .white)
                    .frame(height: 36)
                HStack(spacing: 8) {
                    ForEach(NShotKind.allCases, id: \.self) { k in
                        Button { kind = k; NHaptic.tap() } label: {
                            VStack(spacing: 2) {
                                Text(k.rawValue).font(.system(size: 14, weight: .bold))
                                Text(k == .platziert ? "genau" : (k == .hammer ? "schnell, streut" : "hoher Bogen")).font(.system(size: 11))
                                    .foregroundStyle(kind == k ? nColor(0x0B0B0E).opacity(0.7) : zSub)
                            }
                            .frame(maxWidth: .infinity).frame(height: 50)
                            .foregroundStyle(kind == k ? nColor(0x0B0B0E) : .white)
                            .background(kind == k ? Color.white : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                Text("\(goals) : \(history.count - goals)").font(.system(size: 40, weight: .black).width(.condensed)).foregroundStyle(.white).monospacedDigit()
                Text("Bestwert: \(best) von \(round)").font(.system(size: 13)).foregroundStyle(zSub)
                Spacer(minLength: 0)
                NPillButton(title: history.count >= round ? "Neue Runde" : "Schießen", symbol: "soccerball", darkPill: false) { shoot() }
                    .disabled(shooting || (!aimed && history.count < round))
                    .opacity(!aimed && history.count < round ? 0.5 : 1)
                    .padding(.horizontal, 20).padding(.bottom, 20)
            }
            NConfetti(trigger: confetti).ignoresSafeArea()
            NZenClose(close: close)
        }
        .onAppear {
            if !NZenAudio.shared.isLooping("zen_stadion") { ambience = true; NZenAudio.shared.loop("zen_stadion", on: true, volume: 0.22) }
        }
        .onDisappear { if ambience { NZenAudio.shared.loop("zen_stadion", on: false, volume: 0) } }
    }

    // Torwart: springt in eine der sechs Zonen (links/Mitte/rechts, unten/oben).
    // Fix (Backlog 3.2.1): Pose und Trefferpruefung kommen aus derselben Rechnung (keeperPose),
    // damit jeder Koerperteil, der sichtbar am Ball ist, auch wirklich haelt.
    private struct KeeperPose { var dx: CGFloat; var up: CGFloat; var angle: Double; var sx: CGFloat; var sy: CGFloat }

    private func keeperPose(t: CGFloat) -> KeeperPose {
        let t = min(1, max(0, t))
        let side = keeperCol != 0
        // Die Fuesse bleiben nah an der Mitte, der Koerper streckt sich zur Seite ins Eck.
        let dx = keeperCol * 0.14 * t
        let lift: CGFloat = keeperHigh ? (side ? 80 : 62) : (side ? 4 : 0)
        let up = lift * sin(t * .pi / 2)
        let angle = Double(keeperCol) * (keeperHigh ? 50 : 72) * Double(t)
        let squat = !side && !keeperHigh
        return KeeperPose(dx: dx, up: up, angle: angle, sx: squat ? 1 + 0.25 * t : 1, sy: squat ? 1 - 0.18 * t : 1)
    }

    private func keeper(w: CGFloat, h: CGFloat) -> some View {
        let pose = keeperPose(t: keeperT)
        return NKeeper(armsUp: keeperT > 0.1 && (keeperHigh || keeperCol != 0))
            .frame(width: 78, height: 112)
            .scaleEffect(x: pose.sx, y: pose.sy, anchor: .bottom)
            .rotationEffect(.degrees(pose.angle), anchor: .bottom)
            .offset(x: pose.dx * w, y: -pose.up)
            .position(x: w / 2, y: h - 56)
    }

    /// Koerper des Torwarts als Kreise (Kopf, Rumpf, Beine, Arme, Handschuhe) in der Endpose,
    /// in Tor-Pixeln. Gleiche Masse wie NKeeper (64 x 92 Einheiten auf 78 x 112 Punkte).
    private func keeperBody(w: CGFloat, h: CGFloat) -> [(CGPoint, CGFloat, Bool)] {
        let pose = keeperPose(t: 1)
        let ux: CGFloat = 78 / 64, uy: CGFloat = 112 / 92
        let armsUp = keeperHigh || keeperCol != 0
        let handY: CGFloat = (armsUp ? 4 : 30) + 8
        var parts: [(CGFloat, CGFloat, CGFloat, Bool)] = [(32, 22, 10, false)]               // Kopf
        for y in stride(from: CGFloat(36), through: 62, by: 8) {                              // Rumpf
            for x in [CGFloat(22), 32, 42] { parts.append((x, y, 8, false)) }
        }
        for y in [CGFloat(68), 78, 88] { parts.append((24, y, 6, false)); parts.append((40, y, 6, false)) }   // Beine
        for (sx, hx) in [(CGFloat(20), CGFloat(4)), (CGFloat(44), CGFloat(60))] {                 // Arme
            for k in 1...3 {
                let f = CGFloat(k) / 4
                parts.append((sx + (hx - sx) * f, 38 + (handY - 38) * f, 6, false))
            }
            parts.append((hx, handY, 9, true))                                                // Handschuh
        }
        let rad = pose.angle * .pi / 180
        let c = CGFloat(cos(rad)), sn = CGFloat(sin(rad))
        // Rahmen 78 x 112, Drehpunkt unten Mitte, Rahmenmitte bei (w/2 + dx, h - 56 - up)
        let foot = CGPoint(x: w / 2 + pose.dx * w, y: h - pose.up)
        return parts.map { part in
            let lx = (part.0 * ux - 39) * pose.sx, ly = (part.1 * uy - 112) * pose.sy
            let p = CGPoint(x: foot.x + c * lx - sn * ly, y: foot.y + sn * lx + c * ly)
            return (p, part.2 * ux, part.3)
        }
    }

    /// Haelt der Torwart den Ball? 0 = vorbei, 1 = Koerper, 2 = Handschuh.
    private func keeperTouch(_ ball: CGPoint, w: CGFloat, h: CGFloat) -> Int {
        let ballRadius: CGFloat = 13
        var best = 0
        for (p, r, glove) in keeperBody(w: w, h: h) where hypot(ball.x - p.x, ball.y - p.y) < r + ballRadius * 0.85 {
            best = max(best, glove ? 2 : 1)
        }
        return best
    }

    private func ball(w: CGFloat, h: CGFloat) -> some View {
        let start = CGPoint(x: w / 2, y: h + 130), end = CGPoint(x: target.x * w, y: target.y * h)
        let arc: CGFloat = kind == .lupfer ? -170 : (kind == .hammer ? end.y - 10 : -40)
        let ctrl = CGPoint(x: (start.x + end.x) / 2, y: min(arc, end.y))
        let u = ballT, v = 1 - u
        return NBallView(size: 46 - 20 * u, spin: Double(u) * (kind == .hammer ? 20 : 10))
            .position(x: v * v * start.x + 2 * v * u * ctrl.x + u * u * end.x,
                      y: v * v * start.y + 2 * v * u * ctrl.y + u * u * end.y)
    }

    private func zone(_ p: CGPoint) -> (Int, Bool) { (p.x < 1 / 3 ? -1 : (p.x > 2 / 3 ? 1 : 0), p.y < 0.5) }

    private func shoot() {
        if history.count >= round { history = []; result = nil; aimed = false; return }
        guard aimed, !shooting else { return }
        shooting = true; result = nil
        // Streuung je nach Schussart
        let spread: CGFloat = kind == .hammer ? 0.09 : (kind == .platziert ? 0.035 : 0.05)
        target = CGPoint(x: aim.x + .random(in: -spread...spread), y: aim.y + .random(in: -spread...spread))
        // Torwart entscheidet: ahnt oft die Seite, beim Lupfer springt er meist tief
        let (bc, _) = zone(target)
        let guessCol: Int = Double.random(in: 0...1) < 0.5 ? bc : [-1, 0, 1].randomElement()!
        keeperCol = CGFloat(guessCol)
        keeperHigh = kind == .lupfer ? Double.random(in: 0...1) < 0.3 : Bool.random()
        let duration = kind == .hammer ? 0.32 : (kind == .platziert ? 0.5 : 0.85)
        NZenAudio.shared.play("zen_schuss")
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        withAnimation(.timingCurve(0.2, 0.75, 0.35, 1, duration: duration)) { ballT = 1 }
        withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.55).delay(kind == .hammer ? 0.05 : 0.12)) { keeperT = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            let x = target.x, y = target.y
            let postBand: CGFloat = 0.045
            let outside = x < -0.02 || x > 1.02 || y < -0.04
            let post = !outside && (abs(x) < postBand || abs(x - 1) < postBand || abs(y) < postBand)
            var goal = false
            if outside {
                result = y < 0 ? "Drüber!" : "Daneben!"; NZenAudio.shared.play("zen_oh", volume: 0.9)
            } else if post {
                result = (abs(y) < postBand ? "Latte!" : "Pfosten!"); NZenAudio.shared.play("zen_pfosten"); NZenAudio.shared.play("zen_oh", volume: 0.8); NHaptic.heavy()
            } else {
                // Jeder Koerperteil zaehlt. Ein Hammer kann nur durch die Handschuhe durchrutschen.
                let touch = keeperTouch(CGPoint(x: x * goalSize.width, y: y * goalSize.height), w: goalSize.width, h: goalSize.height)
                let saved = touch == 2 ? (kind != .hammer || Double.random(in: 0...1) < 0.7) : touch == 1
                if saved {
                    result = "Gehalten!"; NZenAudio.shared.play("zen_parade"); NZenAudio.shared.play("zen_oh", volume: 0.7); NHaptic.heavy()
                } else {
                    goal = true; result = "TOOOR!"; net.toggle(); NHaptic.success(); NZenAudio.shared.play("zen_tor")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { net.toggle() }
                }
            }
            history.append(goal)
            if history.count == round {
                if goals > best { best = goals; NZenSieg.play(); confetti += 1 }
                else if goals == round { confetti += 1 }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { keeperT = 0 }
                shooting = false; ballT = 0; aimed = false
            }
        }
    }
}

struct NNetShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        stride(from: 0, through: rect.width, by: 14).forEach { x in p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: rect.height)) }
        stride(from: 0, through: rect.height, by: 14).forEach { y in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: rect.width, y: y)) }
        return p
    }
}

struct NKeeper: View {
    var armsUp: Bool
    var body: some View {
        Canvas { g, s in
            let sx = s.width / 64, sy = s.height / 92
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x * sx, y: y * sy, width: w * sx, height: h * sy) }
            g.fill(Path(roundedRect: r(20, 62, 9, 28), cornerRadius: 4), with: .color(nColor(0x111111)))
            g.fill(Path(roundedRect: r(35, 62, 9, 28), cornerRadius: 4), with: .color(nColor(0x111111)))
            var body = Path(); body.move(to: CGPoint(x: 18 * sx, y: 34 * sy)); body.addQuadCurve(to: CGPoint(x: 46 * sx, y: 34 * sy), control: CGPoint(x: 32 * sx, y: 28 * sy))
            body.addLine(to: CGPoint(x: 48 * sx, y: 64 * sy)); body.addLine(to: CGPoint(x: 16 * sx, y: 64 * sy)); body.closeSubpath()
            g.fill(body, with: .color(zPapaya))
            g.fill(Path(r(18, 46, 28, 6)), with: .color(nColor(0x16181D)))
            let armY: CGFloat = armsUp ? 4 : 30
            for (ax, hx) in [(CGFloat(4), CGFloat(4)), (CGFloat(51), CGFloat(60))] {
                var arm = Path(); arm.move(to: CGPoint(x: (ax < 30 ? 20 : 44) * sx, y: 38 * sy)); arm.addLine(to: CGPoint(x: hx * sx, y: (armY + 8) * sy))
                g.stroke(arm, with: .color(zPapaya), style: StrokeStyle(lineWidth: 9 * sx, lineCap: .round))
                g.fill(Path(ellipseIn: r(hx - 6, armY + 2, 12, 12)), with: .color(nColor(0xF4F6F8)))
                g.stroke(Path(ellipseIn: r(hx - 6, armY + 2, 12, 12)), with: .color(nColor(0x1F7A3A)), lineWidth: 2)
            }
            g.fill(Path(ellipseIn: r(23, 13, 18, 18)), with: .color(nColor(0xFFD2A8)))
            g.fill(Path(r(23, 12, 18, 6)), with: .color(nColor(0x2A1A10)))
        }
    }
}

struct NBallView: View {
    var size: CGFloat
    var spin: Double
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [.white, nColor(0xE8EBF0), nColor(0x8E95A2)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: size * 0.6))
            ForEach(0..<5, id: \.self) { i in
                let a = Double(i) * 1.2566 + spin
                NPentagon().fill(nColor(0x15161A))
                    .frame(width: size * 0.26, height: size * 0.26)
                    .offset(x: CGFloat(cos(a)) * size * 0.3, y: CGFloat(sin(a)) * size * 0.3)
                    .opacity(cos(a) > -0.3 ? 1 : 0.3)
            }
            NPentagon().fill(nColor(0x15161A)).frame(width: size * 0.3, height: size * 0.3).rotationEffect(.radians(spin))
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .shadow(color: .black.opacity(0.4), radius: 6, y: 4)
    }
}

struct NPentagon: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        for k in 0..<5 {
            let a = Double(k) * 2 * .pi / 5 - .pi / 2
            let pt = CGPoint(x: rect.midX + CGFloat(cos(a)) * rect.width / 2, y: rect.midY + CGFloat(sin(a)) * rect.height / 2)
            k == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath(); return p
    }
}

// MARK: - Worträtsel (eins pro Tag, 6 Versuche)

struct NWordGame: View {
    let close: () -> Void
    @AppStorage("kompass.n.wortDay.v1") private var savedDay = ""
    @AppStorage("kompass.n.wortGuesses.v1") private var savedGuesses = ""
    @AppStorage("kompass.n.wortStats.v1") private var stats = ""   // "gespielt,gewonnen"
    @State private var guesses: [String] = []
    @State private var current = ""
    @State private var shake = false
    @State private var flip = -1
    @State private var confetti = 0
    @State private var message: String?

    static var solution: String {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return words[(day * 7919) % words.count]
    }
    static var solvedToday: Bool {
        UserDefaults.standard.string(forKey: "kompass.n.wortDay.v1") == AppState.dayString(Date())
            && (UserDefaults.standard.string(forKey: "kompass.n.wortGuesses.v1") ?? "").split(separator: ",").last.map(String.init) == solution
    }
    private var done: Bool { guesses.last == Self.solution || guesses.count >= 6 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            nColor(0x0B0B0E).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("WORTRÄTSEL").font(.system(size: 28, weight: .black).width(.expanded)).italic().foregroundStyle(.white).padding(.top, 60)
                Text("Finde das Wort mit 5 Buchstaben. Ein neues gibt es morgen.").font(.system(size: 13)).foregroundStyle(zSub)
                VStack(spacing: 6) {
                    ForEach(0..<6, id: \.self) { row in
                        HStack(spacing: 6) {
                            ForEach(0..<5, id: \.self) { col in cell(row, col) }
                        }
                        .offset(x: row == guesses.count && shake ? -8 : 0)
                        .animation(row == guesses.count ? .spring(response: 0.08, dampingFraction: 0.2).repeatCount(3) : nil, value: shake)
                    }
                }
                .padding(.top, 6)
                Text(message ?? " ").font(.system(size: 18, weight: .bold)).foregroundStyle(zPapaya).frame(height: 26)
                Spacer(minLength: 0)
                keyboard
            }
            .padding(.horizontal, 12)
            NConfetti(trigger: confetti).ignoresSafeArea()
            NZenClose(close: close)
        }
        .onAppear(perform: load)
    }

    private func letter(_ row: Int, _ col: Int) -> String {
        if row < guesses.count { return String(Array(guesses[row])[col]) }
        if row == guesses.count, col < current.count { return String(Array(current)[col]) }
        return ""
    }

    private func state(_ guess: String) -> [Int] { // 2 richtig, 1 falscher Platz, 0 nicht drin
        let sol = Array(Self.solution), g = Array(guess)
        var res = Array(repeating: 0, count: 5), left: [Character: Int] = [:]
        for i in 0..<5 { if g[i] == sol[i] { res[i] = 2 } else { left[sol[i], default: 0] += 1 } }
        for i in 0..<5 where res[i] == 0 { if let n = left[g[i]], n > 0 { res[i] = 1; left[g[i]] = n - 1 } }
        return res
    }

    private func color(_ s: Int) -> Color { s == 2 ? nColor(0x3FB950) : (s == 1 ? nColor(0xD4A72C) : nColor(0x3A3A42)) }

    private func cell(_ row: Int, _ col: Int) -> some View {
        let l = letter(row, col)
        let revealed = row < guesses.count && (row < guesses.count - 1 || flip < 0 || col <= flip)
        let s = row < guesses.count ? state(guesses[row])[col] : -1
        return Text(l).font(.system(size: 26, weight: .black)).foregroundStyle(.white)
            .frame(width: 54, height: 54)
            .background(revealed ? color(s) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(revealed ? .clear : (l.isEmpty ? zLine : zSub), lineWidth: 2))
            .rotation3DEffect(.degrees(revealed ? 0 : (row == guesses.count - 1 && flip >= 0 ? 90 : 0)), axis: (1, 0, 0))
            .scaleEffect(row == guesses.count && !l.isEmpty && col == current.count - 1 ? 1.08 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: current)
    }

    private var keyboard: some View {
        let rows = ["QWERTZUIOP", "ASDFGHJKL", "YXCVBNM"]
        var known: [Character: Int] = [:]
        for g in guesses { for (c, s) in zip(g, state(g)) { known[c] = max(known[c] ?? -1, s) } }
        return VStack(spacing: 7) {
            ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                HStack(spacing: 5) {
                    if idx == 2 { key("⏎", wide: true, tint: zPapaya) { enter() } }
                    ForEach(Array(row), id: \.self) { c in
                        key(String(c), tint: known[c].map { color($0) } ?? nColor(0x55555F)) { type(c) }
                    }
                    if idx == 2 { key("⌫", wide: true, tint: nColor(0x55555F)) { if !current.isEmpty { current.removeLast(); NHaptic.tap() } } }
                }
            }
        }
        .disabled(done)
        .padding(.bottom, 10)
    }

    private func key(_ label: String, wide: Bool = false, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                .frame(width: wide ? 50 : 31, height: 50)
                .background(tint, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(NPressStyle())
    }

    private func type(_ c: Character) {
        guard current.count < 5 else { return }
        current.append(c); UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func enter() {
        guard current.count == 5 else { shake.toggle(); NHaptic.heavy(); message = "Zu kurz"; return }
        guesses.append(current); current = ""; message = nil
        save()
        flip = 0
        for i in 1...5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.22) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { flip = i == 5 ? -1 : i }
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                if i == 5 { finishCheck() }
            }
        }
    }

    private func finishCheck() {
        if guesses.last == Self.solution {
            let lines = ["Genial!", "Großartig!", "Stark!", "Sehr gut!", "Gut!", "Knapp!"]
            message = lines[min(guesses.count - 1, 5)]
            confetti += 1; NZenSieg.play(); bump(won: true)
        } else if guesses.count >= 6 {
            message = "Es war: \(Self.solution)"; NHaptic.heavy(); bump(won: false)
        }
    }

    private func bump(won: Bool) {
        let p = stats.split(separator: ",").compactMap { Int($0) }
        let played = (p.first ?? 0) + 1, wins = (p.count > 1 ? p[1] : 0) + (won ? 1 : 0)
        stats = "\(played),\(wins)"
    }

    private func load() {
        let today = AppState.dayString(Date())
        if savedDay == today { guesses = savedGuesses.split(separator: ",").map(String.init).filter { $0.count == 5 } }
        else { guesses = [] }
        if done { message = guesses.last == Self.solution ? "Heute gelöst. Morgen gibt's ein neues." : "Es war: \(Self.solution)" }
    }

    private func save() {
        savedDay = AppState.dayString(Date())
        savedGuesses = guesses.joined(separator: ",")
    }

    // Eigene Liste echter deutscher Woerter mit 5 Buchstaben, ohne Umlaute und ß.
    static let words: [String] = [
        "ABEND", "ADLER", "ALARM", "ANGEL", "ANGST", "ANKER", "APFEL", "APRIL", "ARENA", "ATLAS", "AUGEN", "BACKE", "BANDE", "BASIS", "BAUCH", "BEERE",
        "BERGE", "BESEN", "BETON", "BIENE", "BIRKE", "BIRNE", "BLATT", "BLECH", "BLICK", "BLITZ", "BLOND", "BLUME", "BODEN", "BOHNE", "BONUS", "BOXEN",
        "BRAUT", "BREIT", "BRIEF", "BRUST", "BUCHT", "BUSCH", "CHAOS", "CLOWN", "DAMPF", "DATEN", "DAUER", "DECKE", "DISCO", "DRAHT", "ECKEN", "EIMER",
        "EISEN", "ENGEL", "ENKEL", "ERBSE", "ERNTE", "ESSIG", "ETAGE", "FABEL", "FADEN", "FALKE", "FALTE", "FARBE", "FEDER", "FEIER", "FESTE", "FEUER",
        "FIGUR", "FILME", "FIRMA", "FISCH", "FLACH", "FLECK", "FOLIE", "FORUM", "FOTOS", "FRIST", "FUCHS", "FUNKE", "GABEL", "GASSE", "GEIGE", "GEIST",
        "GENIE", "GLANZ", "GLATT", "GLEIS", "GNADE", "GRILL", "GRUBE", "GURKE", "HAFEN", "HAFER", "HAGEL", "HAKEN", "HALLE", "HANDY", "HARFE", "HASEN",
        "HEBEL", "HECKE", "HERDE", "HEXEN", "HILFE", "HIRTE", "HOBEL", "HONIG", "HOSEN", "HOTEL", "HUMOR", "IDEAL", "IMKER", "INDEX", "INSEL", "JACKE",
        "JUBEL", "JUNGE", "KABEL", "KADER", "KAKAO", "KAMEL", "KANAL", "KANNE", "KANTE", "KAPPE", "KARTE", "KASSE", "KATZE", "KEGEL", "KEHLE", "KEKSE",
        "KELCH", "KELLE", "KERZE", "KETTE", "KIOSK", "KISTE", "KLAGE", "KLANG", "KLEID", "KLIMA", "KNALL", "KNAUF", "KNOPF", "KOHLE", "KOMET", "KRAFT",
        "KRANZ", "KREIS", "KREUZ", "KRONE", "KUGEL", "KUNST", "KURVE", "LACHS", "LADEN", "LAGER", "LAMPE", "LANZE", "LASER", "LATTE", "LAUCH", "LEBEN",
        "LEDER", "LEHRE", "LEINE", "LESEN", "LICHT", "LIEBE", "LIMIT", "LINIE", "LINSE", "LISTE", "LOGIK", "LOTTO", "LUCHS", "MAGEN", "MANGO", "MARKT",
        "MASKE", "MAUER", "MEISE", "MENGE", "MESSE", "METER", "MIETE", "MILCH", "MINZE", "MIXER", "MONAT", "MOTOR", "MOTTE", "MOTTO", "MUSIK", "MUTIG",
        "NABEL", "NACHT", "NADEL", "NAGEL", "NARBE", "NATUR", "NEBEL", "NEFFE", "NELKE", "NOTIZ", "NUDEL", "OLIVE", "ONKEL", "ORDEN", "ORGEL", "OZEAN",
        "PAKET", "PALME", "PANDA", "PANIK", "PAPST", "PARTY", "PAUSE", "PEDAL", "PERLE", "PFAHL", "PFAND", "PFEIL", "PFERD", "PFIFF", "PFLUG", "PHASE",
        "PILOT", "PILZE", "PISTE", "PIZZA", "PLANE", "PLATZ", "POKAL", "PREIS", "PRINZ", "PROBE", "PUDEL", "PUNKT", "PUPPE", "QUARK", "QUOTE", "RABEN",
        "RADAR", "RAMPE", "RANKE", "RASEN", "RATTE", "RAUCH", "RAUPE", "REGAL", "REGEN", "REIHE", "REISE", "RINDE", "RINGE", "ROBBE", "ROLLE", "ROSEN",
        "RUDER", "RUHIG", "RUNDE", "SAHNE", "SAITE", "SALAT", "SALBE", "SAMEN", "SAUNA", "SCHAF", "SEELE", "SEGEL", "SEIFE", "SEITE", "SENSE", "SERIE",
        "SIRUP", "SOCKE", "SONDE", "SONNE", "SORTE", "SPATZ", "SPECK", "SPIEL", "SPION", "SPORT", "SPRAY", "STAAT", "STADT", "STAHL", "STALL", "STAMM",
        "STARK", "STAUB", "STEIN", "STERN", "STIEL", "STIFT", "STOFF", "STOLZ", "STROH", "STROM", "STUBE", "STUFE", "STUHL", "STURM", "SUMPF", "SUPPE",
        "SZENE", "TAFEL", "TANGO", "TANNE", "TANTE", "TASSE", "TASTE", "TAUBE", "TEICH", "TEMPO", "THEMA", "TIGER", "TINTE", "TISCH", "TITEL", "TOAST",
        "TORTE", "TRAUM", "TREND", "TREUE", "TRUHE", "TULPE", "TURBO", "VILLA", "VIRUS", "VOGEL", "WAAGE", "WACHS", "WAGEN", "WANNE", "WANZE", "WAREN",
        "WEIDE", "WELLE", "WESPE", "WESTE", "WIESE", "WITZE", "WOCHE", "WOLKE", "WURST", "ZANGE", "ZEBRA", "ZIEGE", "ZWERG", "ZWIRN",
    ]
}
