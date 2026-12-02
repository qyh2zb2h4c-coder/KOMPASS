import SwiftUI

// 2.1: Splash bei jedem Start. Fuenf Lichter gehen an und aus, der Wagen schiesst mit
// Leuchtspur durchs Bild und zieht den Schriftzug auf. Antippen ueberspringt.

struct NSplash: View {
    @Environment(\.nMotion) private var motion
    var stay = false
    let finished: () -> Void
    @State private var lit = 0
    @State private var lightsGone = false
    @State private var carX: CGFloat = -1
    @State private var reveal: CGFloat = 0
    @State private var tagline = false
    @State private var leaving = false
    @State private var done = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                nColor(0x070D24)
                RadialGradient(colors: [nColor(0x3D6BFF, 0.45), nColor(0x070D24, 0)], center: UnitPoint(x: 0.5, y: 0.45),
                               startRadius: 0, endRadius: w * 0.8)
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        ForEach(0..<5, id: \.self) { i in
                            Circle()
                                .fill(i < lit ? nColor(0xFF3B1E) : nColor(0x2A0A0A))
                                .overlay(Circle().strokeBorder(nColor(0x05061A), lineWidth: 3))
                                .shadow(color: i < lit ? nColor(0xFF3B1E).opacity(0.8) : .clear, radius: 10)
                                .frame(width: 38, height: 38)
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 13)
                    .background(nColor(0x0E1533), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .opacity(lightsGone ? 0 : 1)
                    .scaleEffect(lightsGone ? 0.9 : 1)
                    ZStack(alignment: .leading) {
                        Text("KOMPASS")
                            .font(.system(size: 54, weight: .heavy, design: .rounded)).tracking(-2)
                            .foregroundStyle(.white)
                            .frame(width: w)
                            .mask(alignment: .leading) { Rectangle().frame(width: w * reveal) }
                        Capsule()
                            .fill(LinearGradient(colors: [nColor(0xFF8A2B, 0), nColor(0xFF8A2B)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: min(w, max(0, (carX + 0.1) * w)), height: 6)
                            .opacity(reveal >= 1 ? 0 : 1)
                            .offset(y: 16)
                        KCarSprite().frame(width: 112)
                            .offset(x: carX * w - 60, y: 6)
                    }
                    .frame(width: w, height: 80, alignment: .leading)
                    .clipped()
                    .padding(.top, 26)
                    Text("Weniger nachdenken. Leichter machen.")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundStyle(nColor(0xA9B6E6))
                        .opacity(tagline ? 1 : 0)
                        .offset(y: tagline ? 0 : 10)
                        .padding(.top, 14)
                }
                .offset(y: -20)
            }
            .scaleEffect(leaving ? 1.08 : 1)
            .opacity(leaving ? 0 : 1)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityElement()
        .accessibilityLabel("KOMPASS startet")
        .accessibilityAction { finish() }
        .task { await run() }
    }

    private func run() async {
        guard motion.any else {
            reveal = 1; tagline = true; lightsGone = true; carX = 1.3
            try? await Task.sleep(for: .milliseconds(700))
            finish()
            return
        }
        for i in 1...5 {
            try? await Task.sleep(for: .milliseconds(i == 1 ? 80 : 150))
            withAnimation(.easeOut(duration: 0.08)) { lit = i }
        }
        try? await Task.sleep(for: .milliseconds(260))
        withAnimation(.easeOut(duration: 0.12)) { lit = 0 }
        NSound.shared.play(.go)
        NHaptic.tap()
        withAnimation(.easeIn(duration: 0.25)) { lightsGone = true }
        withAnimation(.timingCurve(0.6, 0, 0.2, 1, duration: 0.6)) { carX = 1.3; reveal = 1 }
        try? await Task.sleep(for: .milliseconds(420))
        withAnimation(.easeOut(duration: 0.35)) { tagline = true }
        try? await Task.sleep(for: .milliseconds(stay ? 60_000 : 700))
        finish()
    }

    private func finish() {
        guard !done else { return }
        done = true
        withAnimation(.easeIn(duration: 0.28)) { leaving = true }
        Task {
            try? await Task.sleep(for: .milliseconds(280))
            finished()
        }
    }
}
