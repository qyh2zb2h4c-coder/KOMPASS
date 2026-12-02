import SwiftUI
import CoreMotion

// 2.0: Die Rennstrecke auf "Jetzt". Grundriss Red Bull Ring, Pixelgrafik in eigener
// Aufloesung (wie die 8-Bit-Szenen). Himmel und Licht folgen der echten Tageszeit,
// beim Neigen bewegen sich Berge und Strecke leicht gegeneinander.

@MainActor final class NParallax: ObservableObject {
    static let shared = NParallax()
    @Published private(set) var offset: CGSize = .zero
    private let manager = CMMotionManager()
    private var users = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let x = max(-1, min(1, motion.gravity.x * 1.6))
            let y = max(-1, min(1, (motion.gravity.y + 0.6) * 1.6))
            self.offset = CGSize(width: x, height: y)
        }
    }
    func stop() {
        users = max(0, users - 1)
        if users == 0 { manager.stopDeviceMotionUpdates(); offset = .zero }
    }
}

enum NSky {
    case night, sunrise, day, evening

    static func at(_ date: Date) -> NSky {
        switch Calendar.current.component(.hour, from: date) {
        case 6..<9: return .sunrise
        case 9..<17: return .day
        case 17..<21: return .evening
        default: return .night
        }
    }
    var bands: [UInt32] {
        switch self {
        case .night: return [0x0B1440, 0x16226B, 0x1D2C80, 0x2A3A98]
        case .sunrise: return [0x3A3FA8, 0x8A4FB0, 0xE2708A, 0xFFB067]
        case .day: return [0x4C9BFF, 0x6FB2FF, 0x9CCBFF, 0xC8E2FF]
        case .evening: return [0x2A1466, 0x5B36F0, 0xC23C8A, 0xFF7A2B]
        }
    }
    var hills: UInt32 { self == .day ? 0x3A7BD5 : (self == .night ? 0x1B2B7A : 0x3A2C8F) }
    var grass: UInt32 { self == .night ? 0x14513C : (self == .day ? 0x2E9A5A : 0x1E6B4E) }
    var lit: Bool { self == .night || self == .evening }
}

struct NTrackScene: View {
    @Environment(\.nMotion) private var motion
    @AppStorage(NPrefs.parallax) private var parallaxOn = true
    @ObservedObject private var parallax = NParallax.shared
    let done: Int
    let total: Int
    var fixedDate: Date? = nil

    static let width = 176, height = 100

    var body: some View {
        Group {
            if motion.any && fixedDate == nil {
                TimelineView(.animation(minimumInterval: motion.full ? 1 / 30 : 1 / 12)) { context in
                    layers(context.date)
                }
            } else {
                layers(fixedDate ?? Date())
            }
        }
        .aspectRatio(CGFloat(Self.width) / CGFloat(Self.height), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.black.opacity(0.85), lineWidth: 2))
        .onAppear { if parallaxOn && motion.full { parallax.start() } }
        .onDisappear { if parallaxOn && motion.full { parallax.stop() } }
        .accessibilityElement()
        .accessibilityLabel("Rennstrecke Spielberg: Runde \(min(done + 1, max(total, 1))) von \(max(total, 1)), \(done) heute geschafft")
    }

    private func layers(_ date: Date) -> some View {
        let shift = (parallaxOn && motion.full) ? parallax.offset : .zero
        return GeometryReader { geo in
            let scale = geo.size.width / CGFloat(Self.width)
            ZStack {
                if let back = Self.background(date) {
                    Image(decorative: back, scale: 1).interpolation(.none).resizable()
                        .frame(width: geo.size.width * 1.08, height: geo.size.height * 1.08)
                        .offset(x: -shift.width * 6, y: -shift.height * 3)
                }
                if let front = Self.foreground(date, done: done, total: total, moving: motion.any && fixedDate == nil, fast: motion.full) {
                    Image(decorative: front, scale: 1).interpolation(.none).resizable()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .offset(x: shift.width * 3, y: shift.height * 2)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .overlay(alignment: .topTrailing) {
                VStack(spacing: 0) {
                    Text("Runde").font(.system(size: 10 * scale / 2, weight: .semibold, design: .rounded))
                    Text("\(min(done + (done < total ? 1 : 0), max(total, done))) / \(max(total, done))")
                        .font(.system(size: 24 * scale / 2, weight: .heavy, design: .rounded)).monospacedDigit()
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 0, x: 1, y: 1)
                .padding(.top, 10).padding(.trailing, 12)
            }
        }
    }

    // MARK: Pixel-Ebenen

    private static func background(_ date: Date) -> CGImage? {
        let sky = NSky.at(date)
        var c = KPixelCanvas(width: width, height: height)
        let bands = sky.bands
        for (i, color) in bands.enumerated() { c.rect(0, i * 9, width, 9, color) }
        c.rect(0, 36, width, height - 36, sky.grass)
        if sky == .night || sky == .evening {
            let seed = Int(date.timeIntervalSinceReferenceDate / 1.2)
            for i in 0..<14 {
                let x = (i * 37 + 11) % width, y = (i * 13 + 3) % 26
                if (seed + i) % 5 != 0 { c.rect(x, y, 1, 1, 0xFFFFFF) }
            }
            c.rect(20, 5, 6, 6, 0xFFE7A8); c.rect(22, 5, 4, 4, bands[0])
        } else {
            c.rect(18, 6, 8, 8, 0xFFD25E); c.rect(20, 4, 4, 1, 0xFFD25E); c.rect(20, 15, 4, 1, 0xFFD25E)
            let drift = Int(date.timeIntervalSinceReferenceDate * 2).quotientAndRemainder(dividingBy: width + 30).remainder - 20
            c.rect(drift, 10, 16, 3, 0xFFFFFF); c.rect(drift + 4, 8, 8, 2, 0xFFFFFF)
            c.rect((drift + 90) % (width + 20) - 10, 18, 12, 2, 0xFFFFFF)
        }
        // Berge der Steiermark
        let peaks: [(Int, Int)] = [(0, 30), (18, 20), (34, 27), (56, 14), (80, 29), (102, 18), (126, 30), (150, 16), (176, 26)]
        for x in 0..<width {
            guard let i = peaks.lastIndex(where: { $0.0 <= x }), i + 1 < peaks.count else { continue }
            let a = peaks[i], b = peaks[i + 1]
            let y = a.1 + (b.1 - a.1) * (x - a.0) / max(1, b.0 - a.0)
            c.rect(x, y, 1, 37 - y, sky.hills)
            if y < 20 { c.rect(x, y, 1, 2, 0xE8EEFF) }
        }
        c.rect(0, 36, width, 2, sky.grass)
        return c.image()
    }

    private static func foreground(_ date: Date, done: Int, total: Int, moving: Bool, fast: Bool) -> CGImage? {
        let sky = NSky.at(date)
        var c = KPixelCanvas(width: width, height: height)
        // Transparent beginnen: nur Strecke, Tribuene, Lichter und Wagen zeichnen.
        let rect = CGRect(x: 14, y: 37, width: 96, height: 96 / KTrack.aspect)
        let pts = KTrack.points(in: rect).map { (Int($0.x.rounded()), Int($0.y.rounded())) }
        guard pts.count > 1 else { return c.image() }
        for i in 0..<pts.count {
            let a = pts[i], b = pts[(i + 1) % pts.count]
            c.line(a.0, a.1, b.0, b.1, 9, (i % 2 == 0) ? 0xFFFFFF : 0xE10600)
        }
        for i in 0..<pts.count {
            let a = pts[i], b = pts[(i + 1) % pts.count]
            c.line(a.0, a.1, b.0, b.1, 6, 0x2B2B36)
        }
        // Start und Ziel
        let (start, _) = KTrack.position(0, in: rect)
        for k in 0..<3 { c.rect(Int(start.x) - 1 + (k % 2), Int(start.y) - 3 + k * 2, 2, 2, k % 2 == 0 ? 0xFFFFFF : 0x05061A) }
        // Tribuene mit Publikum
        c.rect(128, 40, 40, 10, 0x141833)
        let wave = Int(date.timeIntervalSinceReferenceDate * 4)
        for i in 0..<9 {
            let up = moving && (wave + i) % 3 == 0 ? 1 : 0
            c.rect(130 + i * 4, 42 - up, 2, 2, [0xFFD25E, 0xFF8A2B, 0xC8DEFF][i % 3])
        }
        // Flutlicht am Abend
        if sky.lit {
            for x in [132, 162] {
                c.rect(x, 26, 1, 14, 0x8EA2D6)
                c.rect(x - 2, 24, 5, 2, 0xFFF3D6)
            }
        }
        // Runden-Punkte: erledigt orange, naechster gelb (blinkt), Rest dunkel
        let count = max(1, min(total, 12))
        let blink = Int(date.timeIntervalSinceReferenceDate * 2) % 2 == 0
        if total > 0 {
            for i in 0..<count {
                let (p, _) = KTrack.position(Double(i) / Double(count) + 0.07, in: rect)
                let color: UInt32 = i < done ? 0xFF8A2B : (i == done ? (blink || !moving ? 0xFFD25E : 0x8A6A20) : 0x3A4A86)
                c.disc(Int(p.x), Int(p.y), 2, 0x05061A)
                c.disc(Int(p.x), Int(p.y), 1, color)
            }
        }
        // Der Wagen
        let lap = fast ? 9.0 : 15.0
        let fraction = moving ? date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: lap) / lap : 0
        let (p, angle) = KTrack.position(fraction, in: rect)
        drawCar(&c, x: Double(p.x), y: Double(p.y), angle: angle)
        // Runden-Zaehler steht als Text darueber (SwiftUI), damit er scharf bleibt.
        return c.image()
    }

    private static func drawCar(_ c: inout KPixelCanvas, x: Double, y: Double, angle: Double) {
        let dx = cos(angle), dy = sin(angle)
        func at(_ along: Double, _ side: Double) -> (Int, Int) {
            (Int((x + dx * along - dy * side).rounded()), Int((y + dy * along + dx * side).rounded()))
        }
        let rear = at(-4, 0), nose = at(4, 0)
        c.line(rear.0, rear.1, nose.0, nose.1, 2, 0x2747FF)
        let wingA = at(-4, -2), wingB = at(-4, 2)
        c.line(wingA.0, wingA.1, wingB.0, wingB.1, 1, 0xFF8A2B)
        let frontA = at(4, -2), frontB = at(4, 2)
        c.line(frontA.0, frontA.1, frontB.0, frontB.1, 1, 0xFF8A2B)
        let cockpit = at(0, 0)
        c.rect(cockpit.0, cockpit.1, 1, 1, 0xFFD25E)
    }
}
