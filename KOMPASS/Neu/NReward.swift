import SwiftUI

// 2.2: "Level geschafft" nach jeder erledigten Aufgabe, "Boss besiegt" nach der letzten.
// Pixelszene, Jingle und Haptik. Ohne Serie, ohne Punkte. Abschaltbar unter "Ich".

struct NFinish: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let lap: Int
    let total: Int
    let minutes: Int?
    let estimate: Int?
}

struct NFinishOverlay: View {
    @Environment(\.nMotion) private var motion
    let finish: NFinish
    let close: () -> Void
    @State private var appeared = false
    @State private var start = Date()

    private var boss: Bool { finish.total > 0 && finish.lap >= finish.total }

    var body: some View {
        ZStack {
            RadialGradient(colors: [boss ? nColor(0x4A2290) : nColor(0x2A46D8), nColor(0x121B55), nColor(0x070D24)], center: UnitPoint(x: 0.5, y: 0.3),
                           startRadius: 0, endRadius: 560)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !motion.any)) { context in
                    let t = motion.any ? context.date.timeIntervalSince(start) : 3
                    if let image = scene(t) {
                        Image(decorative: image, scale: 1).resizable().interpolation(.none)
                            .aspectRatio(64.0 / 44.0, contentMode: .fit)
                            .frame(maxWidth: 300)
                    }
                }
                .padding(.top, 70)
                .accessibilityHidden(true)
                Spacer()
            }
            VStack(spacing: 12) {
                Spacer()
                Text(boss ? "BOSS\nBESIEGT" : "LEVEL \(finish.lap)\nGESCHAFFT")
                    .font(.system(size: 40, weight: .black, design: .monospaced))
                    .multilineTextAlignment(.center).lineSpacing(-4)
                    .shadow(color: nColor(0xFF8A2B), radius: 0, x: 3, y: 3)
                    .scaleEffect(appeared ? 1 : 0.6).opacity(appeared ? 1 : 0)
                Text(boss ? "Alles für heute erledigt. Feierabend." : finish.title)
                    .font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundStyle(nColor(0xD6E0FF))
                    .multilineTextAlignment(.center).padding(.horizontal, 28)
                HStack(spacing: 8) {
                    pill(boss ? finish.title : "Level \(finish.lap) von \(max(finish.total, finish.lap))", strong: true)
                    if let minutes = finish.minutes {
                        pill(finish.estimate.map { "\(minutes) Min., geplant \($0)" } ?? "\(minutes) Min. gebraucht")
                    }
                }
                .padding(.top, 6)
                Spacer().frame(height: 40)
                Button(boss ? "Zum Lagerfeuer" : "Weiter zu Level \(finish.lap + 1)", action: close)
                    .buttonStyle(NPrimaryButtonStyle(height: 58))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 30)
            }
            .foregroundStyle(.white)
        }
        .environment(\.nPalette, .night)
        .onAppear {
            start = Date()
            NSound.shared.play(.lap)
            NHaptic.success()
            withAnimation(motion.any ? .spring(response: 0.5, dampingFraction: 0.6) : nil) { appeared = true }
        }
        .task {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { close() }
        }
        .onTapGesture(perform: close)
        .accessibilityAddTraits(.isModal)
    }

    private func pill(_ text: String, strong: Bool = false) -> some View {
        Text(text).font(.system(size: 14, weight: .bold, design: .rounded)).lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .foregroundStyle(strong ? nColor(0xFFD25E) : .white)
            .background(strong ? nColor(0xFFD25E, 0.18) : Color.white.opacity(0.1), in: Capsule())
    }

    /// Kleine Pixelszene: Maennchen laeuft ins Zieltor, oder der Boss zerfaellt.
    private func scene(_ t: Double) -> CGImage? {
        let w = 64, h = 44, gy = 36
        var buf = KPixelBuffer(w: w, h: h)
        let theme = boss ? KJumpTheme.boss : KJumpTheme.levels[max(0, finish.lap - 1) % KJumpTheme.levels.count]
        let tick = Int(t * 60)
        KJumpDraw.world(&buf, theme: theme, scroll: t * 20, t: tick, hour: 22, gy: gy)
        if boss {
            if t < 1.2 {
                let blink = t > 0.4 && Int(t * 10) % 2 == 0
                if !blink { KJumpSprites.draw(KJumpSprites.bossAngry, &buf, 38, Double(gy - 21) + max(0, t - 0.4) * 10, flash: t < 0.3) }
            }
            for i in 0..<12 where t < 2.4 {
                let a = Double(i) / 12 * .pi * 2, r = min(1, t / 1.4) * 22
                buf.dot(49 + Int(cos(a) * r), gy - 10 + Int(sin(a) * r * 0.7), ([0x8E5BFF, 0xFFD25E, 0xFFFFFF] as [UInt32])[i % 3])
            }
            let hop = abs(sin(t * 4)) * 8
            KJumpSprites.draw(t > 1.2 ? KJumpSprites.cheer : KJumpSprites.idle, &buf, 12, Double(gy - 12) - (t > 1.2 ? hop : 0))
            if t > 1.3 {
                for i in 0..<3 { KJumpSprites.draw(KJumpSprites.gem, &buf, Double(26 + i * 7), 8 + sin(t * 3 + Double(i)) * 2) }
            }
        } else {
            KJumpDraw.portal(&buf, x: 44, gy: gy, t: tick)
            let k = min(1, t / 1.3)
            let x = 2 + k * 42
            let scale = t < 1.3 ? 1 : max(0, 1 - (t - 1.3) / 0.4)
            if scale > 0 {
                KJumpSprites.draw(KJumpSprites.run[Int(t * 12) % 6], &buf, x, Double(gy - 12), scale: scale)
                var i = 0
                while i < 24 { buf.fill(56, gy - 24 + i, 2, 2, (i / 2) % 2 == 1 ? 0xFFFFFF : 0x05061A); i += 2 }
            }
            if t > 1.6 {
                for i in 0..<10 {
                    let a = Double(i) / 10 * .pi * 2, r = min(1, (t - 1.6) / 0.6) * 18
                    if t < 2.6 { buf.dot(51 + Int(cos(a) * r), gy - 12 + Int(sin(a) * r), ([0x47E0FF, 0xFFD25E, 0xFFFFFF] as [UInt32])[i % 3]) }
                }
            }
        }
        return buf.image()
    }
}
