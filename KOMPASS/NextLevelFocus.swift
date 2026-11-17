import SwiftUI
import UIKit

struct KFocusRequest: Identifiable {
    let id: UUID
}

// Die Stoppuhr misst die bewusste Arbeitsphase. Anders als die B5-Einwirkzeiten
// ist sie kein Countdown und erzeugt keine Benachrichtigung.
// Der lokale Zwischenstand wird pro Aufgaben-ID gespeichert, ohne Aufgaben- oder
// Routine-Datenstrukturen zu ändern.
struct KFocusClockSnapshot: Codable {
    var elapsedBeforeStart: TimeInterval = 0
    var runningSince: Date? = nil

    func elapsed(at date: Date = Date()) -> TimeInterval {
        max(0, elapsedBeforeStart + (runningSince.map { max(0, date.timeIntervalSince($0)) } ?? 0))
    }
}

enum KFocusClockStore {
    private static let prefix = "kompass.focus.stopwatch.v1."
    private static func key(_ taskID: UUID) -> String { prefix + taskID.uuidString }

    static func load(for taskID: UUID) -> KFocusClockSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: key(taskID)) else { return nil }
        return try? JSONDecoder().decode(KFocusClockSnapshot.self, from: data)
    }
    static func save(_ snapshot: KFocusClockSnapshot, for taskID: UUID) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: key(taskID))
    }
    static func clear(for taskID: UUID) {
        UserDefaults.standard.removeObject(forKey: key(taskID))
    }
}

// K-06: Ein Arbeitsmodus statt einer zweiten Aufgabenliste. Die bestehenden
// Schritt-IDs, Einwirkzeit-Timer, manuellen Freigaben und Routine-Resets
// werden weiterverwendet. Keine KI-Automatik, kein Medikamentenbereich hier.
struct KImmersiveFocusView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var r1Motion = "lebendig"
    @State private var arrived = false
    @State private var showPlanner = false
    @State private var showComplete = false
    @State private var showResetClock = false
    @State private var showAllSteps = false
    @State private var showAllTimers = false
    @State private var selectedStepID: UUID?
    @State private var waitRevision = 0
    @State private var waitStarting = false
    @State private var notificationNotice = ""
    @State private var stopwatch = KFocusClockSnapshot()
    @State private var stopwatchLoaded = false

    let taskID: UUID
    var onClose: (() -> Void)? = nil

    private var world: KWorld { KWorld(state.settings.theme) }
    private var task: TaskItem? { state.tasks.first { $0.id == taskID } }
    private var steps: [CoachStep] { task?.steps ?? [] }
    private var finishedSteps: Int { steps.filter(\.done).count }
    private var taskProgress: Double { steps.isEmpty ? 0 : Double(finishedSteps) / Double(steps.count) }
    private func isWaiting(_ step: CoachStep) -> Bool {
        KStepWaitAvailability.isWaiting(step, among: steps)
    }
    private func stepTimer(_ step: CoachStep) -> KTimerRecord? {
        KTimerStore.record("step." + step.id.uuidString)
    }
    private func isTimerRunning(_ step: CoachStep) -> Bool {
        stepTimer(step).map { $0.endsAt > Date() } ?? false
    }
    private var runningStepTimers: [KTimerRecord] {
        let validIDs = Set(steps.map { "step." + $0.id.uuidString })
        return KTimerStore.records()
            .filter { validIDs.contains($0.id) && $0.endsAt > Date() }
            .sorted { $0.endsAt < $1.endsAt }
    }
    private func step(for timer: KTimerRecord) -> CoachStep? {
        steps.first { "step." + $0.id.uuidString == timer.id }
    }
    // Ein laufender Einwirkzeit-Timer soll nicht den nächsten machbaren Schritt
    // verdrängen. Erledigungen bleiben weiterhin unabhängig vom Timer möglich.
    private var pendingStep: CoachStep? {
        let ready = steps.filter { !$0.done && !isWaiting($0) }
        if let chosen = selectedStepID,
           let selected = ready.first(where: { $0.id == chosen }) { return selected }
        return ready.first(where: { !isTimerRunning($0) }) ?? ready.first
    }

    private func syncLiveFocus() {
        guard let task else { return }
        KFocusLiveActivity.display(taskID: taskID, title: task.title, stopwatch: stopwatch)
    }

    private func closeFocus(clearClock: Bool = false) {
        if clearClock {
            KFocusClockStore.clear(for: taskID)
        } else {
            pauseStopwatch()
        }
        // Erst Uhr pausieren, dann Aktivitaet beenden: sonst kann ein
        // letzter Status-Update die beendete Aktivitaet wieder anzeigen.
        KFocusLiveActivity.finish(taskID: taskID)
        if let onClose { onClose() } else { dismiss() }
    }

    var body: some View {
        ZStack {
            KWorldBackground(world: world)
            LinearGradient(colors: [world.background.opacity(0.02), world.background.opacity(0.32)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    topBar
                    taskHeading
                    stopwatchCard
                    if !steps.isEmpty { progressBar }
                    currentStepCard
                    if !runningStepTimers.isEmpty { timersCard }
                    if !steps.isEmpty { stepsOverview }
                    if !notificationNotice.isEmpty {
                        Text(notificationNotice)
                            .font(.caption).foregroundStyle(world.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button { showComplete = true } label: {
                        Label(task?.repeatEveryDays == nil ? "Aufgabe abschließen" : "Routine abschließen",
                              systemImage: "checkmark.circle")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.bordered)
                    .disabled(task?.isAvailable != true)
                    Text("Mit X pausiert die Arbeitszeit. Bei gesperrtem Bildschirm zählt sie weiter; Einwirkzeiten laufen unabhängig.")
                        .font(.caption2).foregroundStyle(world.muted)
                        .padding(.bottom, 22)
                }
                .frame(maxWidth: 570)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
            }
        }
        .tint(world.accent)
        .onAppear {
            restoreStopwatch()
            if reduceMotion { arrived = true }
            else { withAnimation(KR1Motion.spring(reduceMotion: reduceMotion, mode: r1Motion)) { arrived = true } }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            // Einwirkzeiten und Abhängigkeiten aus realen Zeitpunkten neu bewerten.
            if steps.contains(where: { ($0.waitMinutes ?? 0) > 0 }) { waitRevision &+= 1 }
        }
        .onReceive(NotificationCenter.default.publisher(for: KTimerStore.didChange)) { _ in
            waitRevision &+= 1
        }
        .sheet(isPresented: $showPlanner) {
            NavigationStack {
                TaskCoachView(taskID: taskID)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fertig") { showPlanner = false } } }
            }
        }
        .confirmationDialog("Aufgabe als erledigt markieren?", isPresented: $showComplete) {
            Button("Ja, abgeschlossen") {
                if task?.isAvailable == true {
                    state.completeTask(id: taskID)
                    closeFocus(clearClock: true)
                }
            }
            Button("Noch nicht", role: .cancel) { }
        } message: {
            Text("Bei Routinen beginnt danach der nächste geplante Durchgang. Einwirkzeit-Abhängigkeiten bleiben erhalten.")
        }
        .confirmationDialog("Arbeitszeit auf null setzen?", isPresented: $showResetClock) {
            Button("Stoppuhr zurücksetzen", role: .destructive) {
                stopwatch = KFocusClockSnapshot(elapsedBeforeStart: 0, runningSince: Date())
                stopwatchLoaded = true
                KFocusClockStore.save(stopwatch, for: taskID)
                syncLiveFocus()
            }
            Button("Abbrechen", role: .cancel) { }
        } message: { Text("Deine Aufgaben, Schritte und Einwirkzeiten bleiben unverändert.") }
    }

    private var topBar: some View {
        HStack(spacing: 11) {
            KR1Emblem(size: 39, progress: taskProgress)
            VStack(alignment: .leading, spacing: 2) {
                KR1Brow(text: "KOMPASS / FOKUS")
                Text("Eine Sache zur Zeit")
                    .font(.caption).foregroundStyle(world.muted)
            }
            Spacer()
            Menu {
                Button { showPlanner = true } label: {
                    Label("Schritte planen", systemImage: "list.bullet.rectangle")
                }
                Button { showResetClock = true } label: {
                    Label("Stoppuhr zurücksetzen", systemImage: "arrow.counterclockwise")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.headline).foregroundStyle(world.ink)
                    .frame(width: 40, height: 40)
                    .background(world.surface, in: Circle())
            }
            .accessibilityLabel("Fokusoptionen und Schrittplanung")
            Button { closeFocus() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(world.ink)
                    .frame(width: 40, height: 40)
                    .background(world.surface, in: Circle())
                    .overlay(Circle().strokeBorder(world.accent.opacity(0.24)))
            }
            .buttonStyle(KR1PressStyle())
            .accessibilityLabel("Fokusmodus schließen")
        }
        .padding(.top, 12)
    }

    private var taskHeading: some View {
        HStack(alignment: .center, spacing: 13) {
            Image(systemName: KFocusStepSymbols.symbol(for: task?.title ?? ""))
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(world.accent)
                .frame(width: 45, height: 45)
                .background(world.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            Text(task?.title ?? "Deine Aufgabe")
                .font(.system(size: 27, weight: .bold, design: .rounded))
                .foregroundStyle(world.ink)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(arrived ? 1 : 0)
            Spacer(minLength: 0)
        }
    }

    private var stopwatchCard: some View {
        KGlassCard(world: world, padding: 14) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = Int(stopwatch.elapsed(at: context.date))
                HStack(spacing: 12) {
                    Image(systemName: "stopwatch")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(world.accent)
                        .frame(width: 32)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("DEINE ARBEITSZEIT")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1.4)
                            .foregroundStyle(world.muted)
                        Text(String(format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60))
                            .font(.system(size: 29, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(world.ink)
                            .contentTransition(.numericText())
                            .accessibilityLabel("Arbeitszeit")
                    }
                    Spacer(minLength: 4)
                    Button { toggleStopwatch() } label: {
                        Label(stopwatch.runningSince == nil ? "Weiter" : "Pause",
                              systemImage: stopwatch.runningSince == nil ? "play.fill" : "pause.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var progressBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Fortschritt").font(.caption.weight(.semibold))
                Spacer()
                Text("\(finishedSteps) von \(steps.count) Schritten")
                    .font(.caption.monospacedDigit().weight(.semibold))
            }
            .foregroundStyle(world.muted)
            KR1ShimmerBar(progress: taskProgress, tint: world.accent, height: 6)
        }
        .padding(.vertical, 3)
    }

    private var currentStepCard: some View {
        KGlassCard(world: world, padding: 17) {
            if let step = pendingStep {
                let running = isTimerRunning(step)
                HStack(alignment: .top, spacing: 11) {
                    Image(systemName: KFocusStepSymbols.symbol(for: step.text))
                        .font(.system(size: 25, weight: .medium))
                        .foregroundStyle(world.accent)
                        .frame(width: 46, height: 46)
                        .background(world.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 13))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        KTag(text: "Jetzt dran", symbol: "scope", color: world.accent)
                        Text(step.text)
                            .font(.system(size: 21, weight: .semibold, design: .rounded))
                            .foregroundStyle(world.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                if (step.waitMinutes ?? 0) > 0 {
                    if running {
                        Label("Einwirkzeit läuft – du kannst andere Schritte bearbeiten.", systemImage: "hourglass")
                            .font(.caption).foregroundStyle(world.muted)
                        Button { startStepWait(step) } label: {
                            Label("Einwirkzeit erneut starten", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(waitStarting)
                    } else {
                        Button { startStepWait(step) } label: {
                            Label("Einwirkzeit starten (\(step.waitMinutes ?? 0) Min.)", systemImage: "hourglass")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(waitStarting)
                    }
                }
                Button { markStep(step) } label: {
                    Label("Diesen Schritt geschafft", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(KLuminousButtonStyle(world: world))
            } else if !steps.isEmpty && steps.allSatisfy(\.done) {
                Label("Alle Schritte erledigt", systemImage: "checkmark.seal.fill")
                    .font(.headline).foregroundStyle(world.ink)
                Text("Du kannst die Routine jetzt abschließen oder einzelne Schritte in der Übersicht korrigieren.")
                    .font(.subheadline).foregroundStyle(world.muted)
            } else if !steps.isEmpty {
                Label("Gerade ist kein Schritt freigegeben", systemImage: "hourglass")
                    .font(.headline).foregroundStyle(world.ink)
                Text("Die offenen Schritte warten auf eine Einwirkzeit. Schau bei den laufenden Timern oder öffne die Schrittübersicht für eine bewusste Freigabe.")
                    .font(.subheadline).foregroundStyle(world.muted)
            } else {
                Label("Ein Schritt nach dem anderen", systemImage: "scope")
                    .font(.headline).foregroundStyle(world.ink)
                Text(task?.firstStep ?? "In der Schrittplanung kannst du deine Aufgabe in kleine Teile zerlegen.")
                    .font(.subheadline).foregroundStyle(world.muted)
                Button { showPlanner = true } label: {
                    Label("Schritte planen", systemImage: "list.bullet")
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var timersCard: some View {
        KGlassCard(world: world, padding: 14) {
            let timers = runningStepTimers
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { showAllTimers.toggle() }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "hourglass")
                        .foregroundStyle(world.accent)
                    Text("Laufende Einwirkzeiten")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(world.ink)
                    Text("\(timers.count)")
                        .font(.caption.monospacedDigit()).foregroundStyle(world.muted)
                    Spacer()
                    Image(systemName: showAllTimers ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold)).foregroundStyle(world.muted)
                }
            }
            .buttonStyle(.plain)
            // Bei vielen Timern nur eine Vorschau. Der Rest ist ein Tipp entfernt.
            ForEach(showAllTimers ? timers : Array(timers.prefix(2))) { timer in
                if let source = step(for: timer) {
                    KFocusRunningTimerRow(record: timer, symbol: KFocusStepSymbols.symbol(for: source.text),
                                          world: world) { stopStepWait(source) }
                }
            }
            if !showAllTimers && timers.count > 2 {
                Button("Alle \(timers.count) Einwirkzeiten anzeigen") { showAllTimers = true }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(world.accent)
            }
        }
    }

    private var stepsOverview: some View {
        KGlassCard(world: world, padding: 15) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { showAllSteps.toggle() }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "list.bullet.rectangle")
                        .foregroundStyle(world.accent)
                    Text("Alle Schritte")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(world.ink)
                    Spacer()
                    Text("\(steps.count)")
                        .font(.caption.monospacedDigit()).foregroundStyle(world.muted)
                    Image(systemName: showAllSteps ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold)).foregroundStyle(world.muted)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Alle Schritte aufklappen oder einklappen")
            if showAllSteps {
                let _ = waitRevision
                ForEach(steps) { step in
                    stepRow(step)
                }
                Button { showPlanner = true } label: {
                    Label("Schritte bearbeiten und sortieren", systemImage: "slider.horizontal.3")
                }
                .font(.caption.weight(.semibold))
                .padding(.top, 5)
            }
        }
    }

    @ViewBuilder
    private func stepRow(_ step: CoachStep) -> some View {
        let waiting = !step.done && isWaiting(step)
        let running = isTimerRunning(step)
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: KFocusStepSymbols.symbol(for: step.text))
                    .font(.system(size: 18))
                    .foregroundStyle(step.done ? world.muted : world.accent)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(step.text)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(world.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if step.done {
                        Text("Erledigt").font(.caption2).foregroundStyle(world.muted)
                    } else if waiting {
                        let source = steps.first { $0.id == step.waitsForStepID }
                        Text(source.map { "Wartet auf: " + $0.text } ?? "Wartet auf Einwirkzeit")
                            .font(.caption2).foregroundStyle(world.muted)
                    } else if running {
                        Text("Einwirkzeit läuft").font(.caption2).foregroundStyle(world.muted)
                    } else if (step.waitMinutes ?? 0) > 0 {
                        Text("Einwirkzeit: \(step.waitMinutes ?? 0) Min.")
                            .font(.caption2).foregroundStyle(world.muted)
                    }
                }
                Spacer(minLength: 3)
                if step.done {
                    Button("Zurück") { unmarkStep(step) }
                        .font(.caption).buttonStyle(.bordered)
                } else if waiting {
                    Button("Freigeben") { releaseStep(step) }
                        .font(.caption).buttonStyle(.bordered)
                        .accessibilityLabel("\(step.text): vorzeitig freigeben")
                } else {
                    Button { selectedStepID = step.id; showAllSteps = false } label: {
                        Label("Jetzt", systemImage: "arrow.up.right")
                    }
                    .font(.caption).buttonStyle(.bordered)
                    .accessibilityLabel("\(step.text): als nächsten Schritt wählen")
                }
            }
            if (step.waitMinutes ?? 0) > 0 && !step.done && !waiting {
                Button { startStepWait(step) } label: {
                    Label(running ? "Einwirkzeit neu starten" : "Einwirkzeit starten (\(step.waitMinutes ?? 0) Min.)",
                          systemImage: running ? "arrow.clockwise" : "hourglass")
                }
                .font(.caption).buttonStyle(.bordered)
                .disabled(waitStarting)
            }
            if (step.waitMinutes ?? 0) > 0 && step.done {
                Button { startStepWait(step) } label: {
                    Label(running ? "Einwirkzeit erneut starten" : "Einwirkzeit starten (\(step.waitMinutes ?? 0) Min.)",
                          systemImage: "hourglass")
                }
                .font(.caption).buttonStyle(.bordered)
                .disabled(waitStarting)
            }
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(world.ink.opacity(0.10)).frame(height: 0.5)
        }
    }

    private func restoreStopwatch() {
        guard !stopwatchLoaded else { return }
        if let stored = KFocusClockStore.load(for: taskID) {
            stopwatch = stored
        } else {
            // Beim ersten Öffnen beginnt die Arbeitszeit ohne zusätzlichen
            // Startknopf. Ein bewusster Pausenzustand bleibt erhalten.
            stopwatch = KFocusClockSnapshot(elapsedBeforeStart: 0, runningSince: Date())
            KFocusClockStore.save(stopwatch, for: taskID)
        }
        stopwatchLoaded = true
        syncLiveFocus()
    }
    private func toggleStopwatch() {
        guard stopwatchLoaded else { return }
        if stopwatch.runningSince != nil { pauseStopwatch() }
        else {
            stopwatch.runningSince = Date()
            KFocusClockStore.save(stopwatch, for: taskID)
        }
        syncLiveFocus()
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }
    private func pauseStopwatch() {
        guard stopwatchLoaded, stopwatch.runningSince != nil else { return }
        stopwatch.elapsedBeforeStart = stopwatch.elapsed()
        stopwatch.runningSince = nil
        KFocusClockStore.save(stopwatch, for: taskID)
        syncLiveFocus()
    }

    private func startStepWait(_ step: CoachStep) {
        guard !waitStarting, let minutes = step.waitMinutes, minutes > 0 else { return }
        waitStarting = true
        notificationNotice = ""
        // K-05-Regel A: Ein bereits freigegebener abhängiger Schritt darf
        // durch einen erneuten Timerstart nicht wieder gesperrt werden.
        let alreadyAvailableIDs = Set(steps.filter {
            $0.waitsForStepID == step.id && !isWaiting($0)
        }.map(\.id))
        Task { @MainActor in
            let granted = await KTimerStore.start(id: "step." + step.id.uuidString,
                title: "Einwirkzeit: " + step.text, minutes: minutes)
            if let timer = KTimerStore.record("step." + step.id.uuidString),
               let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
               let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) {
                var updated = state.tasks[ti]
                updated.steps[si].waitStartedAt = timer.endsAt.addingTimeInterval(-TimeInterval(timer.minutes * 60))
                for i in updated.steps.indices where alreadyAvailableIDs.contains(updated.steps[i].id) {
                    updated.steps[i].manuallyReleased = true
                }
                state.tasks[ti] = updated
            }
            waitRevision &+= 1
            waitStarting = false
            if !granted {
                notificationNotice = "Timer läuft, aber die iOS-Mitteilung konnte nicht eingerichtet werden. Prüfe die Mitteilungen für KOMPASS in den Einstellungen."
            }
        }
    }
    private func stopStepWait(_ step: CoachStep) {
        KTimerStore.stop(id: "step." + step.id.uuidString)
        if let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
           let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) {
            state.tasks[ti].steps[si].waitStartedAt = nil
        }
        waitRevision &+= 1
    }
    private func releaseStep(_ step: CoachStep) {
        guard let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
              let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) else { return }
        state.tasks[ti].steps[si].manuallyReleased = true
        waitRevision &+= 1
    }
    private func unmarkStep(_ step: CoachStep) {
        guard let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
              let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) else { return }
        state.tasks[ti].steps[si].done = false
        waitRevision &+= 1
    }
    private func markStep(_ step: CoachStep) {
        guard let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
              let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) else { return }
        if !reduceMotion {
            withAnimation(.spring(response: 0.40, dampingFraction: 0.84)) { state.tasks[ti].steps[si].done = true }
        } else { state.tasks[ti].steps[si].done = true }
        waitRevision &+= 1
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

// Die Icons sind systemeigene Vektorsymbole: Sie werden nicht als starre Bilder
// gespeichert und übernehmen automatisch die Farbe der gewählten KOMPASS-Welt.
// Falls eine iOS-Version ein Symbol nicht bereitstellt, greift ein sicherer Fallback.
enum KFocusStepSymbols {
    static func symbol(for title: String) -> String {
        let text = title.lowercased()
        let candidates: [String]
        if text.contains("badezimmer") || text.contains("bad reinigen") {
            candidates = ["bathtub.fill", "drop.fill"]
        } else if text.contains("toilet") || text.contains(" wc") || text.hasPrefix("wc") || text.contains("klosett") {
            candidates = ["toilet.fill", "drop.fill"]
        } else if text.contains("dusch") || text.contains("brause") {
            candidates = ["shower.fill", "drop.fill"]
        } else if text.contains("waschbecken") || text.contains("spülbecken") {
            candidates = ["sink.fill", "drop.fill"]
        } else if text.contains("spiegel") {
            candidates = ["rectangle.on.rectangle", "square.on.square"]
        } else if text.contains("wasser") || text.contains("armatur") || text.contains("hahn") || text.contains("bref") {
            candidates = ["drop.fill"]
        } else if text.contains("boden") || text.contains("saug") || text.contains("wisch") {
            candidates = ["sparkles"]
        } else if text.contains("waschmaschine") {
            candidates = ["washer.fill", "washer"]
        } else {
            candidates = ["checklist", "checkmark.circle"]
        }
        return candidates.first(where: { UIImage(systemName: $0) != nil }) ?? "checkmark.circle"
    }
}

private struct KFocusRunningTimerRow: View {
    let record: KTimerRecord
    let symbol: String
    let world: KWorld
    let onStop: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = max(0, Int(ceil(record.endsAt.timeIntervalSince(context.date))))
            let total = max(1, record.minutes * 60)
            let progress = max(0, min(1, 1 - Double(seconds) / Double(total)))
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.body)
                    .foregroundStyle(world.accent)
                    .frame(width: 23)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(record.title.replacingOccurrences(of: "Einwirkzeit: ", with: ""))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(world.ink)
                            .lineLimit(2)
                        Spacer(minLength: 3)
                        Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(world.ink)
                    }
                    KR1ShimmerBar(progress: progress, tint: world.accent, height: 5, isActive: seconds > 0)
                }
                Button(action: onStop) {
                    Image(systemName: "stop.fill")
                        .font(.caption)
                        .foregroundStyle(world.muted)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Einwirkzeit für \(record.title) beenden")
            }
        }
    }
}
