import SwiftUI
import UIKit

struct KFocusRequest: Identifiable {
    let id: UUID
}

// Ein unabhängiger, freiwilliger Fokusraum. Kein Neustart oder Auto-Erledigen von Aufgaben.
// Die verbleibende Zeit wird aus einem realen Endzeitpunkt berechnet, damit eine
// vorübergehende Hintergrundphase den Timer nicht unbemerkt beschleunigt/verlangsamt.
struct KImmersiveFocusView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var duration = 5
    @State private var remaining: TimeInterval = 300
    @State private var deadline: Date?
    @State private var showPlanner = false
    @State private var showComplete = false
    @State private var sessionFinished = false
    @State private var waitRevision = 0
    @State private var waitStarting = false
    @State private var notificationNotice = ""
    let taskID: UUID

    private var world: KWorld { KWorld(state.settings.theme) }
    private var task: TaskItem? { state.tasks.first { $0.id == taskID } }
    private var steps: [CoachStep] { task?.steps ?? [] }
    private func isWaiting(_ step: CoachStep) -> Bool {
        guard let sourceID = step.waitsForStepID, !step.manuallyReleased,
              let source = steps.first(where: { $0.id == sourceID }) else { return false }
        // Der Startzeitpunkt bleibt nach dem Ablauf erhalten, auch wenn der
        // Timer-Datensatz später entfernt wird. Ohne Start bleibt der Schritt gesperrt.
        if let startedAt = source.waitStartedAt, let minutes = source.waitMinutes, minutes > 0 {
            return startedAt.addingTimeInterval(TimeInterval(minutes * 60)) > Date()
        }
        guard let record = KTimerStore.record("step." + source.id.uuidString) else { return true }
        return record.endsAt > Date()
    }
    private var pendingStep: CoachStep? {
        steps.first { step in
            !step.done && !isWaiting(step) && !(KTimerStore.record("step." + step.id.uuidString).map { $0.endsAt > Date() } ?? false)
        }
    }

    private var finishedSteps: Int { steps.filter(\.done).count }
    private var taskProgress: Double { steps.isEmpty ? 0 : Double(finishedSteps) / Double(steps.count) }
    private var active: Bool { deadline != nil }

    var body: some View {
        ZStack {
            KWorldBackground(world: world)
            // Die Fokuswelt erhält eine eigene Lichtbühne und blendet die Navigation aus.
            LinearGradient(colors: [world.background.opacity(0.03), world.background.opacity(0.50)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    topBar
                    Spacer(minLength: 10)
                    Text("DEIN MOMENT")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(3.5).foregroundStyle(world.accent)
                    Text(task?.title ?? "Ein Schritt nach dem anderen")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(world.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12)
                    timerRing
                    if let next = pendingStep {
                        KGlassCard(world: world, padding: 21) {
                            KTag(text: "Nächster kleiner Schritt", symbol: "scope", color: world.accent)
                            Text(next.text)
                                .font(.system(size: 21, weight: .semibold, design: .rounded))
                                .foregroundStyle(world.ink)
                            if let wait = next.waitMinutes, wait > 0 {
                                let running = KTimerStore.record("step." + next.id.uuidString)
                                if let running, running.endsAt > Date() {
                                    Text("Einwirkzeit läuft bis \(running.endsAt.formatted(date: .omitted, time: .shortened)). Du kannst andere Schritte erledigen.")
                                        .font(.caption).foregroundStyle(world.muted)
                                } else if let startedAt = next.waitStartedAt,
                                          startedAt.addingTimeInterval(TimeInterval(wait * 60)) <= Date() {
                                    Label("Einwirkzeit abgeschlossen", systemImage: "checkmark.circle")
                                        .foregroundStyle(world.muted)
                                } else {
                                    Button {
                                        guard !waitStarting else { return }
                                        waitStarting = true
                                        Task {
                                            let granted = await KTimerStore.start(id: "step." + next.id.uuidString,
                                                title: "Einwirkzeit: " + next.text, minutes: wait)
                                            if let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
                                               let si = state.tasks[ti].steps.firstIndex(where: { $0.id == next.id }),
                                               KTimerStore.record("step." + next.id.uuidString) != nil {
                                                state.tasks[ti].steps[si].waitStartedAt = Date()
                                            }
                                            waitRevision += 1
                                            waitStarting = false
                                            if !granted { notificationNotice = "Timer gespeichert – für eine Erinnerung bitte iOS-Benachrichtigungen erlauben." }
                                        }
                                    } label: { Label(waitStarting ? "Einwirkzeit wird gestartet …" : "Einwirkzeit starten (\(wait) Min.)", systemImage: "hourglass") }
                                        .buttonStyle(.bordered)
                                        .disabled(waitStarting)
                                }
                            }
                            Button { markStep(next) } label: {
                                Label("Diesen Schritt geschafft", systemImage: "checkmark")
                            }
                            .buttonStyle(KLuminousButtonStyle(world: world))
                            if !steps.isEmpty {
                                Text("\(finishedSteps) von \(steps.count) Teilschritten erledigt")
                                    .font(.caption).foregroundStyle(world.muted)
                            }
                        }
                    } else if !steps.isEmpty {
                        KGlassCard(world: world) {
                            Label("Alle Teilschritte erledigt", systemImage: "checkmark.seal.fill")
                                .font(.headline).foregroundStyle(world.ink)
                            Text("Du entscheidest, ob die ganze Aufgabe abgeschlossen ist.")
                                .font(.subheadline).foregroundStyle(world.muted)
                        }
                    } else {
                        KGlassCard(world: world) {
                            Text("Womit möchtest du anfangen?")
                                .font(.headline).foregroundStyle(world.ink)
                            Text(task?.firstStep ?? "Du kannst unten in der Schrittplanung einen ganz kleinen Anfang festlegen.")
                                .font(.subheadline).foregroundStyle(world.muted)
                        }
                    }
                    if steps.contains(where: { !$0.done && isWaiting($0) }) {
                        KGlassCard(world: world) {
                            Text("Wartende Schritte").font(.headline).foregroundStyle(world.ink)
                            ForEach(steps.filter { !$0.done && isWaiting($0) }) { step in
                                Text(step.text).foregroundStyle(world.ink)
                                Button("Bewusst vorzeitig freigeben") { releaseStep(step) }
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                    if !notificationNotice.isEmpty {
                        Text(notificationNotice).font(.caption).foregroundStyle(world.muted)
                    }
                    let _ = waitRevision
                    let runningWaits = steps.compactMap { step -> KTimerRecord? in
                        guard let record = KTimerStore.record("step." + step.id.uuidString), record.endsAt > Date() else { return nil }
                        return record
                    }
                    if !runningWaits.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Aktive Einwirkzeiten").font(.headline).foregroundStyle(world.ink)
                            ForEach(runningWaits) { record in
                                KLiveTimerCard(record: record, compact: true) {
                                    KTimerStore.stop(id: record.id)
                                    waitRevision += 1
                                }
                            }
                        }
                    }
                    sessionControls
                    HStack(spacing: 12) {
                        Button { showPlanner = true } label: {
                            Label("Schritte planen", systemImage: "list.bullet.rectangle")
                        }
                        Spacer()
                        Button { showComplete = true } label: {
                            Label("Aufgabe beenden", systemImage: "checkmark.circle")
                        }
                    }
                    .font(.subheadline.weight(.medium)).foregroundStyle(world.accent)
                    .padding(.horizontal, 9)
                    .padding(.top, 2)
                    Text("Du darfst jederzeit aufhören. Der Timer bewertet dich nicht.")
                        .font(.caption).foregroundStyle(world.muted)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 25)
                }
                .frame(maxWidth: 570)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 22)
            }
        }
        .preferredColorScheme(world.theme.colorScheme)
        .tint(world.accent)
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
                    dismiss()
                }
            }
            Button("Noch nicht", role: .cancel) { }
        } message: {
            Text("Du kannst den Fokusmodus auch ohne Abschluss verlassen. Bei Routinen beginnt danach der nächste geplante Durchgang.")
        }
    }

    private var topBar: some View {
        HStack {
            Image(systemName: "safari.fill")
                .font(.system(size: 19)).foregroundStyle(world.accent)
            Text("KOMPASS / FOKUS")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .tracking(2.0).foregroundStyle(world.ink)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(world.ink)
                    .frame(width: 42, height: 42)
                    .background(world.surface, in: Circle())
            }
            .accessibilityLabel("Fokusmodus schließen")
        }
        .padding(.top, 18)
    }

    private var timerRing: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = max(0, deadline.map { $0.timeIntervalSince(context.date) } ?? remaining)
            let wholeSeconds = Int(ceil(seconds))
            let fraction = duration > 0 ? 1 - min(1, seconds / Double(duration * 60)) : 0
            ZStack {
                Circle().stroke(world.accent.opacity(0.12), lineWidth: 10)
                Circle().trim(from: 0, to: max(0, min(1, fraction)))
                    .stroke(AngularGradient(colors: [world.accent, world.secondary, world.accent], center: .center), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: world.accent.opacity(0.30), radius: 12)
                Circle().stroke(world.accent.opacity(0.15), lineWidth: 1).padding(24)
                VStack(spacing: 7) {
                    Image(systemName: active ? "sparkle" : "pause.circle")
                        .foregroundStyle(world.accent).font(.system(size: 19))
                    Text(String(format: "%02d:%02d", wholeSeconds / 60, wholeSeconds % 60))
                        .font(.system(size: 51, weight: .light, design: .rounded))
                        .monospacedDigit().foregroundStyle(world.ink)
                        .minimumScaleFactor(0.78)
                    Text(seconds == 0 ? "ZEIT IST UM" : active ? "IN DEINEM TEMPO" : "BEREIT, WENN DU ES BIST")
                        .font(.system(size: 9, weight: .bold)).tracking(1.7)
                        .foregroundStyle(world.muted)
                }
            }
            .frame(width: 253, height: 253)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Fokuszeit")
            .accessibilityValue("\(wholeSeconds / 60) Minuten und \(wholeSeconds % 60) Sekunden verbleiben")
        }
    }

    private var sessionControls: some View {
        VStack(spacing: 13) {
            if !active {
                HStack(spacing: 8) {
                    ForEach([3, 5, 10, 20], id: \.self) { mins in
                        Button {
                            duration = mins
                            remaining = TimeInterval(mins * 60)
                            sessionFinished = false
                        } label: {
                            Text("\(mins) min")
                                .font(.caption.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .foregroundStyle(duration == mins ? (world.dark ? Color.black : Color.white) : world.ink)
                                .background(duration == mins ? world.accent : world.surface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button {
                if active {
                    remaining = max(0, deadline?.timeIntervalSinceNow ?? remaining)
                    deadline = nil
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                } else {
                    if remaining <= 0 { remaining = Double(duration * 60) }
                    deadline = Date().addingTimeInterval(remaining)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            } label: {
                Label(active ? "Pause machen" : remaining <= 0 ? "Noch eine Runde" : "Fokus starten / fortsetzen", systemImage: active ? "pause.fill" : "play.fill")
            }
            .buttonStyle(KLuminousButtonStyle(world: world))
            if active {
                Text("Die Zeit läuft weiter, wenn du kurz die App wechselst.")
                    .font(.caption2).foregroundStyle(world.muted)
            }
        }
    }

    private func releaseStep(_ step: CoachStep) {
        guard let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
              let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) else { return }
        state.tasks[ti].steps[si].manuallyReleased = true
        waitRevision += 1
    }

    private func markStep(_ step: CoachStep) {
        guard let ti = state.tasks.firstIndex(where: { $0.id == taskID }),
              let si = state.tasks[ti].steps.firstIndex(where: { $0.id == step.id }) else { return }
        if !reduceMotion {
            withAnimation(.spring(response: 0.40, dampingFraction: 0.84)) { state.tasks[ti].steps[si].done = true }
        } else { state.tasks[ti].steps[si].done = true }
        KTimerStore.stop(id: "step." + step.id.uuidString)
        waitRevision += 1
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
