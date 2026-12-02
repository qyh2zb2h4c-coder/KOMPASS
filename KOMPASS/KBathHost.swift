import SwiftUI

// B223: Waehlt eine Aufgabe und zeigt sie als 8-Bit-Szene. Im Zeitraffer wird nur
// angesehen. In "Echte Zeit" schreibt die Szene Schritte, Einwirkzeiten und den
// Abschluss in dieselben Daten zurueck wie der Fokus (siehe KSceneSync).
struct KSceneHost: View {
    let state: AppState
    /// 2.0: direkt mit einer Aufgabe starten (ohne Auswahlliste).
    var startTaskID: UUID? = nil
    @AppStorage(NPrefs.motion) private var nMotion = "lebendig"
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @AppStorage("kompass.visuals.calm.v1") private var calm = false
    @AppStorage("kompass.rewards.haptics.v1") private var haptics = true
    @State private var selection: Selection?

    struct Selection: Identifiable {
        var id: String
        var title: String
        var steps: [KBathStep]
        var room: KBathRoomKind
        var taskID: UUID?
        var synthetic: Bool
        var isSample: Bool
    }

    // MARK: Auswahl

    private var candidates: [Selection] {
        state.tasks.filter { !$0.done }.compactMap { KSceneHost.selection(for: $0) }
            .sorted { lhs, rhs in
                // Aufgaben mit Schritten zuerst, dann die uebrigen.
                (lhs.synthetic ? 1 : 0, lhs.title.lowercased()) < (rhs.synthetic ? 1 : 0, rhs.title.lowercased())
            }
    }

    static func selection(for task: TaskItem) -> Selection? {
        if task.steps.isEmpty {
            guard task.repeatEveryDays == nil || task.isAvailable else { return nil }
            let room = KBathClassifier.room(title: task.title, texts: [task.title])
            let steps = KBathClassifier.classify([KBathStep(id: task.id, text: task.title)], room: room)
            return Selection(id: task.id.uuidString, title: task.title, steps: steps, room: room,
                             taskID: task.id, synthetic: true, isSample: false)
        }
        let room = KBathClassifier.room(title: task.title, texts: task.steps.map(\.text))
        let raw = task.steps.map {
            KBathStep(id: $0.id, text: $0.text, waitMinutes: $0.waitMinutes, waitsFor: $0.waitsForStepID,
                      scanFlag: NStepFlags.scan($0.id), optionalFlag: NStepFlags.optional($0.id))
        }
        return Selection(id: task.id.uuidString, title: task.title, steps: KBathClassifier.classify(raw, room: room),
                         room: room, taskID: task.id, synthetic: false, isSample: false)
    }

    private var samples: [Selection] {
        [Selection(id: "sample.bad", title: "Beispiel: Bad", steps: KBathClassifier.classify(KBathSample.steps, room: .bad),
                   room: .bad, taskID: nil, synthetic: false, isSample: true),
         Selection(id: "sample.haushalt", title: "Beispiel: Wäsche",
                   steps: KBathClassifier.classify(KBathSample.laundry, room: .haushalt),
                   room: .haushalt, taskID: nil, synthetic: false, isSample: true)]
    }

    // MARK: Rueckschreiben

    private func index(_ taskID: UUID, _ stepID: UUID) -> (Int, Int)? {
        guard let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
              let si = state.tasks[ti].steps.firstIndex(where: { $0.id == stepID }) else { return nil }
        return (ti, si)
    }

    private func sync(for item: Selection) -> KSceneSync? {
        guard let taskID = item.taskID else { return nil }
        let synthetic = item.synthetic
        return KSceneSync(
            initial: {
                guard let task = state.tasks.first(where: { $0.id == taskID }), !synthetic else { return ([], [:], []) }
                var done = Set<UUID>(), soak: [UUID: Date] = [:], released = Set<UUID>()
                for step in task.steps {
                    if step.done { done.insert(step.id) }
                    if let started = step.waitStartedAt { soak[step.id] = started }
                    if step.manuallyReleased { released.insert(step.id) }
                }
                return (done, soak, released)
            },
            timers: {
                var result: [KBathTarget: KBathExternal] = [:]
                let now = Date()
                for target in KBathTarget.allCases {
                    guard let device = target.appliance, let record = KTimerStore.record("appliance." + device),
                          record.endsAt > now else { continue }
                    result[target] = KBathExternal(start: record.endsAt.addingTimeInterval(-TimeInterval(record.minutes * 60)),
                                                   end: record.endsAt)
                }
                return result
            },
            markDone: { stepID, startsWait in
                guard !synthetic, let (ti, si) = index(taskID, stepID) else { return }
                let step = state.tasks[ti].steps[si]
                state.tasks[ti].steps[si].done = true
                guard startsWait, let minutes = step.waitMinutes, minutes > 0 else { return }
                // Wie im Fokus: Bereits freigegebene Folgeschritte bleiben frei.
                let steps = state.tasks[ti].steps
                let alreadyAvailable = Set(steps.filter {
                    $0.waitsForStepID == step.id && !KStepWaitAvailability.isWaiting($0, among: steps)
                }.map(\.id))
                Task { @MainActor in
                    _ = await KTimerStore.start(id: "step." + step.id.uuidString,
                                                title: "Einwirkzeit: " + step.text, minutes: minutes)
                    if let timer = KTimerStore.record("step." + step.id.uuidString),
                       let (ti, si) = index(taskID, stepID) {
                        var updated = state.tasks[ti]
                        updated.steps[si].waitStartedAt = timer.endsAt.addingTimeInterval(-TimeInterval(timer.minutes * 60))
                        for i in updated.steps.indices where alreadyAvailable.contains(updated.steps[i].id) {
                            updated.steps[i].manuallyReleased = true
                        }
                        state.tasks[ti] = updated
                    }
                }
            },
            unmark: { stepID in
                guard !synthetic, let (ti, si) = index(taskID, stepID) else { return }
                KTimerStore.stop(id: "step." + stepID.uuidString)
                state.tasks[ti].steps[si].done = false
                state.tasks[ti].steps[si].waitStartedAt = nil
            },
            release: { stepID in
                guard !synthetic, let (ti, si) = index(taskID, stepID) else { return }
                state.tasks[ti].steps[si].manuallyReleased = true
            },
            unrelease: { stepID in
                guard !synthetic, let (ti, si) = index(taskID, stepID) else { return }
                state.tasks[ti].steps[si].manuallyReleased = false
            },
            complete: {
                guard let task = state.tasks.first(where: { $0.id == taskID }) else { return }
                if task.repeatEveryDays != nil { guard task.isAvailable else { return } } else { guard !task.done else { return } }
                state.completeTask(id: taskID)
            })
    }

    // MARK: Ansicht

    var body: some View {
        Group {
            if let item = selection {
                KBathPreview(title: item.title, steps: item.steps, isSample: item.isSample, room: item.room,
                             sync: sync(for: item), autoLive: startTaskID != nil,
                             animationsAllowed: !reduceMotion && nMotion != "aus",
                             hapticsAllowed: haptics) {
                    if startTaskID != nil { dismiss() } else { selection = nil }
                }
                    .id(item.id)
            } else {
                picker
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard selection == nil, let id = startTaskID,
                  let task = state.tasks.first(where: { $0.id == id }),
                  let item = KSceneHost.selection(for: task) else { return }
            selection = item
        }
    }

    private func row(_ item: Selection) -> some View {
        Button { selection = item } label: {
            HStack(spacing: 12) {
                Image(systemName: item.synthetic ? "checkmark.circle" : "list.bullet")
                    .foregroundStyle(Color(red: 1, green: 0.6, blue: 0.18))
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.headline).foregroundStyle(.white).lineLimit(2)
                    Text(item.synthetic ? "Einzelne Aufgabe" : "\(item.steps.count) Schritte")
                        .font(.caption).foregroundStyle(Color(red: 0.78, green: 0.87, blue: 1))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    .foregroundStyle(Color(red: 0.43, green: 0.47, blue: 0.72))
            }
            .padding(14)
            .background(Color(red: 0.08, green: 0.11, blue: 0.33), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private var picker: some View {
        ZStack {
            Color(red: 0.04, green: 0.06, blue: 0.18).ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline).foregroundStyle(.white)
                            .frame(width: 44, height: 40)
                            .background(Color(red: 0.08, green: 0.11, blue: 0.33), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .accessibilityLabel("Schließen")
                    Spacer()
                    Text("Was machst du jetzt?").font(.headline).foregroundStyle(.white)
                    Spacer()
                    Color.clear.frame(width: 44, height: 40)
                }
                .padding(.horizontal, 14).padding(.top, 6)
                ScrollView {
                    VStack(spacing: 8) {
                        let items = candidates
                        if items.isEmpty {
                            Text("Gerade ist keine Aufgabe offen. Probier die Beispiele.")
                                .font(.subheadline).foregroundStyle(Color(red: 0.78, green: 0.87, blue: 1)).padding(.vertical, 8)
                        }
                        ForEach(items) { row($0) }
                        Text("Beispiele zum Ausprobieren")
                            .font(.caption.weight(.semibold)).foregroundStyle(Color(red: 0.43, green: 0.47, blue: 0.72))
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14)
                        ForEach(samples) { row($0) }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 20)
                }
            }
            .frame(maxWidth: 520)
        }
    }
}
