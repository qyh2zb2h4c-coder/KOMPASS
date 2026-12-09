import SwiftUI

// 3.2 Anchor: Spiele in der Zentrale. Kurz, mit Ende, satter Haptik.

// MARK: - Elfmeter

struct NPenaltyGame: View {
    let close: () -> Void
    @State private var aim: CGFloat = 0.5
    @State private var dir: CGFloat = 1
    @State private var shooting = false
    @State private var ballT: CGFloat = 0
    @State private var ballTarget: CGFloat = 0.5
    @State private var keeperDive: CGFloat = 0     // -1 links, 0 Mitte, 1 rechts
    @State private var keeperT: CGFloat = 0
    @State private var keeperHigh = false
    @State private var result: String?
    @State private var goals = 0
    @State private var saves = 0
    @State private var shots = 0
    @State private var net = false
    @State private var confetti = 0
    @AppStorage("kompass.n.elfmeterBest.v1") private var best = 0
    private let round = 5
    private let timer = Timer.publish(every: 1 / 60, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [nColor(0x04130A), nColor(0x0B2E17)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 18) {
                Text("ELFMETER").font(.system(size: 30, weight: .black).width(.expanded)).italic().foregroundStyle(.white).padding(.top, 60)
                HStack(spacing: 6) {
                    ForEach(0..<round, id: \.self) { i in
                        Circle().fill(i < history.count ? (history[i] ? nColor(0x3FB950) : zRed) : zLine)
                            .frame(width: 14, height: 14)
                    }
                }
                GeometryReader { g in
                    let w = g.size.width, h = g.size.height
                    ZStack {
                        // Tor und Netz
                        NNetShape().stroke(Color.white.opacity(0.18), lineWidth: 1)
                            .scaleEffect(x: net ? 1.03 : 1, y: net ? 1.06 : 1)
                            .animation(.spring(response: 0.25, dampingFraction: 0.35), value: net)
                        Path { p in p.move(to: CGPoint(x: 0, y: h)); p.addLine(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: w, y: h)) }
                            .stroke(Color.white, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        // Zielkreis
                        if !shooting {
                            Circle().stroke(zPapaya, lineWidth: 3).frame(width: 30, height: 30)
                                .shadow(color: zPapaya, radius: 8)
                                .position(x: aim * w, y: h * 0.32)
                        }
                        // Torwart
                        NKeeper(armsUp: keeperT > 0.1)
                            .frame(width: 76, height: 110)
                            .rotationEffect(.degrees(Double(keeperDive * 85 * keeperT)), anchor: .bottom)
                            .offset(x: keeperDive * w * 0.3 * keeperT, y: -(keeperHigh ? 40 : 14) * sin(keeperT * .pi * 0.9))
                            .position(x: w / 2, y: h - 55)
                        // Ball
                        if shooting {
                            let start = CGPoint(x: w / 2, y: h + 120), end = CGPoint(x: ballTarget * w, y: h * 0.32)
                            let ctrl = CGPoint(x: (start.x + end.x) / 2, y: -40)
                            let u = ballT, v = 1 - u
                            NBallView(size: 44 - 18 * u, spin: Double(u) * 12)
                                .position(x: v * v * start.x + 2 * v * u * ctrl.x + u * u * end.x,
                                          y: v * v * start.y + 2 * v * u * ctrl.y + u * u * end.y)
                        }
                    }
                }
                .frame(height: 230)
                .padding(.horizontal, 26)
                Text(result ?? "Tippen zum Schießen. Der Torwart ahnt die Ecke.")
                    .font(.system(size: result == nil ? 15 : 26, weight: .black)).italic()
                    .foregroundStyle(result == "TOOOR!" ? zPapaya : .white)
                    .frame(height: 40)
                Text("\(goals) : \(saves)").font(.system(size: 44, weight: .black).width(.condensed)).foregroundStyle(.white).monospacedDigit()
                Text("Bestwert: \(best) von \(round)").font(.system(size: 13)).foregroundStyle(zSub)
                Spacer()
                NPillButton(title: shots >= round ? "Neue Runde" : "Schießen", symbol: "soccerball", darkPill: false) { tap() }
                    .disabled(shooting)
                    .padding(.horizontal, 20).padding(.bottom, 20)
            }
            NConfetti(trigger: confetti).ignoresSafeArea()
            NZenClose(close: close)
        }
        .onReceive(timer) { _ in
            guard !shooting else { return }
            aim += dir * 0.011
            if aim > 0.9 || aim < 0.1 { dir *= -1 }
        }
    }

    @State private var history: [Bool] = []

    private func tap() {
        if shots >= round { goals = 0; saves = 0; shots = 0; history = []; result = nil; return }
        guard !shooting else { return }
        shooting = true; result = nil
        ballTarget = aim; ballT = 0
        let guess: CGFloat = Double.random(in: 0...1) < 0.55 ? (aim < 0.5 ? -1 : 1) : ([-1, 0, 1] as [CGFloat]).randomElement()!
        keeperDive = guess; keeperHigh = Bool.random()
        NHaptic.tap()
        withAnimation(.timingCurve(0.2, 0.75, 0.35, 1, duration: 0.52)) { ballT = 1 }
        withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.6).delay(0.08)) { keeperT = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.52) {
            let keeperX = 0.5 + guess * 0.3
            let saved = abs(keeperX - ballTarget) < 0.17
            shots += 1; history.append(!saved)
            if saved {
                saves += 1; result = "Gehalten!"; NHaptic.heavy()
            } else {
                goals += 1; result = "TOOOR!"; net.toggle(); NHaptic.success(); NZenAudio.shared.play("zen_stadion", volume: 0.4)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { net.toggle() }
            }
            if shots == round {
                if goals > best { best = goals; NZenSieg.play(); confetti += 1 }
                else if goals == round { confetti += 1 }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { keeperT = 0 }
                shooting = false; ballT = 0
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
