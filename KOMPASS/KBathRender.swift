import Foundation
import CoreGraphics

// B221: Pixelgrafik der Bad-Vorschau. Alle Figuren, Gegenstaende und Bewegungen
// sind eigene Zeichnungen und werden in ihrer Originalaufloesung berechnet.

enum KPix {
    static let K: UInt32 = 0x05061A, n: UInt32 = 0x0B0F2E, d: UInt32 = 0x151D55, b: UInt32 = 0x2539A8
    static let l: UInt32 = 0x4C7BF0, s: UInt32 = 0x8FB8FF, q: UInt32 = 0xC8DEFF, r: UInt32 = 0xA8340A
    static let o: UInt32 = 0xF26A12, a: UInt32 = 0xFF9A2E, y: UInt32 = 0xFFD25E, c: UInt32 = 0xFFF3D6
    static let w: UInt32 = 0xFFFFFF, h: UInt32 = 0x4A2418, p: UInt32 = 0xFFC49A, g: UInt32 = 0x1C6A78
    static let G: UInt32 = 0x2C9A8E, m: UInt32 = 0x6E78B8
    static let white2: UInt32 = 0xEAF2FF, shade: UInt32 = 0xB4C6EE, metal: UInt32 = 0x8EA2D6
    static let mint: UInt32 = 0x7FE0D0, teal: UInt32 = 0x247A74

    static func color(_ character: Character) -> UInt32? {
        switch character {
        case "K": return K
        case "n": return n
        case "d": return d
        case "b": return b
        case "l": return l
        case "s": return s
        case "q": return q
        case "r": return r
        case "o": return o
        case "a": return a
        case "y": return y
        case "c": return c
        case "w": return w
        case "h": return h
        case "p": return p
        case "g": return g
        case "G": return G
        case "m": return m
        case "4": return white2
        case "5": return shade
        case "6": return metal
        case "7": return mint
        default: return nil
        }
    }
}

struct KPixelCanvas {
    let width: Int
    let height: Int
    var originX = 0
    var originY = 0
    private(set) var bytes: [UInt8]

    init(width: Int, height: Int) {
        self.width = max(1, width)
        self.height = max(1, height)
        self.bytes = [UInt8](repeating: 0, count: self.width * self.height * 4)
    }

    mutating func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: UInt32) {
        let left = max(0, x - originX), top = max(0, y - originY)
        let right = min(width, x - originX + w), bottom = min(height, y - originY + h)
        guard right > left, bottom > top else { return }
        let red = UInt8((color >> 16) & 0xFF), green = UInt8((color >> 8) & 0xFF), blue = UInt8(color & 0xFF)
        for row in top..<bottom {
            var index = (row * width + left) * 4
            for _ in left..<right {
                bytes[index] = red
                bytes[index + 1] = green
                bytes[index + 2] = blue
                bytes[index + 3] = 255
                index += 4
            }
        }
    }

    mutating func sprite(_ x: Int, _ y: Int, _ rows: [String], scale: Int = 1, flip: Bool = false, tint: UInt32? = nil) {
        for (rowIndex, row) in rows.enumerated() {
            let characters = flip ? Array(row.reversed()) : Array(row)
            for (column, character) in characters.enumerated() where character != "." {
                guard let color = tint ?? KPix.color(character) else { continue }
                rect(x + column * scale, y + rowIndex * scale, scale, scale, color)
            }
        }
    }

    mutating func disc(_ cx: Int, _ cy: Int, _ radius: Int, _ color: UInt32) {
        for offset in -radius...radius {
            let half = Int(Double(radius * radius - offset * offset).squareRoot() + 0.5)
            rect(cx - half, cy + offset, 2 * half + 1, 1, color)
        }
    }

    mutating func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ thickness: Int, _ color: UInt32) {
        let count = max(abs(x1 - x0), abs(y1 - y0)) + 1
        for i in 0...count {
            let t = Double(i) / Double(count)
            let x = Double(x0) + Double(x1 - x0) * t - Double(thickness) / 2
            let y = Double(y0) + Double(y1 - y0) * t - Double(thickness) / 2
            rect(Int(x), Int(y), thickness, thickness, color)
        }
    }

    mutating func glint(_ x: Int, _ y: Int, _ phase: Int) {
        let step = ((phase % 3) + 3) % 3
        if step == 0 { rect(x, y, 1, 1, KPix.w); return }
        let length = step + 1
        rect(x - length, y, 2 * length + 1, 1, KPix.w)
        rect(x, y - length, 1, 2 * length + 1, KPix.w)
        rect(x, y, 1, 1, KPix.y)
    }

    mutating func word(_ text: String, x: Int, y: Int, color: UInt32) {
        var cursor = x
        for character in text {
            guard let glyph = KBathAssets.glyphs[character] else { cursor += 4; continue }
            let rows = glyph.split(separator: "/")
            for (rowIndex, row) in rows.enumerated() {
                for (column, value) in row.enumerated() where value == "#" {
                    rect(cursor + column, y + rowIndex, 1, 1, color)
                }
            }
            cursor += (rows.first?.count ?? 3) + 1
        }
    }

    static func wordWidth(_ text: String) -> Int {
        var total = 0
        for character in text {
            if let glyph = KBathAssets.glyphs[character] {
                total += (glyph.split(separator: "/").first?.count ?? 3) + 1
            } else { total += 4 }
        }
        return max(1, total - 1)
    }

    func image() -> CGImage? {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

enum KBathRoom {
    static let width = KBathAssets.roomWidth
    static let height = KBathAssets.roomHeight
    static let top = 66

    private static func decode(_ base64: String, _ palette: [UInt32]) -> [UInt32] {
        var result: [UInt32] = []
        result.reserveCapacity(width * height)
        let data = [UInt8](Data(base64Encoded: base64) ?? Data())
        var index = 0
        while index + 1 < data.count {
            let color = palette[min(palette.count - 1, Int(data[index + 1]))]
            for _ in 0..<Int(data[index]) { result.append(color) }
            index += 2
        }
        return result
    }

    static let bathPixels: [UInt32] = decode(KBathAssets.room, KBathAssets.palette)
    static let homePixels: [UInt32] = decode(KHomeAssets.room, KHomeAssets.palette)

    static func pixels(for room: KBathRoomKind) -> [UInt32] { room == .bad ? bathPixels : homePixels }

    static func draw(into canvas: inout KPixelCanvas, room: KBathRoomKind = .bad) {
        let pixels = pixels(for: room)
        guard pixels.count == width * height else { return }
        for row in 0..<min(height, canvas.height) {
            var column = 0
            while column < canvas.width {
                let source = min(width - 1, max(0, canvas.originX + column))
                canvas.rect(canvas.originX + column, top + row, 1, 1, pixels[row * width + source])
                column += 1
            }
        }
    }
}

// Wo die Figur steht und wohin ihre Hand bei welcher Stelle greift.
struct KBathSpot {
    var stand: Int
    var wipeX: Int, wipeY: Int, swingX: Int, swingY: Int
    var pointX: Int, pointY: Int
    var kneel = false

    // Hoehe, in der gesprueht wird (unterhalb des Gesichts).
    var sprayY: Int {
        switch stand {
        case 4: return 196
        case 76: return 176
        case 152: return pointY < 170 ? 160 : 183
        case 244: return 186
        case 326: return 179
        case 442: return 178
        case 484: return 176
        default: return 203
        }
    }

    static func of(_ target: KBathTarget) -> KBathSpot {
        switch target {
        case .trockner: return KBathSpot(stand: 4, wipeX: 48, wipeY: 198, swingX: 7, swingY: 3, pointX: 58, pointY: 201, kneel: true)
        case .regal: return KBathSpot(stand: 76, wipeX: 120, wipeY: 167, swingX: 12, swingY: 3, pointX: 124, pointY: 170)
        case .spiegel: return KBathSpot(stand: 152, wipeX: 204, wipeY: 153, swingX: 13, swingY: 10, pointX: 208, pointY: 150)
        case .waschbecken: return KBathSpot(stand: 152, wipeX: 199, wipeY: 181, swingX: 9, swingY: 4, pointX: 206, pointY: 180)
        case .heizung: return KBathSpot(stand: 244, wipeX: 290, wipeY: 192, swingX: 14, swingY: 5, pointX: 294, pointY: 184)
        case .wc: return KBathSpot(stand: 326, wipeX: 364, wipeY: 187, swingX: 7, swingY: 2, pointX: 386, pointY: 190)
        case .scheibe: return KBathSpot(stand: 442, wipeX: 486, wipeY: 168, swingX: 13, swingY: 16, pointX: 496, pointY: 165)
        case .duscharmatur: return KBathSpot(stand: 484, wipeX: 527, wipeY: 169, swingX: 5, swingY: 4, pointX: 538, pointY: 169)
        case .abfluss: return KBathSpot(stand: 490, wipeX: 524, wipeY: 206, swingX: 5, swingY: 2, pointX: 537, pointY: 211, kneel: true)
        case .waschmaschine: return KBathSpot(stand: 10, wipeX: 62, wipeY: 196, swingX: 6, swingY: 4, pointX: 66, pointY: 184)
        case .waeschetrockner: return KBathSpot(stand: 98, wipeX: 150, wipeY: 196, swingX: 6, swingY: 4, pointX: 156, pointY: 174)
        case .spuelmaschine: return KBathSpot(stand: 210, wipeX: 262, wipeY: 198, swingX: 6, swingY: 4, pointX: 266, pointY: 190)
        case .muelleimer: return KBathSpot(stand: 320, wipeX: 372, wipeY: 186, swingX: 5, swingY: 3, pointX: 376, pointY: 182)
        case .gelberSack: return KBathSpot(stand: 418, wipeX: 509, wipeY: 196, swingX: 5, swingY: 3, pointX: 506, pointY: 190)
        case .aufgabe: return KBathSpot(stand: 514, wipeX: 566, wipeY: 178, swingX: 7, swingY: 3, pointX: 570, pointY: 172)
        }
    }

    static let pause = 238
    static let center = 326
}

// Bewegung der Figur: von der alten Stelle zur neuen.
struct KBathStage {
    var from: Int
    var to: Int
    var start: Date
    var animated = true

    var duration: TimeInterval {
        guard animated, from != to else { return 0 }
        return min(1.8, max(0.35, Double(abs(to - from)) / 170))
    }
    func isWalking(_ now: Date) -> Bool { now.timeIntervalSince(start) < duration }
    func position(_ now: Date) -> Int {
        guard duration > 0 else { return to }
        let raw = min(1, max(0, now.timeIntervalSince(start) / duration))
        let eased = raw * raw * (3 - 2 * raw)
        return Int(Double(from) + Double(to - from) * eased)
    }
    func working(_ now: Date) -> TimeInterval { max(0, now.timeIntervalSince(start) - duration) }
}

enum KBathPose { case stand, walk, sit, kneel, cheer }

enum KBathScene {
    static let viewWidth = 195
    static let viewHeight = KBathAssets.roomHeight
    private static let floor = 218

    private static let head = ["...hhhhh....", "..hhhhhhh...", ".hhhhhhhhh..", ".hhhhhpppp..", ".hhhpppKpp..",
                               "..hppppKpp..", "...ppppppp..", "...pppprr...", ".....pp....."]
    private static let torso = ["....oooo....", "...oooooo...", "...oooooo...", "...oooooo...", "...bbbbbb..."]
    private static let legsStand = ["....bbbbb...", "....bb.bb...", "....bb.bb...", "....KKKKKK.."]
    private static let legsWalkA = ["...bbbbbbb..", "..bbb...bb..", ".bbb.....bb.", ".KKK.....KKK"]
    private static let legsWalkB = ["....bbbb....", "....bbbb....", ".....bbb....", ".....KKKK..."]
    private static let legsSit = ["....bbbbbbbb", "....bbbbbbbb", "..........bb", "..........KKK"]
    private static let legsKneel = ["...bbbbbbb..", "..KKbbbbbKK."]
    private static let cheerRows = ["....hhhh....", "...hhhhhh...", "..hhhhhhhh..", "p.hppppphh.p", "p.pKppKpph.p",
                                    "o.pppppppp.o", "oo.prrrrp.oo", ".oo.pppp.oo.", "..oooaaooo..", "...oooooo...",
                                    "...oooooo...", "...oooooo...", "...bbbbbb...", "...bbbbbb...", "...bb..bb...",
                                    "..bb....bb..", "..bb....bb..", ".KKK....KKK."]

    private struct Tool {
        var action: KBathAction
        var liquid: UInt32
        var paper: Bool
        var targetX: Int
        var targetY: Int
        var toilet: Bool
    }

    // MARK: - Bild

    static func render(run: KBathRun, stage: KBathStage, now: Date,
                       resting: Bool = false, idle: Bool = false) -> CGImage? {
        let animated = stage.animated
        let k = animated ? Int(max(0, now.timeIntervalSince(stage.start)) * 20) : 0
        let x = stage.position(now)
        let walking = stage.isWalking(now)
        var canvas = KPixelCanvas(width: viewWidth, height: viewHeight)
        canvas.originX = max(0, min(KBathRoom.width - viewWidth, x + 18 - 88))
        canvas.originY = KBathRoom.top
        KBathRoom.draw(into: &canvas, room: run.room)

        let working = (!walking && !resting && !idle) ? run.current : nil
        for target in KBathTarget.targets(in: run.room) {
            drawState(&canvas, target: target, run: run, current: working, worked: stage.working(now), k: k)
        }
        for soak in run.soaks(now: now) where soak.remaining > 0 || soak.hasOpenFollowUp {
            drawBubble(&canvas, target: soak.target, ready: soak.remaining <= 0, k: k)
        }
        for target in KBathTarget.targets(in: run.room) where run.isRunning(target, now: now) {
            drawRunning(&canvas, target: target, k: k)
        }

        if run.isFinished && !walking {
            for i in 0..<16 {
                canvas.glint(canvas.originX + 14 + (i * 37) % 168, 92 + (i * 53) % 92, k / 3 + i)
            }
            let hop = [0, 4, 8, 10, 8, 4, 0, 0, 0, 0]
            let jump = (animated && k < 60) ? hop[k % 10] : 0
            canvas.sprite(x, floor - 54 - jump, cheerRows, scale: 3)
        } else if walking {
            figure(&canvas, x: x, pose: .walk, flip: stage.to < stage.from, hand: nil, tool: nil, k: k)
        } else if resting {
            canvas.rect(x + 4, 206, 26, 4, KPix.a)
            canvas.rect(x + 6, 210, 3, 8, KPix.h)
            canvas.rect(x + 24, 210, 3, 8, KPix.h)
            let sip = (k / 22) % 2 == 1 ? -8 : 0
            figure(&canvas, x: x, pose: .sit, flip: false, hand: (x + 40, 194 + sip), tool: nil, k: k)
            cup(&canvas, x + 40, 194 + sip, k)
        } else if !idle, let step = run.current {
            let spot = KBathSpot.of(step.target)
            let hand = handPosition(step.action, spot: spot, k: k)
            let text = step.text.lowercased()
            let tool = Tool(action: step.action,
                            liquid: text.contains("blau") ? KPix.l : KPix.a,
                            paper: text.contains("zewa") || text.contains("papier") || text.contains("feuchttuch"),
                            targetX: spot.pointX, targetY: spot.pointY, toilet: step.target == .wc)
            figure(&canvas, x: x, pose: spot.kneel ? .kneel : .stand, flip: false, hand: hand, tool: tool, k: k)
        } else {
            figure(&canvas, x: x, pose: .stand, flip: false, hand: nil, tool: nil, k: k)
        }
        return canvas.image()
    }

    private static func handPosition(_ action: KBathAction, spot: KBathSpot, k: Int) -> (Int, Int) {
        let t = Double(k)
        let raw = rawHand(action, spot: spot, k: k, t: t)
        // Die Hand bleibt vor der Figur, damit nichts das Gesicht verdeckt.
        return (max(raw.0, spot.stand + 37), raw.1)
    }

    private static func rawHand(_ action: KBathAction, spot: KBathSpot, k: Int, t: Double) -> (Int, Int) {
        switch action {
        case .wischen:
            return (spot.wipeX + Int(Double(spot.swingX) * sin(t * 0.55)),
                    spot.wipeY + Int(Double(spot.swingY) * cos(t * 0.55)))
        case .spruehen:
            return (spot.stand + 39, spot.sprayY + ((k / 4) % 2))
        case .einfuellen:
            return (spot.pointX - 21, spot.pointY - 12)
        case .streuen:
            return (spot.pointX - 17, spot.pointY - 17 + [0, -2, 0, 2][(k / 2) % 4])
        case .abziehen:
            let cycle = Double(k % 48) / 48
            let column = cycle < 0.5 ? 0 : 14
            let stroke = (cycle * 2).truncatingRemainder(dividingBy: 1)
            return (spot.wipeX - 12 + column, spot.wipeY - spot.swingY + Int(Double(2 * spot.swingY + 14) * stroke))
        case .buersten:
            return (spot.pointX - 19 + [-3, -1, 1, 3, 1, -1][(k / 2) % 6], spot.pointY - (spot.kneel ? 9 : 15))
        case .schrauben:
            return (spot.pointX - 16, spot.pointY - 8 + Int(4 * sin(t * 0.5)))
        case .einstellen:
            return (spot.pointX - 14, spot.pointY - 4 + [0, 0, 2, 0][(k / 5) % 4])
        case .raeumen:
            let cycle = Double(k % 40) / 40
            return (spot.wipeX - 20 + Int(cycle * 26), spot.wipeY - 6 - Int(sin(cycle * Double.pi) * 12))
        case .wechseln:
            return (spot.pointX - 10, spot.pointY - 2 + Int(5 * sin(t * 0.4)))
        case .erledigen:
            return (spot.wipeX - 16 + Int(Double(spot.swingX) * sin(t * 0.35)), spot.wipeY + Int(Double(spot.swingY) * cos(t * 0.35)))
        }
    }

    // MARK: - Figur und Werkzeuge

    private static func figure(_ canvas: inout KPixelCanvas, x: Int, pose: KBathPose, flip: Bool,
                               hand: (Int, Int)?, tool: Tool?, k: Int) {
        let legs: [String]
        var hop = 0
        switch pose {
        case .walk:
            legs = [legsWalkA, legsStand, legsWalkB, legsStand][(k / 3) % 4]
            hop = [0, 2, 0, 2][(k / 3) % 4]
        case .sit: legs = legsSit
        case .kneel: legs = legsKneel
        default: legs = legsStand
        }
        let rows = head + torso + legs
        let y = floor - rows.count * 3 - hop
        canvas.rect(x + 9, floor - 1, pose == .sit ? 28 : 22, 2, KPix.K)
        canvas.sprite(x, y, rows, scale: 3, flip: flip)
        var sx = x + (flip ? 20 : 16)
        let sy = y + 31
        if pose == .walk {
            let swing = [7, 0, -7, 0][(k / 3) % 4] * (flip ? -1 : 1)
            canvas.line(sx, sy, sx + swing, sy + 11, 4, KPix.a)
            canvas.rect(sx + swing - 2, sy + 11, 5, 4, KPix.p)
        } else if let grip = hand {
            let (hx, hy) = grip
            sx += flip ? -8 : 8
            let mx = (sx + hx) / 2, my = (sy + hy) / 2 + 5
            canvas.line(sx, sy, mx, my, 6, KPix.K)
            canvas.line(mx, my, hx, hy, 6, KPix.K)
            canvas.line(sx, sy, mx, my, 4, KPix.a)
            canvas.line(mx, my, hx, hy, 3, KPix.p)
            if let tool { draw(tool, &canvas, hx, hy, k) }
            canvas.rect(hx - 2, hy - 2, 5, 5, KPix.p)
        } else {
            canvas.line(sx, sy, sx + 3, sy + 13, 4, KPix.a)
            canvas.rect(sx + 1, sy + 12, 5, 4, KPix.p)
        }
    }

    private static func draw(_ tool: Tool, _ canvas: inout KPixelCanvas, _ x: Int, _ y: Int, _ k: Int) {
        switch tool.action {
        case .wischen:
            canvas.rect(x - 2, y - 6, 13, 11, KPix.K)
            canvas.rect(x - 1, y - 5, 11, 9, tool.paper ? KPix.white2 : KPix.y)
            canvas.rect(x - 1, y - 5, 11, 2, tool.paper ? KPix.w : KPix.c)
        case .spruehen:
            canvas.rect(x - 1, y - 3, 10, 16, KPix.K)
            canvas.rect(x, y - 2, 8, 14, KPix.G)
            canvas.rect(x, y + 3, 8, 4, KPix.w)
            canvas.rect(x + 1, y - 7, 7, 5, KPix.o)
            canvas.rect(x + 7, y - 7, 4, 2, KPix.o)
            if (k / 3) % 3 < 2 {
                for i in 0..<16 {
                    let along = noise(k, i)
                    let spread = noise(i, k + 7) - 0.5
                    let color = [KPix.w, KPix.q, KPix.mint][(i + k) % 3]
                    canvas.rect(x + 13 + Int(along * 18), y - 6 + Int(spread * 16 * along), 2, 2, color)
                }
            }
        case .einfuellen:
            for i in 0..<14 {
                canvas.rect(x - 2 + i, y - 9 + Int(Double(i) * 0.65), 5, 10, i < 11 ? tool.liquid : KPix.w)
            }
            canvas.rect(x + 11, y + 1, 5, 5, KPix.K)
            let fall = Double(max(0, tool.targetY - y - 5))
            for i in 0..<5 {
                let t = Double((k * 2 + i * 5) % 24) / 24
                canvas.rect(x + 15 + Int(t * 8), y + 5 + Int(t * t * fall), 2, 3,
                            tool.liquid == KPix.l ? KPix.s : KPix.y)
            }
        case .streuen:
            canvas.rect(x - 3, y - 8, 17, 15, KPix.K)
            canvas.rect(x - 2, y - 7, 15, 13, KPix.w)
            canvas.rect(x - 2, y - 3, 15, 5, KPix.o)
            let fall = Double(max(0, tool.targetY - y))
            for i in 0..<12 {
                let t = Double((k * 2 + i * 7) % 20) / 20
                canvas.rect(x + 13 + (i % 4) * 2 + Int(t * 7), y + Int(t * t * fall), 2, 2,
                            i % 3 == 0 ? KPix.mint : KPix.w)
            }
        case .abziehen:
            canvas.line(x, y, x + 10, y - 5, 4, KPix.K)
            canvas.rect(x + 8, y - 9, 22, 6, KPix.K)
            canvas.rect(x + 9, y - 8, 20, 2, KPix.y)
            canvas.rect(x + 9, y - 6, 20, 2, KPix.white2)
        case .buersten:
            let wiggle = [-6, -2, 3, 7, 3, -2][(k / 2) % 6]
            let ex = tool.targetX - 6 + wiggle, ey = tool.targetY + 1
            canvas.line(x, y, ex, ey, 5, KPix.K)
            canvas.line(x, y, ex, ey, 3, KPix.white2)
            canvas.rect(ex - 4, ey - 2, 9, 6, KPix.G)
            canvas.rect(ex - 4, ey + 2, 9, 2, KPix.teal)
            for i in 0..<6 {
                let t = Double((k + i * 4) % 12) / 12
                let lift = sin(t * Double.pi) * Double(8 + (i % 3) * 3)
                canvas.rect(ex - 12 + i * 5, ey - 4 - Int(lift), 2, 2, tool.toilet ? KPix.w : KPix.shade)
            }
        case .schrauben:
            let ex = tool.targetX - 3, ey = tool.targetY - 1
            let turn = (k / 6) % 2 == 0 ? -3 : 3
            canvas.line(x, y, ex, ey + turn / 2, 6, KPix.K)
            canvas.line(x, y, ex, ey + turn / 2, 4, KPix.metal)
            canvas.rect(ex - 3, ey - 5 + turn, 10, 4, KPix.shade)
            canvas.rect(ex - 3, ey + 2 + turn, 10, 3, KPix.shade)
            canvas.rect(ex - 3, ey - 2 + turn, 4, 5, KPix.metal)
        case .einstellen:
            // Finger drueckt auf den Knopf, ein kleines Licht antwortet.
            canvas.rect(x - 1, y - 2, 6, 5, KPix.K)
            canvas.rect(x, y - 1, 4, 3, KPix.p)
            if (k / 6) % 2 == 0 { canvas.rect(tool.targetX + 2, tool.targetY - 4, 4, 4, KPix.y) }
        case .raeumen:
            canvas.rect(x - 2, y - 1, 15, 4, KPix.K)
            canvas.rect(x - 1, y, 13, 2, KPix.white2)
            canvas.rect(x + 1, y - 5, 4, 5, KPix.K)
            canvas.rect(x + 2, y - 4, 2, 4, KPix.w)
        case .wechseln:
            canvas.rect(x - 3, y - 2, 18, 20, KPix.K)
            canvas.rect(x - 2, y - 1, 16, 18, KPix.G)
            canvas.rect(x - 2, y - 1, 16, 3, KPix.teal)
            canvas.rect(x + 3, y - 6, 6, 5, KPix.K)
        case .erledigen:
            canvas.rect(x - 1, y - 5, 12, 10, KPix.K)
            canvas.rect(x, y - 4, 10, 8, KPix.y)
            canvas.rect(x + 2, y - 2, 6, 1, KPix.a)
            canvas.rect(x + 2, y + 1, 4, 1, KPix.a)
        }
    }

    private static func cup(_ canvas: inout KPixelCanvas, _ x: Int, _ y: Int, _ k: Int) {
        canvas.rect(x - 1, y - 7, 12, 12, KPix.K)
        canvas.rect(x, y - 6, 10, 10, KPix.w)
        canvas.rect(x, y - 3, 10, 3, KPix.o)
        canvas.rect(x + 10, y - 4, 3, 6, KPix.w)
        for i in 0..<3 {
            let rise = y - 10 - ((k / 2 + i * 5) % 15)
            canvas.rect(x + 3 + ((rise / 3 + i) % 3), rise, 2, 2, KPix.q)
        }
        canvas.rect(x - 2, y - 2, 5, 5, KPix.p)
    }

    private static func noise(_ a: Int, _ b: Int) -> Double {
        let value = sin(Double(a) * 12.9898 + Double(b) * 78.233) * 43758.5453
        return value - value.rounded(.down)
    }

    // MARK: - Schmutz, Mittel, Glanz

    private struct Spot { var x: Int, y: Int, w: Int, h: Int, color: UInt32 }

    private static func scatter(_ count: Int, _ x0: Int, _ x1: Int, _ y0: Int, _ y1: Int,
                                _ w: Int, _ h: Int, _ color: UInt32, _ seed: Int) -> [Spot] {
        (0..<count).map { i in
            Spot(x: x0 + Int(noise(seed, i) * Double(x1 - x0)),
                 y: y0 + Int(noise(i, seed + 31) * Double(y1 - y0)), w: w, h: h, color: color)
        }.sorted { $0.y < $1.y }
    }

    private static func dirt(_ target: KBathTarget) -> [Spot] {
        switch target {
        case .spiegel: return scatter(24, 196, 227, 121, 163, 3, 2, KPix.m, 3)
        case .waschbecken:
            return [(207, 175), (214, 174), (203, 177), (209, 181), (212, 185), (196, 189), (224, 189), (231, 190)]
                .map { Spot(x: $0.0, y: $0.1, w: 2, h: 2, color: KPix.m) }
        case .trockner: return scatter(34, 34, 70, 184, 208, 3, 2, KPix.shade, 5)
        case .regal:
            return scatter(10, 108, 148, 148, 150, 3, 2, KPix.shade, 7) + scatter(10, 108, 148, 168, 170, 3, 2, KPix.shade, 9)
                + scatter(10, 108, 148, 187, 190, 3, 2, KPix.shade, 11)
        case .heizung: return scatter(34, 277, 321, 178, 196, 3, 2, KPix.m, 13)
        case .wc:
            return [(374, 192), (383, 193), (392, 192), (379, 200), (396, 203), (369, 197)]
                .map { Spot(x: $0.0, y: $0.1, w: 3, h: 2, color: KPix.m) }
        case .scheibe: return scatter(60, 484, 522, 117, 203, 2, 2, KPix.q, 17)
        case .duscharmatur:
            return [(536, 166), (542, 170), (538, 172), (533, 168), (544, 164), (540, 161)]
                .map { Spot(x: $0.0, y: $0.1, w: 2, h: 2, color: KPix.m) }
        case .abfluss: return scatter(18, 527, 546, 208, 214, 3, 1, KPix.h, 19)
        default: return []
        }
    }

    private static func foamPoints(_ target: KBathTarget) -> [(Int, Int)] {
        switch target {
        case .spiegel: return [(200, 130), (212, 142), (222, 128), (206, 155), (218, 160)]
        case .waschbecken: return [(202, 176), (207, 174), (211, 171), (216, 172), (209, 179), (214, 183), (204, 186)]
        case .trockner: return [(40, 190), (52, 200), (62, 188)]
        case .regal: return [(112, 148), (128, 167), (142, 186), (118, 188)]
        case .heizung: return [(282, 180), (296, 192), (310, 182), (318, 198)]
        case .wc: return [(371, 190), (377, 188), (386, 189), (394, 188), (401, 190)]
        case .scheibe: return [(488, 130), (508, 142), (494, 160), (516, 170), (486, 186), (506, 196), (518, 122)]
        case .duscharmatur: return [(534, 165), (540, 162), (545, 168), (537, 172), (531, 170)]
        case .abfluss: return [(531, 210), (536, 208), (542, 210)]
        default: return []
        }
    }

    private static func drawState(_ canvas: inout KPixelCanvas, target: KBathTarget, run: KBathRun,
                                  current: KBathStep?, worked: TimeInterval, k: Int) {
        let own = run.steps.filter { $0.target == target }
        guard !own.isEmpty else { return }
        let done = own.filter { run.isDone($0.id) }.count
        let active = current?.target == target
        let share = active ? min(0.9, worked / 8) : 0
        let progress = (Double(done) + share) / Double(own.count)
        let spots = dirt(target)
        let removed = min(spots.count, Int(progress * Double(spots.count) + 0.999))
        for spot in spots.dropFirst(progress <= 0 ? 0 : removed) {
            canvas.rect(spot.x, spot.y, spot.w, spot.h, spot.color)
            if target == .spiegel || target == .scheibe {
                canvas.rect(spot.x + 1, spot.y + 2, 1, 2, spot.color)
            }
        }

        // Aufgetragene Mittel in der Reihenfolge, in der sie benutzt wurden.
        var products: [KBathStep] = []
        for id in run.doneOrder {
            guard let step = run.step(id), step.target == target else { continue }
            if step.action.appliesProduct { products.append(step) } else { products.removeAll() }
        }
        if active, let step = current, step.action.appliesProduct, worked > 0.6 { products.append(step) }

        for product in products {
            let blue = product.text.lowercased().contains("blau")
            if target == .wc && product.action != .spruehen {
                let water = product.action == .streuen ? KPix.mint : (blue ? KPix.l : KPix.a)
                for (row, part) in [(-18, 28), (-21, 34), (-18, 28)].enumerated() {
                    canvas.rect(392 + part.0, 190 + row * 2, part.1, 2, water)
                }
                for i in 0..<4 { canvas.rect(376 + i * 8, 190 + ((k / 5 + i) % 3), 2, 2, KPix.w) }
            } else {
                for (i, point) in foamPoints(target).enumerated() {
                    canvas.disc(point.0, point.1 + ((k / 4 + i) % 2), 2, KPix.w)
                    canvas.rect(point.0 + 1, point.1 + 1, 1, 1, KPix.q)
                }
            }
        }

        if done == own.count && products.isEmpty {
            let spot = KBathSpot.of(target)
            canvas.glint(spot.pointX - 10, spot.pointY - 14, k / 3)
            canvas.glint(spot.pointX + 12, spot.pointY - 6, k / 3 + 1)
        }
    }

    // Das Geraet laeuft: Trommel dreht sich, Spuelmaschine blinkt, Dampf steigt.
    private static func drawRunning(_ canvas: inout KPixelCanvas, target: KBathTarget, k: Int) {
        let spot = KBathSpot.of(target)
        let cx = spot.wipeX
        switch target {
        case .waschmaschine, .waeschetrockner:
            let tint = target == .waschmaschine ? KPix.s : KPix.o
            for i in 0..<4 {
                let angle = Double(k) * 0.35 + Double(i) * 1.57
                canvas.rect(cx + Int(cos(angle) * 7) - 2, 196 + Int(sin(angle) * 7) - 2, 4, 4, i % 2 == 0 ? KPix.w : tint)
            }
            if target == .waschmaschine { canvas.rect(cx - 10, 201, 21, 2, KPix.w) }
        case .spuelmaschine:
            canvas.rect(cx - 4, 196, 3, 3, (k / 5) % 2 == 0 ? KPix.G : KPix.K)
            for i in 0..<3 {
                let rise = (k / 2 + i * 6) % 18
                canvas.rect(cx - 14 + i * 12, 174 - rise, 3, 3, KPix.w)
            }
        default: break
        }
    }

    private static func drawBubble(_ canvas: inout KPixelCanvas, target: KBathTarget, ready: Bool, k: Int) {
        let spot = KBathSpot.of(target)
        let x = spot.pointX - 6
        let base: Int
        switch target {
        case .spiegel: base = 90
        case .waschbecken: base = 106
        case .scheibe: base = 94
        case .duscharmatur: base = 128
        case .abfluss: base = 180
        case .wc: base = 128
        default: base = spot.pointY - 52
        }
        let y = base + ((k / 8) % 2)
        canvas.rect(x - 1, y - 1, 15, 15, KPix.K)
        canvas.rect(x, y, 13, 13, ready ? KPix.o : KPix.w)
        canvas.rect(x + 5, y + 14, 3, 3, ready ? KPix.o : KPix.w)
        if ready {
            canvas.rect(x + 5, y + 2, 3, 6, KPix.w)
            canvas.rect(x + 5, y + 9, 3, 2, KPix.w)
        } else {
            canvas.sprite(x + 4, y + 3, ["KKKKK", ".aaa.", "..a..", "..a..", ".K.K.", ".aaa.", "KKKKK"])
        }
    }
}
