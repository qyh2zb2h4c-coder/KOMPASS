import SwiftUI

// 3.2 Anchor: Runterkommen-Ecke der Zentrale. Fidget-Ecke, Atem-Kreis, Klangteppiche, Lavalampe.

// MARK: - Fidget-Ecke

struct NFidgetView: View {
    let close: () -> Void
    @State private var popped: Set<Int> = []
    @State private var angle: Double = 0
    @State private var velocity: Double = 0
    @State private var lastDrag: CGFloat?
    @State private var lastTick = 0
    @State private var switches = Array(repeating: false, count: 4)
    @State private var clicks = 0
    private let timer = Timer.publish(every: 1 / 60, on: .main, in: .common).autoconnect()
    private let cols = 6, rows = 6

    var body: some View {
        ZStack(alignment: .topLeading) {
            nColor(0x0B0B0E).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 22) {
                    Text("FIDGET-ECKE").font(.system(size: 28, weight: .black).width(.expanded)).italic().foregroundStyle(.white).padding(.top, 60)
                    // Blasenfolie
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Blasenfolie").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            Spacer()
                            Button("Neue Folie") { withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { popped = [] }; NHaptic.tap() }
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(zPapaya)
                        }
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: cols), spacing: 8) {
                            ForEach(0..<(cols * rows), id: \.self) { i in
                                let p = popped.contains(i)
                                Circle()
                                    .fill(p ? AnyShapeStyle(Color.white.opacity(0.05))
                                            : AnyShapeStyle(RadialGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.12)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: 26)))
                                    .overlay(Circle().strokeBorder(Color.white.opacity(p ? 0.08 : 0.3), lineWidth: 1))
                                    .scaleEffect(p ? 0.82 : 1)
                                    .aspectRatio(1, contentMode: .fit)
                                    .onTapGesture {
                                        guard !p else { return }
                                        withAnimation(.spring(response: 0.18, dampingFraction: 0.45)) { _ = popped.insert(i) }
                                        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 1)
                                        NZenAudio.shared.play("zen_plopp", volume: 0.8)
                                    }
                            }
                        }
                    }
                    .padding(16).background(zPanel, in: RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(zLine))

                    // Drehkreisel
                    VStack(spacing: 12) {
                        Text("Drehkreisel: anschubsen").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        ZStack {
                            ForEach(0..<3, id: \.self) { k in
                                Circle().fill(LinearGradient(colors: [zPapaya, zRed], startPoint: .top, endPoint: .bottom))
                                    .frame(width: 70, height: 70)
                                    .overlay(Circle().fill(nColor(0x0B0B0E)).frame(width: 26, height: 26))
                                    .offset(y: -62)
                                    .rotationEffect(.degrees(Double(k) * 120))
                            }
                            Circle().fill(LinearGradient(colors: [nColor(0xD7DAE0), nColor(0x6D727C)], startPoint: .top, endPoint: .bottom)).frame(width: 54, height: 54)
                        }
                        .frame(width: 220, height: 220)
                        .rotationEffect(.degrees(angle))
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                if let last = lastDrag { velocity = Double(v.location.x - last) * 1.8 }
                                lastDrag = v.location.x
                            }
                            .onEnded { _ in lastDrag = nil })
                        Text(String(format: "%.0f U/min", abs(velocity) * 10)).font(.system(size: 13, weight: .semibold)).foregroundStyle(zSub).monospacedDigit()
                    }
                    .padding(16).frame(maxWidth: .infinity).background(zPanel, in: RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(zLine))

                    // Schalter
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Schalter").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        HStack(spacing: 12) {
                            ForEach(0..<4, id: \.self) { i in
                                Button {
                                    withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { switches[i].toggle() }
                                    UIImpactFeedbackGenerator(style: switches[i] ? .heavy : .rigid).impactOccurred()
                                    clicks += 1
                                } label: {
                                    ZStack(alignment: switches[i] ? .top : .bottom) {
                                        RoundedRectangle(cornerRadius: 12).fill(switches[i] ? zPapaya.opacity(0.3) : Color.white.opacity(0.06))
                                        RoundedRectangle(cornerRadius: 10).fill(switches[i] ? zPapaya : nColor(0x55555F))
                                            .frame(height: 40).padding(5)
                                            .shadow(color: switches[i] ? zPapaya : .clear, radius: 10)
                                    }
                                    .frame(height: 96)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Text("\(clicks) Klicks").font(.system(size: 12)).foregroundStyle(zSub).monospacedDigit()
                    }
                    .padding(16).background(zPanel, in: RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(zLine))
                }
                .padding(.horizontal, 16).padding(.bottom, 40)
            }
            NZenClose(close: close)
        }
        .onReceive(timer) { _ in
            guard abs(velocity) > 0.02 else { velocity = 0; return }
            angle += velocity
            velocity *= 0.985
            let tick = Int(angle / 30)
            if tick != lastTick { lastTick = tick; UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: min(1, abs(velocity) / 8 + 0.3)) }
        }
    }
}

// MARK: - Atem-Kreis (Box-Atmung 4-4-4-4, eine Minute)

struct NBreathView: View {
    let close: () -> Void
    @State private var start: Date?
    private let phases = [("Einatmen", 4.0), ("Halten", 4.0), ("Ausatmen", 4.0), ("Halten", 4.0)]

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [nColor(0x041014), nColor(0x0B1F24)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            TimelineView(.animation(paused: start == nil)) { ctx in
                let t = start.map { ctx.date.timeIntervalSince($0) } ?? 0
                let total = 64.0
                let cyc = t.truncatingRemainder(dividingBy: 16)
                let idx = min(3, Int(cyc / 4))
                let u = (cyc - Double(idx) * 4) / 4
                let scale: Double = [0.45 + 0.55 * ease(u), 1.0, 1.0 - 0.55 * ease(u), 0.45][idx]
                VStack(spacing: 30) {
                    Spacer()
                    ZStack {
                        ForEach(0..<3, id: \.self) { k in
                            Circle().fill(nColor(0x7EE0C3).opacity(0.12 - Double(k) * 0.03))
                                .frame(width: 280 + CGFloat(k) * 40, height: 280 + CGFloat(k) * 40)
                                .scaleEffect(scale)
                        }
                        Circle().fill(RadialGradient(colors: [nColor(0xD8FFF3), nColor(0x7EE0C3), nColor(0x2A8C78)], center: .center, startRadius: 4, endRadius: 140))
                            .frame(width: 260, height: 260).scaleEffect(scale)
                            .shadow(color: nColor(0x7EE0C3).opacity(0.6), radius: 30)
                        Text(start == nil ? "Bereit?" : (t >= total ? "Gut gemacht." : phases[idx].0))
                            .font(.system(size: 26, weight: .bold)).foregroundStyle(nColor(0x05221C))
                    }
                    .frame(height: 380)
                    Text(start == nil ? "Eine Minute: 4 Sekunden ein, halten, aus, halten." : String(format: "%d s", max(0, Int(total - t))))
                        .font(.system(size: 15)).foregroundStyle(zSub).monospacedDigit()
                    Spacer()
                    NPillButton(title: start == nil || t >= total ? "Starten" : "Neu starten", symbol: "wind", darkPill: false) {
                        start = Date(); NHaptic.tap()
                    }
                    .padding(.horizontal, 20).padding(.bottom, 20)
                }
                .onChange(of: idx) { _, _ in if start != nil && t < total { UIImpactFeedbackGenerator(style: .soft).impactOccurred() } }
            }
            NZenClose(close: close)
        }
    }
    private func ease(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }
}

// MARK: - Klangteppiche

struct NSoundscapeView: View {
    let close: () -> Void
    @State private var on: [String: Bool] = [:]
    @State private var volume: [String: Double] = [:]
    private let items = [("zen_regen", "Regen", "cloud.rain.fill"), ("zen_feuer", "Lagerfeuer", "flame.fill"), ("zen_wellen", "Wellen", "water.waves"), ("zen_stadion", "Stadion", "sportscourt.fill")]

    var body: some View {
        ZStack(alignment: .topLeading) {
            nColor(0x0B0B0E).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                Text("KLANGTEPPICHE").font(.system(size: 28, weight: .black).width(.expanded)).italic().foregroundStyle(.white).padding(.top, 60)
                Text("Mischen erlaubt. Läuft weiter, wenn du die Zentrale verlässt, bis du es ausschaltest.").font(.system(size: 13)).foregroundStyle(zSub)
                ForEach(items, id: \.0) { item in
                    let isOn = on[item.0] ?? NZenAudio.shared.isLooping(item.0)
                    VStack(alignment: .leading, spacing: 10) {
                        Button {
                            let next = !isOn
                            on[item.0] = next
                            NZenAudio.shared.loop(item.0, on: next, volume: Float(volume[item.0] ?? 0.7))
                            NHaptic.tap()
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: item.2).font(.system(size: 20, weight: .bold)).foregroundStyle(isOn ? nColor(0x0B0B0E) : nColor(0xC9A2FF))
                                    .frame(width: 46, height: 46).background(isOn ? nColor(0xC9A2FF) : nColor(0xC9A2FF).opacity(0.15), in: Circle())
                                Text(item.1).font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                                Spacer()
                                Text(isOn ? "An" : "Aus").font(.system(size: 14, weight: .semibold)).foregroundStyle(isOn ? nColor(0xC9A2FF) : zSub)
                            }
                        }
                        .buttonStyle(.plain)
                        if isOn {
                            Slider(value: Binding(get: { volume[item.0] ?? 0.7 }, set: { v in volume[item.0] = v; NZenAudio.shared.loop(item.0, on: true, volume: Float(v)) }), in: 0...1)
                                .tint(nColor(0xC9A2FF))
                        }
                    }
                    .padding(14).background(zPanel, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(zLine))
                }
                Button("Alles aus") { NZenAudio.shared.stopLoops(); on = [:]; NHaptic.tap() }
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(zSub).frame(maxWidth: .infinity).padding(.top, 6)
                Spacer()
            }
            .padding(.horizontal, 16)
            NZenClose(close: close)
        }
    }
}

// MARK: - Lavalampe

struct NLavaView: View {
    let close: () -> Void
    @State private var start = Date()
    @State private var hue = 0

    private let palettes: [[Color]] = [
        [nColor(0xFF5E7A), nColor(0xFF8000), nColor(0xFFD25E)],
        [nColor(0x58A6FF), nColor(0x7EE0C3), nColor(0xC9A2FF)],
        [nColor(0xE10600), nColor(0xFF8000), nColor(0xFFFFFF)]]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            TimelineView(.animation) { ctx in
                let t = ctx.date.timeIntervalSince(start)
                Canvas { g, size in
                    let cols = palettes[hue % palettes.count]
                    g.addFilter(.alphaThreshold(min: 0.5, color: cols[0]))
                    g.addFilter(.blur(radius: 26))
                    g.drawLayer { l in
                        for i in 0..<7 {
                            let f = Double(i)
                            let x = size.width * (0.5 + 0.32 * sin(t * 0.21 + f * 1.7))
                            let y = size.height * (0.5 + 0.42 * sin(t * (0.13 + f * 0.017) + f * 2.3))
                            let r = 46 + 26 * sin(t * 0.4 + f)
                            l.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 1.15, width: r * 2, height: r * 2.3)), with: .color(.white))
                        }
                        l.fill(Path(CGRect(x: 0, y: size.height - 40, width: size.width, height: 60)), with: .color(.white))
                    }
                }
                .background(
                    LinearGradient(colors: [palettes[hue % palettes.count][2].opacity(0.25), .black, palettes[hue % palettes.count][1].opacity(0.3)], startPoint: .top, endPoint: .bottom)
                )
                .ignoresSafeArea()
            }
            .onTapGesture { withAnimation(.easeInOut(duration: 0.6)) { hue += 1 }; NHaptic.tap() }
            VStack { Spacer(); Text("Tippen wechselt die Farbe").font(.system(size: 13)).foregroundStyle(.white.opacity(0.5)).padding(.bottom, 30) }
                .frame(maxWidth: .infinity).allowsHitTesting(false)
            NZenClose(close: close)
        }
        .statusBarHidden()
    }
}
