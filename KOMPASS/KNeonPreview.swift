import SwiftUI
import UIKit

// B220: Neon-Fahrt als Vorschau. Aufgaben und Termine werden nur gelesen.
// Gespeichert wird lediglich die Farbwahl in einem eigenen, neuen Schlüssel.
// Das Coupé ist eine eigene Zeichnung und bildet kein Serienfahrzeug nach.

private func kNeon(_ hex: UInt32, _ opacity: Double = 1) -> Color {
    Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255,
          green: Double((hex >> 8) & 0xFF) / 255,
          blue: Double(hex & 0xFF) / 255, opacity: opacity)
}

private enum KNeonPalette: String, CaseIterable, Identifiable {
    case pink, blau
    var id: String { rawValue }
    var title: String { self == .pink ? "Pink" : "Blau-Orange" }
    var colors: KNeonColors { self == .pink ? .pink : .blau }
}

private struct KNeonColors {
    let top, mid, low, sunTop, sunMiddle, sunBottom: Color
    let grid, road, edge, tower, window, windowAlt, groundTop, groundBottom: Color
    let buttonStart, buttonEnd, buttonInk, subtle, accent: Color

    static let pink = KNeonColors(
        top: kNeon(0x0A0A2B), mid: kNeon(0x2E0F55), low: kNeon(0x9C1670),
        sunTop: kNeon(0xFFE27A), sunMiddle: kNeon(0xFF6FAE), sunBottom: kNeon(0xFF2386),
        grid: kNeon(0x2FD6FF), road: kNeon(0x2A0A36), edge: kNeon(0xFF3D9A), tower: kNeon(0x140A2C),
        window: kNeon(0x7FE9FF), windowAlt: kNeon(0xFF8AC6),
        groundTop: kNeon(0x0F0A2E), groundBottom: kNeon(0x06041A),
        buttonStart: kNeon(0xFF4FA0), buttonEnd: kNeon(0xFF9A3D), buttonInk: kNeon(0x1C0012),
        subtle: kNeon(0xE4CBF2), accent: kNeon(0xFF8AC6))

    static let blau = KNeonColors(
        top: kNeon(0x040920), mid: kNeon(0x0D2163), low: kNeon(0x2257C9),
        sunTop: kNeon(0xFFEBB0), sunMiddle: kNeon(0xFF9A3D), sunBottom: kNeon(0xFF5410),
        grid: kNeon(0x4F93FF), road: kNeon(0x0A1236), edge: kNeon(0xFF8A2B), tower: kNeon(0x07102F),
        window: kNeon(0x9CC4FF), windowAlt: kNeon(0xFFC08A),
        groundTop: kNeon(0x0A1844), groundBottom: kNeon(0x040920),
        buttonStart: kNeon(0xFFB04D), buttonEnd: kNeon(0xFF6A14), buttonInk: kNeon(0x1D0B00),
        subtle: kNeon(0xCBD9FA), accent: kNeon(0xFFB066))
}

// MARK: - Pfade (absolute Befehle M, L, Q, C, Z; durch Leerzeichen getrennt)

private func kNeonPath(_ data: String) -> Path {
    var path = Path()
    let tokens = data.split(separator: " ")
    var index = 0
    var command: Substring = "Z"
    func number() -> CGFloat {
        guard index < tokens.count else { return 0 }
        defer { index += 1 }
        return CGFloat(Double(String(tokens[index])) ?? 0)
    }
    func point() -> CGPoint {
        let x = number()
        let y = number()
        return CGPoint(x: x, y: y)
    }
    while index < tokens.count {
        if tokens[index].first?.isLetter == true {
            command = tokens[index]
            index += 1
        }
        switch command {
        case "M":
            path.move(to: point())
        case "L":
            path.addLine(to: point())
        case "Q":
            let control = point()
            let end = point()
            path.addQuadCurve(to: end, control: control)
        case "C":
            let first = point()
            let second = point()
            let end = point()
            path.addCurve(to: end, control1: first, control2: second)
        case "Z":
            path.closeSubpath()
        default:
            index += 1
        }
    }
    return path
}

private enum KNeonInk {
    case tire, tread, dark, grid, edge, window, white, tail, hot, metal, plate, body, glass

    func shading(_ colors: KNeonColors, bounds: CGRect) -> GraphicsContext.Shading {
        let top = CGPoint(x: bounds.midX, y: bounds.minY)
        let bottom = CGPoint(x: bounds.midX, y: bounds.maxY)
        switch self {
        case .tire: return .color(kNeon(0x04020E))
        case .tread: return .color(kNeon(0x2A2748))
        case .dark: return .color(kNeon(0x0A0620))
        case .grid: return .color(colors.grid)
        case .edge: return .color(colors.edge)
        case .window: return .color(colors.window)
        case .white: return .color(.white)
        case .tail: return .color(kNeon(0xFF2D55))
        case .hot: return .color(kNeon(0xFFD0DA))
        case .metal: return .color(kNeon(0x8C93B8))
        case .plate: return .color(kNeon(0xEDF1FF))
        case .body:
            return .linearGradient(Gradient(colors: [colors.mid, kNeon(0x090520)]),
                                   startPoint: top, endPoint: bottom)
        case .glass:
            return .linearGradient(Gradient(colors: [kNeon(0x1B1245), kNeon(0x05030F)]),
                                   startPoint: top, endPoint: bottom)
        }
    }
}

private struct KNeonLayer {
    let path: Path
    let fill: KNeonInk?
    let stroke: KNeonInk?
    let width: CGFloat
    let opacity: Double

    init(_ data: String, _ fill: KNeonInk?, _ stroke: KNeonInk?, _ width: CGFloat, _ opacity: Double) {
        path = kNeonPath(data)
        self.fill = fill
        self.stroke = stroke
        self.width = width
        self.opacity = opacity
    }
}

// Heckansicht. Ursprung = Fahrzeugmitte auf Straßenhöhe.
private enum KNeonCar {
    static let layers: [KNeonLayer] = [
        KNeonLayer("M -84 -34 Q -86 -38 -80 -38 L -60 -38 Q -56 -38 -56 -34 L -56 -2 Q -56 2 -61 2 L -79 2 Q -84 2 -84 -2 Z",
                   .tire, nil, 0, 1),
        KNeonLayer("M 84 -34 Q 86 -38 80 -38 L 60 -38 Q 56 -38 56 -34 L 56 -2 Q 56 2 61 2 L 79 2 Q 84 2 84 -2 Z",
                   .tire, nil, 0, 1),
        KNeonLayer("M -77 -9 L -77 0 M -70 -9 L -70 1 M -63 -9 L -63 0",
                   nil, .tread, 1.4, 0.8),
        KNeonLayer("M 77 -9 L 77 0 M 70 -9 L 70 1 M 63 -9 L 63 0",
                   nil, .tread, 1.4, 0.8),
        KNeonLayer("M -66 -20 L 66 -20 L 52 -5 L -52 -5 Z",
                   .dark, .edge, 0.8, 1),
        KNeonLayer("M -30 -17 L -26 -6 M -10 -17 L -9 -6 M 10 -17 L 9 -6 M 30 -17 L 26 -6",
                   nil, .grid, 1.2, 0.7),
        KNeonLayer("M -51 -63 L -67 -70 Q -73 -69 -70 -63 L -55 -58 Z",
                   .body, .grid, 0.9, 1),
        KNeonLayer("M 51 -63 L 67 -70 Q 73 -69 70 -63 L 55 -58 Z",
                   .body, .grid, 0.9, 1),
        KNeonLayer("M -57 -55 C -42 -80 -33 -91 -15 -93 Q 0 -95 15 -93 C 33 -91 42 -80 57 -55 Z",
                   .body, .grid, 1.1, 1),
        KNeonLayer("M -44 -58 C -33 -78 -26 -85 -13 -87 Q 0 -88.5 13 -87 C 26 -85 33 -78 44 -58 Z",
                   .glass, .window, 0.9, 1),
        KNeonLayer("M -30 -61 L -10 -85 L 2 -86 L -18 -60 Z",
                   .white, nil, 0, 0.1),
        KNeonLayer("M -13 -60 L 6 -84 L 10 -83.5 L -8 -60 Z",
                   .white, nil, 0, 0.07),
        KNeonLayer("M -91 -25 C -97 -40 -89 -52 -72 -55 C -62 -57 -55 -59 -44 -59 L 44 -59 C 55 -59 62 -57 72 -55 C 89 -52 97 -40 91 -25 C 89 -17 83 -14 74 -14 L -74 -14 C -83 -14 -89 -17 -91 -25 Z",
                   .body, .grid, 1.3, 1),
        KNeonLayer("M -70 -59 C -40 -66 40 -66 70 -59 L 66 -54 C 38 -59 -38 -59 -66 -54 Z",
                   .dark, nil, 0, 1),
        KNeonLayer("M -68 -59.5 C -40 -66 40 -66 68 -59.5",
                   nil, .edge, 1.8, 1),
        KNeonLayer("M -87 -41 C -83 -49 -72 -51 -52 -50",
                   nil, .white, 1.6, 0.45),
        KNeonLayer("M 87 -41 C 83 -49 72 -51 52 -50",
                   nil, .white, 1.6, 0.45),
        KNeonLayer("M -80 -46 Q 0 -50 80 -46 L 83 -34 Q 0 -31 -83 -34 Z",
                   .dark, nil, 0, 0.85),
        KNeonLayer("M -76 -41 Q 0 -44 76 -41",
                   nil, .tail, 11, 0.28),
        KNeonLayer("M -76 -41 Q 0 -44 76 -41",
                   nil, .tail, 4.2, 1),
        KNeonLayer("M -74 -41.3 Q 0 -44.3 74 -41.3",
                   nil, .hot, 1.2, 0.9),
        KNeonLayer("M -77 -34.5 L -62 -35.2",
                   nil, .tail, 2.6, 1),
        KNeonLayer("M 77 -34.5 L 62 -35.2",
                   nil, .tail, 2.6, 1),
        KNeonLayer("M -50 -22 L -36 -22 Q -33 -19 -36 -16 L -50 -16 Q -53 -19 -50 -22 Z",
                   .tire, .metal, 1.3, 1),
        KNeonLayer("M 50 -22 L 36 -22 Q 33 -19 36 -16 L 50 -16 Q 53 -19 50 -22 Z",
                   .tire, .metal, 1.3, 1),
        KNeonLayer("M -23 -30 L 23 -30 Q 26 -30 26 -27 L 26 -19 Q 26 -16 23 -16 L -23 -16 Q -26 -16 -26 -19 L -26 -27 Q -26 -30 -23 -30 Z",
                   .plate, nil, 0, 1),
        KNeonLayer("M -72 -14.5 L 72 -14.5",
                   nil, .grid, 1.6, 0.9)
    ]
}

// MARK: - Szene

private struct KNeonStar {
    let point: CGPoint
    let radius: CGFloat
    let opacity: Double
    let delay: Double
}

private struct KNeonTower {
    let frame: CGRect
    let windows: [(rect: CGRect, alternate: Bool)]
}

// Fester Zufall, damit Sterne und Fenster bei jedem Bild gleich bleiben.
private struct KNeonRandom {
    var seed: UInt64
    mutating func next() -> Double {
        seed = (seed &* 1_103_515_245 &+ 12_345) % 2_147_483_648
        return Double(seed >> 8) / Double(2_147_483_648 >> 8)
    }
}

private enum KNeonWorld {
    static let width: CGFloat = 390
    static let height: CGFloat = 844
    static let horizon: CGFloat = 440

    static let stars: [KNeonStar] = {
        var random = KNeonRandom(seed: 5)
        return (0..<55).map { index -> KNeonStar in
            let x = 6 + random.next() * 378
            let y = 6 + random.next() * Double(horizon - 136)
            let radii: [CGFloat] = [0.6, 0.9, 1.2]
            let radius = radii[min(2, Int(random.next() * 3))]
            let opacity = 0.25 + random.next() * 0.55
            return KNeonStar(point: CGPoint(x: x, y: y), radius: radius,
                             opacity: opacity, delay: index % 4 == 0 ? random.next() * 4 : -1)
        }
    }()

    static let towers: [KNeonTower] = {
        var random = KNeonRandom(seed: 11)
        let sizes: [(CGFloat, CGFloat, CGFloat)] = [
            (34, 22, 38), (58, 18, 56), (80, 26, 44), (110, 22, 86), (136, 16, 52),
            (155, 28, 104), (186, 22, 70), (211, 18, 116), (232, 26, 62), (262, 20, 92),
            (286, 24, 48), (314, 18, 66), (336, 24, 34)
        ]
        return sizes.map { entry -> KNeonTower in
            let (x, width, height) = entry
            var windows: [(rect: CGRect, alternate: Bool)] = []
            var y = horizon - height + 5
            while y < horizon - 4 {
                var column = x + 4
                while column < x + width - 3 {
                    if random.next() < 0.34 {
                        windows.append((CGRect(x: column, y: y, width: 2.4, height: 3), random.next() < 0.5))
                    }
                    column += 6
                }
                y += 7
            }
            return KNeonTower(frame: CGRect(x: x, y: horizon - height, width: width, height: height),
                              windows: windows)
        }
    }()

    static let palmTrunk = kNeonPath("M -5 0 Q 6 -70 -3 -150 L 4 -150 Q 16 -72 8 0 Z")
    static let palmLeaves: [Path] = [
        "M 0 -150 Q -30 -178 -66 -150 Q -34 -162 0 -142 Z",
        "M 0 -150 Q -18 -196 -56 -196 Q -26 -184 -4 -146 Z",
        "M 0 -150 Q 12 -202 48 -200 Q 20 -184 6 -146 Z",
        "M 0 -150 Q 34 -176 68 -146 Q 36 -160 0 -142 Z",
        "M 0 -148 Q -34 -142 -48 -108 Q -22 -134 2 -140 Z",
        "M 0 -148 Q 32 -140 44 -106 Q 20 -132 -2 -140 Z"
    ].map(kNeonPath)
}

private struct KNeonCarPose {
    var y: CGFloat
    var scale: CGFloat

    func blended(to target: KNeonCarPose, amount: CGFloat) -> KNeonCarPose {
        KNeonCarPose(y: y + (target.y - y) * amount,
                     scale: scale + (target.scale - scale) * amount)
    }
}

private struct KNeonFrame {
    let clock: Double      // für Funkeln und Leuchten
    let travel: Double     // zurückgelegte Fahrzeit; steht beim Boxenstopp
    let bounce: CGFloat
    let car: KNeonCarPose
}

private struct KNeonRenderer {
    let colors: KNeonColors
    var horizon: CGFloat { KNeonWorld.horizon }

    func draw(_ context: inout GraphicsContext, size: CGSize, frame: KNeonFrame) {
        // Hochformat füllt den Bildschirm; im Querformat bleibt die ganze Höhe sichtbar.
        let wide = size.width > size.height * 0.62
        let scale = wide ? size.height / KNeonWorld.height
            : max(size.width / KNeonWorld.width, size.height / KNeonWorld.height)
        context.translateBy(x: (size.width - KNeonWorld.width * scale) / 2,
                            y: (size.height - KNeonWorld.height * scale) / 2)
        context.scaleBy(x: scale, y: scale)

        drawSky(&context, frame: frame)
        drawCity(&context)
        drawGround(&context, frame: frame)
        drawPalm(context, x: 30, y: horizon + 26, scale: 0.95, mirrored: false)
        drawPalm(context, x: 366, y: horizon + 14, scale: 0.8, mirrored: true)
        drawCar(context, frame: frame)
    }

    private func glow(_ context: GraphicsContext, center: CGPoint, radiusX: CGFloat, radiusY: CGFloat,
                      color: Color, opacity: Double) {
        var local = context
        local.translateBy(x: center.x, y: center.y)
        local.scaleBy(x: radiusX, y: radiusY)
        local.opacity = opacity
        local.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
                   with: .radialGradient(Gradient(colors: [color, color.opacity(0)]),
                                         center: .zero, startRadius: 0, endRadius: 1))
    }

    private func drawSky(_ context: inout GraphicsContext, frame: KNeonFrame) {
        context.fill(Path(CGRect(x: -900, y: -300, width: 2_190, height: horizon + 300)),
                     with: .linearGradient(Gradient(stops: [
                        .init(color: colors.top, location: 0),
                        .init(color: colors.mid, location: 0.62),
                        .init(color: colors.low, location: 1)
                     ]), startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: horizon)))

        for star in KNeonWorld.stars {
            var opacity = star.opacity
            if star.delay >= 0 {
                opacity *= 0.6 + 0.4 * cos((frame.clock + star.delay) * 2 * .pi / 3.4)
            }
            let r = star.radius
            context.fill(Path(ellipseIn: CGRect(x: star.point.x - r, y: star.point.y - r,
                                                width: r * 2, height: r * 2)),
                         with: .color(kNeon(0xE8EEFF, opacity)))
        }

        let sunY = horizon - 62
        let breath = (1 - cos(frame.clock * 2 * .pi / 6)) / 2
        glow(context, center: CGPoint(x: 195, y: sunY),
             radiusX: 220 * (1 + 0.07 * breath), radiusY: 180 * (1 + 0.07 * breath),
             color: colors.sunBottom, opacity: 0.75 - 0.15 * breath)

        context.drawLayer { layer in
            layer.fill(Path(ellipseIn: CGRect(x: 79, y: sunY - 116, width: 232, height: 232)),
                       with: .linearGradient(Gradient(colors: [colors.sunTop, colors.sunMiddle, colors.sunBottom]),
                                             startPoint: CGPoint(x: 195, y: sunY - 116),
                                             endPoint: CGPoint(x: 195, y: sunY + 116)))
            layer.blendMode = .destinationOut
            let stripes: [(CGFloat, CGFloat)] = [(-8, 2), (8, 3), (23, 4), (37, 6), (52, 8)]
            for (offset, height) in stripes {
                layer.fill(Path(CGRect(x: 60, y: sunY + offset, width: 270, height: height)),
                           with: .color(.black))
            }
        }
    }

    private func drawCity(_ context: inout GraphicsContext) {
        for tower in KNeonWorld.towers {
            let outline = Path(tower.frame)
            context.fill(outline, with: .color(colors.tower))
            context.stroke(outline, with: .color(colors.grid.opacity(0.45)), lineWidth: 0.6)
            for window in tower.windows {
                context.fill(Path(window.rect),
                             with: .color((window.alternate ? colors.windowAlt : colors.window).opacity(0.75)))
            }
        }
    }

    private func line(_ from: CGPoint, _ to: CGPoint) -> Path {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        return path
    }

    private func drawGround(_ context: inout GraphicsContext, frame: KNeonFrame) {
        let bottom = KNeonWorld.height
        context.fill(Path(CGRect(x: -900, y: horizon, width: 2_190, height: bottom - horizon + 300)),
                     with: .linearGradient(Gradient(colors: [colors.groundTop, colors.groundBottom]),
                                           startPoint: CGPoint(x: 0, y: horizon),
                                           endPoint: CGPoint(x: 0, y: bottom)))
        let gridShade = GraphicsContext.Shading.color(colors.grid.opacity(0.5))
        for step in -9...9 {
            context.stroke(line(CGPoint(x: 195 + CGFloat(step) * 9, y: horizon),
                                CGPoint(x: 195 + CGFloat(step) * 110, y: bottom)),
                           with: gridShade, lineWidth: 1)
        }
        for index in 0..<8 {
            let phase = (frame.travel / 4.8 + Double(index) / 8).truncatingRemainder(dividingBy: 1)
            let y = horizon + CGFloat(pow(phase, 2.2)) * 460
            context.stroke(line(CGPoint(x: -900, y: y), CGPoint(x: 1_290, y: y)),
                           with: gridShade, lineWidth: 1)
        }

        var road = Path()
        road.move(to: CGPoint(x: 188, y: horizon))
        road.addLine(to: CGPoint(x: 202, y: horizon))
        road.addLine(to: CGPoint(x: 372, y: bottom))
        road.addLine(to: CGPoint(x: 18, y: bottom))
        road.closeSubpath()
        context.fill(road, with: .color(colors.road))
        context.stroke(line(CGPoint(x: 188, y: horizon), CGPoint(x: 18, y: bottom)),
                       with: .color(colors.edge), lineWidth: 2.5)
        context.stroke(line(CGPoint(x: 202, y: horizon), CGPoint(x: 372, y: bottom)),
                       with: .color(colors.edge), lineWidth: 2.5)
        let dashPhase = CGFloat((frame.travel * 44).truncatingRemainder(dividingBy: 40))
        context.stroke(line(CGPoint(x: 195, y: horizon + 8), CGPoint(x: 195, y: bottom)),
                       with: .color(.white.opacity(0.75)),
                       style: StrokeStyle(lineWidth: 3, dash: [14, 26], dashPhase: 40 - dashPhase))
        context.stroke(line(CGPoint(x: -900, y: horizon), CGPoint(x: 1_290, y: horizon)),
                       with: .color(colors.edge), lineWidth: 2)
    }

    private func drawPalm(_ context: GraphicsContext, x: CGFloat, y: CGFloat, scale: CGFloat, mirrored: Bool) {
        var local = context
        local.translateBy(x: x, y: y)
        local.scaleBy(x: mirrored ? -scale : scale, y: scale)
        let shade = GraphicsContext.Shading.color(kNeon(0x05031A))
        local.fill(KNeonWorld.palmTrunk, with: shade)
        for leaf in KNeonWorld.palmLeaves { local.fill(leaf, with: shade) }
    }

    private func drawCar(_ context: GraphicsContext, frame: KNeonFrame) {
        var ground = context
        ground.translateBy(x: 195, y: frame.car.y)
        ground.scaleBy(x: frame.car.scale, y: frame.car.scale)
        glow(ground, center: CGPoint(x: 0, y: -12), radiusX: 116, radiusY: 34,
             color: colors.sunMiddle, opacity: 0.55)
        ground.fill(Path(ellipseIn: CGRect(x: -98, y: -9, width: 196, height: 20)),
                    with: .color(.black.opacity(0.6)))
        let tail = kNeon(0xFF2D55)
        glow(ground, center: CGPoint(x: -52, y: 17), radiusX: 30, radiusY: 18, color: tail, opacity: 0.55)
        glow(ground, center: CGPoint(x: 52, y: 17), radiusX: 30, radiusY: 18, color: tail, opacity: 0.55)

        // Nur die Karosserie federt; Schatten und Spiegelung bleiben auf der Straße.
        var car = ground
        car.translateBy(x: 0, y: frame.bounce)
        for layer in KNeonCar.layers {
            var local = car
            local.opacity = layer.opacity
            let bounds = layer.path.boundingRect
            if let fill = layer.fill {
                local.fill(layer.path, with: fill.shading(colors, bounds: bounds))
            }
            if let stroke = layer.stroke {
                local.stroke(layer.path, with: stroke.shading(colors, bounds: bounds),
                             style: StrokeStyle(lineWidth: layer.width, lineCap: .round, lineJoin: .round))
            }
        }
        car.draw(Text("KOMPASS")
                    .font(.system(size: 8.4, weight: .black).italic())
                    .foregroundColor(kNeon(0x120A33)),
                 at: CGPoint(x: 0, y: -23), anchor: .center)
    }
}

// MARK: - Vorschau-Ansicht

private enum KNeonPhase { case ready, running, done }

struct KNeonPreview: View {
    let taskTitle: String?
    let firstStep: String?
    let appointmentTitle: String?
    let appointmentDate: Date?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @AppStorage("kompass.visuals.calm.v1") private var calm = false
    @AppStorage("kompass.rewards.haptics.v1") private var haptics = true
    @AppStorage("kompass.neon.preview.palette.v1") private var paletteName = KNeonPalette.pink.rawValue

    @State private var phase: KNeonPhase = .ready
    @State private var endDate: Date?
    @State private var pausedRemaining: TimeInterval?
    @State private var finishedEarly = true
    @State private var openedAt = Date()
    @State private var changedAt = Date.distantPast
    @State private var previousPose = KNeonCarPose(y: 636, scale: 0.94)
    @State private var noteThought = false

    private let duration: TimeInterval = 600

    init(taskTitle: String?, firstStep: String?, appointmentTitle: String?, appointmentDate: Date?) {
        self.taskTitle = taskTitle
        self.firstStep = firstStep
        self.appointmentTitle = appointmentTitle
        self.appointmentDate = appointmentDate
    }

    private var palette: KNeonPalette { KNeonPalette(rawValue: paletteName) ?? .pink }
    private var colors: KNeonColors { palette.colors }
    private var animated: Bool {
        KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) && !calm
    }
    private var paused: Bool { pausedRemaining != nil }
    private var title: String { taskTitle ?? "Wäsche aufhängen" }
    private var step: String? { taskTitle == nil ? "Korb zur Leine tragen" : firstStep }

    var body: some View {
        ZStack {
            scene
            GeometryReader { geometry in
                ScrollView(showsIndicators: false) {
                    Group {
                        switch phase {
                        case .ready: readyContent
                        case .running: runningContent
                        case .done: doneContent
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                    .frame(maxWidth: 480)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .statusBarHidden(true)
        .sheet(isPresented: $noteThought) { QuickThoughtSheet() }
        .task(id: endDate) {
            guard let end = endDate else { return }
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled, phase == .running, pausedRemaining == nil else { return }
            arrive(early: false)
        }
    }

    private var scene: some View {
        TimelineView(.animation(minimumInterval: animated ? 1.0 / 60.0 : 1.0,
                                paused: scenePhase != .active)) { timeline in
            // Zustandsabhängige Werte hier lesen, damit der Canvas neu gezeichnet wird.
            let current = sceneState(at: timeline.date)
            let renderer = KNeonRenderer(colors: colors)
            Canvas { context, size in
                renderer.draw(&context, size: size, frame: current)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    // MARK: Zeit und Bewegung

    private func remaining(at date: Date) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        guard let endDate else { return duration }
        return min(duration, max(0, endDate.timeIntervalSince(date)))
    }

    private func targetPose(for phase: KNeonPhase, at date: Date) -> KNeonCarPose {
        switch phase {
        case .ready:
            return KNeonCarPose(y: 636, scale: 0.94)
        case .running:
            let progress = CGFloat(1 - remaining(at: date) / duration)
            return KNeonCarPose(y: 580 - 120 * progress, scale: 0.86 - 0.58 * progress)
        case .done:
            return KNeonCarPose(y: 478, scale: 0.34)
        }
    }

    private func pose(at date: Date) -> KNeonCarPose {
        let target = targetPose(for: phase, at: date)
        guard animated else { return target }
        let linear = min(1, max(0, date.timeIntervalSince(changedAt) / 0.9))
        let eased = CGFloat(linear * linear * (3 - 2 * linear))
        return previousPose.blended(to: target, amount: eased)
    }

    private func sceneState(at date: Date) -> KNeonFrame {
        let clock = animated ? max(0, date.timeIntervalSince(openedAt)) : 0
        var travel = clock
        if phase == .running { travel = animated ? duration - remaining(at: date) : 0 }
        let moving = animated && phase == .running && !paused
        let bounce = moving ? CGFloat(sin(clock * 11) * 0.8 + sin(clock * 4.3) * 0.6) : 0
        return KNeonFrame(clock: clock, travel: travel, bounce: bounce, car: pose(at: date))
    }

    private func change(to next: KNeonPhase) {
        let now = Date()
        previousPose = pose(at: now)
        changedAt = now
        withAnimation(animated ? .spring(response: 0.45, dampingFraction: 0.82) : nil) { phase = next }
    }

    private func start() {
        if haptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        let now = Date()
        change(to: .running)
        pausedRemaining = nil
        endDate = now.addingTimeInterval(duration)
    }

    private func togglePause() {
        if let left = pausedRemaining {
            pausedRemaining = nil
            endDate = Date().addingTimeInterval(left)
        } else {
            pausedRemaining = remaining(at: Date())
            endDate = nil
        }
        if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    }

    private func arrive(early: Bool) {
        if haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        finishedEarly = early
        change(to: .done)
        endDate = nil
        pausedRemaining = nil
    }

    private func reset() {
        change(to: .ready)
        endDate = nil
        pausedRemaining = nil
    }

    // MARK: Inhalte

    private var readyContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                paletteSwitch
                Spacer(minLength: 0)
                closeButton(label: "Vorschau schließen") { dismiss() }
            }
            TimelineView(.periodic(from: .now, by: 15)) { timeline in
                label(timeline.date.formatted(.dateTime.weekday(.wide).hour().minute()))
            }
            .padding(.top, 14)
            headline(title, size: 38)
                .padding(.top, 10)
            if let step, !step.isEmpty {
                subline("Erster Schritt: \(step)").padding(.top, 8)
            } else {
                subline("Du kannst ganz klein anfangen.").padding(.top, 8)
            }
            Spacer(minLength: 200)
            VStack(spacing: 10) {
                primaryButton("Losfahren", detail: "10 Min", action: start)
                if let appointmentTitle, let appointmentDate {
                    HStack(spacing: 12) {
                        label("Danach")
                        Text(appointmentTitle).font(.system(size: 15, weight: .bold)).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(appointmentDate.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(colors.subtle)
                    }
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .modifier(KNeonGlass(corner: 14))
                }
                note(taskTitle == nil ? "Vorschau mit Beispiel – gerade ist keine Aufgabe offen."
                                      : "Vorschau – deine Aufgabe bleibt unverändert.")
            }
        }
    }

    private var runningContent: some View {
        VStack(spacing: 0) {
            HStack {
                label(paused ? "Boxenstopp" : "Unterwegs")
                Spacer()
                closeButton(label: "Fahrt beenden", action: reset)
            }
            headline(title, size: 22)
            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let left = remaining(at: timeline.date)
                let seconds = Int(left.rounded(.up))
                VStack(spacing: 0) {
                    Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                        .font(.system(size: 86, weight: .heavy).italic().monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .shadow(color: .black.opacity(0.55), radius: 9, y: 2)
                    subline("\(Int((1 - left / duration) * 100)) % der Strecke")
                }
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 150)
            VStack(spacing: 10) {
                if let step, !step.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        label("Erster Schritt")
                        Text(step).font(.system(size: 18, weight: .heavy)).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .modifier(KNeonGlass(corner: 16))
                }
                primaryButton("Erledigt", detail: nil) { arrive(early: true) }
                HStack(spacing: 10) {
                    quietButton(paused ? "Weiter" : "Pause", action: togglePause)
                    quietButton("Gedanke notieren") { noteThought = true }
                }
            }
        }
    }

    private var doneContent: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                closeButton(label: "Vorschau schließen") { dismiss() }
            }
            label(title).padding(.top, 24)
            headline("Angekommen!", size: 46).padding(.top, 12)
            subline(finishedEarly ? "Ein Ziel erreicht. Kurz durchatmen."
                                  : "10 Minuten geschafft. Kurz durchatmen.")
                .padding(.top, 8)
            Spacer(minLength: 220)
            VStack(spacing: 10) {
                primaryButton("Zurück zur App", detail: nil) { dismiss() }
                quietButton("Noch einmal fahren", action: reset)
                note("Vorschau – die Aufgabe ist noch nicht abgehakt.")
            }
        }
    }

    // MARK: Bausteine

    private var paletteSwitch: some View {
        HStack(spacing: 4) {
            ForEach(KNeonPalette.allCases) { item in
                Button {
                    paletteName = item.rawValue
                    if haptics { UISelectionFeedbackGenerator().selectionChanged() }
                } label: {
                    Text(item.title)
                        .font(.system(size: 13, weight: .heavy))
                        .lineLimit(1)
                        .foregroundStyle(item == palette ? item.colors.buttonInk : .white)
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .background {
                            if item == palette {
                                Capsule().fill(LinearGradient(colors: [item.colors.buttonStart, item.colors.buttonEnd],
                                                              startPoint: .leading, endPoint: .trailing))
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item == palette ? .isSelected : [])
            }
        }
        .padding(4)
        .modifier(KNeonGlass(corner: 24))
    }

    private func closeButton(label text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 18, weight: .bold))
                .frame(width: 48, height: 48)
                .modifier(KNeonGlass(corner: 16))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
    }

    private func label(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 12, weight: .heavy))
            .tracking(2.2)
            .multilineTextAlignment(.center)
            .foregroundStyle(colors.accent)
    }

    private func headline(_ text: String, size: CGFloat) -> some View {
        Text(text)
            .font(.system(size: size, weight: .heavy).italic())
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .minimumScaleFactor(0.6)
            .shadow(color: .black.opacity(0.55), radius: 9, y: 2)
            .accessibilityAddTraits(.isHeader)
    }

    private func subline(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .foregroundStyle(colors.subtle)
            .shadow(color: .black.opacity(0.7), radius: 5, y: 1)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(colors.subtle)
            .shadow(color: .black, radius: 4)
    }

    private func primaryButton(_ text: String, detail: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(text).font(.system(size: 20, weight: .heavy).italic())
                if let detail {
                    Spacer()
                    Text(detail).font(.system(size: 15, weight: .heavy).italic())
                }
            }
            .foregroundStyle(colors.buttonInk)
            .padding(.horizontal, 26)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(LinearGradient(colors: [colors.buttonStart, colors.buttonEnd],
                                       startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: colors.buttonStart.opacity(0.5), radius: 15)
        }
        .buttonStyle(KR1PressStyle())
    }

    private func quietButton(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 15, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 50)
                .modifier(KNeonGlass(corner: 16))
                .contentShape(Rectangle())
        }
        .buttonStyle(KR1PressStyle())
    }
}

private struct KNeonGlass: ViewModifier {
    let corner: CGFloat
    func body(content: Content) -> some View {
        content
            .background(kNeon(0x0A0823, 0.72), in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(kNeon(0xBEC8FF, 0.24), lineWidth: 1))
    }
}
