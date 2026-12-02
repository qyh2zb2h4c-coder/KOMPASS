import SwiftUI

// 2.0: "Jetzt" zeigt eine Sache: den naechsten Schritt. Darum herum nur, was gerade
// laeuft oder gleich kommt. Die Rennstrecke zaehlt die heutigen Runden (Aufgaben).

enum NSession: Identifiable, Equatable {
    case scene(UUID), focus(UUID), twoMinutes(UUID), samples
    var id: String {
        switch self {
        case .scene(let id): return "scene." + id.uuidString
        case .focus(let id): return "focus." + id.uuidString
        case .twoMinutes(let id): return "two." + id.uuidString
        case .samples: return "samples"
        }
    }
}

struct NNowScreen: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var calendar = CalendarStore.shared
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    @AppStorage("kompass.today.energy.v1") private var energy = ""
    @AppStorage("kompass.today.energyDay.v1") private var energyDay = ""
    let open: (NSession) -> Void
    let showSearch: () -> Void
    let showMe: () -> Void
    let capture: () -> Void
    var shotDate: Date? = nil
    @State private var showTimers = false
    @State private var confirmMed = false
    @State private var estimateTask: TaskItem?
    @State private var appointment: KAppointment?
    @State private var timerRevision = 0

    private var activeEnergy: String { energyDay == AppState.dayString(Date()) ? energy : "" }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                NHeader(title: NFormat.greeting(shotDate ?? Date()), subtitle: NFormat.dayLine(), onSearch: showSearch, onMe: showMe)
                energyRow
                trackBlock
                transitionCard
                hero
                timers
                HStack(alignment: .top, spacing: 12) {
                    medicationCard
                    appointmentCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showTimers) { KHouseholdTimerView() }
        .sheet(item: $estimateTask) { task in NEstimateSheet(task: task) }
        .sheet(item: $appointment) { item in NavigationStack { AppointmentDetailView(id: item.id) } }
        .onReceive(NotificationCenter.default.publisher(for: KTimerStore.didChange)) { _ in timerRevision += 1 }
        .confirmationDialog("Einnahme bestätigen?", isPresented: $confirmMed, titleVisibility: .visible) {
            Button("Ja, \(state.settings.dailyDoseLabel) eingenommen") {
                if state.markTaken() { NMedication.recordTaken(); NHaptic.success(); NSound.shared.play(.tick) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Nur bestätigen, wenn du es wirklich eingenommen hast.")
        }
    }

    // MARK: Energie

    private var energyRow: some View {
        HStack(spacing: 8) {
            Text("Energie").font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(p.sub)
            ForEach([("low", "Sanft"), ("normal", "Normal"), ("high", "Schwung")], id: \.0) { value, label in
                Button {
                    energy = activeEnergy == value ? "" : value
                    energyDay = AppState.dayString(Date())
                    NHaptic.tap()
                } label: { NChip(text: label, selected: activeEnergy == value) }
                .buttonStyle(.plain)
                .accessibilityAddTraits(activeEnergy == value ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Strecke

    private var laps: (done: Int, total: Int) {
        let done = NToday.lapsDone(state.tasks)
        return (done, done + NToday.available(state.tasks).count)
    }

    private var trackBlock: some View {
        VStack(spacing: 8) {
            NTrackScene(done: laps.done, total: laps.total, fixedDate: shotDate)
            HStack {
                Text(laps.total == 0 ? "Heute liegt nichts an. Freie Fahrt." :
                        (laps.done >= laps.total ? "Alle Runden geschafft. Ehrenrunde!" : "Jede Aufgabe ist eine Runde"))
                    .foregroundStyle(p.warm).fontWeight(.bold)
                Spacer()
                Text(laps.done == 0 ? "Kein Gegner, nur du." : "\(laps.done) heute geschafft")
                    .foregroundStyle(p.sub)
            }
            .font(.system(size: 13, design: .rounded))
            .padding(.horizontal, 4)
        }
    }

    // MARK: Uebergang vor Terminen

    private var soon: KAppointment? {
        let now = Date()
        return calendar.entries.filter { !$0.isAnnualBirthday && $0.displayedStart > now && $0.displayedStart < now.addingTimeInterval(90 * 60) }
            .min { $0.displayedStart < $1.displayedStart }
    }

    @ViewBuilder private var transitionCard: some View {
        if let item = soon {
            HStack(spacing: 12) {
                Image(systemName: "figure.walk.motion").font(.title3).foregroundStyle(p.warm)
                VStack(alignment: .leading, spacing: 2) {
                    Text("In \(NFormat.minutes(item.displayedStart.timeIntervalSinceNow)): \(item.title)")
                        .font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                    Text("Langsam abschließen. Was brauchst du mit?")
                        .font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub)
                }
                Spacer(minLength: 0)
                Button("Notieren", action: capture)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(p.chip, in: Capsule())
                    .foregroundStyle(p.ink)
            }
            .nCard()
        }
    }

    // MARK: Naechster Schritt

    @ViewBuilder private var hero: some View {
        if let task = NToday.next(state.tasks, energy: activeEnergy) {
            NHeroCard(task: task, lap: laps.done + 1,
                      start: { NStats.markStarted(task.id); open(.scene(task.id)) },
                      twoMinutes: { NStats.markStarted(task.id); open(.twoMinutes(task.id)) },
                      focus: { NStats.markStarted(task.id); open(.focus(task.id)) },
                      estimate: { estimateTask = task })
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Gerade ist nichts offen.").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                Text("Wenn dir etwas einfällt: einfach festhalten.").font(.system(size: 15, design: .rounded)).foregroundStyle(p.sub)
                Button("Festhalten", action: capture).buttonStyle(NPrimaryButtonStyle(height: 50))
            }
            .nCard(radius: 26, padding: 20)
        }
    }

    // MARK: Laufende Timer

    @ViewBuilder private var timers: some View {
        let _ = timerRevision
        let running = KTimerStore.records().filter { $0.endsAt > Date() }.sorted { $0.endsAt < $1.endsAt }
        if !running.isEmpty {
            VStack(spacing: 8) {
                NSectionLabel(text: "Läuft gerade")
                Button { showTimers = true } label: {
                    TimelineView(.periodic(from: .now, by: 20)) { context in
                        VStack(spacing: 12) {
                            ForEach(running.prefix(3)) { record in
                                let total = Double(max(1, record.minutes) * 60)
                                let left = record.endsAt.timeIntervalSince(context.date)
                                VStack(spacing: 8) {
                                    HStack {
                                        Text(record.id.hasPrefix("step.") ? record.title.replacingOccurrences(of: "Einwirkzeit: ", with: "Einwirken: ") : record.title)
                                            .font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(p.ink).lineLimit(1)
                                        Spacer()
                                        Text(left > 0 ? "noch " + NFormat.minutes(left) : "fertig")
                                            .font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.warm)
                                    }
                                    NShimmerBar(progress: 1 - max(0, left) / total)
                                }
                            }
                        }
                    }
                    .nCard()
                }
                .buttonStyle(.plain)
                .accessibilityHint("Öffnet die Haushaltstimer")
            }
        }
    }

    // MARK: Medikation und Termin

    private var medicationCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Medikation").font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(p.sub)
            if state.takenToday {
                Text("Eingenommen").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                if let progress = NMedication.progress() {
                    NMedCurve(progress: progress).frame(height: 26).padding(.top, 4)
                    Text(progress >= 1 ? "Wirkdauer vorbei" : "Wirkt seit \(NFormat.minutes(Date().timeIntervalSince(NMedication.takenAt() ?? Date())))")
                        .font(.system(size: 11, design: .rounded)).foregroundStyle(p.sub)
                }
            } else {
                Text(state.settings.dailyDoseLabel).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                Button("Einnahme bestätigen") { confirmMed = true }
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(p.chip, in: Capsule()).foregroundStyle(p.ink)
                    .padding(.top, 4)
                    .disabled(state.settings.stock <= 0)
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .nCard()
    }

    private var nextAppointment: KAppointment? {
        let start = Calendar.current.startOfDay(for: Date())
        return calendar.entries.filter { $0.isAnnualBirthday ? $0.displayedStart >= start : $0.displayedStart >= Date() }
            .min { $0.displayedStart < $1.displayedStart }
    }

    private var appointmentCard: some View {
        Button {
            if let item = nextAppointment { appointment = item }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Nächster Termin").font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(p.sub)
                if let item = nextAppointment {
                    Text(item.title).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink).lineLimit(2)
                    Text(NFormat.relativeDay(item.displayedStart) + (item.isAnnualBirthday ? "" : ", " + NFormat.time(item.displayedStart)))
                        .font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub)
                } else {
                    Text("Keiner geplant").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                }
            }
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .nCard()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Grosse Karte mit dem naechsten Schritt

struct NHeroCard: View {
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    let task: TaskItem
    let lap: Int
    let start: () -> Void
    let twoMinutes: () -> Void
    let focus: () -> Void
    let estimate: () -> Void

    private var stepsDone: Int { task.steps.filter(\.done).count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Runde \(lap): dein nächster Schritt")
                    .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(p.heroSub)
                Spacer()
                Menu {
                    Button { focus() } label: { Label("Im Fokus öffnen", systemImage: "scope") }
                    Button { start() } label: { Label("Als 8-Bit-Szene", systemImage: "gamecontroller") }
                    Button { estimate() } label: { Label("Dauer schätzen", systemImage: "hourglass") }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white).frame(width: 36, height: 30)
                }
                .accessibilityLabel("Weitere Möglichkeiten")
            }
            Text(NToday.nextStepText(task))
                .font(.system(size: 26, weight: .bold, design: .rounded)).tracking(-0.5)
                .foregroundStyle(p.heroInk).lineLimit(3).minimumScaleFactor(0.7)
                .padding(.top, 2)
            Text(subtitle).font(.system(size: 13, design: .rounded)).foregroundStyle(p.heroSub).padding(.top, 4)
            if !task.steps.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(task.steps.prefix(16).enumerated()), id: \.offset) { _, step in
                        Capsule().fill(step.done ? Color.white : Color.white.opacity(0.25)).frame(height: 4)
                    }
                }
                .padding(.top, 12)
            }
            HStack(spacing: 10) {
                Button("Loslegen", action: start)
                    .buttonStyle(NPrimaryButtonStyle(height: 52))
                    .nGlow()
                    .frame(maxWidth: .infinity)
                    .layoutPriority(1)
                Button("Nur 2 Min.", action: twoMinutes)
                    .buttonStyle(NQuietButtonStyle(height: 52, onHero: true))
                    .frame(width: 118)
            }
            .padding(.top, 16)
        }
        .padding(20)
        .background { NHeroBackground() }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.white.opacity(0.16)))
    }

    private var subtitle: String {
        var parts: [String] = [task.title]
        if !task.steps.isEmpty { parts.append("Schritt \(min(stepsDone + 1, task.steps.count)) von \(task.steps.count)") }
        if let last = NStats.lastDuration(task.id) { parts.append("letztes Mal \(last) Min.") }
        else if let guess = NStats.estimate(task.id) { parts.append("geschätzt \(guess) Min.") }
        return parts.joined(separator: " · ")
    }
}

/// Verlauf mit langsam wanderndem Lichtschimmer.
struct NHeroBackground: View {
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    var body: some View {
        if motion.full {
            TimelineView(.animation(minimumInterval: 1 / 20)) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 8) / 8
                ZStack {
                    LinearGradient(colors: [p.heroTop, p.heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                    LinearGradient(colors: [.white.opacity(0), .white.opacity(0.14), .white.opacity(0)],
                                   startPoint: UnitPoint(x: -0.6 + 2.2 * t, y: 0), endPoint: UnitPoint(x: -0.2 + 2.2 * t, y: 1))
                }
            }
        } else {
            LinearGradient(colors: [p.heroTop, p.heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

/// Ruhige Linie: Wirkung steigt, haelt, laesst nach. Der Punkt zeigt "jetzt".
struct NMedCurve: View {
    @Environment(\.nPalette) private var p
    let progress: Double
    var body: some View {
        Canvas { context, size in
            func y(_ x: Double) -> CGFloat {
                let rise = min(1, x / 0.15), fall = x > 0.7 ? max(0, 1 - (x - 0.7) / 0.3) : 1
                return size.height - 3 - CGFloat(rise * fall) * (size.height - 6)
            }
            var path = Path()
            for i in 0...60 {
                let x = Double(i) / 60
                let point = CGPoint(x: CGFloat(x) * size.width, y: y(x))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            context.stroke(path, with: .color(p.sub.opacity(0.4)), lineWidth: 2)
            var done = Path()
            let end = Int(progress * 60)
            for i in 0...max(0, end) {
                let x = Double(i) / 60
                let point = CGPoint(x: CGFloat(x) * size.width, y: y(x))
                if i == 0 { done.move(to: point) } else { done.addLine(to: point) }
            }
            context.stroke(done, with: .color(p.accent2), lineWidth: 2.5)
            let dot = CGPoint(x: CGFloat(progress) * size.width, y: y(progress))
            context.fill(Path(ellipseIn: CGRect(x: dot.x - 3.5, y: dot.y - 3.5, width: 7, height: 7)), with: .color(p.accent2))
        }
        .accessibilityLabel("Wirkkurve, \(Int(progress * 100)) Prozent der eingetragenen Wirkdauer")
    }
}

/// Dauer einer Aufgabe schaetzen. Nach dem Erledigen zeigt KOMPASS die echte Dauer daneben.
struct NEstimateSheet: View {
    @Environment(\.dismiss) private var dismiss
    let task: TaskItem
    @State private var minutes: Int = 10
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Geschätzte Dauer", selection: $minutes) {
                        ForEach([2, 5, 10, 15, 20, 30, 45, 60, 90, 120], id: \.self) { Text("\($0) Min.").tag($0) }
                    }
                    .pickerStyle(.wheel)
                } footer: {
                    Text(NStats.lastDuration(task.id).map { "Letztes Mal hat es \($0) Min. gedauert." } ??
                         "Wenn du über „Loslegen“ startest, misst KOMPASS die echte Dauer bis zum Abschluss.")
                }
            }
            .navigationTitle(task.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { NStats.setEstimate(task.id, minutes: minutes); dismiss() }
                }
            }
            .onAppear { minutes = NStats.estimate(task.id) ?? 10 }
        }
        .presentationDetents([.medium])
    }
}
