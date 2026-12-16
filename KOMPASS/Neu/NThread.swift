import SwiftUI

// Anchor 4.0 "Thread": der Tag als Faden.
// Unter der grossen Karte laeuft ein Faden durch den Rest des Tages: Erledigtes als Knoten,
// die aktuelle Aufgabe als Lichtpunkt, freie Zeit als sichtbare Luecke, Termine als Bloecke
// mit echter Laenge (mit "Losgehen um"), danach die naechsten Aufgaben mit ungefaehrer Uhrzeit.
// Zeit wird zu Flaeche: Laenger heisst hoeher (mit Grenzen, damit es ruhig bleibt).

struct NThreadRow: Identifiable {
    enum Kind {
        case done(title: String, time: Date)
        case now(title: String, until: Date)
        case gap(minutes: Int, until: Date, label: String)
        case event(title: String, start: Date, end: Date, leave: Date?, travel: Int)
        case task(id: UUID, title: String, start: Date, minutes: Int)
        case end(time: Date)
    }
    let id: Int
    let kind: Kind
}

enum NThreadPlan {
    struct Slot { let title: String; let start: Date; let end: Date; let travel: Int }

    /// Heutige Termine, die noch nicht vorbei sind (Apple-Kalender mit echter Dauer, eigene mit einer Stunde).
    @MainActor static func events(now: Date) -> [Slot] {
        let cal = Calendar.current
        let apple = NAppleCalendar.shared
        let live = apple.ready ? apple.events.filter { !$0.allDay && !$0.isBirthday && cal.isDate($0.start, inSameDayAs: now) } : []
        var out = live.filter { $0.end > now }.map { Slot(title: $0.title, start: $0.start, end: $0.end, travel: NTravel.minutes($0.id)) }
        let liveIDs = Set(live.map(\.eventID))
        for a in CalendarStore.shared.entries where !a.isAnnualBirthday {
            if let ident = a.appleEventIdentifier, liveIDs.contains(ident) { continue }
            let s = a.displayedStart
            guard cal.isDate(s, inSameDayAs: now), s.addingTimeInterval(3600) > now else { continue }
            out.append(Slot(title: a.title, start: s, end: s.addingTimeInterval(3600), travel: NTravel.minutes(a.id)))
        }
        return out.sorted { $0.start < $1.start }
    }

    static func dayEnd(_ now: Date) -> Date {
        let hour = max(18, min(23, UserDefaults.standard.object(forKey: NPrefs.quietFrom) as? Int ?? 22))
        return Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: now) ?? now
    }

    @MainActor static func rows(current: TaskItem?, next: [TaskItem], now: Date) -> [NThreadRow] {
        var rows: [NThreadRow] = []
        func add(_ k: NThreadRow.Kind) { rows.append(NThreadRow(id: rows.count, kind: k)) }

        // Erledigtes heute (die letzten drei), aus dem Tageslog.
        let done = NWeekLog.all().filter { Calendar.current.isDate(Date(timeIntervalSince1970: $0.date), inSameDayAs: now) }
            .sorted { $0.date < $1.date }.suffix(3)
        for entry in done { add(.done(title: entry.title, time: Date(timeIntervalSince1970: entry.date))) }

        var cursor = now
        if let current {
            cursor = now.addingTimeInterval(Double(NDayCheck.minutes(current)) * 60)
            add(.now(title: current.title, until: cursor))
        }
        var events = events(now: now)
        var tasks = Array(next.prefix(6))
        let end = dayEnd(now)
        while (!events.isEmpty || !tasks.isEmpty) && rows.count < 11 && cursor < end {
            let event = events.first
            let leave = event.map { $0.start.addingTimeInterval(-Double($0.travel) * 60) }
            if let task = tasks.first {
                let minutes = NDayCheck.minutes(task)
                if leave == nil || cursor.addingTimeInterval(Double(minutes) * 60) <= leave! {
                    add(.task(id: task.id, title: task.title, start: cursor, minutes: minutes))
                    cursor = cursor.addingTimeInterval(Double(minutes) * 60)
                    tasks.removeFirst()
                    continue
                }
            }
            guard let event, let leave else { break }
            let free = Int(leave.timeIntervalSince(cursor) / 60)
            if free >= 10 {
                add(.gap(minutes: free, until: leave, label: event.travel > 0 ? "bis zum Losgehen" : "bis „\(event.title)“"))
            }
            add(.event(title: event.title, start: event.start, end: event.end,
                       leave: event.travel > 0 ? leave : nil, travel: event.travel))
            cursor = max(cursor, event.end)
            events.removeFirst()
        }
        if cursor < end, !rows.isEmpty { add(.end(time: end)) }
        return rows
    }
}

struct NThreadView: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var apple = NAppleCalendar.shared
    @Environment(\.nPalette) private var p
    let current: TaskItem?
    let next: [TaskItem]
    var openTask: (UUID) -> Void
    @State private var clock = Date()

    var body: some View {
        let rows = NThreadPlan.rows(current: current, next: next, now: clock)
        let left = max(0, Int(NThreadPlan.dayEnd(clock).timeIntervalSince(clock) / 60))
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Dein Thread").font(.system(size: 17, weight: .semibold)).foregroundStyle(p.ink)
                Spacer()
                if left > 0 {
                    Text("noch \(NDayCheck.text(left)) bis Feierabend")
                        .font(.system(size: 13)).foregroundStyle(p.sub)
                }
            }
            .padding(.horizontal, 4)
            if rows.isEmpty {
                Text("Heute ist alles erledigt oder noch nichts geplant. Ein ruhiger Faden.")
                    .font(.system(size: 15)).foregroundStyle(p.sub)
                    .padding(.horizontal, 4)
            } else {
                VStack(spacing: 0) {
                    ForEach(rows) { row in line(row, last: row.id == rows.last?.id) }
                }
                .padding(.vertical, 14).padding(.horizontal, 14)
                .background(p.card, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { clock = $0 }
    }

    // MARK: Zeilen

    @ViewBuilder private func line(_ row: NThreadRow, last: Bool) -> some View {
        switch row.kind {
        case .done(let title, let time):
            item(rail: .knot(filled: true, glow: false), height: 34, solid: true, last: last) {
                HStack {
                    Text(title).font(.system(size: 15)).foregroundStyle(p.sub).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(NFormat.time(time)).font(.system(size: 13)).monospacedDigit().foregroundStyle(p.faint)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Erledigt um \(NFormat.time(time)): \(title)")
        case .now(let title, let until):
            item(rail: .knot(filled: true, glow: true), height: 46, solid: false, last: last) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Jetzt · bis ca. \(NFormat.time(until))").font(.system(size: 12, weight: .bold)).foregroundStyle(p.accent2)
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                }
            }
        case .gap(let minutes, let until, let label):
            item(rail: .none, height: min(110, max(34, CGFloat(minutes) * 0.8)), solid: false, last: last) {
                Label("\(NDayCheck.text(minutes)) Platz \(label) (\(NFormat.time(until)))", systemImage: "clock")
                    .font(.system(size: 13)).foregroundStyle(p.sub).lineLimit(2)
            }
        case .event(let title, let start, let end, let leave, let travel):
            let minutes = max(15, Int(end.timeIntervalSince(start) / 60))
            let h = min(120, max(56, CGFloat(minutes) * 0.7))
            item(rail: .block(height: h - 8), height: h, solid: false, last: last) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(NFormat.time(start)) · \(title)").font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Text(leave.map { "Losgehen um \(NFormat.time($0)) · \(travel) Min. Weg" } ?? "bis \(NFormat.time(end))")
                        .font(.system(size: 13)).opacity(0.75).lineLimit(1)
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: h - 8, alignment: .leading)
                .padding(.horizontal, 14)
                .background(NAnchorColor.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        case .task(let id, let title, let start, let minutes):
            item(rail: .knot(filled: false, glow: false), height: 46, solid: false, last: last) {
                Button { openTask(id) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title).font(.system(size: 15, weight: .medium)).foregroundStyle(p.ink).lineLimit(1)
                            Text("ca. \(NFormat.time(start)) · \(minutes) Min.").font(.system(size: 12)).foregroundStyle(p.sub)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(p.faint)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        case .end(let time):
            item(rail: .knot(filled: false, glow: false), height: 30, solid: false, last: true) {
                Text("Feierabend · \(NFormat.time(time))").font(.system(size: 13)).foregroundStyle(p.faint)
            }
        }
    }

    private enum Rail { case knot(filled: Bool, glow: Bool), block(height: CGFloat), none }

    private func item<C: View>(rail: Rail, height: CGFloat, solid: Bool, last: Bool, @ViewBuilder content: () -> C) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                // Der Faden: bis "Jetzt" durchgezogen in Orange, danach gestrichelt.
                if !last || solid {
                    Path { path in
                        path.move(to: CGPoint(x: 11, y: 0))
                        path.addLine(to: CGPoint(x: 11, y: height))
                    }
                    .stroke(solid ? AnyShapeStyle(NAnchorColor.orange) : AnyShapeStyle(p.faint.opacity(0.7)),
                            style: StrokeStyle(lineWidth: solid ? 3 : 2, lineCap: .round, dash: solid ? [] : [4, 5]))
                }
                switch rail {
                case .knot(let filled, let glow):
                    if glow {
                        NOrb(size: 20, glow: 0.9)
                    } else if filled {
                        Circle().fill(NAnchorColor.orange).frame(width: 12, height: 12)
                    } else {
                        Circle().strokeBorder(p.faint, lineWidth: 2).background(Circle().fill(p.card)).frame(width: 13, height: 13)
                    }
                case .block(let h):
                    Capsule().fill(NAnchorColor.ink).frame(width: 14, height: h)
                case .none:
                    EmptyView()
                }
            }
            .frame(width: 22, height: height)
            content()
        }
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
    }
}

// MARK: - Abend: der Tag als Faden mit Knoten

struct NThreadArt: View {
    let times: [Date]      // Zeitpunkte der erledigten Dinge
    var highlight: Int? = nil
    @State private var drawn: CGFloat = 0

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let points = knotPoints(w: w, h: h)
            ZStack {
                path(w: w, h: h)
                    .trim(from: 0, to: drawn)
                    .stroke(NAnchorColor.orange, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                ForEach(Array(points.enumerated()), id: \.offset) { pair in
                    let big = pair.offset == highlight
                    Circle().fill(Color(red: 1, green: 0.69, blue: 0.56))
                        .frame(width: big ? 22 : 14, height: big ? 22 : 14)
                        .background(Circle().fill(NAnchorColor.orangeB.opacity(big ? 0.3 : 0)).frame(width: 42, height: 42))
                        .position(pair.element)
                        .opacity(drawn >= CGFloat(pair.offset + 1) / CGFloat(points.count + 1) ? 1 : 0)
                        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: drawn)
                }
            }
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.6)) { drawn = 1 } }
        .accessibilityElement()
        .accessibilityLabel("Der Faden des Tages mit \(times.count) Knoten")
    }

    private func y(_ x: CGFloat, w: CGFloat, h: CGFloat) -> CGFloat {
        h * 0.5 + sin(x / w * .pi * 2.6 + 0.6) * h * 0.32
    }

    private func path(w: CGFloat, h: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: -8, y: y(-8, w: w, h: h)))
            var x: CGFloat = -8
            while x <= w + 8 { p.addLine(to: CGPoint(x: x, y: y(x, w: w, h: h))); x += 4 }
        }
    }

    private func knotPoints(w: CGFloat, h: CGFloat) -> [CGPoint] {
        guard !times.isEmpty else { return [] }
        let cal = Calendar.current
        let start = cal.date(bySettingHour: 6, minute: 0, second: 0, of: times[0]) ?? times[0]
        let span: Double = 17 * 3600
        return times.map { t in
            let f = min(1, max(0, t.timeIntervalSince(start) / span))
            let x = 16 + CGFloat(f) * (w - 32)
            return CGPoint(x: x, y: y(x, w: w, h: h))
        }
    }
}
