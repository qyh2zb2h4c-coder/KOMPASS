import SwiftUI
import UIKit

// 4.2: Neuer kurzer Splash (festgelegt mit Andy am 20.12.).
// Dunkler Grund. Das Anker-Zeichen zeichnet sich, der orange Lichtpunkt fällt in seinen Ring.
// Dann tritt der Anker zurück, der Lichtpunkt fährt von links nach rechts und legt den Schriftzug
// „⚓nchor“ frei (Michroma, der Anker ist das A, sehr groß), danach springt er in den Ring des A.
// Darunter klein und kursiv „Weniger Kopf, mehr Tag.“ Zum Schluss fliegt der Lichtpunkt in das kleine
// Logo oben auf Jetzt. Ohne Ton. Antippen überspringt. Alles ist eine Funktion der Zeit t.

enum NBrand {
    static let fontName = "Michroma-Regular"
    static let slogan = "Weniger Kopf, mehr Tag."
    static let night = nColor(0x0B0F1C)
    static let light = nColor(0xF2F3F5)
    static let sloganInk = nColor(0xB9B6E0)

    static func font(_ size: CGFloat) -> UIFont {
        UIFont(name: fontName, size: size) ?? .systemFont(ofSize: size, weight: .semibold)
    }

    /// Maße für den Schriftzug „⚓nchor“: Anker als A, 1,9 × Versalhöhe.
    struct Metrics {
        let size: CGFloat
        let capH: CGFloat
        let xH: CGFloat
        let ascender: CGFloat
        let scale: CGFloat
        let anchorW: CGFloat
        let gap: CGFloat
        let textW: CGFloat
        var total: CGFloat { anchorW + gap + textW }

        init(size: CGFloat) {
            let f = NBrand.font(size)
            self.size = size
            capH = f.capHeight
            xH = f.xHeight
            ascender = f.ascender
            scale = capH * 1.9 / 150
            anchorW = 120 * scale
            gap = size * 0.06
            textW = ("nchor" as NSString).size(withAttributes: [.font: f]).width
        }
    }

    /// Anker-Pfad wie NAnchorShape, Ursprung oben links, Maßstab s (Grundmaß 120 × 150).
    static func anchorPath(origin o: CGPoint, scale s: CGFloat) -> Path {
        NAnchorShape().path(in: CGRect(x: o.x, y: o.y, width: 120 * s, height: 150 * s))
    }
}

/// Kleiner Schriftzug für oben auf Jetzt: „⚓nchor“ mit dem Lichtpunkt im Ring des A.
struct NWordmark: View {
    var size: CGFloat = 19
    var ink: Color = NAnchorColor.ink
    var showOrb = true

    var body: some View {
        let m = NBrand.Metrics(size: size)
        let height = max(m.ascender, 150 * m.scale) + 4
        Canvas { ctx, canvas in
            let base = canvas.height - 2
            let oy = base + m.capH * 0.1 - 146 * m.scale
            ctx.stroke(NBrand.anchorPath(origin: CGPoint(x: 0, y: oy), scale: m.scale), with: .color(ink),
                       style: StrokeStyle(lineWidth: max(1.4, size * 0.08), lineCap: .round, lineJoin: .round))
            let text = ctx.resolve(Text("nchor").font(.custom(NBrand.fontName, fixedSize: size)).foregroundColor(ink))
            ctx.draw(text, at: CGPoint(x: m.anchorW + m.gap, y: base - m.ascender), anchor: .topLeading)
            if showOrb {
                let c = CGPoint(x: 60 * m.scale, y: oy + 22 * m.scale), r = 14 * m.scale
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                         with: .radialGradient(Gradient(colors: [nColor(0xFFF3E6), NAnchorColor.orangeA, NAnchorColor.orangeB]),
                                               center: CGPoint(x: c.x - r * 0.25, y: c.y - r * 0.3), startRadius: 0, endRadius: r * 1.25))
            }
        }
        .frame(width: m.total + 2, height: height)
        .accessibilityElement()
        .accessibilityLabel("Anchor")
    }

    /// Mitte des Rings im Schriftzug, relativ zur linken oberen Ecke der Ansicht.
    static func ringCenter(size: CGFloat) -> CGPoint {
        let m = NBrand.Metrics(size: size)
        let height = max(m.ascender, 150 * m.scale) + 4
        let oy = height - 2 + m.capH * 0.1 - 146 * m.scale
        return CGPoint(x: 60 * m.scale, y: oy + 22 * m.scale)
    }
}

struct NAnchorSplash: View {
    @Environment(\.nMotion) private var motion
    var stay = false
    let finished: () -> Void

    static let dayKey = "kompass.n.splashDay.v1"
    static let end = 3.1
    @State private var start = Date()
    @State private var full = true
    @State private var exiting = false
    @State private var frozen: Double?
    @State private var canvas: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1 / 60, paused: exiting || frozen != nil)) { ctx in
                let t = frozen ?? min(Self.end, time(ctx.date))
                Canvas { g, size in draw(&g, size: size, t: t) }
            }
            .onAppear { canvas = geo.size }
            .onChange(of: geo.size) { _, value in canvas = value }
        }
        .background(NBrand.night)
        .ignoresSafeArea()
        .opacity(exiting ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture { leave() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Anchor. \(NBrand.slogan)")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Tippen zum Überspringen")
        .onAppear(perform: begin)
    }

    // Kurzfassung (wahlweise ab dem zweiten Öffnen am Tag): dieselbe Geschichte, schneller.
    private var speed: Double { full ? 1 : 2.2 }
    private func time(_ now: Date) -> Double { now.timeIntervalSince(start) * speed }

    private func begin() {
        start = Date()
        let today = AppState.dayString(Date())
        let mode = UserDefaults.standard.string(forKey: NPrefs.splashMode) ?? "immer"
        let firstToday = UserDefaults.standard.string(forKey: Self.dayKey) != today
        full = mode == "immer" || firstToday
        #if targetEnvironment(simulator)
        let forced = UserDefaults.standard.double(forKey: "NSplashT")
        if forced > 0 { frozen = forced; return }
        #endif
        // Bewegung reduziert: gleich das fertige Bild, kurz stehen lassen.
        if !motion.any { frozen = Self.end }
        UserDefaults.standard.set(today, forKey: Self.dayKey)
        if frozen == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85 / speed) { NHaptic.tap() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.65 / speed) { NHaptic.tap() }
        }
        guard !stay else { return }
        let wait = frozen != nil ? 1.2 : Self.end / speed + 0.15
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { leave() }
    }

    private func leave() {
        guard !exiting, !stay else { return }
        // Sitzt der Lichtpunkt im Ring des A, fliegt er weiter ins Logo auf Jetzt.
        if motion.any, frozen == nil, canvas.width > 0, NSplashHandoff.target != nil {
            let lay = layout(canvas)
            NotificationCenter.default.post(name: .nSplashOrb, object: lay.ring)
        }
        withAnimation(.easeInOut(duration: 0.4)) { exiting = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.41) { finished() }
    }

    // MARK: Zeitkurven

    private static func clamp(_ v: Double) -> Double { min(1, max(0, v)) }
    private static func ease(_ v0: Double) -> Double { let v = clamp(v0); return v < 0.5 ? 4 * v * v * v : 1 - pow(-2 * v + 2, 3) / 2 }
    private static func back(_ v0: Double) -> Double { let v = clamp(v0), c = 1.6; return 1 + (c + 1) * pow(v - 1, 3) + c * pow(v - 1, 2) }
    private static func mix(_ a: CGFloat, _ b: CGFloat, _ k: Double) -> CGFloat { a + (b - a) * CGFloat(k) }

    // MARK: Aufbau

    private struct Layout {
        let m: NBrand.Metrics
        let cx: CGFloat
        let base: CGFloat
        let left: CGFloat
        let oy: CGFloat
        let ring: CGPoint
        let ringR: CGFloat
        let bigOrigin: CGPoint
        let bigScale: CGFloat
        let bigOrb: CGPoint
    }

    private func layout(_ size: CGSize) -> Layout {
        let m = NBrand.Metrics(size: 54)
        let cx = size.width / 2, cy = size.height * 0.47
        let base = cy + 40
        let left = cx - m.total / 2
        let oy = base + m.capH * 0.1 - 146 * m.scale
        let bigScale: CGFloat = 1.15
        let bigOrigin = CGPoint(x: cx - 60 * bigScale, y: cy - 120)
        return Layout(m: m, cx: cx, base: base, left: left, oy: oy,
                      ring: CGPoint(x: left + 60 * m.scale, y: oy + 22 * m.scale), ringR: 14 * m.scale,
                      bigOrigin: bigOrigin, bigScale: bigScale, bigOrb: CGPoint(x: cx, y: bigOrigin.y + 22 * bigScale))
    }

    private func draw(_ g: inout GraphicsContext, size: CGSize, t: Double) {
        let L = layout(size), m = L.m
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(NBrand.night))

        // 1. Der große Anker zeichnet sich (0 bis 0,7 s) und tritt ab 0,95 s zurück.
        let lp = Self.ease(t / 0.7)
        let bigAlpha = 1 - Self.ease((t - 0.95) / 0.35)
        if bigAlpha > 0 {
            let path = NBrand.anchorPath(origin: L.bigOrigin, scale: L.bigScale).trimmedPath(from: 0, to: CGFloat(lp))
            var layer = g
            layer.opacity = bigAlpha
            layer.stroke(path, with: .color(nColor(0xE9E7FF)), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
        }

        // 2. Lichtpunkt: fällt in den Ring, fährt nach links, dann nach rechts und legt den Namen frei,
        //    springt zum Schluss in den Ring des A.
        let p1 = Self.ease((t - 1.05) / 0.3), p2 = Self.ease((t - 1.35) / 0.8), p3 = Self.ease((t - 2.2) / 0.45)
        let sx = L.left - 14, ex = L.left + m.total + 6, sy = L.base - m.xH * 0.45
        var x = Self.mix(Self.mix(L.bigOrb.x, sx, p1), ex, p2)
        var y = Self.mix(L.bigOrb.y, sy, p1)
        var r = Self.mix(18, 9, p1)
        if t < 0.1 { y = -30 } else if t < 0.85 { y = Self.mix(-30, L.bigOrb.y, Self.back((t - 0.1) / 0.7)) }
        if p3 > 0 {
            x = Self.mix(ex, L.ring.x, p3)
            y = Self.mix(sy, L.ring.y, p3) - CGFloat(sin(p3 * .pi)) * 36
            r = Self.mix(9, L.ringR, p3)
        }

        // 3. Schriftzug, freigelegt bis zum Lichtpunkt.
        if t > 1.3 {
            var layer = g
            layer.clip(to: Path(CGRect(x: 0, y: 0, width: p3 > 0 ? size.width : x, height: size.height)))
            let text = layer.resolve(Text("nchor").font(.custom(NBrand.fontName, fixedSize: m.size)).foregroundColor(NBrand.light))
            layer.draw(text, at: CGPoint(x: L.left + m.anchorW + m.gap, y: L.base - m.ascender), anchor: .topLeading)
            layer.stroke(NBrand.anchorPath(origin: CGPoint(x: L.left, y: L.oy), scale: m.scale), with: .color(NBrand.light),
                         style: StrokeStyle(lineWidth: m.size * 0.08, lineCap: .round, lineJoin: .round))
        }

        // 4. Satz darunter, klein und kursiv.
        let sa = Self.ease((t - 2.5) / 0.4)
        if sa > 0 {
            var layer = g
            layer.opacity = sa
            // Michroma hat keine Kursive: schräg stellen wie in der Vorschau.
            let slogan = layer.resolve(Text(NBrand.slogan).font(.custom(NBrand.fontName, fixedSize: 15)).foregroundColor(NBrand.sloganInk))
            layer.translateBy(x: L.cx, y: L.base + 38)
            layer.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.21, d: 1, tx: 0, ty: 0))
            layer.draw(slogan, at: .zero, anchor: .center)
        }

        // 5. Der Lichtpunkt mit Schein.
        var glow = g
        glow.addFilter(.shadow(color: NAnchorColor.orangeB.opacity(0.75), radius: r * 1.2))
        glow.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                  with: .radialGradient(Gradient(colors: [nColor(0xFFF3E6), NAnchorColor.orangeA, NAnchorColor.orangeB]),
                                        center: CGPoint(x: x - r * 0.25, y: y - r * 0.3), startRadius: 0, endRadius: r * 1.25))
    }
}
