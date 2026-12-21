import SwiftUI

// B222: 8-Bit-Bausteine fuer Widgets, Sperrbildschirm und das NFC-Popup.
// Reine Anzeige. Keine Daten, keine Aktionen.

enum KPixelClock {
    /// "1:40:00" oder "12:05", wie auf dem Geraet.
    static func text(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%02d:%02d", s / 60, s % 60)
    }
    static func short(_ device: String) -> String {
        switch device {
        case "Waschmaschine": return "WASCHEN"
        case "Trockner": return "TROCKNER"
        case "Spülmaschine": return "SPÜLEN"
        default: return device.uppercased()
        }
    }
}

// MARK: - Gemeinsame Widget-Inhalte (in der Extension und in der Pruefung nutzbar)

/// Link fuer Widgets. In der Bildpruefung (Mac) wird nur der Inhalt gezeichnet.
struct KLink<Content: View>: View {
    let destination: URL
    @ViewBuilder var content: Content
    var body: some View {
        #if KPIXEL_PREVIEW
        content
        #else
        Link(destination: destination) { content }
        #endif
    }
}

enum KWidgetLayout { case small, medium, large }

// MARK: - 3.3 Anchor-Inhalte fuer die Widgets

struct KWDevicesContent: View {
    let timers: [KWidgetTimer]
    let date: Date
    var layout: KWidgetLayout = .medium
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = AWInk(dark: scheme == .dark)
        let devices = ["Waschmaschine", "Trockner", "Spülmaschine"]
        let running = devices.filter { d in timers.first(where: { $0.id == "appliance." + d }).map { $0.endsAt > date } ?? false }.count
        VStack(alignment: .leading, spacing: layout == .small ? 8 : 12) {
            HStack(spacing: 6) {
                AWLogo(size: 15, color: ink.text)
                Text("Geräte").font(.system(size: 14, weight: .bold)).foregroundStyle(ink.text)
                Spacer(minLength: 2)
                Text(running == 0 ? "Alles ruhig" : "\(running) läuft")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(running == 0 ? ink.faint : AW.orangeB)
                    .lineLimit(1)
            }
            HStack(alignment: .top, spacing: layout == .small ? 4 : 10) {
                ForEach(devices, id: \.self) { device in
                    KLink(destination: KWidgetLink.timer(device)) {
                        AWDeviceRing(device: device, timer: timers.first(where: { $0.id == "appliance." + device }),
                                     date: date, ink: ink, size: layout == .small ? 34 : 50, showName: layout != .small)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(layout == .small ? 13 : 16)
    }
}

struct KWOverviewContent: View {
    let snapshot: KWidgetSnapshot?
    let timers: [KWidgetTimer]
    let date: Date
    var layout: KWidgetLayout = .medium
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = AWInk(dark: scheme == .dark)
        let task = snapshot?.nextTask(at: date)
        let appointment = snapshot?.nextAppointment(at: date)
        let pending = snapshot?.medicationPending(at: date) == true && snapshot?.medicationReminderEnabled == true
        let done = snapshot?.lapsDone ?? 0
        let total = max(snapshot?.lapsTotal ?? 0, done)
        VStack(alignment: .leading, spacing: layout == .large ? 12 : 8) {
            HStack(spacing: 6) {
                AWLogo(size: 16, color: ink.text)
                Text("Anchor").font(.system(size: 13, weight: .bold)).foregroundStyle(ink.text)
                Spacer(minLength: 2)
                if layout != .small {
                    Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE"))))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(ink.sub).lineLimit(1)
                }
            }
            if total > 0 { AWDayBar(done: done, total: total, ink: ink, height: layout == .small ? 6 : 7, showCount: layout != .small) }
            VStack(alignment: .leading, spacing: 3) {
                Text(task == nil ? (total > 0 && done >= total ? "Alles geschafft" : "Ruhiger Moment") : "Jetzt dran")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(AW.orangeB)
                Text(task?.title ?? (snapshot == nil ? "Anchor öffnen" : "Gerade nichts fällig"))
                    .font(.system(size: layout == .large ? 24 : (layout == .small ? 17 : 21), weight: .bold))
                    .tracking(-0.4)
                    .foregroundStyle(ink.text)
                    .lineLimit(layout == .small ? 3 : 2)
                    .minimumScaleFactor(0.75)
                if layout != .small, let step = task?.nextStep, !step.isEmpty {
                    Text("Anfangen mit: " + step)
                        .font(.system(size: 12)).foregroundStyle(ink.sub)
                        .lineLimit(layout == .large ? 2 : 1)
                }
            }
            if layout == .large {
                HStack(spacing: 8) {
                    KLink(destination: KWidgetLink.calendar) {
                        chip(icon: "calendar", text: appointment.map {
                            $0.title + " · " + $0.date.formatted(date: .omitted, time: $0.birthday ? .omitted : .shortened)
                        } ?? "Kein Termin", hot: appointment != nil, ink: ink)
                    }
                    if snapshot?.medicationReminderEnabled == true {
                        KLink(destination: KWidgetLink.medication) {
                            chip(icon: pending ? "pills.fill" : "checkmark", text: pending ? "Einnahme offen" : "Eingenommen", hot: pending, ink: ink)
                                .frame(maxWidth: 140)
                        }
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    ForEach(["Waschmaschine", "Trockner", "Spülmaschine"], id: \.self) { device in
                        KLink(destination: KWidgetLink.timer(device)) {
                            AWDeviceRing(device: device, timer: timers.first(where: { $0.id == "appliance." + device }),
                                         date: date, ink: ink, size: 40, showName: false)
                        }
                    }
                }
                .padding(.vertical, 10)
                .background(ink.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            Spacer(minLength: 0)
            if layout == .small {
                AWPill(title: task == nil ? "Öffnen" : "Los", symbol: "arrow.right", ink: ink, height: 34)
            } else {
                HStack(spacing: 8) {
                    KLink(destination: task.map { KWidgetLink.focus($0.id) } ?? KWidgetLink.now) {
                        AWPill(title: task == nil ? "Öffnen" : "Loslegen", symbol: "arrow.right", ink: ink, height: 38)
                    }
                    KLink(destination: KWidgetLink.thought) {
                        AWPill(title: "Gedanke", symbol: "plus", ink: ink, height: 38, filled: false)
                    }
                    .frame(maxWidth: 130)
                }
            }
        }
        .padding(layout == .small ? 13 : 16)
    }

    private func chip(icon: String, text: String, hot: Bool, ink: AWInk) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hot ? AW.orangeB : ink.faint)
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(ink.text).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(ink.card, in: Capsule())
    }
}

/// Hintergrund fuer alle Anchor-Widgets: hell #EEF0F3 oder Tinte, wie die App.
struct KWidgetBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        AWInk(dark: scheme == .dark).back
    }
}
