import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

// 3.2 Anchor: Zentrale voller Reize. Pausenzeit mit 20-Minuten-Karte, Stolz-Karte der Woche,
// Spiele, Runterkommen-Ecke, Trophaeenraum, Siegesmusik, freche Sprueche und Easter-Eggs.

let zCarbon = nColor(0x0B0B0E)
let zPanel = nColor(0x16161B)
let zLine = nColor(0x24242B)
let zSub = nColor(0x9A9AA6)
let zRed = nColor(0xE10600)
let zPapaya = nColor(0xFF8000)

// MARK: - Klang

/// Spielt Zentrale-Klaenge. Schleifen fuer die Klangteppiche, einmalige Toene fuer Spiele.
@MainActor final class NZenAudio {
    static let shared = NZenAudio()
    private var loops: [String: AVAudioPlayer] = [:]
    private var once: [AVAudioPlayer] = []

    private func session() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }
    private var soundOn: Bool { NPrefs.bool(NPrefs.sounds, default: true) && NSound.pack != "vibration" }

    func play(_ name: String, volume: Float = 1) {
        guard soundOn, let url = Bundle.main.url(forResource: name, withExtension: "wav"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return }
        session(); p.volume = volume; p.play()
        once = once.filter(\.isPlaying) + [p]
    }

    func loop(_ name: String, on: Bool, volume: Float) {
        if !on { loops[name]?.setVolume(0, fadeDuration: 0.6); let p = loops[name]; DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { p?.stop() }; loops[name] = nil; return }
        if let p = loops[name] { p.volume = volume; return }
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"), let p = try? AVAudioPlayer(contentsOf: url) else { return }
        session(); p.numberOfLoops = -1; p.volume = 0; p.play(); p.setVolume(volume, fadeDuration: 1.2)
        loops[name] = p
    }
    func isLooping(_ name: String) -> Bool { loops[name] != nil }
    func stopLoops() { for k in Array(loops.keys) { loop(k, on: false, volume: 0) } }
}

/// Siegesmusik: eigene Melodie oder ein Song, den du dir aus deinen Dateien aussuchst (bleibt auf dem iPhone).
@MainActor enum NZenSieg {
    static var songURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("siegesmusik.audio")
    }
    static var hasSong: Bool { FileManager.default.fileExists(atPath: songURL.path) }
    private static var player: AVAudioPlayer?

    static func play() {
        NHaptic.success()
        guard NPrefs.bool(NPrefs.sounds, default: true), NSound.pack != "vibration" else { return }
        if hasSong, let p = try? AVAudioPlayer(contentsOf: songURL) {
            try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
            player = p; p.volume = 0.9; p.play()
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { p.setVolume(0, fadeDuration: 2) }
        } else {
            NZenAudio.shared.play("zen_sieg")
        }
    }
    static func importSong(from url: URL) -> Bool {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        try? FileManager.default.removeItem(at: songURL)
        return (try? FileManager.default.copyItem(at: url, to: songURL)) != nil
    }
    static func remove() { try? FileManager.default.removeItem(at: songURL) }
}

// MARK: - Schuetteln erkennen (Easter-Egg)

extension Notification.Name { static let nShake = Notification.Name("anchor.shake") }
extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake { NotificationCenter.default.post(name: .nShake, object: nil) }
        super.motionEnded(motion, with: event)
    }
}

// MARK: - Konfetti

struct NConfetti: View {
    let trigger: Int
    @State private var pieces: [Piece] = []
    @State private var start = Date()
    struct Piece { let x: CGFloat; let vx: CGFloat; let vy: CGFloat; let c: Color; let w: CGFloat; let spin: Double }

    var body: some View {
        TimelineView(.animation(paused: pieces.isEmpty)) { ctx in
            Canvas { g, size in
                let t = ctx.date.timeIntervalSince(start)
                guard t < 3.5 else { return }
                for p in pieces {
                    let x = p.x * size.width + p.vx * t
                    let y = size.height * 0.35 + p.vy * t + 420 * t * t
                    var c = g
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(p.spin * t))
                    c.scaleBy(x: 1, y: CGFloat(cos(p.spin * t * 1.7)))
                    c.opacity = max(0, 1 - t / 3.5)
                    c.fill(Path(CGRect(x: -p.w / 2, y: -p.w / 4, width: p.w, height: p.w / 2)), with: .color(p.c))
                }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in
            let cols: [Color] = [zRed, zPapaya, .white, nColor(0xB5121B), nColor(0xFFD400), nColor(0x1F7A3A)]
            pieces = (0..<160).map { i in
                Piece(x: CGFloat.random(in: 0.2...0.8), vx: CGFloat.random(in: -260...260), vy: CGFloat.random(in: -720 ... -260),
                      c: cols[i % cols.count], w: CGFloat.random(in: 7...13), spin: Double.random(in: -9...9))
            }
            start = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.6) { pieces = [] }
        }
    }
}

// MARK: - Sprueche

enum NZenSpruch {
    static let all = [
        "Pause verdient. Die Wäsche läuft nicht weg. Leider.",
        "Boxenstopp für den Kopf.",
        "Kurz durchatmen, dann wieder Vollgas.",
        "Hier darfst du. 20 Minuten lang.",
        "Dein Hirn hat Feierabend beantragt. Genehmigt.",
        "Reifenwechsel fürs Gemüt.",
        "Kein Abseits in der Pause.",
        "Gelbe Flagge für den Stress.",
        "Heute schon Weltmeister im Durchhalten.",
        "Flutlicht an, Kopf aus.",
        "Wer das liest, hat eine Pause. Schön.",
        "Die To-do-Liste wartet. Sie ist geduldig."]
    static var today: String {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return all[day % all.count]
    }
}

// MARK: - Pausenzeit und 20-Minuten-Karte

@MainActor final class NZenClock: ObservableObject {
    @Published var seconds = 0
    @Published var guardShown = false
    private var start = Date()
    private var limit = 20 * 60
    private var timer: Timer?

    func begin() {
        start = Date(); limit = 20 * 60; seconds = 0; guardShown = false
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }
    private func tick() {
        seconds = Int(Date().timeIntervalSince(start))
        if seconds >= limit && !guardShown {
            guardShown = true
            NHaptic.success()
            NSound.shared.play(.calm)
        }
    }
    func extend() { limit = seconds + 10 * 60; guardShown = false }
    func stop() { timer?.invalidate(); timer = nil }
    var label: String { String(format: "Pause %d:%02d", seconds / 60, seconds % 60) }
}

struct NZenGuardSheet: View {
    @EnvironmentObject private var state: AppState
    let timeUp: Bool
    let back: () -> Void
    let more: () -> Void

    var body: some View {
        let next = NToday.next(state.tasks, energy: "")
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                NOrb(size: 10, glow: 0.6)
                Text(timeUp ? "20 Minuten Pause sind um" : "Gute Pause").font(.system(size: 13, weight: .semibold)).foregroundStyle(NAnchorColor.sub)
            }
            Text("Zurück zum Tag?").font(.system(size: 30, weight: .bold)).tracking(-0.6)
            if let next {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Jetzt dran").font(.system(size: 13)).foregroundStyle(NAnchorColor.sub)
                    Text(next.title).font(.system(size: 22, weight: .bold))
                    if !next.steps.isEmpty { Text("\(next.steps.count) Schritte").font(.system(size: 13)).foregroundStyle(NAnchorColor.sub) }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            } else {
                Text("Heute ist nichts mehr offen. Genieß die Pause.").font(.system(size: 16)).foregroundStyle(NAnchorColor.sub)
            }
            NPillButton(title: "Zurück zum Tag", darkPill: true) { back() }
            if timeUp {
                Button("Noch 10 Min.") { more() }
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(NAnchorColor.sub)
                    .frame(maxWidth: .infinity).frame(height: 40)
            }
        }
        .foregroundStyle(NAnchorColor.ink)
        .padding(22)
        .background(NAnchorColor.bg)
        .presentationDetents([.medium])
        .presentationCornerRadius(30)
        .presentationBackground(NAnchorColor.bg)
        .interactiveDismissDisabled(timeUp)
    }
}

// MARK: - Zusatzbereiche in der Zentrale

enum NZenScreen: String, Identifiable {
    case elfmeter, wort, fidget, atmen, klaenge, lava, stufe, welt
    var id: String { rawValue }
}

struct NZentraleExtras: View {
    var startPage: String? = nil
    @EnvironmentObject private var state: AppState
    @State private var open: NZenScreen?
    @State private var songPicker = false
    @State private var hasSong = NZenSieg.hasSong

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NZenPride()
            section("News")
            NZenNews()
            section("Spiele")
            HStack(spacing: 10) {
                tile("Elfmeter", "Torwart austricksen", "soccerball", zPapaya) { open = .elfmeter }
                tile("Worträtsel", NWordGame.solvedToday ? "Heute gelöst" : "Eins pro Tag", "character.textbox", nColor(0x3FB950)) { open = .wort }
            }
            section("Runterkommen")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                tile("Fidget-Ecke", "Ploppen, drehen, klicken", "circle.grid.3x3.fill", nColor(0x58A6FF)) { open = .fidget }
                tile("Atem-Kreis", "Eine Minute ruhig", "wind", nColor(0x7EE0C3)) { open = .atmen }
                tile("Klangteppiche", "Regen, Feuer, Wellen", "waveform", nColor(0xC9A2FF)) { open = .klaenge }
                tile("Lavalampe", "Einfach zuschauen", "drop.fill", nColor(0xFF5E7A)) { open = .lava }
            }
            section("Trophäenraum")
            HStack(spacing: 10) {
                tile("Deine Stufe", "Freischaltungen", "trophy.fill", nColor(0xFFD25E)) { open = .stufe }
                tile("8-Bit-Welt", "Jump'n'Run", "gamecontroller.fill", nColor(0x9BE15D)) { open = .welt }
            }
            Button { if hasSong { NZenSieg.remove(); hasSong = false; NHaptic.tap() } else { songPicker = true } } label: {
                HStack(spacing: 12) {
                    Image(systemName: "music.note").font(.system(size: 16, weight: .bold)).foregroundStyle(zPapaya)
                        .frame(width: 38, height: 38).background(zPapaya.opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Siegesmusik").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        Text(hasSong ? "Dein Song ist gesetzt. Tippen zum Entfernen." : "Eigene Melodie. Tippen für einen Song aus deinen Dateien.")
                            .font(.system(size: 12)).foregroundStyle(zSub)
                    }
                    Spacer(minLength: 0)
                    Button { NZenSieg.play() } label: { Image(systemName: "play.fill").foregroundStyle(.white).frame(width: 36, height: 36).background(zLine, in: Circle()) }
                        .accessibilityLabel("Siegesmusik anhören")
                }
                .padding(12)
                .background(zPanel, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(zLine))
            }
            .buttonStyle(.plain)
            .fileImporter(isPresented: $songPicker, allowedContentTypes: [.audio]) { result in
                if case .success(let url) = result, NZenSieg.importSong(from: url) { hasSong = true; NZenSieg.play() }
            }
        }
        .onAppear {
            if let p = startPage, p.hasPrefix("z-"), let s = NZenScreen(rawValue: String(p.dropFirst(2))) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { open = s }
            }
        }
        .fullScreenCover(item: $open) { screen in
            Group {
                switch screen {
                case .elfmeter: NPenaltyGame { open = nil }
                case .wort: NWordGame { open = nil }
                case .fidget: NFidgetView { open = nil }
                case .atmen: NBreathView { open = nil }
                case .klaenge: NSoundscapeView { open = nil }
                case .lava: NLavaView { open = nil }
                case .stufe: NStufeView()
                case .welt: NZenWorld { open = nil }
                }
            }
            .preferredColorScheme(.dark)
            .environmentObject(state)
        }
    }

    private func section(_ title: String) -> some View {
        Text(title.uppercased()).font(.system(size: 13, weight: .black).width(.expanded)).italic()
            .foregroundStyle(zSub).padding(.top, 8).padding(.leading, 2)
    }

    private func tile(_ title: String, _ subtitle: String, _ symbol: String, _ tint: Color, action: @escaping () -> Void) -> some View {
        Button { NHaptic.tap(); action() } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol).font(.system(size: 20, weight: .bold)).foregroundStyle(tint)
                    .frame(width: 42, height: 42).background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(zSub).lineLimit(1)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [zPanel, tint.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(zLine))
        }
        .buttonStyle(NPressStyle())
    }
}

/// "Diese Woche": erledigte Dinge und Fokuszeit, aus dem Wochenlog.
struct NZenPride: View {
    var body: some View {
        let weekAgo = Date().addingTimeInterval(-7 * 86400).timeIntervalSince1970
        let entries = NWeekLog.all().filter { $0.date >= weekAgo }
        let minutes = entries.compactMap(\.minutes).reduce(0, +)
        VStack(alignment: .leading, spacing: 8) {
            Text("DIESE WOCHE").font(.system(size: 12, weight: .black).width(.expanded)).italic().foregroundStyle(zPapaya)
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text("\(entries.count)").font(.system(size: 54, weight: .black).width(.condensed)).italic().foregroundStyle(.white)
                Text(entries.count == 1 ? "Ding erledigt" : "Dinge erledigt").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
            }
            Text(minutes > 0 ? "\(minutes / 60) Std. \(minutes % 60) Min. im Fokus. Das ist Zeit, die du dir selbst geschenkt hast." : "Jede erledigte Sache landet hier.")
                .font(.system(size: 14)).foregroundStyle(zSub)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [nColor(0x2A0E06), zPanel], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(zPapaya.opacity(0.35)))
    }
}

/// Die 8-Bit-Welt aus dem frueheren Startbildschirm, jetzt im Trophaeenraum.
struct NZenWorld: View {
    @EnvironmentObject private var state: AppState
    let close: () -> Void
    var body: some View {
        let done = NToday.lapsDone(state.tasks)
        let total = done + NToday.available(state.tasks).count
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            VStack(spacing: 16) {
                Spacer()
                NGameStage(done: done, total: max(total, 1), boosts: [], bossHP: max(0, total - done), bossMax: max(total, 1), fixedDate: nil, height: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                Text("Jede erledigte Aufgabe bringt dich ein Level weiter.").font(.system(size: 15)).foregroundStyle(zSub)
                Spacer()
            }
            .padding(16)
            NZenClose(close: close)
        }
    }
}

struct NZenClose: View {
    let close: () -> Void
    var body: some View {
        Button { close() } label: {
            Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                .frame(width: 42, height: 42).background(Color.white.opacity(0.12), in: Circle())
        }
        .padding(16)
        .accessibilityLabel("Schließen")
    }
}

// MARK: - News F1 und FCN (Google-News-RSS, kostenlos, ohne Konto)

struct NZenNewsItem: Identifiable, Hashable { let id = UUID(); let title: String; let source: String; let link: URL?; let date: Date? }

final class NZenRSS: NSObject, XMLParserDelegate {
    private var items: [NZenNewsItem] = []
    private var el = "", title = "", link = "", date = "", source = ""
    private var inItem = false
    static func load(_ query: String) async -> [NZenNewsItem] {
        var c = URLComponents(string: "https://news.google.com/rss/search")!
        c.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "hl", value: "de"), URLQueryItem(name: "gl", value: "DE"), URLQueryItem(name: "ceid", value: "DE:de")]
        guard let url = c.url, let result = try? await URLSession.shared.data(from: url) else { return [] }
        let p = XMLParser(data: result.0), d = NZenRSS(); p.delegate = d; p.parse()
        return Array(d.items.prefix(6))
    }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        el = name
        if name == "item" { inItem = true; title = ""; link = ""; date = ""; source = "" }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard inItem else { return }
        switch el { case "title": title += string; case "link": link += string; case "pubDate": date += string; case "source": source += string; default: break }
    }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "item" {
            inItem = false
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
            var t = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let s = source.trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty, t.hasSuffix(" - " + s) { t = String(t.dropLast(s.count + 3)) }
            items.append(NZenNewsItem(title: t, source: s, link: URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)), date: f.date(from: date.trimmingCharacters(in: .whitespacesAndNewlines))))
        }
        el = ""
    }
}

struct NZenNews: View {
    @Environment(\.openURL) private var openURL
    @State private var tab = 0
    @State private var f1: [NZenNewsItem] = []
    @State private var fcn: [NZenNewsItem] = []
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(Array(["F1", "FCN"].enumerated()), id: \.offset) { i, label in
                    Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { tab = i }; NHaptic.tap() } label: {
                        Text(label).font(.system(size: 13, weight: .bold)).frame(maxWidth: .infinity).frame(height: 34)
                            .foregroundStyle(tab == i ? nColor(0x0B0B0E) : .white)
                            .background(tab == i ? Color.white : Color.white.opacity(0.07), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            let list = tab == 0 ? f1 : fcn
            if list.isEmpty {
                Text(loaded ? "Gerade keine News erreichbar." : "News laden …").font(.system(size: 14)).foregroundStyle(zSub).padding(.vertical, 8)
            }
            ForEach(list.prefix(5)) { item in
                Button { if let l = item.link { openURL(l) } } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Text(tab == 0 ? "F1" : "FCN").font(.system(size: 10, weight: .black)).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(tab == 0 ? zRed : nColor(0xB5121B), in: RoundedRectangle(cornerRadius: 5))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white).multilineTextAlignment(.leading).lineLimit(3)
                            Text([item.source, item.date.map { NFormat.relativeDay($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.system(size: 12)).foregroundStyle(zSub)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(zPanel, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(zLine))
        .task {
            async let a = NZenRSS.load("Formel 1")
            async let b = NZenRSS.load("\"1. FC Nürnberg\"")
            let (x, y) = await (a, b)
            f1 = x; fcn = y; loaded = true
        }
    }
}
