import SwiftUI

// 2.0: "Machen" – alles, was jetzt dran ist, mit dem direkten Weg in die 8-Bit-Szene
// oder den klassischen Fokus. Die Szenen selbst (KBath*) bleiben unveraendert.

struct NMachenScreen: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    let open: (NSession) -> Void
    let showMe: () -> Void
    let openTask: (UUID) -> Void

    private var open_: [TaskItem] { NToday.available(state.tasks) }
    private var later: [TaskItem] {
        state.tasks.filter { !$0.done && !$0.routinePaused && ($0.nextDueDate.map { $0 > Date() } ?? false) }
            .sorted { ($0.nextDueDate ?? .distantFuture) < ($1.nextDueDate ?? .distantFuture) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                NHeader(title: "Machen", subtitle: "Such dir eine Runde aus", onMe: showMe)
                if open_.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Alles erledigt, was gerade dran ist.").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                        Text("Neue Aufgaben kommen über den Plus-Knopf rein.").font(.system(size: 14, design: .rounded)).foregroundStyle(p.sub)
                    }
                    .nCard()
                } else {
                    NSectionLabel(text: "Jetzt dran, \(open_.count)")
                    VStack(spacing: 10) {
                        ForEach(Array(open_.enumerated()), id: \.element.id) { index, task in row(task).nEntrance(index) }
                    }
                }
                if !later.isEmpty {
                    NSectionLabel(text: "Kommt später")
                    VStack(spacing: 0) {
                        ForEach(later.prefix(6)) { task in
                            HStack {
                                Text(task.title).font(.system(size: 15, weight: .medium, design: .rounded)).foregroundStyle(p.sub)
                                Spacer()
                                Text(task.nextDueDate.map(NFormat.relativeDay) ?? "").font(.system(size: 13, design: .rounded)).foregroundStyle(p.faint)
                            }
                            .padding(.vertical, 10)
                        }
                    }
                    .nCard(padding: 14)
                }
                Button { open(.samples) } label: {
                    HStack {
                        Image(systemName: "gamecontroller")
                        Text("Beispiele in 8 Bit ansehen")
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.bold))
                    }
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(p.ink)
                    .nCard(padding: 14)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
    }

    private func row(_ task: TaskItem) -> some View {
        let done = task.steps.filter(\.done).count
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Button { openTask(task.id) } label: {
                    HStack(spacing: 6) {
                        Text(task.title).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(p.ink).lineLimit(2)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(p.faint)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                if task.repeatEveryDays != nil {
                    Text("Routine").font(.system(size: 11, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(p.chip, in: Capsule()).foregroundStyle(p.chipInk)
                }
            }
            Text(task.steps.isEmpty ? "Ein Schritt" : "\(done) von \(task.steps.count) Schritten, als Nächstes: \(NToday.nextStepText(task))")
                .font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub).lineLimit(2)
            if !task.steps.isEmpty { NShimmerBar(progress: Double(done) / Double(task.steps.count)) }
            HStack(spacing: 10) {
                Button("In 8 Bit") { NStats.markStarted(task.id); open(.scene(task.id)) }
                    .buttonStyle(NPrimaryButtonStyle(height: 44))
                Button("Fokus") { NStats.markStarted(task.id); open(.focus(task.id)) }
                    .buttonStyle(NQuietButtonStyle(height: 44))
                Button("2 Min.") { NStats.markStarted(task.id); open(.twoMinutes(task.id)) }
                    .buttonStyle(NQuietButtonStyle(height: 44))
            }
        }
        .nCard()
    }
}

// MARK: - Sitzungen (8 Bit, Fokus, 2 Minuten) mit Hyperfokus-Pause

struct NSessionView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let session: NSession
    @State private var started = Date()
    @State private var pauseShown = false
    @State private var pauseDismissed = false

    var body: some View {
        content
            .overlay(alignment: .top) {
                if pauseShown && !pauseDismissed { NHyperfocusBanner { pauseDismissed = true } }
            }
            .task {
                guard NPrefs.bool(NPrefs.hyperfocus, default: true) else { return }
                try? await Task.sleep(for: .seconds(90 * 60))
                if !Task.isCancelled { withAnimation { pauseShown = true }; NSound.shared.play(.light) }
            }
    }

    @ViewBuilder private var content: some View {
        switch session {
        case .scene(let id): KSceneHost(state: state, startTaskID: id)
        case .samples: KSceneHost(state: state)
        case .focus(let id): KImmersiveFocusView(taskID: id) { dismiss() }
        case .twoMinutes(let id): NTwoMinutesView(taskID: id) { next in
            dismiss()
            if let next { NotificationCenter.default.post(name: .nOpenSession, object: next.id) }
        }
        }
    }
}

extension Notification.Name {
    static let nOpenSession = Notification.Name("kompass.n.openSession")
}

struct NHyperfocusBanner: View {
    let close: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "cup.and.saucer.fill").font(.title3).foregroundStyle(nColor(0xFFB067))
            VStack(alignment: .leading, spacing: 2) {
                Text("Seit 90 Minuten dran.").font(.system(size: 15, weight: .bold, design: .rounded))
                Text("Kurz trinken, strecken, aufs Klo?").font(.system(size: 13, design: .rounded)).opacity(0.85)
            }
            Spacer(minLength: 0)
            Button("Okay", action: close).font(.system(size: 14, weight: .bold, design: .rounded))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.white.opacity(0.18), in: Capsule())
        }
        .foregroundStyle(.white)
        .padding(14)
        .background(nColor(0x16235A).opacity(0.96), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 14).padding(.top, 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - Nur 2 Minuten

/// Startet bewusst klein: zwei Minuten am naechsten Schritt. Danach darf man aufhoeren.
struct NTwoMinutesView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let taskID: UUID
    let finish: (NSession?) -> Void
    @State private var end = Date().addingTimeInterval(120)
    @State private var over = false

    private var task: TaskItem? { state.tasks.first { $0.id == taskID } }

    var body: some View {
        ZStack {
            nColor(0x070D24).ignoresSafeArea()
            VStack(spacing: 22) {
                HStack {
                    Button { finish(nil) } label: {
                        Image(systemName: "xmark").font(.headline).foregroundStyle(.white)
                            .frame(width: 44, height: 44).background(Color.white.opacity(0.1), in: Circle())
                    }
                    .accessibilityLabel("Schließen")
                    Spacer()
                }
                Spacer()
                Text(over ? "Zwei Minuten geschafft." : "Nur zwei Minuten.")
                    .font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text(task.map { NToday.nextStepText($0) } ?? "")
                    .font(.system(size: 20, weight: .semibold, design: .rounded)).foregroundStyle(nColor(0xD6E0FF))
                    .multilineTextAlignment(.center).padding(.horizontal, 24)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = max(0, end.timeIntervalSince(context.date))
                    VStack(spacing: 14) {
                        Text(String(format: "%d:%02d", Int(left) / 60, Int(left) % 60))
                            .font(.system(size: 64, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(.white)
                        KCarSprite().frame(width: 66)
                            .offset(x: CGFloat(1 - left / 120) * 200 - 100)
                            .animation(reduceMotion ? nil : .linear(duration: 1), value: Int(left))
                        Capsule().fill(Color.white.opacity(0.12)).frame(height: 6)
                            .overlay(alignment: .leading) {
                                GeometryReader { g in Capsule().fill(nColor(0xFF8A2B)).frame(width: g.size.width * CGFloat(1 - left / 120)) }
                            }
                            .frame(width: 260)
                    }
                    .onChange(of: left <= 0) { _, isOver in
                        if isOver && !over { over = true; NSound.shared.play(.done); NHaptic.success() }
                    }
                }
                Spacer()
                if over {
                    Text("Du darfst jetzt aufhören. Oder einfach weitermachen.")
                        .font(.system(size: 15, design: .rounded)).foregroundStyle(nColor(0xA9B6E6))
                    VStack(spacing: 10) {
                        Button("Weitermachen") { finish(.scene(taskID)) }.buttonStyle(NPrimaryButtonStyle())
                        Button("Für jetzt genug") { finish(nil) }.buttonStyle(NQuietButtonStyle())
                    }
                    .padding(.horizontal, 24)
                } else {
                    Button("Läuft schon, weiter in 8 Bit") { finish(.scene(taskID)) }
                        .buttonStyle(NQuietButtonStyle()).padding(.horizontal, 24)
                }
            }
            .padding(.vertical, 20)
        }
        .environment(\.nPalette, .night)
        .onAppear { end = Date().addingTimeInterval(120); NSound.shared.play(.go) }
    }
}
