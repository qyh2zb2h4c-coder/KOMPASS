import SwiftUI

// B221: Verbindet die Vorschau mit den vorhandenen Aufgaben. Es wird nur
// gelesen: Die Schritte werden einmal beim Oeffnen kopiert.
struct KBathHost: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @AppStorage("kompass.visuals.calm.v1") private var calm = false
    @AppStorage("kompass.rewards.haptics.v1") private var haptics = true
    @State private var content: Content

    private struct Content {
        var title: String
        var steps: [KBathStep]
        var isSample: Bool
    }

    init(tasks: [TaskItem]) {
        _content = State(initialValue: KBathHost.load(tasks))
    }

    private static func load(_ tasks: [TaskItem]) -> Content {
        let withSteps = tasks.filter { !$0.steps.isEmpty }
        let task = withSteps.first { $0.title.lowercased().contains("badezimmer") }
            ?? withSteps.first { $0.title.lowercased().hasPrefix("bad") }
        guard let task else {
            return Content(title: "Badezimmer", steps: KBathClassifier.classify(KBathSample.steps), isSample: true)
        }
        let steps = task.steps.map {
            KBathStep(id: $0.id, text: $0.text, waitMinutes: $0.waitMinutes, waitsFor: $0.waitsForStepID)
        }
        return Content(title: task.title, steps: KBathClassifier.classify(steps), isSample: false)
    }

    var body: some View {
        KBathPreview(title: content.title, steps: content.steps, isSample: content.isSample,
                     animationsAllowed: KR1Motion.shouldAnimate(reduceMotion: reduceMotion, mode: motion) && !calm,
                     hapticsAllowed: haptics) { dismiss() }
            .statusBarHidden(false)
            .preferredColorScheme(.dark)
    }
}
