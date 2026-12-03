import SwiftUI

// 2.4: Zentrale-Dopamin. Trikot-Duell vor FCN-Spielen, Torjubel bei FCN-Toren,
// und eine kleine Vorschau auf Jetzt, wenn heute oder morgen ein Spiel oder Rennen ist.
// Keine Vereinslogos: Trikots nur in Vereinsfarben und Mustern.

// MARK: - Vereinsfarben

struct NKit: Equatable {
    enum Pattern { case plain, stripes, hoops, sash, halves }
    let main: UInt32
    let accent: UInt32
    let pattern: Pattern
}

enum NKits {
    static let fcn = NKit(main: 0xB01E36, accent: 0x111111, pattern: .plain)

    /// Bekannte Vereine nach Namensteil. Unbekannte bekommen ein neutrales Trikot.
    private static let table: [(String, NKit)] = [
        ("Fürth", NKit(main: 0xFFFFFF, accent: 0x00A650, pattern: .sash)),
        ("Fuerth", NKit(main: 0xFFFFFF, accent: 0x00A650, pattern: .sash)),
        ("Hertha", NKit(main: 0x005CA9, accent: 0xFFFFFF, pattern: .halves)),
        ("Schalke", NKit(main: 0x004D9D, accent: 0xFFFFFF, pattern: .plain)),
        ("Hamburg", NKit(main: 0xFFFFFF, accent: 0x0A3F86, pattern: .plain)),
        ("HSV", NKit(main: 0xFFFFFF, accent: 0x0A3F86, pattern: .plain)),
        ("Köln", NKit(main: 0xFFFFFF, accent: 0xE30613, pattern: .plain)),
        ("Kaiserslautern", NKit(main: 0xE2001A, accent: 0xFFFFFF, pattern: .plain)),
        ("Karlsruhe", NKit(main: 0x0055A4, accent: 0xFFFFFF, pattern: .plain)),
        ("Paderborn", NKit(main: 0x005EA8, accent: 0x111111, pattern: .stripes)),
        ("Darmstadt", NKit(main: 0x004E9E, accent: 0xFFFFFF, pattern: .plain)),
        ("Düsseldorf", NKit(main: 0xE30613, accent: 0xFFFFFF, pattern: .plain)),
        ("Fortuna", NKit(main: 0xE30613, accent: 0xFFFFFF, pattern: .plain)),
        ("Hannover", NKit(main: 0xD40511, accent: 0x111111, pattern: .plain)),
        ("Magdeburg", NKit(main: 0x0055A4, accent: 0xFFFFFF, pattern: .plain)),
        ("Braunschweig", NKit(main: 0xFFD400, accent: 0x0055A4, pattern: .plain)),
        ("Bochum", NKit(main: 0x005CA9, accent: 0xFFFFFF, pattern: .plain)),
        ("Kiel", NKit(main: 0x004B97, accent: 0xE30613, pattern: .plain)),
        ("Elversberg", NKit(main: 0xFFFFFF, accent: 0x111111, pattern: .halves)),
        ("Münster", NKit(main: 0x008D3F, accent: 0xFFFFFF, pattern: .plain)),
        ("Ulm", NKit(main: 0x111111, accent: 0xFFFFFF, pattern: .plain)),
        ("Regensburg", NKit(main: 0xD7141A, accent: 0xFFFFFF, pattern: .plain)),
        ("Dresden", NKit(main: 0xFDCE00, accent: 0x111111, pattern: .plain)),
        ("Bielefeld", NKit(main: 0x005B9F, accent: 0xFFFFFF, pattern: .plain)),
        ("Rostock", NKit(main: 0x004899, accent: 0xFFFFFF, pattern: .plain)),
        ("Saarbrücken", NKit(main: 0x004E9E, accent: 0x111111, pattern: .stripes)),
        ("1860", NKit(main: 0x7AB6E6, accent: 0xFFFFFF, pattern: .plain)),
        ("St. Pauli", NKit(main: 0x6F4E37, accent: 0xFFFFFF, pattern: .plain)),
        ("Heidenheim", NKit(main: 0xE2001A, accent: 0x004B97, pattern: .plain)),
        ("Mainz", NKit(main: 0xC3141E, accent: 0xFFFFFF, pattern: .plain)),
        ("Augsburg", NKit(main: 0xFFFFFF, accent: 0xBA3733, pattern: .hoops)),
        ("Freiburg", NKit(main: 0xE2001A, accent: 0x111111, pattern: .plain)),
        ("Bayern", NKit(main: 0xDC052D, accent: 0xFFFFFF, pattern: .plain)),
        ("Dortmund", NKit(main: 0xFDE100, accent: 0x111111, pattern: .plain)),
        ("Leverkusen", NKit(main: 0x111111, accent: 0xE32221, pattern: .plain)),
        ("Union", NKit(main: 0xEB1923, accent: 0xFFFFFF, pattern: .plain)),
        ("Wolfsburg", NKit(main: 0x65B32E, accent: 0xFFFFFF, pattern: .plain)),
        ("Bremen", NKit(main: 0x1D9053, accent: 0xFFFFFF, pattern: .plain)),
        ("Gladbach", NKit(main: 0xFFFFFF, accent: 0x1E8C3A, pattern: .plain)),
        ("Frankfurt", NKit(main: 0x111111, accent: 0xE1000F, pattern: .plain)),
        ("Stuttgart", NKit(main: 0xFFFFFF, accent: 0xE32219, pattern: .hoops)),
        ("Hoffenheim", NKit(main: 0x1C63B7, accent: 0xFFFFFF, pattern: .plain)),
        ("Leipzig", NKit(main: 0xFFFFFF, accent: 0xDD0741, pattern: .plain)),
        ("Wiesbaden", NKit(main: 0xE30613, accent: 0x111111, pattern: .plain)),
        ("Osnabrück", NKit(main: 0x5B2C83, accent: 0xFFFFFF, pattern: .plain)),
        ("Aue", NKit(main: 0x5F2A84, accent: 0xFFFFFF, pattern: .plain)),
        ("Essen", NKit(main: 0xE30613, accent: 0xFFFFFF, pattern: .plain)),
        ("Duisburg", NKit(main: 0x0055A4, accent: 0xFFFFFF, pattern: .hoops)),
        ("Cottbus", NKit(main: 0xE30613, accent: 0xFFFFFF, pattern: .plain)),
    ]

    static func kit(_ team: String) -> NKit {
        if NClub.isFCN(team) { return fcn }
        return table.first(where: { team.localizedCaseInsensitiveContains($0.0) })?.1
            ?? NKit(main: 0xE6E8EF, accent: 0x3A4257, pattern: .plain)
    }
}

// MARK: - Trikot

struct NJerseyShape: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        var p = Path()
        p.move(to: CGPoint(x: w * 0.36, y: 0))
        p.addQuadCurve(to: CGPoint(x: w * 0.64, y: 0), control: CGPoint(x: w * 0.5, y: h * 0.1))
        p.addLine(to: CGPoint(x: w * 0.86, y: h * 0.06))
        p.addLine(to: CGPoint(x: w, y: h * 0.3))
        p.addLine(to: CGPoint(x: w * 0.84, y: h * 0.4))
        p.addLine(to: CGPoint(x: w * 0.8, y: h * 0.32))
        p.addLine(to: CGPoint(x: w * 0.8, y: h))
        p.addLine(to: CGPoint(x: w * 0.2, y: h))
        p.addLine(to: CGPoint(x: w * 0.2, y: h * 0.32))
        p.addLine(to: CGPoint(x: w * 0.16, y: h * 0.4))
        p.addLine(to: CGPoint(x: 0, y: h * 0.3))
        p.addLine(to: CGPoint(x: w * 0.14, y: h * 0.06))
        p.closeSubpath()
        return p
    }
}

struct NJersey: View {
    let kit: NKit
    var number: String = ""

    var body: some View {
        ZStack {
            NJerseyShape().fill(nColor(kit.main))
            pattern.clipShape(NJerseyShape())
            // Licht von oben links, damit es nach Stoff aussieht
            NJerseyShape().fill(LinearGradient(colors: [.white.opacity(0.28), .clear, .black.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing))
            GeometryReader { g in
                // Kragen und Aermelbuendchen
                Path { p in
                    p.move(to: CGPoint(x: g.size.width * 0.36, y: 0))
                    p.addQuadCurve(to: CGPoint(x: g.size.width * 0.64, y: 0), control: CGPoint(x: g.size.width * 0.5, y: g.size.height * 0.1))
                }
                .stroke(nColor(kit.accent), lineWidth: g.size.width * 0.05)
                if !number.isEmpty {
                    Text(number).font(.system(size: g.size.width * 0.3, weight: .black, design: .rounded))
                        .foregroundStyle(nColor(kit.accent))
                        .frame(width: g.size.width, height: g.size.height * 0.9, alignment: .center)
                        .offset(y: g.size.height * 0.08)
                }
            }
            NJerseyShape().stroke(Color.black.opacity(0.35), lineWidth: 1)
        }
        .aspectRatio(0.95, contentMode: .fit)
        .shadow(color: nColor(kit.main).opacity(0.6), radius: 18, y: 6)
    }

    @ViewBuilder private var pattern: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            switch kit.pattern {
            case .plain: Color.clear
            case .stripes:
                HStack(spacing: w * 0.08) { ForEach(0..<6, id: \.self) { _ in Rectangle().fill(nColor(kit.accent)).frame(width: w * 0.08) } }
                    .frame(width: w, height: h)
            case .hoops:
                VStack(spacing: h * 0.1) { ForEach(0..<5, id: \.self) { _ in Rectangle().fill(nColor(kit.accent)).frame(height: h * 0.1) } }
                    .frame(width: w, height: h).offset(y: h * 0.12)
            case .sash:
                Rectangle().fill(nColor(kit.accent)).frame(width: w * 0.22, height: h * 1.6).rotationEffect(.degrees(-38)).position(x: w * 0.5, y: h * 0.55)
            case .halves:
                HStack(spacing: 0) { Color.clear; nColor(kit.accent) }
            }
        }
    }
}

// MARK: - Duell

/// Zwei Trikots fliegen ein, dazwischen ein pulsierendes VS und der Countdown bis Anpfiff.
struct NJerseyDuel: View {
    @Environment(\.nMotion) private var motion
    let home: String
    let away: String
    let kickoff: Date?
    var compact = false
    @State private var shown = false
    @State private var sparks: Date?

    var body: some View {
        VStack(spacing: compact ? 6 : 12) {
            HStack(alignment: .center, spacing: 0) {
                side(home, from: -1)
                ZStack {
                    Text("VS").font(.system(size: compact ? 22 : 38, weight: .black).width(.expanded)).italic()
                        .foregroundStyle(.white)
                        .shadow(color: nColor(0xFF2D55), radius: 0, x: 2, y: 2)
                        .phaseAnimator(motion.any ? [1.0, 1.12] : [1.0]) { v, s in v.scaleEffect(s) } animation: { _ in .easeInOut(duration: 0.7) }
                    NPixelSparks(trigger: sparks).frame(width: 90, height: 90).allowsHitTesting(false)
                }
                .frame(width: compact ? 56 : 84)
                .opacity(shown ? 1 : 0)
                side(away, from: 1)
            }
            if let kickoff, !compact { countdown(kickoff) }
        }
        .onAppear {
            withAnimation(motion.any ? .spring(response: 0.7, dampingFraction: 0.62).delay(0.15) : nil) { shown = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { sparks = Date() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(home) gegen \(away)" + (kickoff.map { ", Anpfiff " + NFormat.relativeDay($0) + " " + NFormat.time($0) } ?? ""))
    }

    private func side(_ team: String, from dir: CGFloat) -> some View {
        VStack(spacing: 6) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !motion.any)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                NJersey(kit: NKits.kit(team), number: NClub.isFCN(team) ? "1" : "")
                    .rotationEffect(.degrees(motion.any ? sin(t * 1.3 + Double(dir)) * 3 : 0))
                    .offset(y: motion.any ? sin(t * 1.7 + Double(dir) * 2) * 3 : 0)
            }
            .frame(height: compact ? 64 : 120)
            if !compact {
                Text(NClub.short(team).uppercased()).font(.system(size: 18, weight: .heavy).width(.condensed)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity)
        .offset(x: shown ? 0 : dir * 220)
        .rotationEffect(.degrees(shown ? 0 : Double(dir) * 25))
    }

    private func countdown(_ date: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let s = max(0, Int(date.timeIntervalSince(ctx.date)))
            let d = s / 86400, h = s / 3600 % 24, m = s / 60 % 60, sec = s % 60
            HStack(spacing: 6) {
                Text("ANPFIFF IN").font(.system(size: 13, weight: .bold).width(.condensed)).tracking(2).foregroundStyle(nColor(0xF2D9DD))
                Text(s == 0 ? "JETZT" : (d > 0 ? String(format: "%dT %02d:%02d:%02d", d, h, m, sec) : String(format: "%02d:%02d:%02d", h, m, sec)))
                    .font(.system(size: 20, weight: .black, design: .monospaced)).foregroundStyle(.white)
                    .contentTransition(.numericText(countsDown: true))
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Color.black.opacity(0.35), in: Capsule())
            .overlay(Capsule().strokeBorder(nColor(0xFF2D55).opacity(0.6)))
        }
    }
}

// MARK: - Torjubel

struct NGoalRef: Identifiable { let id = UUID(); let score: String }

/// Erscheint, wenn der FCN waehrend eines Live-Spiels ein Tor schiesst.
struct NGoalCelebration: View {
    @Environment(\.nMotion) private var motion
    let score: String
    var close: () -> Void
    @State private var start = Date()
    @State private var pop = false

    var body: some View {
        ZStack {
            // Deckend, damit der Jubel ueberall gleich aussieht
            RadialGradient(colors: [nColor(0x9A1A30), nColor(0x3A0712), nColor(0x0A0204)], center: .center, startRadius: 10, endRadius: 520)
                .ignoresSafeArea()
            VStack { NClubStripes().frame(height: 12); Spacer(); NClubStripes().frame(height: 12) }.ignoresSafeArea()
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !motion.any)) { ctx in
                if let image = confetti(ctx.date.timeIntervalSince(start)) {
                    Image(decorative: image, scale: 1).resizable().interpolation(.none).ignoresSafeArea()
                }
            }
            .allowsHitTesting(false)
            VStack(spacing: 10) {
                NClubStripes().frame(height: 10).frame(maxWidth: 220).clipShape(Capsule())
                Text("TOOOR!").font(.system(size: 76, weight: .black).width(.expanded)).italic()
                    .foregroundStyle(.white)
                    .shadow(color: nColor(0xB01E36), radius: 0, x: 5, y: 5)
                    .scaleEffect(pop ? 1 : 2.4).opacity(pop ? 1 : 0)
                Text(score).font(.system(size: 34, weight: .heavy).width(.compressed)).foregroundStyle(nColor(0xF2D9DD))
                Text("Der Club trifft!").font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(nColor(0xF2D9DD))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { close() }
        .onAppear {
            start = Date()
            NHaptic.heavy()
            NSound.shared.play(.done)
            withAnimation(motion.any ? .spring(response: 0.4, dampingFraction: 0.5) : nil) { pop = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NHaptic.heavy() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { close() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func confetti(_ t: Double) -> CGImage? {
        var b = KPixelBuffer(w: 96, h: 200)
        let colors: [UInt32] = [0xB01E36, 0x111111, 0xFFFFFF, 0xFFD25E, 0xFF2D55]
        for i in 0..<70 {
            let x = KJumpDraw.wrap(Double((i * 37) % 96) + sin(t * 2 + Double(i)) * 6, 96)
            let y = Double((i * 53) % 60) - 60 + t * Double(40 + (i % 5) * 12)
            guard y < 200 else { continue }
            b.fill(Int(x), Int(y), i % 3 == 0 ? 2 : 1, 2, colors[i % colors.count])
        }
        return b.image()
    }
}

// MARK: - Vorschau fuer Jetzt

/// Kleiner Zwischenspeicher, damit Jetzt ohne Zentrale weiss, ob heute oder morgen etwas ansteht.
enum NZentraleCache {
    struct Item: Codable, Equatable {
        enum Kind: String, Codable { case fcn, f1 }
        let kind: Kind
        let title: String
        let home: String
        let away: String
        let date: Date
    }

    private static let key = "kompass.n.zentraleNext.v1"
    private static let stampKey = "kompass.n.zentraleNextStamp.v1"

    static var items: [Item] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([Item].self, from: data) else { return [] }
        return list
    }

    static func store(fcn: FCNMatchResult?, f1: F1CircuitInfo?) {
        var list: [Item] = []
        if let m = fcn { list.append(Item(kind: .fcn, title: "\(NClub.short(m.homeTeam)) – \(NClub.short(m.awayTeam))", home: m.homeTeam, away: m.awayTeam, date: m.date)) }
        if let c = f1, let start = c.raceStart { list.append(Item(kind: .f1, title: c.name, home: "", away: "", date: start)) }
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: stampKey)
        NotificationCenter.default.post(name: changed, object: nil)
    }
    static let changed = Notification.Name("kompass.n.zentraleCacheChanged")

    /// Hoechstens alle sechs Stunden kurz nachladen.
    static func refreshIfNeeded() async {
        let last = UserDefaults.standard.double(forKey: stampKey)
        guard Date().timeIntervalSince1970 - last > 6 * 3600 else { return }
        async let matches = OpenLigaAPI.fetchLastMatches()
        async let circuit = ErgastAPI.fetchNextRaceInfo()
        let m = await matches, c = await circuit
        guard !m.isEmpty || c != nil else { return }
        await MainActor.run { store(fcn: m.first(where: { !$0.isFinished }), f1: c) }
    }

    /// Was heute oder morgen ansteht (und nicht schon laenger als drei Stunden vorbei ist).
    static func soon(now: Date = Date()) -> Item? {
        items.filter { $0.date > now.addingTimeInterval(-3 * 3600) && $0.date < now.addingTimeInterval(36 * 3600) }
            .min { $0.date < $1.date }
    }
}

struct NZentraleSoonCard: View {
    let item: NZentraleCache.Item
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                if item.kind == .fcn {
                    HStack(spacing: -10) {
                        NJersey(kit: NKits.kit(item.home)).frame(height: 40)
                        NJersey(kit: NKits.kit(item.away)).frame(height: 40)
                    }
                    .frame(width: 70)
                } else {
                    HStack(spacing: 4) {
                        ForEach(0..<5, id: \.self) { i in Circle().fill(nColor(0xE10600)).frame(width: 9, height: 9).opacity(0.4 + Double(i) * 0.15) }
                    }
                    .frame(width: 70)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.kind == .fcn ? "DER CLUB" : "FORMEL 1").font(.system(size: 11, weight: .bold).width(.condensed)).tracking(2)
                        .foregroundStyle(item.kind == .fcn ? nColor(0xF2D9DD) : nColor(0xFF6B63))
                    Text(item.title).font(.system(size: 18, weight: .heavy).width(.condensed)).foregroundStyle(.white).lineLimit(1)
                    Text(line).font(.system(size: 13, weight: .semibold)).foregroundStyle(nColor(0xC8C8D2))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(nColor(0x9A9AA6))
            }
            .padding(14)
            .background(
                LinearGradient(colors: item.kind == .fcn ? [nColor(0x8E1B2E), nColor(0x2A0810)] : [nColor(0x24242B), nColor(0x0E0E11)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(alignment: .top) {
                if item.kind == .fcn { NClubStripes().frame(height: 4).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.kind == .fcn ? "Der Club" : "Formel 1"): \(item.title), \(line). Öffnet die Zentrale.")
    }

    private var line: String {
        let rel = NFormat.relativeDay(item.date) + ", " + NFormat.time(item.date)
        return item.date < Date() ? "Läuft gerade" : (item.kind == .fcn ? "Anpfiff " : "Rennen ") + rel
    }
}
