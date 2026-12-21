import SwiftUI

// 2.3: Moderne Bewegung mit 8-Bit-Akzenten. Fliessender Hintergrund, nahtloses Zoomen
// von der Karte in Szene, Fokus und Aufgabe, Pixelfunken als kleine Retro-Spur.
// Alles richtet sich nach "Bewegung" (Lebendig, Sanft, Aus).

extension Notification.Name {
    static let nScrollTop = Notification.Name("kompass.n.scrollTop")
    static let nOpenVault = Notification.Name("kompass.n.openVault")
    static let nOpenReview = Notification.Name("kompass.n.openReview")
}

struct NReviewRef: Identifiable {
    let id = UUID()
    let date: Date
}

extension View {
    /// Quelle fuer den Zoom-Uebergang (ab iOS 18, sonst ohne Wirkung).
    @ViewBuilder func nZoomSource(_ id: String, _ ns: Namespace.ID?) -> some View {
        if #available(iOS 18.0, *), let ns {
            self.matchedTransitionSource(id: id, in: ns) { source in
                source.clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
        } else {
            self
        }
    }

    /// Ziel des Zoom-Uebergangs: das Vollbild waechst aus der Karte heraus.
    @ViewBuilder func nZoomTarget(_ id: String, _ ns: Namespace.ID?) -> some View {
        if #available(iOS 18.0, *), let ns {
            self.navigationTransition(.zoom(sourceID: id, in: ns))
        } else {
            self
        }
    }
}

/// Hintergrund, der langsam fliesst: Blau, Nachtblau und ein Hauch Orange.
struct NLiveBackground: View {
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion

    var body: some View {
        if true {
            // 3.0 Anchor: ruhige Flaeche, hell wie dunkel.
            ZStack { p.bg; if p.paper { NPaperRuling() } }.ignoresSafeArea()
        } else if #available(iOS 18.0, *), motion.any {
            TimelineView(.animation(minimumInterval: motion.full ? 1 / 24 : 1 / 8)) { context in
                mesh(context.date.timeIntervalSinceReferenceDate * (motion.full ? 1 : 0.4))
            }
            .ignoresSafeArea()
        } else {
            NBackground()
        }
    }

    @available(iOS 18.0, *)
    private func mesh(_ t: Double) -> some View {
        func w(_ a: Double, _ s: Double) -> Float { Float(sin(t * s + a) * 0.08) }
        let points: [SIMD2<Float>] = [
            [0, 0], [0.5 + w(1, 0.21), 0], [1, 0],
            [0, 0.5 + w(2, 0.17)], [0.5 + w(3, 0.23), 0.45 + w(4, 0.19)], [1, 0.5 + w(5, 0.15)],
            [0, 1], [0.5 + w(6, 0.2), 1], [1, 1],
        ]
        let warm = p.dark ? p.glow2.opacity(0.85) : p.glow2.opacity(0.7)
        let colors: [Color] = [
            p.glow1, p.bg, p.bg,
            p.bg, p.glow1.opacity(0.55), p.bg,
            p.bg, p.bg, warm,
        ]
        return MeshGradient(width: 3, height: 3, points: points, colors: colors, smoothsColors: true)
            .overlay(p.bg.opacity(p.dark ? 0.15 : 0.35))
    }
}

/// Kleine 8-Bit-Funken, die bei einem Wechsel aus einem Knopf spritzen.
struct NPixelSparks: View {
    @Environment(\.nMotion) private var motion
    let trigger: Date?

    var body: some View {
        if let trigger, motion.full {
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                let age = context.date.timeIntervalSince(trigger)
                Canvas { ctx, size in
                    guard age < 0.6 else { return }
                    let colors: [Color] = [nColor(0xFFD25E), nColor(0xFF8A2B), .white, nColor(0x47E0FF)]
                    for i in 0..<10 {
                        let a = Double(i) / 10 * .pi * 2 + 0.4
                        let d = 10 + age * 70
                        let x = size.width / 2 + CGFloat(cos(a) * d), y = size.height / 2 + CGFloat(sin(a) * d * 0.6)
                        let s: CGFloat = 3
                        ctx.fill(Path(CGRect(x: (x / s).rounded() * s, y: (y / s).rounded() * s, width: s, height: s)),
                                 with: .color(colors[i % colors.count].opacity(1 - age / 0.6)))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Ein Lichtstreifen, der einmal ueber eine Flaeche faehrt (z. B. beim Abhaken).
struct NLightSweep: View {
    @Environment(\.nMotion) private var motion
    let trigger: Date?

    var body: some View {
        if let trigger, motion.any {
            TimelineView(.animation(minimumInterval: 1 / 60)) { context in
                let k = context.date.timeIntervalSince(trigger) / 0.7
                GeometryReader { geo in
                    if k < 1 {
                        LinearGradient(colors: [.clear, .white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.45)
                            .rotationEffect(.degrees(18))
                            .offset(x: -geo.size.width * 0.5 + CGFloat(k) * geo.size.width * 1.6)
                            .blendMode(.plusLighter)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Neigt eine Karte leicht mit dem iPhone (Lebendig, Neigen an).
struct NTilt: ViewModifier {
    @Environment(\.nMotion) private var motion
    @AppStorage(NPrefs.parallax) private var parallaxOn = true
    @ObservedObject private var parallax = NParallax.shared

    func body(content: Content) -> some View {
        let on = motion.full && parallaxOn
        content
            .rotation3DEffect(.degrees(on ? Double(parallax.offset.width) * 4 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .rotation3DEffect(.degrees(on ? Double(-parallax.offset.height) * 3 : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
    }
}

extension View {
    func nTilt() -> some View { modifier(NTilt()) }
}
