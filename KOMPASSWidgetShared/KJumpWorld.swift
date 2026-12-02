import SwiftUI

// 2.2: Jump'n'Run statt Rennstrecke. Gemeinsame Pixelgrafik fuer "Jetzt" und Widgets.
// Gezeichnet wird in einen kleinen RGBA-Puffer (z. B. 131 x 120), angezeigt ohne Glaettung.
// Figur, Kaefer und Boss sind eigene Erfindungen in den KOMPASS-Farben.

struct KPixelBuffer {
    let w: Int
    let h: Int
    var data: [UInt8]
    /// Verschiebung fuer Bildschirmwackeln.
    var ox = 0, oy = 0

    init(w: Int, h: Int) {
        self.w = max(1, w); self.h = max(1, h)
        data = [UInt8](repeating: 255, count: self.w * self.h * 4)
    }

    mutating func fill(_ x: Int, _ y: Int, _ rw: Int, _ rh: Int, _ c: UInt32) {
        let x0 = max(0, x + ox), y0 = max(0, y + oy), x1 = min(w, x + ox + rw), y1 = min(h, y + oy + rh)
        guard x1 > x0, y1 > y0 else { return }
        let r = UInt8((c >> 16) & 255), g = UInt8((c >> 8) & 255), b = UInt8(c & 255)
        let width = w
        data.withUnsafeMutableBufferPointer { buf in
            for yy in y0..<y1 {
                var i = (yy * width + x0) * 4
                for _ in x0..<x1 {
                    buf[i] = r; buf[i + 1] = g; buf[i + 2] = b; buf[i + 3] = 255
                    i += 4
                }
            }
        }
    }

    mutating func fill(_ x: Double, _ y: Double, _ rw: Double, _ rh: Double, _ c: UInt32) {
        fill(Int(x.rounded()), Int(y.rounded()), Int(rw.rounded()), Int(rh.rounded()), c)
    }

    mutating func dot(_ x: Int, _ y: Int, _ c: UInt32) { fill(x, y, 1, 1, c) }
    mutating func dot(_ x: Double, _ y: Double, _ c: UInt32) { fill(Int(x.rounded()), Int(y.rounded()), 1, 1, c) }

    /// Ganzes Bild mit einer Farbe ueberblenden (Blitz).
    mutating func wash(_ c: UInt32, _ a: Double) {
        let r = Double((c >> 16) & 255), g = Double((c >> 8) & 255), b = Double(c & 255), k = max(0, min(1, a))
        data.withUnsafeMutableBufferPointer { buf in
            var i = 0
            while i < buf.count {
                buf[i] = UInt8(Double(buf[i]) + (r - Double(buf[i])) * k)
                buf[i + 1] = UInt8(Double(buf[i + 1]) + (g - Double(buf[i + 1])) * k)
                buf[i + 2] = UInt8(Double(buf[i + 2]) + (b - Double(buf[i + 2])) * k)
                i += 4
            }
        }
    }

    func image() -> CGImage? {
        let bytes = Data(data)
        guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

enum KJumpMix {
    static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func ch(_ v: UInt32, _ s: UInt32) -> Double { Double((v >> s) & 255) }
        let k = max(0, min(1, t))
        let r = UInt32((ch(a, 16) + (ch(b, 16) - ch(a, 16)) * k).rounded())
        let g = UInt32((ch(a, 8) + (ch(b, 8) - ch(a, 8)) * k).rounded())
        let bl = UInt32((ch(a, 0) + (ch(b, 0) - ch(a, 0)) * k).rounded())
        return (r << 16) | (g << 8) | bl
    }
}

struct KJumpTheme {
    enum Deco { case hills, forest, cave, clouds, castle, snow }
    let name: String
    let deco: Deco
    let sky: (UInt32, UInt32)
    let far: UInt32, mid: UInt32, near: UInt32
    let top: UInt32, dirt: UInt32, dirt2: UInt32
    var grass = false
    var cave = false
    var fixedSky = false

    static let levels: [KJumpTheme] = [
        KJumpTheme(name: "Wiese", deco: .hills, sky: (0x4FA8FF, 0xBFE6FF), far: 0x8FB8D8, mid: 0x5BC27A, near: 0x2E9E5B,
                   top: 0x3FD15A, dirt: 0x9A5F2C, dirt2: 0x7E4A1F, grass: true),
        KJumpTheme(name: "Wald", deco: .forest, sky: (0x6EC0E6, 0xD8F1E6), far: 0x4E9A72, mid: 0x2F7A50, near: 0x1F6B42,
                   top: 0x5FBF3A, dirt: 0x6E4424, dirt2: 0x573419, grass: true),
        KJumpTheme(name: "Höhle", deco: .cave, sky: (0x1A1430, 0x2A2148), far: 0x3A2F63, mid: 0x4B3D7C, near: 0x5B4C96,
                   top: 0x7C6BB8, dirt: 0x3A2F63, dirt2: 0x2C2450, cave: true),
        KJumpTheme(name: "Wolken", deco: .clouds, sky: (0x8FA8FF, 0xFFD7EC), far: 0xFFFFFF, mid: 0xF3EEFF, near: 0xE6DFFF,
                   top: 0xFFFFFF, dirt: 0xDCD6FF, dirt2: 0xC6BEF5),
    ]
    static let boss = KJumpTheme(name: "Burg", deco: .castle, sky: (0x3A0F2E, 0xC8402A), far: 0x4A2238, mid: 0x5E2B3E, near: 0x6E3448,
                                 top: 0x8A8FA8, dirt: 0x55596E, dirt2: 0x44475A, fixedSky: true)
    static let rest = KJumpTheme(name: "Feierabend", deco: .hills, sky: (0x4FA8FF, 0xBFE6FF), far: 0x8FB8D8, mid: 0x5BC27A, near: 0x2E9E5B,
                                 top: 0x3FD15A, dirt: 0x9A5F2C, dirt2: 0x7E4A1F, grass: true)

    // 2.3: saisonale und freischaltbare Welten
    static let snow = KJumpTheme(name: "Schnee", deco: .snow, sky: (0x8FB4E8, 0xE4EEFF), far: 0xB8C8E8, mid: 0xE8F0FF, near: 0x2F6A55,
                                 top: 0xFFFFFF, dirt: 0xDCE6F5, dirt2: 0xC4D2EA)
    static let beach = KJumpTheme(name: "Strand", deco: .hills, sky: (0x5FC8FF, 0xE6F7FF), far: 0x2FA6D8, mid: 0xF2D59A, near: 0xE0B870,
                                  top: 0xF7E2A8, dirt: 0xE8C98A, dirt2: 0xD9B670)
    static let neon = KJumpTheme(name: "Neon-Stadt", deco: .castle, sky: (0x120A3A, 0xFF3BAA), far: 0x2A1466, mid: 0x3A1A7A, near: 0x4A2290,
                                 top: 0x47E0FF, dirt: 0x1A1040, dirt2: 0x24164F, fixedSky: true)
    /// Reihenfolge der Level-Welten. Die App setzt sie nach Jahreszeit und Freischaltungen.
    static var rotation: [KJumpTheme] = levels

    enum Mode: Equatable { case level, boss, rest }

    static func mode(level: Int, total: Int) -> Mode {
        if total <= 0 || level >= total { return .rest }
        return level == total - 1 ? .boss : .level
    }

    static func theme(level: Int, total: Int) -> KJumpTheme {
        switch mode(level: level, total: total) {
        case .rest: return rest
        case .boss: return boss
        case .level:
            let list = rotation.isEmpty ? levels : rotation
            return list[max(0, level) % list.count]
        }
    }
}

// MARK: - Tageszeit

enum KJumpLight {
    /// 0 Nacht, 1 Morgen, 2 Tag, 3 Abend, mit Uebergang t.
    static func phase(_ hour: Double) -> (a: Int, b: Int, t: Double) {
        let k: [(Double, Int)] = [(0, 0), (4.5, 0), (6.5, 1), (8.5, 2), (16.5, 2), (18.5, 3), (20.5, 0), (24, 0)]
        for i in 0..<(k.count - 1) where hour >= k[i].0 && hour < k[i + 1].0 {
            return (k[i].1, k[i + 1].1, (hour - k[i].0) / (k[i + 1].0 - k[i].0))
        }
        return (0, 0, 0)
    }

    static func sky(_ th: KJumpTheme, _ hour: Double) -> (UInt32, UInt32) {
        let l = phase(hour)
        if th.fixedSky {
            let n = (l.a == 0 ? 1 - l.t : 0) + (l.b == 0 ? l.t : 0)
            return (KJumpMix.mix(th.sky.0, 0x14040F, n * 0.6), KJumpMix.mix(th.sky.1, 0x3A0C10, n * 0.5))
        }
        func pick(_ i: Int) -> (UInt32, UInt32) {
            switch i {
            case 0: return (0x070B2A, 0x1E2A66)
            case 1: return (0x5A4C9E, 0xFFB08A)
            case 3: return (0x3A2A6E, 0xFF7A5C)
            default: return th.sky
            }
        }
        let a = pick(l.a), b = pick(l.b)
        return (KJumpMix.mix(a.0, b.0, l.t), KJumpMix.mix(a.1, b.1, l.t))
    }

    static func tint(_ hour: Double) -> (col: UInt32, amt: Double, night: Double) {
        let l = phase(hour)
        func v(_ i: Int) -> (UInt32, Double) {
            switch i {
            case 0: return (0x0B1030, 0.62)
            case 1: return (0xFF8A6B, 0.18)
            case 3: return (0x7A3A5A, 0.3)
            default: return (0x000000, 0)
            }
        }
        let a = v(l.a), b = v(l.b)
        return (l.t < 0.5 ? a.0 : b.0, a.1 + (b.1 - a.1) * l.t, (l.a == 0 ? 1 - l.t : 0) + (l.b == 0 ? l.t : 0))
    }

    static func hour(_ date: Date) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
    }
}

// MARK: - Sprites

enum KJumpSprites {
    static let palette: [Character: UInt32] = [
        "B": 0x2747FF, "b": 0x1A2C9E, "O": 0xFF8A2B, "o": 0xC85F12, "S": 0xF6C89F, "K": 0x05061A, "W": 0xFFFFFF,
        "Y": 0xFFD25E, "y": 0xE0A21C, "C": 0xB06A2E, "c": 0x7A4416, "P": 0x8E5BFF, "p": 0x5A2FC2, "R": 0xFF3B5C,
        "G": 0x9AA3C7, "g": 0x5E678F, "L": 0xDCD6FF, "l": 0xB7AEF0,
    ]
    private static let head = ["...BBBB...", "..BBBBBBB.", "..SSSKS...", "..SSSSS...", "...OOO...."]
    private static let arms = [["..OOWOO...", ".SOOOOOS..", "...OOO...."], ["..OOWOS...", "..SOOO....", "...OOO...."], ["..SOWOO...", "...OOOOS..", "...OOO...."]]
    private static let legs = [["...b..b...", "..bb...b..", "..b....bb.", ".KK....KK."], ["...b.b....", "..bb..b...", "..b...bb..", "..KK..KK.."],
                               ["...bb.....", "...bb.....", "...bb.....", "...KKK...."], ["...b.b....", "...b..b...", "...b..bK..", "..KK......"],
                               ["...b..b...", "..b....b..", ".bb....b..", ".KK....KK."], ["....bb....", "....b.b...", "...b..K...", "..KK......"]]
    static let run: [[String]] = (0..<6).map { head + arms[[0, 1, 2, 0, 1, 2][$0]] + legs[$0] }
    static let jump = ["...BBBB...", "..BBBBBBB.", "..SSSKS.S.", "..SSSSS.O.", "...OOOOO..", ".SOOWOO...", ".O.OOO....", "...OOO....",
                       "..bb.bb...", ".bb...bb..", ".K.....K..", ".........."]
    static let idle = ["...BBBB...", "..BBBBBBB.", "..SSSKS...", "..SSSSS...", "...OOO....", "..OOWOO...", "..SOOOS...", "...OOO....",
                       "...b.b....", "...b.b....", "...b.b....", "..KK.KK..."]
    static let crouch = ["..........", "..........", "...BBBB...", "..BBBBBBB.", "..SSSKS...", "..SSSSS...", ".SOOWOOS..", "..OOOOO...",
                         "..bb.bb...", ".bb...bb..", ".KK...KK..", ".........."]
    static let cheer = ["S..BBBB..S", "O.BBBBBBBO", "O.SSSKS..O", ".OSSSSS.O.", "..OOOOOO..", "...OWOO...", "...OOO....", "...OOO....",
                        "...b.b....", "...b.b....", "...b.b....", "..KK.KK..."]
    static let sit = ["..........", "..........", "...BBBB...", "..BBBBBBB.", "..SSSKS...", "..SSSSS...", "...OOO....", "..OOWOOS..",
                      "..SOOO....", "..bbbbbb..", "..bb..KK..", ".........."]
    static let tuck = ["..BBBB...", ".BBBBBBB.", ".SSSKS...", ".SSSSSO..", "OOOWOOS..", "OOOOObb..", ".SObbbb..", "..bbKK...", "...KK...."]
    static let star = ["S.........S", ".S...B...S.", "..S.BBB.S..", "...OSKSO...", "....OOO....", "....OWO....", "....OOO....",
                       "...b...b...", "..b.....b..", ".b.......b.", "K.........K"]
    static let slide = ["......BBBB..", ".....BBBBBBB", "..OOOOSSKS..", "bbOOWOOSSS..", "bbbb..OO....", "KK.........."]
    static let crate = ["cccccccc", "cCCCCCCc", "cCcCCcCc", "cCCcCcCc", "cCCCcCCc", "cCcCCcCc", "cCCCCCCc", "cccccccc"]
    static let block = ["KKKKKKKK", "KBBBBBBK", "KBBBBBWK", "KBBBBWBK", "KWBBWBBK", "KBWWBBBK", "KBBBBBBK", "KKKKKKKK"]
    static let used = ["KKKKKKKK", "KggggggK", "KgGggGgK", "KggggggK", "KggggggK", "KgGggGgK", "KggggggK", "KKKKKKKK"]
    static let gem = [".YYY.", "YWYYY", "YYYYy", ".YYy.", "..y.."]
    static let gem1 = [".YY.", "YWYy", "YYYy", ".Yy.", "..y."]
    static let gem2 = [".Y.", "WYy", "YYy", ".y.", ".y."]
    static let bug1 = [".....R..", "..PPPPR.", ".PPWPKP.", "PPPPPPP.", ".K.K.K.."]
    static let bug2 = [".....R..", "..PPPPR.", ".PPWPKP.", "PPPPPPP.", "K.K.K..."]
    static let star5 = ["..Y..", ".YWY.", "YWWWY", ".YWY.", "..Y.."]
    static let pillow = [".LLLL.", "LWWWWL", "LWWWWL", ".lLLl."]
    static let zzz = ["KKKK.....", "...K.KKK.", "..K....K.", "KKKK..K..", ".....KKK."]
    static let bird1 = ["K...K", ".K.K.", "..K.."]
    static let bird2 = [".....", "KK.KK", "..K.."]
    static let boss = ["......pppppppppp......", "....ppPPPPPPPPPPpp....", "...pPPPPPPPPPPPPPPp...", "..pPPPPPPPPPPPPPPPPp..",
                       "..pPPppppPPPPppppPPp..", ".pPPPWWWWPPPPWWWWPPPp.", ".pPPPWWKWPPPPWKWWPPPp.", ".pPPPPPPPPPPPPPPPPPPp.",
                       ".pPPPPPKKKKKKKKPPPPPp.", ".pPPPPPKWKWWKWKPPPPPp.", ".pPPPPPPKKKKKKPPPPPPp.", ".pPPPPPPPWWWWPPPPPPPp.",
                       ".pPPPPPPWWKWWWPPPPPPp.", ".pPPPPPPWWKKWWPPPPPPp.", ".pPPPPPPWWWWWWPPPPPPp.", ".pPPPPPPPWWWWPPPPPPPp.",
                       "..pPPPPPPPPPPPPPPPPp..", "..pPPPPPPPPPPPPPPPPp..", "...ppPPPpppppPPPpp....", ".....ppp.....ppp......"]
    static let bossAngry = ["......pppppppppp......", "....ppPPPPPPPPPPpp....", "...pPPPPPPPPPPPPPPp...", "..pPPKPPPPPPPPPPKPPp..",
                            "..pPPPKKPPPPPPKKPPPp..", ".pPPPWWWWPPPPWWWWPPPp.", ".pPPPWRKWPPPPWKRWPPPp.", ".pPPPPPPPPPPPPPPPPPPp.",
                            ".pPPPPPKKKKKKKKPPPPPp.", ".pPPPPKWKWWWWKWKPPPPp.", ".pPPPPPKKKKKKKKPPPPPp.", ".pPPPPPPPWWWWPPPPPPPp.",
                            ".pPPPPPPWWKWWWPPPPPPp.", ".pPPPPPPWWKKWWPPPPPPp.", ".pPPPPPPWWWWWWPPPPPPp.", ".pPPPPPPPWWWWPPPPPPPp.",
                            "..pPPPPPPPPPPPPPPPPp..", "..pPPPPPPPPPPPPPPPPp..", "...ppPPPpppppPPPpp....", ".....ppp.....ppp......"]

    /// 2.3: Farbe der Kappe (Schatzkammer). nil = Blau.
    static var capColor: UInt32?
    static func color(_ ch: Character) -> UInt32? { ch == "B" ? (capColor ?? palette[ch]) : palette[ch] }

    static func draw(_ s: [String], _ buf: inout KPixelBuffer, _ x: Double, _ y: Double, flash: Bool = false, mirror: Bool = false, scale: Double = 1) {
        let ox = Int(x.rounded()), oy = Int(y.rounded())
        let rows = s.count
        for (r, line) in s.enumerated() {
            let w = line.count
            for (c, ch) in line.enumerated() where ch != "." {
                guard let col = color(ch) else { continue }
                let color: UInt32 = flash && ch != "K" ? 0xFFFFFF : col
                if scale >= 0.999 {
                    buf.dot(mirror ? ox + w - 1 - c : ox + c, oy + r, color)
                } else if scale > 0.05 {
                    let cx = Double(w) / 2, by = Double(rows)
                    buf.dot(x + cx + (Double(c) - cx) * scale, y + by + (Double(r) - by) * scale, color)
                }
            }
        }
    }

    /// Gedreht zeichnen (Salto). Mittelpunkt cx/cy, Winkel im Uhrzeigersinn.
    static func drawRotated(_ s: [String], _ buf: inout KPixelBuffer, cx: Double, cy: Double, angle: Double, mirror: Bool = false) {
        let rows = s.map { Array($0) }
        let h = rows.count, w = rows.first?.count ?? 0
        let r = Int((Double(w * w + h * h).squareRoot() / 2).rounded(.up))
        let c = cos(-angle), sn = sin(-angle)
        let ox = Int(cx.rounded()), oy = Int(cy.rounded())
        for dy in -r...r {
            for dx in -r...r {
                var sx = Int((c * Double(dx) - sn * Double(dy) + Double(w) / 2).rounded(.down))
                let sy = Int((sn * Double(dx) + c * Double(dy) + Double(h) / 2).rounded(.down))
                guard sx >= 0, sy >= 0, sy < h, sx < w else { continue }
                if mirror { sx = w - 1 - sx }
                guard sx < rows[sy].count else { continue }
                let ch = rows[sy][sx]
                guard ch != ".", let col = color(ch) else { continue }
                buf.dot(ox + dx, oy + dy, col)
            }
        }
    }
}

// MARK: - Pixelschrift 3x5

enum KJumpFont {
    static let glyphs: [Character: String] = [
        "A": "010101111101101", "B": "110101110101110", "C": "011100100100011", "D": "110101101101110", "E": "111100110100111",
        "F": "111100110100100", "G": "011100101101011", "H": "101101111101101", "I": "111010010010111", "K": "101101110101101",
        "L": "100100100100111", "M": "101111111101101", "N": "110101101101101", "O": "010101101101010", "P": "110101110100100",
        "R": "110101110101101", "S": "011100010001110", "T": "111010010010010", "U": "101101101101111", "V": "101101101101010",
        "W": "101101111111101", "Z": "111001010100111", "!": "010010010000010", "+": "000010111010000", "1": "010110010010111",
        "2": "110001010100111", "3": "110001010001110", "4": "101101111001001", "5": "111100110001110", "6": "011100110101010",
        "7": "111001010010010", "8": "010101010101010", "9": "010101011001110", "0": "010101101101010", " ": "000000000000000",
    ]
    static func width(_ s: String) -> Int { s.count * 4 - 1 }
    static func draw(_ s: String, _ buf: inout KPixelBuffer, x: Int, y: Int, color: UInt32, shadow: UInt32?) {
        var cx = x
        for ch in s.uppercased() {
            let g = Array(glyphs[ch] ?? "000000000000000")
            if let shadow { for i in 0..<15 where g[i] == "1" { buf.dot(cx + i % 3 + 1, y + i / 3 + 1, shadow) } }
            for i in 0..<15 where g[i] == "1" { buf.dot(cx + i % 3, y + i / 3, color) }
            cx += 4
        }
    }
}

// MARK: - Welt

enum KJumpDraw {
    static func bands(_ buf: inout KPixelBuffer, _ a: UInt32, _ b: UInt32, _ y0: Int, _ y1: Int) {
        let n = 10
        for i in 0..<n {
            let ya = y0 + (y1 - y0) * i / n, yb = y0 + (y1 - y0) * (i + 1) / n
            buf.fill(0, ya, buf.w, yb - ya, KJumpMix.mix(a, b, Double(i) / Double(n - 1)))
        }
    }

    static func wrap(_ v: Double, _ m: Double) -> Double {
        guard m > 0 else { return 0 }
        let r = v.truncatingRemainder(dividingBy: m)
        return r < 0 ? r + m : r
    }

    static func clouds(_ buf: inout KPixelBuffer, _ s: Double, _ col: UInt32, y: Int, k: Double) {
        let step = 56 * k, off = wrap(s, step)
        var i = -1
        while Double(i) * step - off < Double(buf.w) + step {
            let x = (Double(i) * step - off).rounded(), yy = Double(y)
            buf.fill(x, yy, 18 * k, 4 * k, col)
            buf.fill(x + 3 * k, yy - 3 * k, 10 * k, 3 * k, col)
            buf.fill(x + 7 * k, yy - 5 * k, 5 * k, 2 * k, col)
            i += 1
        }
    }

    static func bush(_ b: inout KPixelBuffer, _ x: Int, _ gy: Int, _ c: UInt32, _ hi: UInt32) {
        b.fill(x, gy - 5, 14, 5, c); b.fill(x + 2, gy - 8, 9, 3, c); b.fill(x + 4, gy - 10, 4, 2, c)
        b.fill(x + 3, gy - 8, 2, 1, hi); b.fill(x + 5, gy - 10, 2, 1, hi)
    }

    static func pine(_ b: inout KPixelBuffer, _ x: Int, _ gy: Int, _ leaf: UInt32, _ trunk: UInt32, _ size: Int) {
        b.fill(x + 5, gy - 4, 2, 4, trunk)
        for r in 0..<size {
            let ww = max(1, Int(Double(r) * 0.45) + 1)
            b.fill(x + 6 - ww, gy - 4 - size + r, ww * 2, 1, leaf)
        }
    }

    static func bigTree(_ b: inout KPixelBuffer, _ x: Int, _ gy: Int, _ leaf: UInt32, _ trunk: UInt32) {
        b.fill(x + 8, gy - 22, 4, 22, trunk); b.fill(x + 7, gy - 3, 6, 3, trunk)
        func blob(_ bx: Int, _ by: Int, _ r: Int) {
            for dy in -r...r {
                let ww = Int(Double(r * r - dy * dy).squareRoot().rounded())
                b.fill(bx - ww, by + dy, ww * 2, 1, leaf)
            }
        }
        blob(x + 10, gy - 28, 8); blob(x + 4, gy - 24, 6); blob(x + 16, gy - 24, 6)
        b.fill(x + 6, gy - 32, 3, 1, KJumpMix.mix(leaf, 0xFFFFFF, 0.25))
    }

    /// Hintergrund und Boden einer Welt. `gy` ist die Oberkante des Bodens.
    static func world(_ b: inout KPixelBuffer, theme th: KJumpTheme, scroll: Double, t: Int, hour: Double, gy: Int, shift: Double = 0) {
        let w = b.w, h = b.h, td = Double(t), wd = Double(w), gyd = Double(gy)
        let tint = KJumpLight.tint(hour)
        func T(_ c: UInt32) -> UInt32 { KJumpMix.mix(c, tint.col, tint.amt) }
        let night = tint.night > 0.5
        if th.cave {
            bands(&b, T(th.sky.0), T(th.sky.1), 0, gy)
        } else {
            let s = KJumpLight.sky(th, hour)
            bands(&b, s.0, s.1, 0, gy)
            if tint.night > 0.2 {
                for i in 0..<34 {
                    let px = (i * 37 + 11) % w, py = (i * 23 + 5) % max(1, Int(gyd * 0.7))
                    if ((t / 20) + i * 3) % 11 != 0 { b.dot(px, py, i % 5 != 0 ? 0xFFFFFF : 0xFFF3C4) }
                }
                let ss = t % 420
                if ss < 26 {
                    b.dot(w - 10 - ss * 3, 8 + ss, 0xFFFFFF); b.dot(w - 9 - ss * 3, 7 + ss, 0x9AA3C7); b.dot(w - 8 - ss * 3, 7 + ss, 0x5E678F)
                }
            }
            let sunP = (hour - 6) / 14, moonP = wrap(hour + 24 - 19, 24) / 11
            if sunP > 0 && sunP < 1 && !th.fixedSky {
                let sx = wd * 0.08 + sunP * wd * 0.84 - shift * 2, sy = gyd * 0.62 - sin(sunP * .pi) * gyd * 0.42
                let c: UInt32 = (sunP < 0.15 || sunP > 0.85) ? 0xFFB45C : 0xFFE27A
                b.fill(sx, sy, 10, 10, c); b.fill(sx - 1, sy + 1, 12, 8, c); b.fill(sx + 1, sy - 1, 8, 12, c); b.fill(sx + 2, sy + 2, 4, 4, 0xFFF6C8)
            }
            if moonP > 0 && moonP < 1 && tint.night > 0.3 {
                let mx = wd * 0.1 + moonP * wd * 0.8, my = gyd * 0.55 - sin(moonP * .pi) * gyd * 0.38
                b.fill(mx, my, 8, 8, 0xFFF3C4); b.fill(mx - 1, my + 1, 10, 6, 0xFFF3C4); b.fill(mx + 1, my - 1, 6, 10, 0xFFF3C4)
                b.fill(mx + 3, my - 1, 6, 7, s.0)
            }
        }
        switch th.deco {
        case .hills:
            for x in 0..<w {
                let X = Double(x) + scroll * 0.08 + shift * 2
                let hh = Int((26 - abs(wrap(X / 22, 2) - 1) * 14 + sin(X / 7) * 2).rounded())
                b.fill(x, gy - hh - 12, 1, hh + 12, T(th.far))
                if hh > 20 { b.fill(x, gy - hh - 12, 1, 2, T(0xF4F8FF)) }
            }
            clouds(&b, td * 0.15 + scroll * 0.12, T(0xFFFFFF), y: Int(gyd * 0.45), k: 1)
            for x in 0..<w {
                let X = Double(x) + scroll * 0.25 + shift * 3
                let hh = Int((16 + sin(X / 14) * 6 + sin(X / 5.3) * 2).rounded())
                b.fill(x, gy - hh - 4, 1, hh + 4, T(th.mid))
            }
            let off = wrap(scroll * 0.55, 34)
            var i = -1
            while Double(i) * 34 - off < wd + 34 {
                bush(&b, Int((Double(i) * 34 - off).rounded()), gy, T(th.near), T(KJumpMix.mix(th.near, 0xFFFFFF, 0.2)))
                i += 1
            }
            if !night {
                for k in 0..<3 {
                    let bx = wrap(td * 0.5 + Double(k * 90), wd + 60) - 30, by = gyd * 0.3 + Double(k * 7) + sin(td / 20 + Double(k)) * 3
                    KJumpSprites.draw(((t / 8) + k) % 2 == 0 ? KJumpSprites.bird1 : KJumpSprites.bird2, &b, wd - bx, by)
                }
            }
        case .forest:
            for x in 0..<w {
                let X = Int((Double(x) + scroll * 0.1 + shift * 2) / 5)
                let hh = 22 + ((X * 7) % 5) * 3
                b.fill(x, gy - hh - 6, 1, hh + 6, T(th.far))
            }
            clouds(&b, td * 0.12 + scroll * 0.1, T(0xF4FBFF), y: Int(gyd * 0.35), k: 1)
            var off = wrap(scroll * 0.3, 26)
            var i = -1
            while Double(i) * 26 - off < wd + 26 { pine(&b, Int((Double(i) * 26 - off).rounded()), gy, T(th.mid), T(0x3A2414), 24); i += 1 }
            off = wrap(scroll * 0.6, 44)
            i = -1
            while Double(i) * 44 - off < wd + 44 { bigTree(&b, Int((Double(i) * 44 - off).rounded()), gy, T(th.near), T(0x4A2E16)); i += 1 }
            for k in 0..<7 {
                let lx = wrap(Double(k * 53) - td * 0.4 - scroll * 0.6, wd + 20) - 10, ly = wrap(td * 0.35 + Double(k * 29), gyd + 10) - 6
                let sw = sin(td / 14 + Double(k)) * 2
                b.dot(lx + sw, ly, k % 2 == 1 ? T(0xE0A21C) : T(0xC85F12))
                b.dot(lx + sw + 1, ly, k % 2 == 1 ? T(0xFFD25E) : T(0xFF8A2B))
            }
        case .cave:
            let wx = Int(wrap(wd * 0.7 - scroll * 0.15, wd + 60)) - 30
            b.fill(wx, 0, 10, gy, 0x2A5A9E)
            var y = 0
            while y < gy {
                let k = (y + Int(td * 1.5)) % 6
                b.fill(wx + 1 + k % 3, y, 2, 1, 0x7FD0FF); b.fill(wx + 6 + (k + 1) % 3, y, 1, 1, 0xBFF6FF)
                y += 2
            }
            for k in 0..<5 { b.dot(wx - 1 + (t / 3 + k * 3) % 12, gy - 1 - (t / 2 + k * 5) % 4, 0xBFF6FF) }
            for x in 0..<w {
                let X = Double(x) + scroll * 0.2
                let hh = Int((10 + abs(sin(X / 7)) * 8 + (Int(X / 9) % 3 == 0 ? 7 : 0)).rounded())
                b.fill(x, 0, 1, hh, th.far)
                if Int(X) % 9 == 4 { b.fill(x, hh, 1, 3, th.far) }
            }
            for k in 0..<3 {
                let dx = wrap(Double(k * 47) - scroll * 0.2, wd), dy = wrap(td * 1.2 + Double(k * 40), Double(max(1, gy - 16))) + 16
                b.dot(dx, dy, 0x7FD0FF)
            }
            for k in 0..<6 {
                let cx = Int(wrap(Double(k * 41 + 7) - scroll * 0.35, wd + 20)) - 10, cy = gy - 16 - (k % 3) * 12
                let gl = 0.5 + 0.5 * sin(td / 16 + Double(k))
                let c = KJumpMix.mix(0x2AA6C8, 0x9AF4FF, gl)
                b.fill(cx, cy, 2, 6, c); b.fill(cx - 1, cy + 2, 4, 3, c); b.dot(cx, cy + 1, 0xFFFFFF)
                if gl > 0.8 { b.dot(cx - 2, cy, 0xBFF6FF); b.dot(cx + 3, cy + 4, 0xBFF6FF) }
            }
            for x in 0..<w {
                let X = Double(x) + scroll * 0.5
                let hh = Int((6 + sin(X / 6) * 3).rounded())
                b.fill(x, gy - hh, 1, hh, th.mid)
            }
        case .clouds:
            clouds(&b, td * 0.1 + scroll * 0.1, T(0xFFFFFF), y: Int(gyd * 0.3), k: 1.2)
            let off = wrap(scroll * 0.3, 70)
            var i = -1
            while Double(i) * 70 - off < wd + 70 {
                let x = Int((Double(i) * 70 - off).rounded()), y = Int((gyd * 0.5 + sin(td / 40 + Double(i)) * 3).rounded())
                b.fill(x, y, 22, 4, T(0x5BC27A)); b.fill(x + 2, y + 4, 18, 3, T(0x9A5F2C))
                b.fill(x + 6, y + 7, 10, 3, T(0x7E4A1F)); b.fill(x + 9, y + 10, 4, 2, T(0x7E4A1F))
                pine(&b, x + 4, y, T(0x2E9E5B), T(0x5A3A1E), 10)
                i += 1
            }
            clouds(&b, td * 0.2 + scroll * 0.6 + 40, T(th.near), y: Int(gyd * 0.8), k: 1.7)
            for k in 0..<6 {
                let sx = wrap(Double(k * 31) - td * 0.2, wd), sy = Double((k * 19) % max(1, Int(gyd * 0.8)))
                if Int(td / 8 + Double(k)) % 6 < 3 { b.dot(sx, sy, 0xFFFFFF) }
            }
        case .snow:
            for x in 0..<w {
                let X = Double(x) + scroll * 0.08 + shift * 2
                let hh = Int((28 - abs(wrap(X / 18, 2) - 1) * 16 + sin(X / 6) * 2).rounded())
                b.fill(x, gy - hh - 12, 1, hh + 12, T(th.far))
                b.fill(x, gy - hh - 12, 1, 3, T(0xFFFFFF))
            }
            clouds(&b, td * 0.12 + scroll * 0.1, T(0xFFFFFF), y: Int(gyd * 0.4), k: 1)
            for x in 0..<w {
                let X = Double(x) + scroll * 0.25 + shift * 3
                let hh = Int((14 + sin(X / 13) * 5 + sin(X / 4.7) * 2).rounded())
                b.fill(x, gy - hh - 4, 1, hh + 4, T(th.mid))
                if Int(X) % 7 == 0 { b.dot(x, gy - hh - 3, T(0xC4D2EA)) }
            }
            var off = wrap(scroll * 0.55, 30)
            var i = -1
            while Double(i) * 30 - off < wd + 30 {
                let x = Int((Double(i) * 30 - off).rounded())
                pine(&b, x, gy, T(th.near), T(0x4A2E16), 20)
                var r = 0
                while r < 20 {
                    let ww = max(1, Int(Double(r) * 0.45) + 1)
                    b.fill(x + 6 - ww, gy - 24 + r, ww * 2, 1, T(0xFFFFFF))
                    r += 5
                }
                i += 1
            }
            off = wrap(scroll * 0.55 + 60, 150)
            i = -1
            while Double(i) * 150 - off < wd + 150 {
                let x = Int((Double(i) * 150 - off).rounded())
                b.fill(x + 1, gy - 7, 8, 7, 0xFFFFFF); b.fill(x, gy - 6, 10, 5, 0xFFFFFF); b.fill(x + 2, gy - 12, 6, 5, 0xFFFFFF)
                b.fill(x + 3, gy - 13, 4, 1, 0xFFFFFF); b.dot(x + 3, gy - 11, 0x05061A); b.dot(x + 6, gy - 11, 0x05061A)
                b.fill(x + 7, gy - 10, 2, 1, 0xFF8A2B); b.fill(x + 2, gy - 8, 6, 1, 0xFF3B5C)
                b.dot(x + 5, gy - 5, 0x05061A); b.dot(x + 5, gy - 3, 0x05061A)
                i += 1
            }
            for k in 0..<40 {
                let fx = wrap(Double(k * 37) + sin(td / 30 + Double(k)) * 6 - scroll * 0.3 - td * 0.15, wd)
                let fy = wrap(td * 0.35 * (1 + Double(k % 3) * 0.35) + Double(k * 29), gyd + 4)
                b.dot(fx, fy, k % 4 == 0 ? 0xDCE6F5 : 0xFFFFFF)
            }
        case .castle:
            for x in 0..<w {
                let Xf = (Double(x) + scroll * 0.12 + shift * 2) / 6
                let X = Int(Xf)
                let hh = X % 7 == 0 ? 50 : (X % 7 == 1 ? 44 : (X % 7 == 4 ? 40 : 30))
                b.fill(x, gy - hh, 1, hh, T(th.far))
                if X % 7 == 0 && Int(Xf * 6) % 6 == 2 {
                    b.fill(x, gy - 58, 1, 8, 0x05061A)
                    b.fill(x + 1, gy - 58 + (t / 8) % 2, 4, 3, 0xFF3B5C)
                }
            }
            let off = Int(scroll * 0.5) % 24
            b.fill(0, gy - 26, w, 26, T(th.mid))
            var x = -off
            while x < w { b.fill(x, gy - 30, 5, 4, T(th.mid)); x += 8 }
            var y = gy - 24
            while y < gy {
                var bx = ((y / 4) % 2 == 0 ? 4 : 0) - off
                while bx < w { b.fill(bx, y, 1, 3, T(0x3E1A26)); bx += 8 }
                y += 4
            }
            x = 6 - off
            while x < w {
                let f = abs(t / 5 + x) % 3
                b.fill(x + 1, gy - 20, 2, 6, 0x4A2E16)
                b.fill(x, gy - 24 - (f == 1 ? 1 : 0), 4, 4, 0xFF8A2B)
                b.fill(x + 1, gy - 25 - f % 2, 2, 3, 0xFFD25E)
                x += 24
            }
            for k in 0..<8 {
                let ex = wrap(Double(k * 29) + td * 0.2, wd), ey = gyd - wrap(td * 0.6 + Double(k * 23), gyd)
                b.dot(ex + sin(td / 10 + Double(k)) * 2, ey, k % 2 == 1 ? 0xFF8A2B : 0xFFD25E)
            }
        }
        // Boden
        b.fill(0, gy, w, 3, T(th.top))
        let o8 = Int(scroll) % 8
        let dirtA = T(th.dirt), dirtB = T(th.dirt2), topC = T(th.top), nearC = T(th.near)
        var yy = gy + 3
        while yy < h {
            var x = -o8 - 8
            while x < w {
                let k = ((x + o8 + 8) / 4 + (yy - gy - 3) / 4) & 1
                b.fill(x, yy, 4, 4, k == 1 ? dirtA : dirtB)
                x += 4
            }
            yy += 4
        }
        var gx = -o8
        while gx < w {
            if th.grass {
                let sw = sin(td / 12 + Double(gx) * 0.3) > 0 ? 1 : 0
                b.dot(gx + 2 + sw, gy - 1, topC); b.dot(gx + 5, gy - 1 - sw, topC)
                if ((gx + o8) / 8) % 5 == 0 { b.dot(gx + 3, gy - 2, 0xFF6B8A); b.dot(gx + 3, gy - 1, nearC) }
            } else {
                b.fill(gx + 2, gy + 3, 2, 1, topC)
            }
            gx += 8
        }
        if tint.night > 0.4 && !th.fixedSky {
            for k in 0..<9 {
                let fx = wrap(Double(k * 43) + td * 0.25, wd + 10) - 5 + sin(td / 30 + Double(k)) * 6
                let fy = Double(gy - 8 - (k * 13) % 30) + sin(td / 20 + Double(k * 2)) * 4
                if sin(td / 9 + Double(k) * 1.7) > -0.2 { b.dot(fx, fy, 0xC8FF6B) }
            }
        }
    }

    static func portal(_ buf: inout KPixelBuffer, x: Int, gy: Int, t: Int) {
        let h = 24
        var i = 0
        while i < h {
            let c: UInt32 = (i / 2) % 2 == 1 ? 0xFFFFFF : 0x05061A
            buf.fill(x, gy - h + i, 2, 2, c); buf.fill(x + 12, gy - h + i, 2, 2, c)
            i += 2
        }
        i = 0
        while i < 14 {
            let c: UInt32 = (i / 2) % 2 == 1 ? 0x05061A : 0xFFFFFF
            buf.fill(x + i, gy - h - 2, 2, 2, c)
            i += 2
        }
        for yy in (gy - h)..<gy {
            for xx in (x + 2)..<(x + 12) {
                let v = sin(Double(xx) * 1.3 + Double(yy) * 0.7 + Double(t) * 0.25)
                buf.dot(xx, yy, v > 0.3 ? 0x47E0FF : (v > -0.4 ? 0x3D6BFF : 0x2747FF))
            }
        }
        let f = (t / 6) % 2
        buf.fill(x + 6, gy - h - 10, 1, 8, 0xFF8A2B); buf.fill(x + 7, gy - h - 10 + f, 5, 3, 0xFF8A2B); buf.fill(x + 7, gy - h - 9 + f, 2, 1, 0xFFD25E)
        for k in 0..<6 {
            let a = Double(t) / 14 + Double(k) * .pi / 3
            buf.dot(Double(x + 7) + cos(a) * 9, Double(gy - 12) + sin(a) * 13, k % 2 == 1 ? 0x47E0FF : 0xFFFFFF)
        }
    }

    static func campfire(_ buf: inout KPixelBuffer, x: Int, y: Int, t: Int, moving: Bool) {
        buf.fill(x, y - 2, 12, 2, 0x7A4416); buf.fill(x + 2, y - 3, 8, 1, 0x7A4416)
        let f = (t / 6) % 3
        buf.fill(x + 3, y - 8, 6, 6, 0xFF3B1E)
        buf.fill(x + 4, y - 10 + (f == 1 ? 1 : 0), 4, 7, 0xFF8A2B)
        buf.fill(x + 5, y - 7 - (f == 2 ? 1 : 0), 2, 4, 0xFFD25E)
        if moving { for k in 0..<3 { buf.dot(x + 4 + (t / 9 + k * 3) % 5, y - 12 - (t / 3 + k * 7) % 10, 0xFFD25E) } }
    }

    static func bossBar(_ buf: inout KPixelBuffer, x: Int, y: Int, hp: Int, max: Int) {
        let n = Swift.max(1, Swift.min(max, 10)), bw = 4
        let x0 = x + 11 - (n * (bw + 1)) / 2
        for i in 0..<n {
            buf.fill(x0 + i * (bw + 1) - 1, y - 1, bw + 2, 4, 0x05061A)
            buf.fill(x0 + i * (bw + 1), y, bw, 2, i < hp ? 0xFF3B5C : 0x3A2A4A)
        }
    }

    /// Standbild fuer Widgets: Figur im aktuellen Level, Tor oder Boss rechts.
    static func still(level: Int, total: Int, hour: Double, w: Int, h: Int, groundInset: Int = 22) -> CGImage? {
        var buf = KPixelBuffer(w: w, h: h)
        let gy = h - groundInset
        let mode = KJumpTheme.mode(level: level, total: total)
        world(&buf, theme: KJumpTheme.theme(level: level, total: total), scroll: Double(level * 37), t: 40, hour: hour, gy: gy)
        switch mode {
        case .rest:
            campfire(&buf, x: w / 2 + 4, y: gy, t: 0, moving: false)
            KJumpSprites.draw(KJumpSprites.sit, &buf, Double(w / 2 - 16), Double(gy - 12))
        case .boss:
            KJumpSprites.draw(KJumpSprites.run[1], &buf, Double(w) * 0.18, Double(gy - 12))
            KJumpSprites.draw(KJumpSprites.boss, &buf, Double(w - 28), Double(gy - 21))
        case .level:
            KJumpSprites.draw(KJumpSprites.run[1], &buf, Double(w) * 0.18, Double(gy - 12))
            portal(&buf, x: w - 22, gy: gy, t: 8)
        }
        return buf.image()
    }
}
