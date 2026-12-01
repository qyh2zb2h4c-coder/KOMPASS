import SwiftUI
import ImageIO
import UniformTypeIdentifiers

let out = URL(fileURLWithPath: CommandLine.arguments[1])
var failures = 0
func check(_ ok: Bool, _ name: String) { print((ok ? "ok      " : "FEHLER  ") + name); if !ok { failures += 1 } }

@MainActor func save<V: View>(_ view: V, size: CGSize, name: String, scale: CGFloat = 2) {
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
    renderer.scale = scale
    guard let image = renderer.cgImage else { check(false, "gerendert " + name); return }
    let url = out.appendingPathComponent(name + ".png")
    guard let target = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(target, image, nil)
    check(CGImageDestinationFinalize(target), "gespeichert " + name)
}

struct Cell: View {
    let image: CGImage?
    let label: String
    var body: some View {
        VStack(spacing: 2) {
            if let image { Image(decorative: image, scale: 1).interpolation(.none).resizable().frame(width: 390, height: 346) }
            Text(label).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
        }
    }
}

@MainActor func sheet(_ items: [(CGImage?, String)], name: String) {
    let columns = 2
    let rows = (items.count + 1) / 2
    let view = VStack(spacing: 6) {
        ForEach(0..<rows, id: \.self) { r in
            HStack(spacing: 6) {
                ForEach(0..<columns, id: \.self) { c in
                    let i = r * columns + c
                    if i < items.count { Cell(image: items[i].0, label: items[i].1) } else { Color.clear.frame(width: 390, height: 364) }
                }
            }
        }
    }
    .padding(6).background(Color(red: 0.04, green: 0.06, blue: 0.18))
    save(view, size: CGSize(width: 792, height: CGFloat(rows) * 370 + 12), name: name, scale: 1)
}

@MainActor func scene(_ run: KBathRun, now: Date, walking: Bool = false, idle: Bool = false) -> CGImage? {
    let to = run.current.map { KBathSpot.of($0.target).stand } ?? KBathSpot.center
    let stage = KBathStage(from: to, to: to, start: now.addingTimeInterval(-3), animated: true)
    return KBathScene.render(run: run, stage: stage, now: now, resting: false, idle: idle)
}

@MainActor func runAll() {
    let now = Date()

    // Raumerkennung
    check(KBathClassifier.room(title: "Wäsche", texts: ["Waschmittel ins Fach", "Trockner entfusseln"]) == .haushalt, "Raum: Wäsche = Haushalt")
    check(KBathClassifier.room(title: "Badezimmer putzen", texts: ["Spiegel putzen"]) == .bad, "Raum: Badezimmer = Bad")
    check(KBathClassifier.room(title: "Putzen", texts: ["Toilette: blauer Reiniger", "Spiegel"]) == .bad, "Raum: WC/Spiegel = Bad")
    check(KBathClassifier.room(title: "Steuererklärung", texts: ["Belege sortieren"]) == .haushalt, "Raum: sonst Haushalt/Aufgabe")

    let steps = KBathClassifier.classify(KBathSample.laundry, room: .haushalt)
    let targets = steps.map { $0.target }
    print(steps.map { "\($0.target.rawValue)/\($0.action.rawValue)\($0.isOptional ? "/optional" : "")\($0.waitsForScan ? "/scan" : "")" })
    check(targets == [.waschmaschine, .waschmaschine, .waschmaschine, .waschmaschine, .waeschetrockner, .waeschetrockner, .muelleimer, .gelberSack], "Wäsche: Stationen")
    check(steps[3].waitsForScan && !steps[0].waitsForScan, "Scan-Schritt erkannt")
    check(steps[6].isOptional && steps[7].isOptional && !steps[4].isOptional, "optionale Schritte erkannt")
    check(steps[0].action == .einfuellen && steps[2].action == .einstellen && steps[4].action == .buersten, "Aktionen Wäsche")
    check(steps[5].action == .einfuellen, "Wasser ausgießen = einfüllen")
    check(steps[6].action == .wechseln, "Müllsack entnehmen = wechseln")

    // Scan: Timer vor dem Schritt zaehlt nicht, Timer danach schon
    var r = KBathRun(steps: steps, speed: 1, now: now, room: .haushalt)
    r.finishCurrent(now: now); r.finishCurrent(now: now); r.finishCurrent(now: now)
    check(r.current?.waitsForScan == true, "vierter Schritt ist der Scan")
    r.external[.waschmaschine] = KBathExternal(start: now.addingTimeInterval(-600), end: now.addingTimeInterval(3000))
    check(!r.scanArrived(now: now), "alter Timer löst den Scan nicht aus")
    r.external[.waschmaschine] = KBathExternal(start: now.addingTimeInterval(5), end: now.addingTimeInterval(3600))
    check(r.scanArrived(now: now.addingTimeInterval(6)), "neuer Timer löst den Scan aus")
    check(r.isRunning(.waschmaschine, now: now.addingTimeInterval(6)), "Waschmaschine läuft")
    // Optionaler Schritt ueberspringen
    var s = KBathRun(steps: steps, speed: 1, now: now, room: .haushalt, done: Set(steps[0..<6].map(\.id)))
    check(s.current?.id == steps[6].id, "Start nach bereits erledigten Schritten")
    s.skipCurrent(now: now)
    check(s.isDone(steps[6].id) && s.soakStart[steps[6].id] == nil && s.current?.id == steps[7].id, "Heute nicht nötig zählt als erledigt")
    s.undo()
    check(!s.isDone(steps[6].id), "Zurück nach Überspringen")

    // Szenen: Contact-Sheet pro Schritt
    var run = KBathRun(steps: steps, speed: 1, now: now, room: .haushalt)
    var frames: [(CGImage?, String)] = []
    for index in 0..<steps.count {
        var shown = run
        if index >= 4 { shown.external[.waschmaschine] = KBathExternal(start: now.addingTimeInterval(-60), end: now.addingTimeInterval(3540)) }
        frames.append((scene(shown, now: now), "\(index + 1) \(steps[index].target.rawValue)/\(steps[index].action.rawValue)"))
        run.finishCurrent(now: now)
    }
    frames.append((scene(run, now: now), "Fertig"))
    var dry = run; dry.external[.waeschetrockner] = KBathExternal(start: now.addingTimeInterval(-60), end: now.addingTimeInterval(6000))
    dry.external[.spuelmaschine] = KBathExternal(start: now.addingTimeInterval(-60), end: now.addingTimeInterval(3000))
    frames.append((scene(KBathRun(steps: steps, speed: 1, now: now, room: .haushalt, done: Set(steps.map(\.id))), now: now, idle: true), "Geräte laufen (idle)"))
    sheet(frames, name: "haushalt-schritte")

    // Geraete laufen: alle drei zugleich
    var all = KBathRun(steps: steps, speed: 1, now: now, room: .haushalt)
    for t in [KBathTarget.waschmaschine, .waeschetrockner, .spuelmaschine] {
        all.external[t] = KBathExternal(start: now.addingTimeInterval(-300), end: now.addingTimeInterval(3000))
    }
    var blank = KBathScene.render(run: all, stage: KBathStage(from: 262, to: 262, start: now.addingTimeInterval(-3), animated: true), now: now, resting: false, idle: true)
    sheet([(blank, "alle drei laufen")], name: "haushalt-laufen")

    // Einzelaufgabe
    let single = KBathClassifier.classify([KBathStep(text: "Steuerunterlagen sortieren")], room: .haushalt)
    var one = KBathRun(steps: single, speed: 1, now: now, room: .haushalt)
    var oneFrames: [(CGImage?, String)] = [(scene(one, now: now), "Einzelaufgabe: arbeitet")]
    one.finishCurrent(now: now)
    oneFrames.append((scene(one, now: now), "Einzelaufgabe: geschafft"))
    sheet(oneFrames, name: "einzelaufgabe")
    check(single[0].target == .aufgabe, "Einzelaufgabe: Station Aufgabe")

    // Bad weiter intakt
    let bath = KBathClassifier.classify(KBathSample.steps, room: .bad)
    var bathRun = KBathRun(steps: bath, speed: 1, now: now, room: .bad)
    bathRun.finishCurrent(now: now)
    sheet([(scene(bathRun, now: now), "Bad (unverändert)")], name: "bad-kontrolle")

    // Vorschau-Bildschirme
    let noop = KSceneSync(initial: { ([], [:], []) }, timers: { [:] }, markDone: { _, _ in }, unmark: { _ in },
                          release: { _ in }, unrelease: { _ in }, complete: {})
    var scan = KBathRun(steps: steps, speed: 1, now: now, room: .haushalt)
    scan.finishCurrent(now: now); scan.finishCurrent(now: now); scan.finishCurrent(now: now)
    let stage = KBathStage(from: 10, to: 10, start: now.addingTimeInterval(-3), animated: true)
    save(KBathPreview(title: "Wäsche", steps: steps, isSample: false, room: .haushalt, sync: noop, run: scan, stage: stage, fixedNow: now) {},
         size: CGSize(width: 390, height: 844), name: "vorschau-scan")
    var opt = KBathRun(steps: steps, speed: 1, now: now, room: .haushalt, done: Set(steps[0..<6].map(\.id)))
    opt.external[.waschmaschine] = KBathExternal(start: now.addingTimeInterval(-900), end: now.addingTimeInterval(2700))
    save(KBathPreview(title: "Wäsche", steps: steps, isSample: false, room: .haushalt, sync: noop, run: opt,
                      stage: KBathStage(from: 320, to: 320, start: now.addingTimeInterval(-3), animated: true), fixedNow: now) {},
         size: CGSize(width: 390, height: 844), name: "vorschau-optional")
    save(KBathPreview(title: "Wäsche", steps: steps, isSample: false, room: .haushalt, sync: noop, fixedNow: now) {},
         size: CGSize(width: 390, height: 844), name: "vorschau-start")
    var fin = KBathRun(steps: single, speed: 1, now: now, room: .haushalt); fin.finishCurrent(now: now)
    save(KBathPreview(title: "Steuern", steps: single, isSample: false, room: .haushalt, sync: noop, run: fin,
                      stage: KBathStage(from: 514, to: 514, start: now.addingTimeInterval(-3), animated: true), fixedNow: now) {},
         size: CGSize(width: 390, height: 844), name: "vorschau-einzel-fertig")
}

MainActor.assumeIsolated { runAll() }
print(failures == 0 ? "ALLES OK" : "FEHLER: \(failures)")
