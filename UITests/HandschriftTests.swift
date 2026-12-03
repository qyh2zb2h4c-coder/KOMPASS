import XCTest

// Nur fuer die Pruefung im Simulator: Schreibt mit "Finger" auf das Tagebuch-Blatt
// und zaehlt die Striche. Einmal mit altem Aufbau, einmal mit dem neuen.
final class HandschriftTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testAlterAufbau() { run("alt") }
    func testNeuerAufbau() { run("neu") }
    func testSchlicht() { run("schlicht") }

    private func run(_ mode: String) {
        let legacy = mode
        let app = XCUIApplication()
        app.launchArguments = ["-NShot", "hand-test", "-NTime", "10", "-NHandMode", mode]
        app.launch()
        let canvas = app.descendants(matching: .any)["handCanvas"]
        guard canvas.waitForExistence(timeout: 30) else {
            print("HANDTEST legacy=\(legacy) canvas=fehlt")
            save(app, "hand-\(mode)-fehlt")
            return
        }
        // waagerecht, senkrecht nach unten, schraeg nach oben
        let strokes: [(CGVector, CGVector)] = [
            (CGVector(dx: 0.2, dy: 0.25), CGVector(dx: 0.8, dy: 0.27)),
            (CGVector(dx: 0.5, dy: 0.15), CGVector(dx: 0.52, dy: 0.6)),
            (CGVector(dx: 0.2, dy: 0.7), CGVector(dx: 0.7, dy: 0.45))
        ]
        for (a, b) in strokes {
            canvas.coordinate(withNormalizedOffset: a).press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: b))
            sleep(1)
        }
        let label = app.staticTexts["strokeCount"]
        let text = label.exists ? label.label : "kein Zaehler"
        let sheetStill = app.descendants(matching: .any)["handCanvas"].exists
        print("HANDTEST legacy=\(legacy) \(text) blattNochOffen=\(sheetStill)")
        save(app, "hand-\(mode)")
    }

    private func save(_ app: XCUIApplication, _ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let att = XCTAttachment(screenshot: shot); att.name = name; att.lifetime = .keepAlways; add(att)
        if let dir = ProcessInfo.processInfo.environment["SHOT_DIR"] {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
