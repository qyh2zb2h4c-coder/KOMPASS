import SwiftUI
import ImageIO
import UniformTypeIdentifiers

let out = URL(fileURLWithPath: CommandLine.arguments[1])
var failures = 0
func check(_ ok: Bool, _ name: String) { print((ok ? "ok      " : "FEHLER  ") + name); if !ok { failures += 1 } }
func save(_ image: CGImage, _ name: String) {
    let url = out.appendingPathComponent(name + ".png")
    guard let target = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(target, image, nil)
    check(CGImageDestinationFinalize(target), "gespeichert " + name)
}

// Die 13 Schritte wie in der App angelegt
let powder = UUID()
let raw: [KBathStep] = [
    KBathStep(text: "Toilette Blauer WC Reiniger unter dem Rand", waitsFor: powder),
    KBathStep(text: "WC Schaum unter den Rand", waitsFor: powder),
    KBathStep(id: powder, text: "Wc Pulver in die Toilette", waitMinutes: 10),
    KBathStep(text: "Die Amaturen mit bref einsprühen (Dusche)", waitMinutes: 5),
    KBathStep(text: "Bref auf die Duschscheibe sprühen", waitMinutes: 5),
    KBathStep(text: "Waschbeckenamatur mit Bref einsprühen", waitMinutes: 5),
    KBathStep(text: "Spiegel putzen mit Glasreiniger"),
    KBathStep(text: "Alle Oberflächen mit Glasreiniger + Zewa"),
    KBathStep(text: "Heizung mit feuchtem Lappen (wo auch immer der zu finden soll ich Zauber dann einfach)"),
    KBathStep(text: "Abfluss mit Schraubschlüssel öffnen"),
    KBathStep(text: "Bref in den Abfluss der Dusche"),
    KBathStep(text: "Trockner Flusensieb (unten mit der Zahnbürste nach unten schieben)"),
    KBathStep(text: "Mit Feuchttuch sauber machen")
]
let steps = KBathClassifier.classify(raw)
let expected: [(KBathTarget, KBathAction)] = [
    (.wc, .einfuellen), (.wc, .spruehen), (.wc, .streuen), (.duscharmatur, .spruehen), (.scheibe, .spruehen),
    (.waschbecken, .spruehen), (.spiegel, .wischen), (.regal, .wischen), (.heizung, .wischen),
    (.abfluss, .schrauben), (.abfluss, .einfuellen), (.trockner, .buersten), (.trockner, .wischen)]
for (index, step) in steps.enumerated() {
    check(step.target == expected[index].0 && step.action == expected[index].1,
          "Schritt \(index + 1): \(step.target.rawValue)/\(step.action.rawValue)")
}

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
var run = KBathRun(steps: steps, speed: 30, now: t0)
check(run.current?.id == powder, "beginnt mit dem WC-Pulver")
check(run.isBlocked(steps[0], now: t0) && run.isBlocked(steps[1], now: t0), "Schritte 1 und 2 warten")
run.finishCurrent(now: t0)
check(run.soakRemaining(powder, now: t0) == 600, "Einwirkzeit startet mit Erledigt")
check(run.soakRemaining(powder, now: t0.addingTimeInterval(10)) == 300, "Zeitraffer 30-fach")
run.undo()
check(run.current?.id == powder && run.doneOrder.isEmpty && run.soakStart.isEmpty, "Zurück stellt alles wieder her")
run.finishCurrent(now: t0)
let before = run.currentID
run.postpone(now: t0)
check(run.currentID != before, "Später wechselt den Schritt")
run.undo()
// Waehrend eines Schritts wird nicht gewechselt
let held = run.currentID
_ = run.availableSteps(now: t0.addingTimeInterval(30))
check(run.currentID == held && run.readyNext(now: t0.addingTimeInterval(30))?.id == steps[0].id,
      "fertig eingewirkt kommt als Nächstes")

// Zuegig durchtippen: Pause entsteht, Trotzdem weiter hilft heraus
var quick = KBathRun(steps: steps, speed: 1, now: t0)
var taps = 0
while quick.current != nil && taps < 40 { quick.finishCurrent(now: t0); taps += 1 }
check(quick.currentID == nil && !quick.isFinished && quick.doneOrder.count == 11, "Pause, solange das WC wirkt")
let pauseRun = quick
check(quick.shortestWait(now: t0)?.remaining == 600, "zeigt Restzeit")
quick.releaseNext(now: t0)
check(quick.currentID == steps[0].id, "Trotzdem weiter gibt Schritt 1 frei")
quick.finishCurrent(now: t0)
if quick.currentID == nil { quick.releaseNext(now: t0) }
quick.finishCurrent(now: t0)
check(quick.isFinished, "alle 13 Schritte erledigbar")
var ready = pauseRun
check(ready.availableSteps(now: t0.addingTimeInterval(601)).count == 2, "nach 10 Minuten geht es weiter")
ready.pick(now: t0.addingTimeInterval(601))
check(ready.currentID == steps[0].id, "Weiter wählt Schritt 1")

MainActor.assumeIsolated {
    @MainActor func screen(_ name: String, _ run: KBathRun?, _ stage: KBathStage?, _ now: Date, _ height: CGFloat = 778) {
        let view = KBathPreview(title: "Badezimmer", steps: steps, isSample: false, run: run, stage: stage,
                                fixedNow: now, onClose: {})
            .frame(width: 402, height: height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        if let image = renderer.cgImage { save(image, name) } else { check(false, "Bild " + name) }
    }
    func working(_ run: KBathRun, _ now: Date, after: TimeInterval = 2.2) -> KBathStage {
        let x = run.current.map { KBathSpot.of($0.target).stand } ?? (run.isFinished ? KBathSpot.center : KBathSpot.pause)
        return KBathStage(from: x, to: x, start: now.addingTimeInterval(-after))
    }

    screen("00-start", nil, nil, t0)
    var walk = KBathRun(steps: steps, speed: 30, now: t0)
    var now = t0
    var number = 1
    while !walk.isFinished && number < 30 {
        if walk.currentID == nil { now = now.addingTimeInterval(30); walk.pick(now: now); continue }
        screen(String(format: "%02d-schritt", number), walk, working(walk, now), now)
        walk.finishCurrent(now: now)
        now = now.addingTimeInterval(1.5)
        number += 1
    }
    check(walk.isFinished, "Durchlauf vollständig")
    screen("30-fertig", walk, working(walk, now, after: 1.0), now)
    screen("31-pause", pauseRun, working(pauseRun, t0, after: 3), t0)
    screen("32-weiter", pauseRun, working(pauseRun, t0.addingTimeInterval(601), after: 3), t0.addingTimeInterval(601))
    var first = KBathRun(steps: steps, speed: 30, now: t0)
    screen("33-klein", first, working(first, t0), t0, 650)
    first.finishCurrent(now: t0)
    screen("34-unterwegs", first, KBathStage(from: 326, to: 484, start: t0.addingTimeInterval(-0.4)), t0)

    let begin = Date()
    for i in 0..<400 {
        _ = KBathScene.render(run: first, stage: working(first, t0), now: t0.addingTimeInterval(Double(i) / 20))
    }
    let each = Date().timeIntervalSince(begin) / 400 * 1000
    check(each < 15, String(format: "Zeichenzeit %.2f ms je Bild", each))
}

print(failures == 0 ? "ALLES OK" : "\(failures) FEHLER")
exit(failures == 0 ? 0 : 1)
