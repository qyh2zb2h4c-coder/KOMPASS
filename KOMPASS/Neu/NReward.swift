import SwiftUI

// 2.0: Zieleinfahrt nach jeder erledigten Aufgabe. Flagge, Wagen ueber die Ziellinie,
// Konfetti, Jingle und Haptik. Ohne Serie, ohne Punkte. Abschaltbar unter "Ich".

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

    var body: some View {
        ZStack {
            RadialGradient(colors: [nColor(0x2A46D8), nColor(0x121B55), nColor(0x070D24)], center: UnitPoint(x: 0.5, y: 0.3),
                           startRadius: 0, endRadius: 560)
                .ignoresSafeArea()
            if motion.any {
                TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                    let t = context.date.timeIntervalSince(start)
                    ZStack {
                        confetti(t)
                        VStack(spacing: 0) {
                            flag(t).frame(width: 170, height: 120).padding(.top, 90)
                            road(t).frame(height: 54).padding(.top, 30)
                            Spacer()
                        }
                    }
                }
                .accessibilityHidden(true)
            } else {
                VStack {
                    flag(0).frame(width: 170, height: 120).padding(.top, 90)
                    Spacer()
                }
                .accessibilityHidden(true)
            }
            VStack(spacing: 12) {
                Spacer()
                Text("Runde geschafft!")
                    .font(.system(size: 46, weight: .heavy, design: .rounded)).tracking(-1.2)
                    .scaleEffect(appeared ? 1 : 0.6).opacity(appeared ? 1 : 0)
                Text(finish.title).font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundStyle(nColor(0xD6E0FF))
                    .multilineTextAlignment(.center).padding(.horizontal, 28)
                HStack(spacing: 8) {
                    pill("Runde \(finish.lap) von \(max(finish.total, finish.lap)) heute", strong: true)
                    if let minutes = finish.minutes {
                        pill(finish.estimate.map { "\(minutes) Min., geschätzt \($0)" } ?? "\(minutes) Min. gebraucht")
                    }
                }
                .padding(.top, 6)
                Spacer().frame(height: 40)
                Button("Nächste Runde", action: close)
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
        Text(text).font(.system(size: 14, weight: .bold, design: .rounded))
            .padding(.horizontal, 12).padding(.vertical, 8)
            .foregroundStyle(strong ? nColor(0xFFD25E) : .white)
            .background(strong ? nColor(0xFFD25E, 0.18) : Color.white.opacity(0.1), in: Capsule())
    }

    private func flag(_ t: Double) -> some View {
        Canvas { context, size in
            let cols = 9, rows = 6
            let w = (size.width - 8) / CGFloat(cols), h = size.height / CGFloat(rows)
            context.fill(Path(CGRect(x: 0, y: 0, width: 5, height: size.height * 1.6)), with: .color(nColor(0xC8DEFF)))
            for x in 0..<cols {
                for y in 0..<rows {
                    let wave = CGFloat(sin(t * 6 + Double(x) * 0.7)) * 5 * CGFloat(x) / CGFloat(cols)
                    let rect = CGRect(x: 6 + CGFloat(x) * w, y: CGFloat(y) * h + wave, width: w + 0.5, height: h + 0.5)
                    context.fill(Path(rect), with: .color((x + y) % 2 == 0 ? .white : nColor(0x05061A)))
                }
            }
        }
    }

    private func road(_ t: Double) -> some View {
        GeometryReader { geo in
            let progress = min(1, t / 1.6)
            let eased = 1 - pow(1 - progress, 3)
            ZStack(alignment: .leading) {
                Rectangle().fill(nColor(0x2B2B36))
                VStack { Rectangle().fill(.white).frame(height: 3); Spacer(); Rectangle().fill(.white).frame(height: 3) }
                Canvas { context, size in
                    let x = size.width * 0.5
                    for i in 0..<9 {
                        context.fill(Path(CGRect(x: x, y: CGFloat(i) * size.height / 9, width: 12, height: size.height / 9)),
                                     with: .color(i % 2 == 0 ? .white : nColor(0x05061A)))
                    }
                }
                KCarSprite().frame(width: 80)
                    .offset(x: -90 + (geo.size.width + 180) * eased)
            }
        }
    }

    private func confetti(_ t: Double) -> some View {
        Canvas { context, size in
            let colors: [Color] = [nColor(0xFFD25E), nColor(0xFF8A2B), nColor(0x7FE0D0), .white, nColor(0x3D6BFF), nColor(0xE2508A)]
            for i in 0..<46 {
                let seed = Double(i) * 12.9898
                let x = (sin(seed) * 0.5 + 0.5) * size.width
                let speed = 160 + (sin(seed * 3.1) * 0.5 + 0.5) * 220
                let y = -30 + (t * speed + Double(i * 37)).truncatingRemainder(dividingBy: Double(size.height + 60))
                var piece = context
                piece.translateBy(x: x + sin(t * 2 + seed) * 14, y: y)
                piece.rotate(by: .radians(t * 3 + seed))
                piece.fill(Path(CGRect(x: -4, y: -2, width: 8, height: 4)), with: .color(colors[i % colors.count]))
            }
        }
        .opacity(t < 4.5 ? 1 : max(0, 1 - (t - 4.5)))
    }
}
