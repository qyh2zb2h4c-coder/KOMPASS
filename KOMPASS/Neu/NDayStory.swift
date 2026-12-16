import SwiftUI

// 3.0 Anchor: Tagesrueckblick als Story. Vier Seiten, tippen rechts = weiter, links = zurueck.
// 1 geschafft (zaehlt hoch), 2 laengster Fokus (Ring), 3 der Tag als Thread mit Knoten, 4 Blick auf morgen.

struct NDayStory: View {
    @EnvironmentObject private var state: AppState
    let close: () -> Void
    @State private var page = 0
    @State private var progress: CGFloat = 0
    @State private var counted = 0
    @State private var ring: CGFloat = 0
    @State private var paused = false
    private let pages = 4
    private let seconds = 6.0

    private var entries: [NLogEntry] {
        NWeekLog.all().filter { Calendar.current.isDateInToday(Date(timeIntervalSince1970: $0.date)) }
            .sorted { $0.date < $1.date }
    }
    private var doneCount: Int { max(NToday.lapsDone(state.tasks), entries.count) }
    private var tomorrow: [TaskItem] {
        let cal = Calendar.current
        guard let start = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())),
              let end = cal.date(byAdding: .day, value: 1, to: start) else { return [] }
        _ = start
        // Offenes von heute wandert mit, dazu alles, was morgen faellig wird.
        return state.tasks.filter { task in
            guard !task.done, !task.routinePaused else { return false }
            guard let due = task.nextDueDate else { return true }
            return due < end
        }
    }

    var body: some View {
        ZStack {
            NAnchorColor.ink.ignoresSafeArea()
            RadialGradient(colors: [NAnchorColor.orangeB.opacity(0.35), .clear], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 10, endRadius: 420)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                bars.padding(.top, 8)
                HStack {
                    NAnchorLogo(size: 30, ink: .white)
                    Text("Dein Tag").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Button { close() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).frame(width: 40, height: 40)
                            .background(Color.white.opacity(0.12), in: Circle())
                    }
                    .accessibilityLabel("Schließen")
                }
                .padding(.top, 12)
                Spacer()
                Group {
                    switch page {
                    case 0: slideCount
                    case 1: slideFocus
                    case 2: slideTimeline
                    default: slideTomorrow
                    }
                }
                .id(page)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 40)), removal: .opacity.combined(with: .offset(x: -40))))
                Spacer()
            }
            .padding(.horizontal, 22)
            .foregroundStyle(.white)
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).onTapGesture { go(-1) }
                Color.clear.contentShape(Rectangle()).onTapGesture { go(1) }.frame(maxWidth: .infinity)
            }
            .padding(.top, 110).padding(.bottom, page == pages - 1 ? 140 : 0)
            .onLongPressGesture(minimumDuration: 0.25, pressing: { paused = $0 }, perform: {})
        }
        .preferredColorScheme(.dark)
        .task(id: page) { await run() }
    }

    private var bars: some View {
        HStack(spacing: 5) {
            ForEach(0..<pages, id: \.self) { i in
                GeometryReader { g in
                    Capsule().fill(Color.white.opacity(0.22))
                        .overlay(alignment: .leading) {
                            Capsule().fill(Color.white)
                                .frame(width: g.size.width * (i < page ? 1 : (i == page ? progress : 0)))
                        }
                }
                .frame(height: 3)
            }
        }
    }

    // MARK: Seiten

    private var slideCount: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Heute geschafft").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            Text("\(counted)")
                .font(.system(size: 140, weight: .bold)).tracking(-6)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(counted)))
                .foregroundStyle(NAnchorColor.orange)
            Text(doneCount == 0 ? "Morgen ist ein neuer Tag." : (doneCount == 1 ? "Aufgabe. Eins nach dem anderen." : "Aufgaben. Eins nach dem anderen."))
                .font(.system(size: 22, weight: .semibold))
        }
        .task {
            counted = 0
            for i in 0...doneCount {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { counted = i }
                try? await Task.sleep(for: .milliseconds(doneCount > 10 ? 60 : 160))
            }
        }
    }

    private var slideFocus: some View {
        let best = entries.max { ($0.minutes ?? 0) < ($1.minutes ?? 0) }
        let minutes = best?.minutes ?? 0
        return VStack(alignment: .leading, spacing: 18) {
            Text("Längster Fokus").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            ZStack {
                Circle().stroke(Color.white.opacity(0.12), lineWidth: 18)
                Circle().trim(from: 0, to: ring)
                    .stroke(NAnchorColor.orange, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text("\(minutes)").font(.system(size: 64, weight: .bold)).monospacedDigit()
                    Text("Minuten").font(.system(size: 16)).foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(width: 230, height: 230)
            .frame(maxWidth: .infinity)
            Text(best?.title ?? "Noch kein Fokus heute.").font(.system(size: 22, weight: .semibold))
        }
        .onAppear {
            ring = 0
            withAnimation(.easeOut(duration: 1.6).delay(0.2)) { ring = min(1, CGFloat(minutes) / 45) }
        }
    }

    // 4.0 Thread: der Tag als Faden, jede erledigte Sache ein Knoten, der laengste Fokus leuchtet.
    private var slideTimeline: some View {
        let list = entries
        let longest = list.indices.max { (list[$0].minutes ?? 0) < (list[$1].minutes ?? 0) }
        return VStack(alignment: .leading, spacing: 14) {
            Text("Dein Thread heute").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            if list.isEmpty {
                Text("Heute ist noch nichts eingetragen.").font(.system(size: 22, weight: .semibold))
            } else {
                NThreadArt(times: list.map { Date(timeIntervalSince1970: $0.date) },
                           highlight: (longest.flatMap { list[$0].minutes } ?? 0) > 0 ? longest : nil)
                    .frame(height: 170)
                    .padding(.horizontal, -24)
                Text("\(list.count) Knoten im Faden.")
                    .font(.system(size: 28, weight: .bold)).tracking(-0.5)
                ForEach(Array(list.suffix(4).enumerated()), id: \.offset) { pair in
                    HStack(spacing: 14) {
                        Text(NFormat.time(Date(timeIntervalSince1970: pair.element.date)))
                            .font(.system(size: 15, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
                            .frame(width: 52, alignment: .leading)
                        Text(pair.element.title).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                        if let m = pair.element.minutes { Text("\(m) Min.").font(.system(size: 14)).foregroundStyle(.white.opacity(0.6)) }
                    }
                }
            }
        }
    }

    private var slideTomorrow: some View {
        let list = tomorrow
        return VStack(alignment: .leading, spacing: 14) {
            Text("Morgen").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            Text(list.isEmpty ? "Morgen ist noch frei." : "\(list.count) \(list.count == 1 ? "Sache wartet" : "Sachen warten"). Ganz ruhig, eine nach der anderen.")
                .font(.system(size: 26, weight: .bold)).tracking(-0.5)
            if let first = list.first {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Morgen fängst du an mit").font(.system(size: 12, weight: .bold)).tracking(0.8).textCase(.uppercase)
                        .foregroundStyle(NAnchorColor.orangeA)
                    Text("\(first.title) · ca. \(NDayCheck.text(NDayCheck.minutes(first)))").font(.system(size: 18, weight: .semibold)).lineLimit(2)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            ForEach(list.dropFirst().prefix(2)) { task in
                HStack(spacing: 12) {
                    Image(systemName: NRoomIcon.symbol(task.title)).frame(width: 34, height: 34).background(Color.white.opacity(0.1), in: Circle())
                    Text(task.title).font(.system(size: 17, weight: .medium)).lineLimit(1)
                }
            }
            NPillButton(title: "Tag abschließen", symbol: "moon.fill", darkPill: false) {
                UserDefaults.standard.set(AppState.dayString(Date()), forKey: "kompass.n.dayClosed.v1")
                NSound.shared.play(.calm)
                NHaptic.success()
                close()
            }
            .padding(.top, 18)
        }
    }

    // MARK: Ablauf

    private func run() async {
        progress = 0
        let step = 0.05
        var t = 0.0
        while t < seconds {
            try? await Task.sleep(for: .seconds(step))
            if Task.isCancelled { return }
            if paused { continue }
            t += step
            progress = CGFloat(t / seconds)
        }
        if page < pages - 1 { go(1) }
    }

    private func go(_ delta: Int) {
        let next = page + delta
        guard next >= 0, next < pages else { if delta > 0 && page == pages - 1 { close() }; return }
        NHaptic.tap()
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { page = next }
    }
}
