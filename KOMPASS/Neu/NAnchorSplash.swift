import AVFoundation
import SwiftUI

// 3.0 Anchor: Splash "Dein Anker im Gedankensturm."
// Gewitter mit Regen und Blitzen. Ein 2D-Anker faellt wie ein Blitz von oben, Einschlag mit Licht und
// Druckwellen. Die Wolken loesen sich vom Anker aus auf, Sonnenstrahlen kommen durch, die Sonne
// erscheint und wird zum orangen Lichtpunkt im Ring des Ankers. Dann Name und Satz.
// Bei jedem Oeffnen in voller Laenge. Antippen ueberspringt.
// Alles ist eine Funktion der Zeit t, darum laeuft es auch bei Rucklern synchron.

struct NAnchorSplash: View {
    @Environment(\.nMotion) private var motion
    var stay = false
    let finished: () -> Void

    static let dayKey = "kompass.n.splashDay.v1"
    @State private var start = Date()
    @State private var full = true
    @State private var exiting = false
    @State private var audio = NSplashAudio()
    @State private var frozen: Double?
    @State private var canvas: CGSize = .zero
    @State private var handedOff = false


    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1 / 60, paused: exiting)) { ctx in
                let t = frozen ?? time(ctx.date)
                scene(t, size: geo.size)
            }
            .onAppear { canvas = geo.size }
            .onChange(of: geo.size) { _, value in canvas = value }
        }
        .ignoresSafeArea()
        .opacity(exiting ? 0 : 1)
        .scaleEffect(exiting ? 1.06 : 1)
        .contentShape(Rectangle())
        .onTapGesture { leave() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Anchor. Dein Anker im Gedankensturm.")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Tippen zum Überspringen")
        .onAppear(perform: begin)
    }

    // Kurzfassung (ab dem zweiten Oeffnen am Tag): dieselbe Geschichte vom Gewitter an, nur schneller.
    private var speed: Double { full ? 1 : 2.2 }
    private func time(_ now: Date) -> Double { now.timeIntervalSince(start) * speed }

    private func begin() {
        start = Date()
        let today = AppState.dayString(Date())
        // 3.1.1: Standard bei jedem Oeffnen in voller Laenge. 3.4: wahlweise voll nur beim ersten Oeffnen des Tages.
        let mode = UserDefaults.standard.string(forKey: NPrefs.splashMode) ?? "immer"
        let firstToday = UserDefaults.standard.string(forKey: Self.dayKey) != today
        full = motion.any && (mode == "immer" || firstToday)
        #if targetEnvironment(simulator)
        let forced = UserDefaults.standard.double(forKey: "NSplashT")
        if forced > 0 { frozen = forced; full = true; return }
        #endif
        if !motion.any { frozen = 4.9 }
        UserDefaults.standard.set(today, forKey: Self.dayKey)
        if full && NPrefs.bool(NPrefs.sounds, default: true) && NSound.pack != "vibration" {
            audio.play("splash_regen", volume: 0.55, at: 0, fadeAt: 1.9)
            audio.play("splash_donner", volume: 0.25, at: 0.3)
            audio.play("splash_donner", volume: 0.9, at: 1.12)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.9) { NSound.shared.play(.go) }
        }
        if frozen == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.55 / speed) { NHaptic.heavy() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.2 / speed) { NHaptic.tap() }
        }
        guard !stay else { return }
        let wait = frozen != nil ? 1.2 : 5.2 / speed
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { leave() }
    }

    private func leave() {
        guard !exiting, !stay else { return }
        audio.stop()
        // 3.3: Sitzt die Sonne schon als Lichtpunkt im Ring, fliegt sie weiter in die Tagesleiste.
        if motion.any, frozen == nil, time(Date()) >= 4.25, canvas.width > 0, NSplashHandoff.target != nil {
            handedOff = true
            let socket = CGPoint(x: canvas.width / 2, y: canvas.height * 0.44 - 53)
            NotificationCenter.default.post(name: .nSplashOrb, object: socket)
        }
        withAnimation(.easeInOut(duration: 0.45)) { exiting = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.46) { finished() }
    }

    // MARK: Zeitkurven

    private static func seg(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
    private static func ease(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }
    private static func outBack(_ x: Double) -> Double { let c = 1.70158, d = x - 1; return 1 + (c + 1) * d * d * d + c * d * d }

    static let impact = 1.55

    private func clear(_ t: Double) -> Double { Self.ease(Self.seg(t, Self.impact + 0.05, Self.impact + 2.3)) }

    private func flash(_ t: Double) -> Double {
        func pulse(_ at: Double, _ peak: Double, _ len: Double) -> Double {
            guard t >= at else { return 0 }
            let x = (t - at) / len
            return x > 1 ? 0 : peak * (1 - x) * (1 - x)
        }
        return pulse(0.32, 0.28, 0.25) + pulse(0.42, 0.18, 0.2) + pulse(0.85, 0.22, 0.3) + pulse(1.18, 0.25, 0.2) + pulse(Self.impact, 0.6, 0.55)
    }

    // MARK: Szene

    @ViewBuilder private func scene(_ t: Double, size: CGSize) -> some View {
        let w = size.width, h = size.height
        let clr = clear(t)
        let anchorCenter = CGPoint(x: w / 2, y: h * 0.44)
        let socket = CGPoint(x: anchorCenter.x, y: anchorCenter.y - 53)
        let sunHome = CGPoint(x: w / 2, y: h * 0.14)
        let sunIn = Self.seg(t, 2.45, 3.0)
        let sunFly = Self.ease(Self.seg(t, 3.55, 4.25))
        let halo = sunIn * (1 - Self.seg(t, 3.55, 4.0))
        ZStack {
            Rectangle().fill(.black)
                .colorEffect(ShaderLibrary.anchorSky(.float2(Float(w), Float(h)), .float(Float(t)), .float(Float(clr)),
                                                     .float(Float(flash(t))), .float2(0.5, 0.44), .float(Float(halo))))
            rain(t, clr: clr, size: size)
            farBolts(t, size: size)
            bolt(t, to: CGPoint(x: anchorCenter.x, y: anchorCenter.y - 80), size: size)
            rings(t, at: anchorCenter, w: w)
            anchor(t, center: anchorCenter, h: h)
            // Sonne: erscheint oben, fliegt dann in den Ring und wird zum Lichtpunkt
            if sunIn > 0 {
                let pos = CGPoint(x: sunHome.x + (socket.x - sunHome.x) * sunFly,
                                  y: sunHome.y + (socket.y - sunHome.y) * sunFly - sin(sunFly * .pi) * 40)
                let d = 112 - (112 - 30) * sunFly
                ZStack {
                    Circle().fill(RadialGradient(colors: [nColor(0xFFFDF5), nColor(0xFFF0C8), nColor(0xFFD08A, 0)],
                                                 center: .center, startRadius: 0, endRadius: d * 0.62))
                        .opacity(1 - sunFly)
                    NOrb(size: d * 0.8).opacity(sunFly)
                }
                .frame(width: d, height: d)
                .scaleEffect(0.4 + 0.6 * Self.outBack(sunIn))
                .opacity(handedOff ? 0 : sunIn)
                .position(pos)
            }
            brand(t, top: anchorCenter.y + 108, w: w)
        }
        .frame(width: w, height: h)
    }

    private func rain(_ t: Double, clr: Double, size: CGSize) -> some View {
        Canvas { ctx, s in
            let alpha = 0.32 * (1 - Self.seg(clr, 0, 0.6))
            guard alpha > 0.01 else { return }
            for i in 0..<150 {
                let h1 = fract(sin(Double(i) * 12.9898) * 43758.5453)
                let h2 = fract(sin(Double(i) * 78.233) * 12345.678)
                let speed = 0.8 + h2 * 0.6
                let len = 16 + h1 * 18
                let y = (h2 * s.height + t * 1100 * speed).truncatingRemainder(dividingBy: s.height + 60) - 30
                let x = (h1 * (s.width + 80) - t * 120 * speed).truncatingRemainder(dividingBy: s.width + 80)
                let px = x < 0 ? x + s.width + 80 : x
                var p = Path()
                p.move(to: CGPoint(x: px, y: y))
                p.addLine(to: CGPoint(x: px - len * 0.12, y: y + len))
                ctx.stroke(p, with: .color(Color(red: 0.75, green: 0.82, blue: 1).opacity(alpha * (0.5 + h1 * 0.5))), lineWidth: 1.1)
            }
        }
        .allowsHitTesting(false)
    }

    private func fract(_ x: Double) -> Double { x - floor(x) }

    private func zigzag(from a: CGPoint, to b: CGPoint, seed: Double, jitter: CGFloat, steps: Int = 9) -> Path {
        var p = Path()
        p.move(to: a)
        for k in 1..<steps {
            let u = CGFloat(k) / CGFloat(steps)
            let r = CGFloat(fract(sin(seed * 91.7 + Double(k) * 17.3) * 43758.5453)) - 0.5
            p.addLine(to: CGPoint(x: a.x + (b.x - a.x) * u + r * jitter, y: a.y + (b.y - a.y) * u))
        }
        p.addLine(to: b)
        return p
    }

    private func farBolts(_ t: Double, size: CGSize) -> some View {
        let shows: [(Double, Double, Double)] = [(0.3, 0.22, 1), (0.83, 0.78, 2)]
        return ZStack {
            ForEach(0..<shows.count, id: \.self) { i in
                let item = shows[i]
                let o = t >= item.0 ? max(0, 1 - (t - item.0) / 0.32) : 0
                zigzag(from: CGPoint(x: size.width * item.1, y: -10), to: CGPoint(x: size.width * (item.1 + 0.08), y: size.height * 0.36),
                       seed: item.2, jitter: 46, steps: 7)
                    .stroke(Color(red: 0.85, green: 0.9, blue: 1).opacity(o * 0.55), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                    .blur(radius: 0.6)
            }
        }
        .allowsHitTesting(false)
    }

    private func bolt(_ t: Double, to end: CGPoint, size: CGSize) -> some View {
        let draw = Self.seg(t, 1.12, 1.32)
        let fade = 1 - Self.seg(t, 1.6, 1.95)
        let path = zigzag(from: CGPoint(x: end.x - 30, y: -20), to: end, seed: 7, jitter: 70, steps: 10)
        return ZStack {
            path.trim(from: 0, to: draw).stroke(Color(red: 0.6, green: 0.75, blue: 1).opacity(0.7), style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round)).blur(radius: 10)
            path.trim(from: 0, to: draw).stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        .opacity(draw > 0 ? fade : 0)
        .allowsHitTesting(false)
    }

    private func rings(_ t: Double, at c: CGPoint, w: CGFloat) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                let x = Self.seg(t, Self.impact + Double(i) * 0.12, Self.impact + 0.95 + Double(i) * 0.12)
                Circle().stroke(Color.white.opacity((1 - x) * 0.8), lineWidth: 3 - CGFloat(i) * 0.7)
                    .frame(width: 40 + w * 1.3 * x, height: 40 + w * 1.3 * x)
                    .position(c)
                    .opacity(x > 0 && x < 1 ? 1 : 0)
            }
        }
        .allowsHitTesting(false)
    }

    private func anchor(_ t: Double, center: CGPoint, h: CGFloat) -> some View {
        let fall = Self.seg(t, 1.13, Self.impact)
        let eased = fall * fall * fall
        let y = -h * 0.75 * (1 - eased)
        let squashT = Self.seg(t, Self.impact, Self.impact + 0.45)
        let squash = 1 - 0.14 * exp(-squashT * 6) * cos(squashT * 18)
        let stretch = fall < 1 ? 1 + 0.35 * (1 - fall) : squash
        let cool = Self.seg(t, 2.25, 3.05)
        let glow = (1 - cool)
        return ZStack {
            NAnchorShape()
                .stroke(Color.white, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                .shadow(color: Color(red: 0.75, green: 0.85, blue: 1).opacity(glow), radius: 18)
                .shadow(color: .white.opacity(glow * 0.8), radius: 6)
                .opacity(1 - cool)
            NAnchorShape()
                .stroke(NAnchorColor.ink, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                .opacity(cool)
            Circle().stroke(Color.white.opacity((1 - cool) * 0.9), lineWidth: 5)
                .frame(width: 28, height: 28).offset(y: -53)
        }
        .frame(width: 120, height: 150)
        .scaleEffect(x: CGFloat(fall < 1 ? 1 / stretch : 1 / squash), y: CGFloat(stretch), anchor: .bottom)
        .blur(radius: fall < 1 ? 7 * (1 - fall) : 0)
        .position(x: center.x, y: center.y + y)
        .opacity(t >= 1.13 ? 1 : 0)
        .allowsHitTesting(false)
    }

    private func brand(_ t: Double, top: CGFloat, w: CGFloat) -> some View {
        let letters = Array("Anchor")
        let words = "Dein Anker im Gedankensturm.".split(separator: " ").map(String.init)
        return VStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(0..<letters.count, id: \.self) { i in
                    let x = Self.seg(t, 3.7 + Double(i) * 0.06, 4.15 + Double(i) * 0.06)
                    Text(String(letters[i]))
                        .font(.system(size: 54, weight: .bold)).tracking(-1.5)
                        .foregroundStyle(NAnchorColor.ink)
                        .opacity(x)
                        .offset(y: 16 * (1 - Self.outBack(x)))
                        .blur(radius: 6 * (1 - x))
                }
            }
            HStack(spacing: 5) {
                ForEach(0..<words.count, id: \.self) { i in
                    let x = Self.seg(t, 4.05 + Double(i) * 0.09, 4.45 + Double(i) * 0.09)
                    Text(words[i]).font(.system(size: 18, weight: .medium))
                        .foregroundStyle(nColor(0x3A3F49))
                        .opacity(x).offset(y: 8 * (1 - x))
                }
            }
        }
        .frame(width: w)
        .position(x: w / 2, y: top + 40)
        .allowsHitTesting(false)
    }
}

/// Regen und Donner, selbst erzeugt (tools/splashklang.py). Respektiert den Stummschalter.
final class NSplashAudio {
    private var players: [AVAudioPlayer] = []

    func play(_ name: String, volume: Float, at delay: Double, fadeAt: Double? = nil) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        player.volume = volume
        player.prepareToPlay()
        players.append(player)
        player.play(atTime: player.deviceCurrentTime + delay)
        if let fadeAt {
            DispatchQueue.main.asyncAfter(deadline: .now() + fadeAt) { player.setVolume(0, fadeDuration: 1.6) }
        }
    }

    func stop() {
        for p in players where p.isPlaying { p.setVolume(0, fadeDuration: 0.3) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [players] in players.forEach { $0.stop() } }
    }
}
