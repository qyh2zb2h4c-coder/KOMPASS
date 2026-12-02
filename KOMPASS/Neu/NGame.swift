import SwiftUI

// 2.2: Jump'n'Run auf "Jetzt". Die Figur laeuft im Loop durch das Level des Tages und
// macht dabei Parkour: Salto, Doppelsalto, Schraube, Rad, Hechtsprung, Wandlauf, Rutschen.
// Schritt erledigt: Haekchen-Block, Diamant. Aufgabe erledigt: Zieltor, naechstes Level.
// Letzte Aufgabe: Boss-Arena. Der Boss greift an, jeder Schritt ist ein Treffer.
// Alles geschafft: Lagerfeuer. Die 8-Bit-Szenen zum Abarbeiten bleiben davon unberuehrt.

final class NGameEngine {
    enum Kind { case crate, stack, bug, pit, bar, wall, tall, post, block, gemfly, gem, shot, pillow, zzz }
    enum Style { case plain, tuck, layout, dive, screw, double, wheel }
    enum Phase { case run, portal, enter, wipe, boss, finishing, bossDie, bossGone, rest }
    enum Motion { case full, soft, off }

    struct Obj {
        var kind: Kind; var x: Double; var y: Double; var w = 8.0; var h = 8.0
        var hit = false; var vx = 0.0; var vy = 0.0; var life = 0; var bump = 0; var phase = 0; var wide = false; var last = false; var dead = false; var id = 0
    }
    struct Part { var x, y, vx, vy: Double; var life: Int; var color: UInt32; var g = 0.08; var bounce: Double? = nil }
    struct Word { let text: String; let x: Double; let y: Double; var t = 0; let color: UInt32 }

    // Zustand
    private(set) var level = -1
    private(set) var total = 0
    private(set) var phase: Phase = .run
    private var t = 0
    private var scroll = 0.0
    private var objs: [Obj] = []
    private var parts: [Part] = []
    private var words: [Word] = []
    private var next = 50
    private var freeze = 0, shake = 0, slow = 0, flash = 0
    private var portalX: Double?
    private var enterT = 0
    private var wipe = 0
    private var wipeTarget: Int?
    private var lastBoost: Date?
    private var lastTime: Date?
    private var seed: UInt64 = 0x9E3779B97F4A7C15
    private var nextID = 1
    private var w = 131, gy = 98

    // Figur
    private var hx = 30.0, hy0 = 0.0, vy = 0.0, air = false, style: Style = .plain, rot = 0.0, spin = 0.0, airT = 0, dur = 30.0
    private var slide = 0, crouch = 0, pending: (Double, Style)?, land = 0, roll = 0, mirror = false, dash = 0.0, backflip = false
    private var wallObj: Int?, wallT = 0, fallFrom = 0.0, scale = 1.0, hidden = false, cheer = false
    private var scarf: [(x: Double, y: Double)] = Array(repeating: (x: 30.0, y: 80.0), count: 6)

    // Boss
    private var bossX = 93.0, bossHP = 1, bossMax = 1, bossFlash = 0, bossDying = 0, bossKnock = 0.0, bossCool = 120, bossBob = 0.0

    var motion: Motion = .full
    /// Schalfarbe.
    static var scarfColors: (UInt32, UInt32) = (0xFF3B5C, 0xC8264A)
    /// 2.3.1: Freigeschaltete Moves (Stufen). Leer = nur Laufen, Springen, Rutschen, Wandlauf.
    static var moves: Set<String> = ["salto", "hecht", "rolle", "rad", "schraube", "doppel"]
    private func has(_ m: String) -> Bool { Self.moves.contains(m) }
    private var speed: Double { motion == .off ? 0 : (motion == .soft ? 0.35 : 0.75) }
    private var fancy: Bool { motion == .full }

    private func rnd() -> Double {
        seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
        return Double(seed % 10_000) / 10_000
    }

    private var mode: KJumpTheme.Mode { KJumpTheme.mode(level: level, total: total) }

    // MARK: Abgleich mit den echten Aufgaben

    func sync(done: Int, total newTotal: Int, boosts: [Date], bossHP hp: Int, bossMax mx: Int) {
        let oldTotal = total
        total = newTotal
        bossMax = max(1, mx)
        if level < 0 {
            level = done
            lastBoost = boosts.last
            setup()
            bossHP = max(1, min(hp, bossMax))
            return
        }
        if done < level {
            level = done; setup()
        } else if done > level, wipeTarget == nil {
            if phase == .boss || KJumpTheme.mode(level: level, total: max(oldTotal, level + 1)) == .boss {
                bossHP = 0
                objs.append(Obj(kind: .shot, x: hx + 8, y: Double(gy - 26), w: 5, h: 5, last: true))
                phase = .finishing
            } else if phase == .run || phase == .rest {
                objs.removeAll { $0.kind != .gemfly }
                portalX = speed == 0 ? hx + 30 : hx + 56
                phase = .portal
            }
            wipeTarget = done
        } else if wipeTarget == nil, oldTotal != newTotal {
            let was = KJumpTheme.mode(level: level, total: oldTotal), now = KJumpTheme.mode(level: level, total: newTotal)
            if was != now { wipeTarget = level; wipe = 1; phase = .wipe }
        }
        if let last = boosts.last, last != lastBoost {
            lastBoost = last
            if Date().timeIntervalSince(last) < 3 { step() }
        }
        if phase == .boss || phase == .run { bossHP = max(1, min(hp, bossMax)) }
    }

    private func setup() {
        hx = 30; hy0 = 0; vy = 0; air = false; rot = 0; spin = 0; slide = 0; crouch = 0; pending = nil; land = 0; roll = 0
        wallObj = nil; scale = 1; hidden = false; cheer = false; dash = 0; backflip = false; mirror = false
        objs = []; portalX = nil; next = 60; bossDying = 0; bossFlash = 0; bossKnock = 0
        switch mode {
        case .rest: phase = .rest; hx = Double(w) / 2 - 26
        case .boss: phase = .boss; hx = 24; bossCool = 90
        case .level: phase = .run
        }
    }

    private func step() {
        if phase == .boss {
            objs.append(Obj(kind: .shot, x: hx + 8, y: Double(gy - 26), w: 5, h: 5))
            jump(-3.2, fancy ? .tuck : .plain)
        } else if phase == .run {
            objs.removeAll { $0.kind != .gemfly && $0.kind != .block && $0.x + $0.w > hx - 4 && $0.x < hx + 40 }
            wallObj = nil
            objs.append(Obj(kind: .block, x: speed == 0 ? hx + 1 : Double(w + 2), y: Double(gy - 44)))
            next = max(next, 90)
        }
    }

    private func say(_ text: String, _ x: Double, _ y: Double, _ color: UInt32 = 0xFFD25E) {
        guard fancy else { return }
        words.append(Word(text: text, x: x, y: y, color: color))
    }

    private func burst(_ x: Double, _ y: Double, _ colors: [UInt32], _ n: Int, v: Double = 1, up: Double = 1, g: Double = 0.08) {
        guard motion != .off else { return }
        let count = motion == .soft ? (n + 1) / 2 : n
        for i in 0..<count {
            let a = rnd() * .pi * 2, s = v * (0.5 + rnd() * 1.4)
            parts.append(Part(x: x, y: y, vx: cos(a) * s, vy: sin(a) * s - up, life: 25 + Int(rnd() * 25), color: colors[i % colors.count], g: g))
        }
    }

    private func flip() -> Style {
        guard fancy, has("salto") else { return .plain }
        let r = rnd()
        if r < 0.8 && r >= 0.6 && has("schraube") { return .screw }
        if r >= 0.8 && has("doppel") { return .double }
        return r < 0.45 ? .tuck : .layout
    }

    private func jump(_ v: Double, _ s: Style) {
        guard !air && crouch == 0 && wallObj == nil else { return }
        var st = s
        if !fancy && st != .plain && st != .dive { st = .plain }
        st = allowed(st)
        if speed > 0 { crouch = 4; pending = (v, st) } else { launch(v, st) }
    }

    /// Was noch nicht freigeschaltet ist, wird zum einfacheren Move.
    private func allowed(_ s: Style) -> Style {
        switch s {
        case .tuck, .layout: return has("salto") ? s : .plain
        case .dive: return has("hecht") ? s : .plain
        case .wheel: return has("rad") ? s : .plain
        case .screw: return has("schraube") ? s : allowed(.layout)
        case .double: return has("doppel") ? s : allowed(.tuck)
        case .plain: return s
        }
    }

    private func launch(_ v: Double, _ s0: Style) {
        let s = allowed(s0)
        vy = v; air = true; style = s; rot = 0; airT = 0; slide = 0
        dur = 2 * abs(v) / 0.2; fallFrom = hy0
        let turns: Double = s == .double ? 2 : ([.tuck, .layout, .screw, .wheel].contains(s) ? 1 : 0)
        spin = turns * .pi * 2 / (dur * 0.9)
        if fancy && turns > 0 {
            let word: String
            switch s { case .double: word = "DOPPEL!"; case .screw: word = "SCHRAUBE!"; case .wheel: word = "RAD!"; default: word = "SALTO!" }
            if rnd() < 0.7 || s != .tuck { say(word, hx - 4, Double(gy - 30) + hy0) }
        }
        if fancy {
            for i in 0..<3 { parts.append(Part(x: hx + 3 + Double(i) * 2, y: Double(gy - 1) + hy0, vx: -0.4 - Double(i) * 0.2, vy: -0.2, life: 10, color: 0xE8E4D8, g: 0)) }
        }
    }

    private func floorAt(_ x: Double) -> Double {
        var f = 0.0
        for o in objs where (o.kind == .wall || o.kind == .post || o.kind == .tall) && x + 7 > o.x && x + 3 < o.x + o.w { f = min(f, -o.h) }
        return f
    }

    private func make(_ kind: Kind, x: Double, wide: Bool = false) -> Obj {
        let g = Double(gy)
        switch kind {
        case .bug: return Obj(kind: kind, x: x, y: g - 5, w: 8, h: 5)
        case .stack: return Obj(kind: kind, x: x, y: g - 16, w: 8, h: 16)
        case .pit: return Obj(kind: kind, x: x, y: g, w: wide ? 24 : 14, h: 0, wide: wide)
        case .bar: return Obj(kind: kind, x: x, y: g - 14, w: 10, h: 3)
        case .wall: return Obj(kind: kind, x: x, y: g - 10, w: 22, h: 10)
        case .tall: return Obj(kind: kind, x: x, y: g - 24, w: 12, h: 24)
        case .post: return Obj(kind: kind, x: x, y: g - 12, w: 6, h: 12)
        default: return Obj(kind: .crate, x: x, y: g - 8)
        }
    }

    private static let patterns: [[(Kind, Bool)]] = [
        [(.crate, false)], [(.bug, false)], [(.stack, false)], [(.pit, false)], [(.bar, false)], [(.wall, false)], [(.tall, false)],
        [(.pit, true)], [(.post, false), (.post, false)], [(.crate, false), (.bug, false)], [(.crate, false), (.crate, false)],
        [(.bug, false), (.stack, false)], [(.pit, false), (.crate, false)], [(.wall, false), (.bug, false)], [(.bar, false), (.crate, false)],
        [(.post, false), (.post, false), (.post, false)], [(.tall, false), (.pit, false)],
    ]

    private func spawn() {
        guard phase == .run else { return }
        next -= 1
        guard next <= 0 else { return }
        let pattern = Self.patterns[Int(rnd() * Double(Self.patterns.count)) % Self.patterns.count]
        var x = Double(w + 4)
        for (kind, wide) in pattern {
            var o = make(kind, x: x, wide: wide)
            o.id = nextID; nextID += 1
            objs.append(o)
            x += o.w + (kind == .post ? 12 : (kind == .tall ? 34 : 28))
        }
        if rnd() < 0.6 {
            let x0 = Double(w + 10)
            for i in 0..<4 {
                objs.append(Obj(kind: .gem, x: x0 + Double(i * 7), y: Double(gy - 22) - sin(Double(i) / 3 * .pi) * 10, w: 5, h: 5, phase: i * 2))
            }
        }
        next = 50 + pattern.count * 40 + Int(rnd() * 50)
    }

    // MARK: Simulation (60 Schritte pro Sekunde)

    func layout(w width: Int, gy ground: Int) { w = width; gy = ground }

    func advance(to date: Date) {
        let dt = lastTime.map { date.timeIntervalSince($0) } ?? 0
        lastTime = date
        let steps = min(6, max(1, Int((dt * 60).rounded())))
        for _ in 0..<steps { update() }
    }

    private func update() {
        if freeze > 0 { freeze -= 1; t += 1; return }
        if slow > 0 { slow -= 1; if slow % 2 == 1 { t += 1; return } }
        t += 1
        let sp = speed, g = Double(gy)
        let moving = phase == .run || phase == .portal || phase == .boss
        if moving { scroll += sp }
        spawn()
        for i in objs.indices where ![.shot, .pillow, .zzz, .gemfly].contains(objs[i].kind) {
            objs[i].x -= moving ? sp : 0
            if objs[i].kind == .bug { objs[i].x -= sp * 0.15 }
        }

        // Parkour-Entscheidungen
        if phase == .run && !air && slide == 0 && crouch == 0 && wallObj == nil && roll == 0 {
            for o in objs {
                let d = o.x - hx
                if (o.kind == .crate || o.kind == .bug) && d > 8 && d < 14 && hy0 == 0 { jump(-3.1, rnd() < 0.55 ? flip() : .plain); break }
                if o.kind == .stack && d > 7 && d < 12 && hy0 == 0 { jump(-4.0, .dive); if has("hecht") && fancy { say("HECHT!", hx, g - 36) }; break }
                if o.kind == .pit && d > 10 && d < 13 && hy0 == 0 {
                    if o.wide { jump(-3.9, fancy ? .double : .plain); dash = 0.45 } else { jump(-3.5, fancy ? .tuck : .plain) }
                    break
                }
                if (o.kind == .wall || o.kind == .post) && d > 8 && d < 12 && hy0 == 0 { jump(o.kind == .post ? -3.0 : -3.4, .plain); break }
                if o.kind == .tall && d > 7 && d < 10 && hy0 == 0 { wallObj = o.id; wallT = 0; say("WANDLAUF!", hx - 8, g - 40); break }
                if o.kind == .bar && d > 3 && d < 15 { slide = 30; if rnd() < 0.5 { say("RUTSCH!", hx, g - 24) }; break }
                if o.kind == .block && !o.hit && d > 1 && d < 8 { jump(-4.1, .plain); break }
            }
            if !air && crouch == 0 && hy0 < 0,
               let pl = objs.first(where: { ($0.kind == .wall || $0.kind == .post || $0.kind == .tall) && hx + 7 > $0.x && hx + 3 < $0.x + $0.w }),
               pl.x + pl.w < hx + 9 {
                let hasNext = objs.contains { $0.kind == .post && $0.x > pl.x + pl.w && $0.x < pl.x + pl.w + 20 }
                jump(hasNext ? -2.8 : -3.0, hasNext ? .plain : flip())
            }
            if !air && crouch == 0 && hy0 == 0 && fancy && has("rad") && t % 300 == 150 && !objs.contains(where: { $0.x > hx && $0.x < hx + 50 && $0.kind != .gem }) {
                jump(-2.2, .wheel)
            }
        }
        if sp == 0 && phase == .run, objs.contains(where: { $0.kind == .block && !$0.hit }), !air { launch(-4.1, .plain) }

        // Ausholen, Wandlauf, Rutschen, Abrollen
        if crouch > 0 {
            crouch -= 1
            if crouch == 0, let p = pending { launch(p.0, p.1); pending = nil }
        }
        if let wid = wallObj {
            if let wl = objs.first(where: { $0.id == wid }) {
                wallT += 1; hy0 -= 1.6; hx = min(hx, wl.x - 8)
                if fancy && wallT % 3 == 0 { parts.append(Part(x: hx + 8, y: g + hy0, vx: -0.3, vy: 0.3, life: 10, color: 0xE8E4D8, g: 0)) }
                if -hy0 >= wl.h - 4 {
                    wallObj = nil; hy0 = -wl.h + 2
                    launch(-2.6, fancy ? .tuck : .plain); backflip = fancy && has("salto"); dash = 0.9
                }
            } else {
                wallObj = nil
            }
        }
        if slide > 0 {
            slide -= 1
            if slide % 3 == 0 && motion != .off { parts.append(Part(x: hx, y: g - 1, vx: -0.6, vy: -0.3, life: 12, color: 0xC8C2B0)) }
        }
        if roll > 0 { roll -= 1; rot += .pi * 2 / 16; if roll == 0 { rot = 0 } }
        if land > 0 { land -= 1 }

        // Physik
        if air {
            vy += 0.2; hy0 += vy; airT += 1; rot += backflip ? -spin : spin; hx += dash
            if style == .dive { rot = (.pi / 2) * sin(.pi * min(1, Double(airT) / dur)) }
            if style == .screw { mirror = (airT / 3) % 2 == 1 }
            if spin != 0 && airT % 2 == 0 && fancy {
                parts.append(Part(x: hx + 5, y: g - 6 + hy0, vx: -0.5, vy: -0.05, life: 9, color: style == .double ? 0x47E0FF : 0xFF8A2B, g: 0))
            }
            let fl = floorAt(hx)
            if vy > 0 && hy0 >= fl {
                let drop = fl - fallFrom
                hy0 = fl; vy = 0; air = false; rot = 0; spin = 0; mirror = false; dash = 0; backflip = false
                if motion != .off {
                    for i in 0..<5 { parts.append(Part(x: hx + 2 + Double(i) * 1.5, y: g + hy0 - 1, vx: Double(i - 2) * 0.45, vy: -0.5, life: 12, color: 0xE8E4D8, g: 0.05)) }
                }
                if fancy && drop > 14 && has("rolle") { roll = 16; shake = max(shake, 3) } else { land = 5 }
            }
        } else if wallObj == nil && hy0 < floorAt(hx) {
            air = true; vy = 0; style = .plain; spin = 0; dur = 20; fallFrom = hy0
        }
        if !air && wallObj == nil && hx > 30 && phase != .enter { hx = max(30, hx - 0.25) }
        if !air && wallObj == nil && hx < 30 && phase == .run { hx = min(30, hx + 0.25) }

        // Kollisionen
        let hy = g - 12 + hy0
        var spawned: [Obj] = []
        for i in objs.indices {
            let o = objs[i]
            if o.kind == .block && !o.hit && vy < 0 && abs(o.x - hx) < 8 && hy <= o.y + 8 && hy > o.y {
                objs[i].hit = true; objs[i].bump = 6; vy = 1
                if fancy { freeze = 4 }
                shake = 2
                burst(o.x + 4, o.y, [0xFFD25E, 0xFFFFFF, 0x47E0FF], 18)
                spawned.append(Obj(kind: .gemfly, x: o.x + 1, y: o.y - 6, w: 5, h: 5, vy: -1.8, life: 44))
                words.append(Word(text: "+1", x: o.x, y: o.y - 12, color: 0xFFD25E))
            }
            if o.kind == .gem && !o.hit && abs(o.x - hx - 3) < 6 && abs(o.y - hy - 4) < 8 {
                objs[i].hit = true; burst(o.x + 2, o.y + 2, [0xFFD25E, 0xFFFFFF], 6, v: 0.7, up: 0.4)
            }
            if objs[i].bump > 0 { objs[i].bump -= 1 }
            if o.kind == .gemfly { objs[i].y += objs[i].vy; objs[i].vy += 0.08; objs[i].life -= 1 }
        }
        objs.append(contentsOf: spawned)

        // Boss
        bossX = Double(w) - 38
        if phase == .boss {
            let angry = bossHP * 2 <= bossMax
            bossBob = sin(Double(t) / (angry ? 12 : 22)) * 3
            if bossFlash > 0 { bossFlash -= 1 }
            if bossKnock > 0.1 { bossKnock *= 0.85 } else { bossKnock = 0 }
            if sp > 0 {
                bossCool -= 1
                if bossCool <= 0 {
                    if angry && rnd() < 0.5 { objs.append(Obj(kind: .zzz, x: bossX - 6, y: g - 15, w: 9, h: 5, vx: -0.9)) }
                    else { objs.append(Obj(kind: .pillow, x: bossX, y: g - 24, w: 6, h: 4, vx: -1.25, vy: -1.7)) }
                    bossCool = angry ? 90 : 140
                }
            }
            if !air && crouch == 0 {
                for o in objs {
                    if o.kind == .pillow && o.x - hx < 26 && o.x > hx && o.vy > -0.4 { jump(-3.3, flip()); break }
                    if o.kind == .zzz && o.x - hx < 16 && o.x > hx && slide == 0 { slide = 26; break }
                }
            }
            if !air && crouch == 0 && slide == 0 && t % 150 == 0 && sp > 0 { jump(-3.0, flip()) }
        }
        for i in objs.indices {
            switch objs[i].kind {
            case .pillow:
                objs[i].x += objs[i].vx; objs[i].y += objs[i].vy; objs[i].vy += 0.06
                if objs[i].y > g - 4 { objs[i].dead = true; burst(objs[i].x + 3, g - 2, [0xFFFFFF, 0xDCD6FF], 8, v: 0.6, up: 0.6) }
            case .zzz:
                objs[i].x += objs[i].vx; objs[i].y = g - 15 + sin(Double(t) / 8) * 1.5
                if objs[i].x < -12 { objs[i].dead = true }
            case .shot:
                objs[i].x += 2.6
                if objs[i].x > bossX - 2 {
                    objs[i].dead = true; bossFlash = 16; bossKnock = 6; flash = 2
                    if fancy { freeze = 6; shake = 8 }
                    burst(bossX + 6, g - 24, [0xFFFFFF, 0x8E5BFF, 0xFFD25E], 22, v: 1.3)
                    say("TREFFER!", bossX - 12, g - 50, 0xFF3B5C)
                    if objs[i].last { phase = .bossDie; bossDying = 0; shake = fancy ? 30 : 0 }
                }
            default: break
            }
        }
        objs.removeAll { $0.dead || $0.x < -30 || ($0.kind == .gemfly && $0.life <= 0) || ($0.kind == .gem && $0.hit) }
        if let wid = wallObj, !objs.contains(where: { $0.id == wid }) { wallObj = nil }

        if phase == .bossDie {
            bossDying += 1
            if bossDying == 18 {
                if motion != .off {
                    let s = KJumpSprites.bossAngry, by = g - 21 + bossBob.rounded()
                    for (r, line) in s.enumerated() {
                        for (c, ch) in line.enumerated() where ch != "." && rnd() > 0.35 {
                            parts.append(Part(x: bossX + Double(c), y: by + Double(r), vx: Double(c - 11) * 0.12 + (rnd() - 0.5) * 0.8,
                                              vy: -1.5 - rnd() * 1.8, life: 80 + Int(rnd() * 40), color: KJumpSprites.palette[ch] ?? 0x8E5BFF, g: 0.09, bounce: g))
                        }
                    }
                }
                flash = 3
                say("BOSS BESIEGT!", Double(w) / 2 - 26, g - 42)
            }
            if bossDying > 18 { cheer = true }
            if bossDying > 110 { phase = .bossGone; wipe = 1 }
        }

        // Partikel, Schriftzuege
        for i in parts.indices {
            parts[i].x += parts[i].vx; parts[i].y += parts[i].vy; parts[i].vy += parts[i].g; parts[i].life -= 1
            if let b = parts[i].bounce, parts[i].y > b - 1 && parts[i].vy > 0 { parts[i].y = b - 1; parts[i].vy *= -0.45; parts[i].vx *= 0.7 }
        }
        parts.removeAll { $0.life <= 0 }
        if parts.count > 600 { parts.removeFirst(parts.count - 600) }
        for i in words.indices { words[i].t += 1 }
        words.removeAll { $0.t >= 50 }

        // Zieltor und Uebergang
        if phase == .portal, var px = portalX {
            px = sp == 0 ? max(hx + 2, px - 1.2) : px - sp
            portalX = px
            if px <= hx + 3 { phase = .enter; enterT = 0; slow = fancy ? 40 : 0 }
        }
        if phase == .enter {
            enterT += 1
            scale = max(0, 1 - Double(enterT) / 24); hx += 0.5
            if fancy && enterT % 2 == 0, let px = portalX { burst(px + 7, g - 12, [0x47E0FF, 0xFFFFFF], 2, v: 0.8, up: 0.2, g: 0) }
            if enterT > 26 { hidden = true; wipe = 1; phase = .wipe }
        }
        if wipe > 0 {
            wipe += 1
            if wipe == 22 {
                level = wipeTarget ?? level
                setup()
                phase = .wipe
            }
            if wipe > 44 { wipe = 0; wipeTarget = nil; setup() }
        }
        if shake > 0 { shake -= 1 }
        if flash > 0 { flash -= 1 }

        // Schal folgt dem Hals
        let neck = neckPoint()
        scarf[0] = neck
        for i in 1..<scarf.count {
            let q = scarf[i - 1]
            var p = scarf[i]
            let wave = sin(Double(t) / 4 - Double(i) * 0.9) * (0.35 + Double(i) * 0.08) * (sp > 0 ? 1 : 0.3)
            p.x += (q.x - 1.7 - p.x) * 0.55; p.y += (q.y + 0.25 + wave - p.y) * 0.55
            let dx = p.x - q.x, dy = p.y - q.y, d = (dx * dx + dy * dy).squareRoot()
            if d > 2.2 { p.x = q.x + dx / d * 2.2; p.y = q.y + dy / d * 2.2 }
            scarf[i] = p
        }
    }

    private func neckPoint() -> (x: Double, y: Double) {
        let hy = Double(gy - 12) + hy0
        if mode == .rest { return (hx + 3, hy + 6) }
        if slide > 0 && !air { return (hx + 6, Double(gy) + hy0 - 4) }
        if (air && spin != 0) || roll > 0 || (air && style == .dive) {
            let cx = hx + 5, cy = hy + 6, a = rot, dx = -1.0, dy = -2.0
            return (cx + dx * cos(a) - dy * sin(a), cy + dx * sin(a) + dy * cos(a))
        }
        if wallObj != nil { return (hx + 5, hy + 4) }
        return (hx + 3, hy + 4 + ((crouch > 0 || land > 0) ? 2 : 0))
    }

    // MARK: Zeichnen

    func render(h: Int, hour: Double, shift: Double) -> CGImage? {
        var b = KPixelBuffer(w: w, h: h)
        let g = Double(gy), th = KJumpTheme.theme(level: level, total: total)
        if shake > 0 && motion != .off { b.ox = Int(rnd() * 3) - 1; b.oy = Int(rnd() * 3) - 1 }
        KJumpDraw.world(&b, theme: th, scroll: scroll, t: t, hour: hour, gy: gy, shift: shift)
        for o in objs {
            let x = Int(o.x.rounded()), y = Int(o.y.rounded())
            switch o.kind {
            case .crate: KJumpSprites.draw(KJumpSprites.crate, &b, o.x, o.y)
            case .stack: KJumpSprites.draw(KJumpSprites.crate, &b, o.x, o.y); KJumpSprites.draw(KJumpSprites.crate, &b, o.x, o.y + 8)
            case .bug: KJumpSprites.draw((t / 8) % 2 == 0 ? KJumpSprites.bug1 : KJumpSprites.bug2, &b, o.x, o.y)
            case .pit:
                b.fill(x, gy, Int(o.w), h - gy, 0x05061A)
                b.fill(x, gy + 3, 1, h, th.dirt2); b.fill(x + Int(o.w) - 1, gy + 3, 1, h, th.dirt2)
            case .bar:
                var cy = 0
                while cy < y { b.dot(x + 1, cy, 0x9AA3C7); b.dot(x + Int(o.w) - 2, cy, 0x9AA3C7); cy += 2 }
                b.fill(x, y, Int(o.w), 3, 0x7A4416); b.fill(x, y, Int(o.w), 1, 0xB06A2E)
            case .wall, .tall, .post:
                b.fill(x, y, Int(o.w), Int(o.h), 0x6A6E88); b.fill(x, y, Int(o.w), 2, 0x9AA3C7); b.fill(x, y, 1, Int(o.h), 0x8A8FA8)
                var ry = y + 4
                while ry < y + Int(o.h) {
                    var bx = x + ((ry / 3) % 2 == 1 ? 1 : 4)
                    while bx < x + Int(o.w) { b.fill(bx, ry, 1, 2, 0x44475A); bx += 6 }
                    ry += 3
                }
            case .block: KJumpSprites.draw(o.hit ? KJumpSprites.used : KJumpSprites.block, &b, o.x, o.y - Double((o.bump + 1) / 2))
            case .gemfly: KJumpSprites.draw(KJumpSprites.gem, &b, o.x, o.y)
            case .gem:
                let f = (t / 6 + o.phase) % 4
                KJumpSprites.draw(f == 0 ? KJumpSprites.gem : (f == 2 ? KJumpSprites.gem2 : KJumpSprites.gem1), &b, o.x, o.y + sin(Double(t) / 10 + Double(o.phase)))
            case .shot:
                KJumpSprites.draw(KJumpSprites.star5, &b, o.x, o.y)
                b.dot(x - 2, y + 2, 0xFFD25E); b.dot(x - 4, y + 2, 0xFFF6C8)
            case .pillow: KJumpSprites.draw(KJumpSprites.pillow, &b, o.x, o.y)
            case .zzz: KJumpSprites.draw(KJumpSprites.zzz, &b, o.x, o.y)
            }
        }
        if let px = portalX { KJumpDraw.portal(&b, x: Int(px.rounded()), gy: gy, t: t) }
        if mode == .boss && phase != .wipe && phase != .bossGone && !(phase == .bossDie && bossDying >= 18) {
            let by = g - 21 + bossBob.rounded(), bx = bossX + bossKnock.rounded()
            let angry = bossHP * 2 <= bossMax || phase == .bossDie
            let blink = phase == .bossDie && (bossDying / 2) % 2 == 1
            if !blink { KJumpSprites.draw(angry ? KJumpSprites.bossAngry : KJumpSprites.boss, &b, bx, by, flash: bossFlash > 8 || phase == .bossDie) }
            if phase == .boss { KJumpDraw.bossBar(&b, x: Int(bx), y: Int(by) - 6, hp: bossHP, max: bossMax) }
        }
        let hy = g - 12 + hy0
        if mode == .rest && phase != .wipe {
            KJumpDraw.campfire(&b, x: w / 2 - 4, y: gy, t: t, moving: speed > 0)
            KJumpSprites.draw(KJumpSprites.sit, &b, Double(w) / 2 - 26, g - 12)
            drawScarf(&b)
        } else if !hidden && phase != .wipe && phase != .bossGone {
            drawScarf(&b)
            if scale < 0.999 {
                KJumpSprites.draw(KJumpSprites.run[0], &b, hx, hy, scale: scale)
            } else if cheer {
                KJumpSprites.draw(KJumpSprites.cheer, &b, hx, hy - ((t / 8) % 2 == 1 ? 2 : 0))
            } else if wallObj != nil {
                KJumpSprites.drawRotated(KJumpSprites.run[(t / 3) % 6], &b, cx: hx + 6, cy: hy + 6, angle: -.pi / 2)
            } else if roll > 0 {
                KJumpSprites.drawRotated(KJumpSprites.tuck, &b, cx: hx + 5, cy: hy + 7, angle: rot)
            } else if slide > 0 && !air {
                KJumpSprites.draw(KJumpSprites.slide, &b, hx - 1, g + hy0 - 6)
            } else if crouch > 0 || land > 0 {
                KJumpSprites.draw(KJumpSprites.crouch, &b, hx, hy)
            } else if air && (style == .tuck || style == .double) {
                KJumpSprites.drawRotated(KJumpSprites.tuck, &b, cx: hx + 5, cy: hy + 7, angle: rot)
            } else if air && style == .wheel {
                KJumpSprites.drawRotated(KJumpSprites.star, &b, cx: hx + 5, cy: hy + 6, angle: rot)
            } else if air && (style == .layout || style == .dive || style == .screw) {
                KJumpSprites.drawRotated(KJumpSprites.jump, &b, cx: hx + 5, cy: hy + 6, angle: rot, mirror: mirror)
            } else if air {
                KJumpSprites.draw(KJumpSprites.jump, &b, hx, hy)
            } else if speed == 0 {
                KJumpSprites.draw(KJumpSprites.idle, &b, hx, hy)
            } else {
                let f = (t / (motion == .soft ? 8 : 4)) % 6
                KJumpSprites.draw(KJumpSprites.run[f], &b, hx, hy + Double([0, 1, 0, 0, 1, 0][f]))
            }
            if phase == .enter, let px = portalX {
                var i = 0
                while i < 24 { b.fill(Int(px) + 12, gy - 24 + i, 2, 2, (i / 2) % 2 == 1 ? 0xFFFFFF : 0x05061A); i += 2 }
            }
        }
        for p in parts { b.dot(p.x, p.y, p.color) }
        for wd in words where !(wd.t > 38 && wd.t % 4 < 2) {
            let y = wd.y - min(10, Double(wd.t) * 0.5)
            let x = max(1, min(Double(w - KJumpFont.width(wd.text) - 1), wd.x))
            KJumpFont.draw(wd.text, &b, x: Int(x.rounded()), y: Int(y.rounded()), color: wd.color, shadow: 0x05061A)
        }
        b.ox = 0; b.oy = 0
        if flash > 0 { b.wash(0xFFFFFF, 0.55) }
        if wipe > 0 {
            let k = wipe <= 22 ? Double(wipe) / 22 : Double(44 - wipe) / 22
            var y = 0
            while y < h {
                var x = 0
                while x < w {
                    if Double(x + y) / Double(w + h) < k * 1.05 { b.fill(x, y, 10, 10, 0x05061A) }
                    x += 10
                }
                y += 10
            }
        }
        return b.image()
    }

    private func drawScarf(_ b: inout KPixelBuffer) {
        for i in 1..<scarf.count {
            let a = scarf[i - 1], c = scarf[i]
            let col: UInt32 = i < 3 ? Self.scarfColors.0 : Self.scarfColors.1
            b.dot(c.x, c.y, col)
            b.dot((a.x + c.x) / 2, (a.y + c.y) / 2, col)
            if i == scarf.count - 1 { b.dot(c.x - 1, c.y + 1, col) }
        }
    }
}

struct NGameStage: View {
    @Environment(\.nMotion) private var motion
    @AppStorage(NPrefs.parallax) private var parallaxOn = true
    @ObservedObject private var parallax = NParallax.shared
    let done: Int
    let total: Int
    let boosts: [Date]
    let bossHP: Int
    let bossMax: Int
    var fixedDate: Date? = nil
    var height: CGFloat = 360
    /// So weit liegt die Karte unten ueber der Buehne.
    var cardOverlap: CGFloat = 40
    @State private var engine = NGameEngine()

    private let px: CGFloat = 3

    var body: some View {
        GeometryReader { geo in
            let w = Int((geo.size.width / px).rounded(.up)), h = Int((height / px).rounded(.up))
            let gy = h - Int((cardOverlap / px).rounded()) - 9
            TimelineView(.animation(minimumInterval: motion.any ? 1 / 60 : 1, paused: false)) { context in
                if let image = frame(date: context.date, w: w, h: h, gy: gy) {
                    Image(decorative: image, scale: 1).resizable().interpolation(.none)
                        .frame(width: CGFloat(w) * px, height: CGFloat(h) * px, alignment: .topLeading)
                }
            }
        }
        .frame(height: height)
        .clipped()
        .onAppear { if parallaxOn && motion.full { parallax.start() } }
        .onDisappear { if parallaxOn && motion.full { parallax.stop() } }
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    private func frame(date: Date, w: Int, h: Int, gy: Int) -> CGImage? {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        engine.motion = !motion.any ? .off : ((motion.full && !lowPower) ? .full : .soft)
        engine.layout(w: w, gy: gy)
        engine.sync(done: done, total: total, boosts: boosts, bossHP: bossHP, bossMax: bossMax)
        engine.advance(to: date)
        let shift = (parallaxOn && motion.full) ? Double(parallax.offset.width) : 0
        return engine.render(h: h, hour: KJumpLight.hour(fixedDate ?? date), shift: shift)
    }

    private var accessibilityText: String {
        switch KJumpTheme.mode(level: done, total: total) {
        case .rest: return total == 0 ? "Spielwelt: Lagerfeuer, nichts offen" : "Spielwelt: alle Level geschafft, Feierabend"
        case .boss: return "Spielwelt: Endboss, Level \(done + 1) von \(total), \(bossHP) Treffer fehlen"
        case .level: return "Spielwelt: Level \(done + 1) von \(total), \(KJumpTheme.theme(level: done, total: total).name)"
        }
    }
}
