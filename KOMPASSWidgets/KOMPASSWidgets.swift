import SwiftUI
import WidgetKit
import ActivityKit

private enum KWColors {
    static let background = Color(red: 0.065, green: 0.09, blue: 0.15)
    static let orange = Color(red: 1.0, green: 0.45, blue: 0.12)
    static let muted = Color(red: 0.70, green: 0.73, blue: 0.80)
}

struct KWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: KWidgetSnapshot?
}

struct KWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> KWidgetEntry { KWidgetEntry(date: .now, snapshot: nil) }
    func getSnapshot(in context: Context, completion: @escaping (KWidgetEntry) -> Void) {
        completion(KWidgetEntry(date: Date(), snapshot: KWidgetSharedStore.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<KWidgetEntry>) -> Void) {
        let now = Date()
        let snapshot = KWidgetSharedStore.load()
        let next = snapshot?.nextReload(after: now) ?? now.addingTimeInterval(60 * 60)
        completion(Timeline(entries: [KWidgetEntry(date: now, snapshot: snapshot)], policy: .after(next)))
    }
}

private struct KWRow: View {
    let symbol: String
    let heading: String
    let detail: String
    let highlight: Bool
    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(highlight ? KWColors.orange : KWColors.muted)
                .frame(width: 19)
            Text(heading).font(.system(size: 11, weight: .medium)).foregroundStyle(KWColors.muted)
            Text(detail).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

private struct KOverviewView: View {
    let entry: KWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let task = entry.snapshot?.nextTask(at: entry.date)
        let appointment = entry.snapshot?.nextAppointment(at: entry.date)
        VStack(alignment: .leading, spacing: family == .systemLarge ? 13 : 5) {
            Link(destination: KWidgetLink.now) {
                HStack(spacing: 6) {
                    Image(systemName: "location.north.circle.fill").foregroundStyle(KWColors.orange)
                    Text("KOMPASS").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    Spacer()
                    Text("MEIN JETZT").font(.system(size: 9, weight: .bold)).foregroundStyle(KWColors.muted)
                }
            }
            if let task {
                VStack(alignment: .leading, spacing: 2) {
                    Text("DEIN NÄCHSTER SCHRITT")
                        .font(.system(size: 10, weight: .bold)).tracking(0.5)
                        .foregroundStyle(KWColors.orange)
                    Text(task.title).font(.system(size: family == .systemLarge ? 19 : 16, weight: .bold, design: .rounded))
                        .lineLimit(1).foregroundStyle(.white)
                    if family == .systemLarge, let step = task.nextStep, !step.isEmpty {
                        Text("Anfangen mit: \(step)").font(.caption).foregroundStyle(KWColors.muted)
                            .lineLimit(2)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("DEIN NÄCHSTER SCHRITT").font(.system(size: 10, weight: .bold)).foregroundStyle(KWColors.orange)
                    Text(entry.snapshot == nil ? "KOMPASS öffnen" : "Gerade kein fälliger Schritt")
                        .font(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(.white)
                }
            }
            Divider().overlay(KWColors.muted.opacity(0.35))
            Link(destination: KWidgetLink.calendar) {
                KWRow(symbol: "calendar", heading: "Termin", detail: appointment.map {
                    "\($0.title) · \($0.date.formatted(date: .abbreviated, time: $0.birthday ? .omitted : .shortened)))"
                } ?? (entry.snapshot == nil ? "App öffnen" : "Nichts eingetragen"), highlight: appointment != nil)
            }
            Link(destination: KWidgetLink.medication) {
                KWRow(symbol: "pills", heading: "Medikation", detail: entry.snapshot.map {
                    $0.medicationPending(at: entry.date) ?
                        ($0.medicationStockAvailable ? "Nicht bestätigt" : "Vorrat prüfen") : "Heute bestätigt"
                } ?? "App öffnen", highlight: entry.snapshot?.medicationPending(at: entry.date) == true)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Link(destination: task.map { KWidgetLink.focus($0.id) } ?? KWidgetLink.now) {
                    Label("Jetzt starten", systemImage: "play.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(KWColors.orange, in: Capsule())
                        .foregroundStyle(Color.black)
                }
                Link(destination: KWidgetLink.thought) {
                    Label("Gedanke", systemImage: "square.and.pencil")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.12), in: Capsule())
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(family == .systemLarge ? 15 : 10)
        .containerBackground(for: .widget) { KWColors.background }
    }
}

struct KOverviewWidget: Widget {
    let kind = KWidgetConstants.overviewKind
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: KWidgetProvider()) { entry in
            KOverviewView(entry: entry)
        }
        .configurationDisplayName("KOMPASS – Mein Jetzt")
        .description("Nächster Schritt, Termin, Einnahmestatus und schnelle Zugänge.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

private struct KLockView: View {
    let entry: KWidgetEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let task = entry.snapshot?.nextTask(at: entry.date)
        let appointment = entry.snapshot?.nextAppointment(at: entry.date)
        let pending = entry.snapshot?.medicationPending(at: entry.date) == true
        Group {
            if family == .accessoryInline {
                Label("KOMPASS · Mein Jetzt", systemImage: "location.north")
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "location.north.circle.fill")
                        .font(.system(size: 23))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("KOMPASS · Mein Jetzt")
                            .font(.caption2.weight(.semibold))
                        if entry.snapshot?.lockShowsTitles == true, let task {
                            Text(task.title).font(.caption.weight(.bold)).lineLimit(1)
                        } else {
                            Text(task == nil ? "Ein Moment für dich" : "Ein Schritt wartet")
                                .font(.caption.weight(.bold)).lineLimit(1)
                        }
                        Text([appointment != nil ? "Termin" : nil,
                              pending ? (entry.snapshot?.lockShowsTitles == true ? "Einnahme offen" : "Erinnerung") : nil]
                              .compactMap { $0 }.joined(separator: " · ").isEmpty
                             ? "Antippen zum Öffnen" :
                                [appointment != nil ? "Termin" : nil,
                                 pending ? (entry.snapshot?.lockShowsTitles == true ? "Einnahme offen" : "Erinnerung") : nil]
                                .compactMap { $0 }.joined(separator: " · "))
                        .font(.caption2).lineLimit(1)
                    }
                }
            }
        }
        .widgetURL(KWidgetLink.now)
        .containerBackground(for: .widget) { Color.clear }
    }
}

struct KLockWidget: Widget {
    let kind = KWidgetConstants.lockKind
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: KWidgetProvider()) { entry in KLockView(entry: entry) }
            .configurationDisplayName("KOMPASS – Sperrbildschirm")
            .description("Ein kleiner, datensparsamer Überblick auf dem Sperrbildschirm.")
            .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

private struct KFocusActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: KFocusActivityAttributes.self) { context in
            HStack(spacing: 12) {
                Image(systemName: "stopwatch.fill").font(.title2).foregroundStyle(KWColors.orange)
                VStack(alignment: .leading, spacing: 4) {
                    Text("KOMPASS · " + (context.state.running ? "Fokus läuft" : "Fokus pausiert"))
                        .font(.caption.weight(.semibold)).foregroundStyle(KWColors.orange)
                    Text(context.state.taskTitle).font(.headline).lineLimit(1)
                    timer(context.state).font(.title3.monospacedDigit().weight(.semibold))
                }
                Spacer(minLength: 0)
            }
            .padding(13)
            .activityBackgroundTint(KWColors.background)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "kompass://focus/" + context.attributes.taskID))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "stopwatch.fill").foregroundStyle(KWColors.orange)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.taskTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timer(context.state).font(.caption.monospacedDigit())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.running ? "Du bist gerade dran." : "Dein Fokus ist pausiert.")
                        .font(.caption).foregroundStyle(KWColors.muted)
                }
            } compactLeading: {
                Image(systemName: "stopwatch.fill").foregroundStyle(KWColors.orange)
            } compactTrailing: {
                timer(context.state).font(.caption2.monospacedDigit())
            } minimal: {
                Image(systemName: "stopwatch.fill").foregroundStyle(KWColors.orange)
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

@main struct KOMPASSWidgetsBundle: WidgetBundle {
    var body: some Widget {
        KOverviewWidget()
        KLockWidget()
        KFocusActivityWidget()
    }
}
