import SwiftUI
import WidgetKit
import ActivityKit

// 3.3: Widgets im Anchor-Look (vorher B222: 8-Bit in Blau und Orange). Die Extension liest nur die Anzeige-Kopie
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
        .configurationDisplayName("Anchor – Jetzt dran")
        .description("Deine nächste Aufgabe und die Tagesleiste. Groß mit Termin und Geräten.")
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
        .configurationDisplayName("Anchor – Geräte")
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
        let pending = entry.snapshot?.medicationPending(at: entry.date) == true && entry.snapshot?.medicationReminderEnabled == true
        let running = entry.timers.filter { $0.endsAt > entry.date }.sorted { $0.endsAt < $1.endsAt }.first
        let done = entry.snapshot?.lapsDone ?? 0
        let total = max(entry.snapshot?.lapsTotal ?? 0, done)
        Group {
            if family == .accessoryInline {
                if let running {
                    Label {
                        Text(running.title + " ") + Text(timerInterval: entry.date...running.endsAt, countsDown: true)
                    } icon: { Image(systemName: AW.symbol(device: running.title)) }
                } else if total > 0 {
                    Text("Anchor · \(done) von \(total)")
                } else {
                    Text("Anchor")
                }
            } else if family == .accessoryCircular {
                if let running {
                    VStack(spacing: 0) {
                        Image(systemName: AW.symbol(device: running.title)).font(.system(size: 13))
                        Text(timerInterval: entry.date...running.endsAt, countsDown: true)
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .minimumScaleFactor(0.6).multilineTextAlignment(.center)
                    }
                } else if total > 0 {
                    Gauge(value: Double(min(done, total)), in: 0...Double(max(total, 1))) {
                        AWLogo(size: 14, color: .white, orb: false)
                    } currentValueLabel: {
                        Text("\(done)").font(.system(size: 15, weight: .bold))
                    }
                    .gaugeStyle(.accessoryCircular)
                } else {
                    AWLogo(size: 26, color: .white, orb: false)
                }
            } else {
                HStack(spacing: 8) {
                    if running == nil {
                        AWLogo(size: 24, color: .white, orb: false).widgetAccentable()
                    } else {
                        Image(systemName: AW.symbol(device: running?.title ?? "")).font(.system(size: 22))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        if let running {
                            Text(running.title).font(.caption2.weight(.semibold))
                            Text(timerInterval: entry.date...running.endsAt, countsDown: true)
                                .font(.system(size: 18, weight: .bold).monospacedDigit())
                            Text("Fertig um " + running.endsAt.formatted(date: .omitted, time: .shortened))
                                .font(.caption2).lineLimit(1)
                        } else {
                            Text(total > 0 ? "Anchor · \(done) von \(total)" : "Anchor").font(.caption2.weight(.semibold))
                            if entry.snapshot?.lockShowsTitles == true, let task {
                                Text(task.title).font(.caption.weight(.bold)).lineLimit(1)
                            } else {
                                Text(task == nil ? "Ein ruhiger Moment" : "Eine Aufgabe wartet")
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
            .configurationDisplayName("Anchor – Sperrbildschirm")
            .description("Ein kleiner, datensparsamer Überblick. Zeigt auch den laufenden Geräte-Timer.")
            .supportedFamilies([.accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

// MARK: Live-Aktivitaeten (Tinte, weisse Schrift, oranger Lichtpunkt)

private struct KFocusActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KFocusActivityAttributes.self) { context in
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(Color.white.opacity(0.08))
                    AWLogo(size: 30, color: .white)
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(context.state.running ? "Fokus läuft" : "Fokus pausiert")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(AW.orangeA)
                    Text(context.state.taskTitle).font(.system(size: 17, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                }
                Spacer(minLength: 0)
                timer(context.state).font(.system(size: 24, weight: .bold).monospacedDigit()).foregroundStyle(.white)
                    .multilineTextAlignment(.trailing).frame(maxWidth: 96, alignment: .trailing)
            }
            .padding(16)
            .activityBackgroundTint(AW.ink)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "\(KWidgetConstants.scheme)://focus/" + context.attributes.taskID))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    AWLogo(size: 26, color: .white).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.taskTitle).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timer(context.state).font(.system(size: 15, weight: .bold).monospacedDigit()).foregroundStyle(AW.orangeA)
                        .frame(maxWidth: 70)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.running ? "Eins nach dem anderen. Du bist dran." : "Dein Fokus ist pausiert.")
                        .font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.6))
                }
            } compactLeading: {
                AWOrb(size: 12)
            } compactTrailing: {
                timer(context.state).font(.system(size: 13, weight: .semibold).monospacedDigit()).frame(maxWidth: 52)
            } minimal: {
                AWOrb(size: 12)
            }
            .widgetURL(URL(string: "\(KWidgetConstants.scheme)://focus/" + context.attributes.taskID))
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

// 4.2 Fusion: Aufbruch (aus Tagwerk). Zaehlt bis zum Losfahren herunter.
private struct KLeaveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KLeaveActivityAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: "figure.walk.departure")
                    .font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.08), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(context.isStale ? "Los geht's" : "Aufbruch").font(.system(size: 12, weight: .semibold)).foregroundStyle(AW.orangeA)
                    Text(context.attributes.title).font(.system(size: 17, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                    Text(Self.line(context.state)).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.6)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if context.state.leaveAt > Date() {
                    Text(timerInterval: Date()...context.state.leaveAt, countsDown: true)
                        .font(.system(size: 24, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                        .multilineTextAlignment(.trailing).frame(maxWidth: 96, alignment: .trailing)
                } else {
                    Text("Jetzt los").font(.system(size: 18, weight: .bold)).foregroundStyle(AW.orangeA)
                }
                // 4.4: Angekommen, dann ist Ruhe
                if let url = Self.arrivedURL(context.attributes.anchorID) {
                    Link(destination: url) {
                        Text("Bin da").font(.system(size: 13, weight: .bold)).foregroundStyle(AW.ink)
                            .padding(.horizontal, 10).padding(.vertical, 8)
                            .background(Color.white, in: Capsule())
                    }
                }
            }
            .padding(16)
            .activityBackgroundTint(AW.ink)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "\(KWidgetConstants.scheme)://aufbruch"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "figure.walk.departure").font(.system(size: 20, weight: .semibold)).foregroundStyle(AW.orangeA)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...max(Date(), context.state.leaveAt), countsDown: true)
                        .font(.system(size: 15, weight: .bold)).monospacedDigit().foregroundStyle(AW.orangeA).frame(maxWidth: 70)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(Self.line(context.state)).font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.6))
                }
            } compactLeading: {
                Image(systemName: "figure.walk.departure").foregroundStyle(AW.orangeA)
            } compactTrailing: {
                Text(timerInterval: Date()...max(Date(), context.state.leaveAt), countsDown: true)
                    .font(.system(size: 13, weight: .semibold)).monospacedDigit().frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "figure.walk.departure").foregroundStyle(AW.orangeA)
            }
            .widgetURL(URL(string: "\(KWidgetConstants.scheme)://aufbruch"))
        }
    }

    private static func arrivedURL(_ anchorID: String) -> URL? {
        var c = URLComponents()
        c.scheme = KWidgetConstants.scheme
        c.host = "binda"
        c.queryItems = [URLQueryItem(name: "id", value: anchorID)]
        return c.url
    }

    private static func line(_ s: KLeaveActivityAttributes.ContentState) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "H:mm"
        var parts = ["Los \(f.string(from: s.leaveAt))", "Beginn \(f.string(from: s.startAt))"]
        if s.driveMinutes > 0 { parts.append("Fahrt \(s.driveMinutes) Min") }
        return parts.joined(separator: " · ")
    }
}

private struct KTimerActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KTimerActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: context.isStale ? "checkmark" : AW.symbol(device: context.attributes.device))
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(context.isStale ? AW.green : .white)
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.08), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.device).font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                        Text(context.isStale ? "Ist fertig." : "Fertig um " + context.state.endsAt.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.6))
                    }
                    Spacer(minLength: 0)
                    if !context.isStale {
                        Text(timerInterval: Date()...context.state.endsAt, countsDown: true)
                            .font(.system(size: 26, weight: .bold)).monospacedDigit()
                            .foregroundStyle(AW.orangeA).multilineTextAlignment(.trailing).frame(maxWidth: 120, alignment: .trailing)
                    }
                }
                if !context.isStale {
                    AWTimerBar(endsAt: context.state.endsAt, minutes: context.state.minutes)
                }
            }
            .padding(16)
            .activityBackgroundTint(AW.ink)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(KWidgetLink.timer(context.attributes.device))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: AW.symbol(device: context.attributes.device))
                        .font(.system(size: 20, weight: .semibold)).foregroundStyle(AW.orangeA)
                        .frame(width: 38, height: 38)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.device).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...context.state.endsAt, countsDown: true)
                        .font(.system(size: 15, weight: .bold).monospacedDigit()).foregroundStyle(AW.orangeA).frame(maxWidth: 74)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        AWTimerBar(endsAt: context.state.endsAt, minutes: context.state.minutes)
                        Text("Fertig um " + context.state.endsAt.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.6))
                    }
                }
            } compactLeading: {
                Image(systemName: AW.symbol(device: context.attributes.device)).foregroundStyle(AW.orangeA)
            } compactTrailing: {
                Text(timerInterval: Date()...context.state.endsAt, countsDown: true)
                    .font(.system(size: 13, weight: .semibold).monospacedDigit()).frame(maxWidth: 52)
            } minimal: {
                Image(systemName: AW.symbol(device: context.attributes.device)).foregroundStyle(AW.orangeA)
            }
            .widgetURL(KWidgetLink.timer(context.attributes.device))
        }
    }
}

// MARK: 3.3 Dein Tag (ersetzt das Jump'n'Run-Widget, gleiche Kennung)

private struct KTrackView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: KWidgetEntry
    var body: some View {
        let ink = AWInk(dark: scheme == .dark)
        let done = entry.snapshot?.lapsDone ?? 0
        let total = max(entry.snapshot?.lapsTotal ?? 0, done)
        let next = entry.snapshot?.nextTask(at: entry.date)
        let small = family == .systemSmall
        let title = next?.title ?? (total > 0 && done >= total ? "Alles geschafft." : "Nichts offen.")
        if family == .accessoryRectangular {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(total > 0 ? "\(done) von \(total)" : "Anchor").font(.system(size: 13, weight: .bold))
                    Text(next.map { $0.nextStep ?? $0.title } ?? title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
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
            VStack(alignment: .leading, spacing: small ? 8 : 10) {
                HStack(spacing: 6) {
                    AWLogo(size: 15, color: ink.text)
                    Text("Dein Tag").font(.system(size: 13, weight: .bold)).foregroundStyle(ink.text)
                    Spacer(minLength: 0)
                }
                AWDayBar(done: done, total: max(total, 1), ink: ink, height: small ? 7 : 9, showCount: true)
                VStack(alignment: .leading, spacing: 2) {
                    if let step = next?.nextStep, !step.isEmpty, !small {
                        Text(step).font(.system(size: 12, weight: .medium)).foregroundStyle(ink.sub).lineLimit(1)
                    }
                    Text(title).font(.system(size: small ? 16 : 19, weight: .bold)).tracking(-0.3)
                        .foregroundStyle(ink.text).lineLimit(2).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                if let next {
                    Button(intent: KCompleteStepIntent(taskID: next.id.uuidString)) {
                        AWPill(title: next.nextStep == nil ? "Erledigt" : "Schritt erledigt", symbol: "checkmark", ink: ink, height: small ? 34 : 38)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(small ? 13 : 16)
            .widgetURL(KWidgetLink.now)
        }
    }
}

struct KTrackWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: KWidgetConstants.trackKind, provider: KWidgetProvider()) { entry in
            KTrackView(entry: entry)
                .containerBackground(for: .widget) { KWidgetBackdrop() }
        }
        .contentMarginsDisabled()
        .configurationDisplayName("Anchor – Dein Tag")
        .description("Die Tagesleiste und die nächste Aufgabe zum Abhaken. Auch für Sperrbildschirm und StandBy.")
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
        KLeaveActivityWidget()
        KTrackWidget()
    }
}
