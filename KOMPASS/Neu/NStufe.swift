import SwiftUI

// 2.3.1: "Deine Stufe". Erfahrung aus erledigten Aufgaben, Stufen, Freischaltungen.
// Nichts zu kaufen, nichts verfaellt, keine Serien.

struct NStufeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nMotion) private var motion
    @AppStorage(NStufe.xpKey) private var xp = 0
    @State private var engine = NGameEngine()
    @State private var filled = false

    var body: some View {
        let lv = NStufe.level(xp)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .lastTextBaseline, spacing: 10) {
                        Text("Stufe").font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundStyle(nColor(0xC9D4FF))
                        Text("\(lv.stufe)").font(.system(size: 64, weight: .black, design: .monospaced)).foregroundStyle(nColor(0xFFD25E))
                            .shadow(color: nColor(0xFF8A2B), radius: 0, x: 3, y: 3)
                            .contentTransition(.numericText())
                        Spacer()
                        Text("\(xp) EP").font(.system(size: 15, weight: .bold, design: .monospaced)).foregroundStyle(nColor(0xA9B6E6))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.12))
                                Capsule().fill(LinearGradient(colors: [nColor(0x47E0FF), nColor(0xFFD25E), nColor(0xFF8A2B)], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(10, geo.size.width * (filled ? Double(lv.into) / Double(lv.need) : 0)))
                            }
                        }
                        .frame(height: 12)
                        Text("Noch \(lv.need - lv.into) EP bis Stufe \(lv.stufe + 1)")
                            .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(nColor(0xA9B6E6))
                    }
                    .accessibilityElement(children: .combine)
                    preview
                        .frame(height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .accessibilityHidden(true)
                    Text("Freischaltungen").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(nColor(0xA9B6E6))
                    VStack(spacing: 8) {
                        row(NUnlock(stufe: 1, id: "start", name: "Laufen, Springen, Rutschen, Wandlauf", kind: .move, info: "Von Anfang an dabei."), have: true)
                        ForEach(NStufe.unlocks) { u in row(u, have: lv.stufe >= u.stufe) }
                    }
                    Text("Jede erledigte Aufgabe bringt Erfahrung, Aufgaben mit Schritten etwas mehr. Dieselbe Aufgabe zählt pro Tag einmal. Erfahrung geht nie verloren, auch nicht nach einer Pause.")
                        .font(.system(size: 13, design: .rounded)).foregroundStyle(nColor(0xA9B6E6))
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(.white)
            .background(LinearGradient(colors: [nColor(0x1B1446), nColor(0x0A1030)], startPoint: .top, endPoint: .center).ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .toolbarBackground(nColor(0x1B1446), for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .tint(nColor(0xFF8A2B))
        .onAppear {
            NStufe.applyLook()
            withAnimation(motion.any ? .spring(response: 0.9, dampingFraction: 0.8).delay(0.2) : nil) { filled = true }
        }
    }

    private func row(_ u: NUnlock, have: Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(have ? nColor(0xFFD25E, 0.18) : Color.white.opacity(0.06)).frame(width: 40, height: 40)
                Image(systemName: have ? (u.kind == .world ? "globe.europe.africa.fill" : "figure.run") : "lock.fill")
                    .foregroundStyle(have ? nColor(0xFFD25E) : nColor(0x6B78A8))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(u.name).font(.system(size: 16, weight: .bold, design: .rounded))
                Text(u.info).font(.system(size: 13, design: .rounded)).foregroundStyle(nColor(0xA9B6E6))
            }
            Spacer(minLength: 4)
            Text(have ? "✓" : "Stufe \(u.stufe)").font(.system(size: 13, weight: .black, design: .monospaced))
                .foregroundStyle(have ? nColor(0x7BE07B) : nColor(0xA9B6E6))
        }
        .padding(12)
        .background(nColor(0x111A3D), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(have ? nColor(0xFFD25E, 0.35) : nColor(0x26326E), lineWidth: 1.5))
        .opacity(have ? 1 : 0.75)
        .accessibilityElement(children: .combine)
    }

    private var preview: some View {
        GeometryReader { geo in
            let w = Int((geo.size.width / 3).rounded(.up)), h = 50
            TimelineView(.animation(minimumInterval: motion.any ? 1 / 30 : 1)) { context in
                if let image = frame(context.date, w: w, h: h) {
                    Image(decorative: image, scale: 1).resizable().interpolation(.none)
                }
            }
        }
    }

    private func frame(_ date: Date, w: Int, h: Int) -> CGImage? {
        engine.motion = motion.any ? (motion.full ? .full : .soft) : .off
        engine.layout(w: w, gy: h - 10)
        engine.sync(done: 0, total: 3, boosts: [], bossHP: 1, bossMax: 1)
        engine.advance(to: date)
        return engine.render(h: h, hour: KJumpLight.hour(date), shift: 0)
    }
}
