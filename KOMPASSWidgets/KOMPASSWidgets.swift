import SwiftUI
import WidgetKit
import ActivityKit

// B222: neue 8-Bit-Widgets in Blau und Orange. Die Extension liest nur die Anzeige-Kopie
// aus der gemeinsamen App-Gruppe. Sie aendert nichts und fuehrt keine Aktionen aus.

struct KWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: KWidgetSnapshot?
    let timers: [KWidgetTimer]
}

struct KWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> KWidgetEntry {
        KWidgetEntry(date: .now, snapshot: nil, timers: [])
    }
    func getSnapshot(in context: Context, completion: @escaping (KWidgetEntry) -> Void) {
        completion(KWidgetEntry(date: Date(), snapshot: KWidgetSharedStore.load(), timers: KWidgetSharedStore.loadTimers()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<KWidgetEntry>) -> Void) {
        let now = Date()
        let snapshot = KWidgetSharedStore.load()
        let timers = KWidgetSharedStore.loadTimers()
        var entries = [KWidgetEntry(date: now, snapshot: snapshot, timers: timers)]
        // Solange ein Geraet laeuft, bekommt das Widget alle zweieinhalb Minuten einen neuen
        // Balken-Stand und zum Ende ein "Fertig". Die Zahl selbst zaehlt das System.
        let ends = timers.map(\.endsAt).filter { $0 > now }
        if let last = ends.max() {
            var moment = now.addingTimeInterval(150)
            var count = 0
            while moment < last && count < 44 {
                entries.append(KWidgetEntry(date: moment, snapshot: snapshot, timers: timers))
                moment = moment.addingTimeInterval(150)
                count += 1
            }
            for end in ends.sorted() {
                entries.append(KWidgetEntry(date: end.addingTimeInterval(1), snapshot: snapshot, timers: timers))
            }
        }
        entries.sort { $0.date < $1.date }
        let base = snapshot?.nextReload(after: now) ?? now.addingTimeInterval(60 * 60)
        let after = max(entries.last?.date.addingTimeInterval(60) ?? base, now.addingTimeInterval(60))
        completion(Timeline(entries: entries, policy: .after(ends.isEmpty ? base : min(after, base.addingTimeInterval(3 * 3600)))))
    }
}

// MARK: Mein Jetzt

private struct KOverviewView: View {
    let entry: KWidgetEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let layout: KWidgetLayout = family == .systemSmall ? .small : (family == .systemLarge ? .large : .medium)
        KWOverviewContent(snapshot: entry.snapshot, timers: entry.timers, date: entry.date, layout: layout)
            .widgetURL(layout == .small ? KWidgetLink.now : nil)
            .containerBackground(for: .widget) { KWidgetBackdrop() }
    }
}

struct KOverviewWidget: Widget {
    let kind = KWidgetConstants.overviewKind
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: KWidgetProvider()) { entry in
            KOverviewView(entry: entry)
        }
        .configurationDisplayName("KOMPASS – Mein Jetzt")
        .description("Dein nächster Schritt, Termin und Einnahmestatus. Groß mit den Geräte-Timern.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

// MARK: Geraete

private struct KDevicesView: View {
    let entry: KWidgetEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        KWDevicesContent(timers: entry.timers, date: entry.date, layout: family == .systemSmall ? .small : .medium)
            .containerBackground(for: .widget) { KWidgetBackdrop() }
    }
}

struct KDevicesWidget: Widget {
    let kind = KWidgetConstants.devicesKind
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: KWidgetProvider()) { entry in
            KDevicesView(entry: entry)
        }
        .configurationDisplayName("KOMPASS – Geräte")
        .description("Waschmaschine, Trockner und Spülmaschine mit laufender Zeit.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

// MARK: Sperrbildschirm

private struct KLockView: View {
    let entry: KWidgetEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let task = entry.snapshot?.nextTask(at: entry.date)
        let appointment = entry.snapshot?.nextAppointment(at: entry.date)
        let pending = entry.snapshot?.medicationPending(at: entry.date) == true
        let running = entry.timers.filter { $0.endsAt > entry.date }.sorted { $0.endsAt < $1.endsAt }.first
        Group {
            if family == .accessoryInline {
                if let running {
                    Label {
                        Text(running.title + " ") + Text(timerInterval: entry.date...running.endsAt, countsDown: true)
                    } icon: { Image(systemName: "washer") }
                } else {
                    Label("KOMPASS · Mein Jetzt", systemImage: "location.north")
                }
            } else if family == .accessoryCircular {
                if let running {
                    VStack(spacing: 0) {
                        Image(systemName: "washer").font(.system(size: 13))
                        Text(timerInterval: entry.date...running.endsAt, countsDown: true)
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .minimumScaleFactor(0.6).multilineTextAlignment(.center)
                    }
                } else {
                    Image(systemName: "location.north.circle.fill").font(.system(size: 26))
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: running == nil ? "location.north.circle.fill" : "washer")
                        .font(.system(size: 23))
                    VStack(alignment: .leading, spacing: 2) {
                        if let running {
                            Text(running.title).font(.caption2.weight(.semibold))
                            Text(timerInterval: entry.date...running.endsAt, countsDown: true)
                                .font(.system(size: 18, weight: .bold).monospacedDigit())
                            Text("Fertig um " + running.endsAt.formatted(date: .omitted, time: .shortened))
                                .font(.caption2).lineLimit(1)
                        } else {
                            Text("KOMPASS · Mein Jetzt").font(.caption2.weight(.semibold))
                            if entry.snapshot?.lockShowsTitles == true, let task {
                                Text(task.title).font(.caption.weight(.bold)).lineLimit(1)
                            } else {
                                Text(task == nil ? "Ein Moment für dich" : "Ein Schritt wartet")
                                    .font(.caption.weight(.bold)).lineLimit(1)
                            }
                            let hints = [appointment != nil ? "Termin" : nil,
                                         pending ? (entry.snapshot?.lockShowsTitles == true ? "Einnahme offen" : "Erinnerung") : nil]
                                .compactMap { $0 }.joined(separator: " · ")
                            Text(hints.isEmpty ? "Antippen zum Öffnen" : hints).font(.caption2).lineLimit(1)
                        }
                    }
                }
            }
        }
        .widgetURL(running.map { KWidgetLink.timer(deviceName($0)) } ?? KWidgetLink.now)
        .containerBackground(for: .widget) { Color.clear }
    }
    private func deviceName(_ timer: KWidgetTimer) -> String {
        timer.id.hasPrefix("appliance.") ? String(timer.id.dropFirst("appliance.".count)) : timer.title
    }
}

struct KLockWidget: Widget {
    let kind = KWidgetConstants.lockKind
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: KWidgetProvider()) { entry in KLockView(entry: entry) }
            .configurationDisplayName("KOMPASS – Sperrbildschirm")
            .description("Ein kleiner, datensparsamer Überblick. Zeigt auch den laufenden Geräte-Timer.")
            .supportedFamilies([.accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

// MARK: Live-Aktivitaeten

private struct KFocusActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KFocusActivityAttributes.self) { context in
            HStack(spacing: 12) {
                Image(systemName: "stopwatch.fill").font(.title2).foregroundStyle(KPal.orange)
                VStack(alignment: .leading, spacing: 4) {
                    Text("KOMPASS · " + (context.state.running ? "Fokus läuft" : "Fokus pausiert"))
                        .font(.caption.weight(.semibold)).foregroundStyle(KPal.orange)
                    Text(context.state.taskTitle).font(.headline).lineLimit(1)
                    timer(context.state).font(.title3.monospacedDigit().weight(.semibold))
                }
                Spacer(minLength: 0)
            }
            .padding(13)
            .activityBackgroundTint(KPal.night)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "kompass://focus/" + context.attributes.taskID))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "stopwatch.fill").foregroundStyle(KPal.orange)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.taskTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timer(context.state).font(.caption.monospacedDigit())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.running ? "Du bist gerade dran." : "Dein Fokus ist pausiert.")
                        .font(.caption).foregroundStyle(KPal.muted)
                }
            } compactLeading: {
                Image(systemName: "stopwatch.fill").foregroundStyle(KPal.orange)
            } compactTrailing: {
                timer(context.state).font(.caption2.monospacedDigit())
            } minimal: {
                Image(systemName: "stopwatch.fill").foregroundStyle(KPal.orange)
            }
            .widgetURL(URL(string: "kompass://focus/" + context.attributes.taskID))
        }
    }

    @ViewBuilder private func timer(_ state: KFocusActivityAttributes.ContentState) -> some View {
        if state.running {
            Text(state.clockAnchor, style: .timer)
        } else {
            Text(Self.formatted(state.elapsedSeconds))
        }
    }
    private static func formatted(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, secs)
                         : String(format: "%02d:%02d", minutes, secs)
    }
}

private struct KTimerActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KTimerActivityAttributes.self) { context in
            // 2.0: Der Wagen faehrt Richtung Ziel; die Strecke fuellt sich von selbst.
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(context.attributes.device + (context.isStale ? " ist fertig" : " läuft"))
                        .font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    Spacer()
                    if context.isStale {
                        Text("Ziel").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(KPal.green)
                    } else {
                        Text(timerInterval: Date()...context.state.endsAt, countsDown: true)
                            .font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundStyle(KPal.orange).multilineTextAlignment(.trailing).frame(maxWidth: 110)
                    }
                }
                if let phase = context.state.phase {
                    KRunStrip(phase: phase, height: 30)
                } else {
                HStack(spacing: 8) {
                    KCarSprite().frame(width: 34)
                    ProgressView(timerInterval: context.state.endsAt.addingTimeInterval(-TimeInterval(max(1, context.state.minutes) * 60))...context.state.endsAt,
                                 countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .progressViewStyle(.linear)
                        .tint(KPal.orange)
                    Image(systemName: "flag.checkered").foregroundStyle(.white)
                }
                }
                Text("Ziel um " + context.state.endsAt.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(KPal.muted)
            }
            .padding(14)
            .activityBackgroundTint(KPal.night)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(KWidgetLink.timer(context.attributes.device))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    KPixelSprite(kind: KPixelKind(device: context.attributes.device))
                        .frame(width: 34, height: 34)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.device).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...context.state.endsAt, countsDown: true)
                        .font(.caption.monospacedDigit()).frame(maxWidth: 70)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let phase = context.state.phase {
                        KRunStrip(phase: phase, height: 30)
                            .animation(.easeInOut(duration: 0.45), value: phase)
                    } else {
                        Text("Fertig um " + context.state.endsAt.formatted(date: .omitted, time: .shortened))
                            .font(.caption).foregroundStyle(KPal.muted)
                    }
                }
            } compactLeading: {
                KCarSprite().frame(width: 30)
            } compactTrailing: {
                Text(timerInterval: Date()...context.state.endsAt, countsDown: true)
                    .font(.caption2.monospacedDigit()).frame(maxWidth: 48)
            } minimal: {
                KCarSprite().frame(width: 22)
            }
            .widgetURL(KWidgetLink.timer(context.attributes.device))
        }
    }
}

// MARK: 2.0 Rennstrecke (auch im StandBy-Modus)

private struct KTrackView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KWidgetEntry
    var body: some View {
        let done = entry.snapshot?.lapsDone ?? 0
        let total = max(entry.snapshot?.lapsTotal ?? 0, done)
        let small = family == .systemSmall
        let mode = KJumpTheme.mode(level: done, total: total)
        let next = mode == .rest ? nil : entry.snapshot?.nextTask(at: entry.date)
        let title = mode == .rest ? "Feierabend" : (mode == .boss ? "Endboss" : "Level \(done + 1)/\(total)")
        let sub = mode == .rest ? (total == 0 ? "Nichts offen" : "Alles erledigt") : (next.map { $0.nextStep ?? $0.title } ?? KJumpTheme.theme(level: done, total: total).name)
        if family == .accessoryRectangular {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.system(size: 13, weight: .heavy, design: .rounded))
                    Text(sub).font(.system(size: 12, weight: .semibold, design: .rounded)).lineLimit(2)
                }
                Spacer(minLength: 0)
                if let next {
                    Button(intent: KCompleteStepIntent(taskID: next.id.uuidString)) {
                        Image(systemName: "checkmark").font(.system(size: 16, weight: .heavy))
                    }
                    .buttonStyle(.plain)
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.25), in: Circle())
                }
            }
            .widgetURL(KWidgetLink.now)
        } else {
            ZStack(alignment: .bottomLeading) {
                if let image = still(done: done, total: total, small: small) {
                    Image(decorative: image, scale: 1).resizable().interpolation(.none).scaledToFill()
                }
                LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.system(size: small ? 14 : 18, weight: .heavy, design: .rounded)).monospacedDigit()
                        Text(sub).font(.system(size: small ? 11 : 13, weight: .semibold, design: .rounded)).opacity(0.9).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    if let next {
                        Button(intent: KCompleteStepIntent(taskID: next.id.uuidString)) {
                            Label(small ? "" : "Erledigt", systemImage: "checkmark")
                                .labelStyle(.titleAndIcon)
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(red: 0.1, green: 0.17, blue: 0.62))
                                .padding(.horizontal, small ? 9 : 12).padding(.vertical, 8)
                                .background(.white, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                .padding(12)
            }
            .widgetURL(KWidgetLink.now)
        }
    }

    private func still(done: Int, total: Int, small: Bool) -> CGImage? {
        let month = Calendar.current.component(.month, from: entry.date)
        KJumpTheme.rotation = (month == 12 || month == 1) ? [KJumpTheme.snow] + KJumpTheme.levels : KJumpTheme.levels
        return KJumpDraw.still(level: done, total: total, hour: KJumpLight.hour(entry.date), w: small ? 72 : 150, h: small ? 72 : 70, groundInset: small ? 22 : 18)
    }
}

struct KTrackWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: KWidgetConstants.trackKind, provider: KWidgetProvider()) { entry in
            KTrackView(entry: entry)
                .containerBackground(for: .widget) { KPal.night }
        }
        .contentMarginsDisabled()
        .configurationDisplayName("Jump'n'Run")
        .description("Dein Level und der nächste Schritt zum Abhaken. Auch für Sperrbildschirm und StandBy.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

@main struct KOMPASSWidgetsBundle: WidgetBundle {
    var body: some Widget {
        KOverviewWidget()
        KDevicesWidget()
        KLockWidget()
        KFocusActivityWidget()
        KTimerActivityWidget()
        KTrackWidget()
    }
}
