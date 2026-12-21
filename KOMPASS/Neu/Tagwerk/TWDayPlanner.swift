import Foundation

// 4.1 Fusion: Tagesplaner aus Tagwerk 2.3.0.
// Verteilt Aufgaben in die freien Fenster zwischen festen Ankern: kurze Sachen in kleine Lücken,
// Großes in lange, mit Puffer und Wegen.
// Neu gegenüber Tagwerk: Fahrtketten. Reicht die Zeit nicht für den Weg nach Hause und wieder los,
// geht es direkt vom Anker davor weiter, ohne Fertigmachen zu Hause.

/// Eine Aufgabe, wie der Planer sie sieht.
struct TWPlanItem: Identifiable, Hashable {
    var id: UUID
    var title: String
    var minutes: Int
    /// Feste Uhrzeit (Minute des Tages), sonst nil
    var minute: Int? = nil
    var important = false
}

struct TWPlannedTask: Identifiable, Hashable {
    var id: UUID
    var title: String
    var start: Int
    var minutes: Int
}

struct TWFreeWindow: Identifiable, Hashable {
    var id: Int { start }
    var start: Int
    var end: Int
    var tasks: [TWPlannedTask] = []
    var length: Int { end - start }
    var used: Int { tasks.reduce(0) { $0 + $1.minutes } }
    var rest: Int { length - used }
}

enum TWTimelineKind: Hashable {
    case anchor(TWDayAnchor)
    /// Aufbruch. chained = direkt vom Anker davor, nicht von zu Hause
    case leave(TWDayAnchor, at: Int, chained: Bool)
    case fixed(TWPlanItem)
    case window(TWFreeWindow)
}

struct TWTimelineRow: Identifiable, Hashable {
    var id: String
    var minute: Int
    var kind: TWTimelineKind
}

struct TWDayPlan {
    var rows: [TWTimelineRow] = []
    var windows: [TWFreeWindow] = []
    var unplaced: [TWPlanItem] = []
    var nextAnchor: TWDayAnchor? = nil
}

enum TWDayPlanner {
    /// Welche Anker direkt vom Anker davor angefahren werden (Schlüssel: id des späteren Ankers).
    static func chains(_ anchors: [TWDayAnchor], prep: Int) -> [String: TWDayAnchor] {
        let away = anchors.filter { !$0.optional && !$0.hidden && $0.travel > 0 }.sorted { $0.minute < $1.minute }
        var out: [String: TWDayAnchor] = [:]
        for (i, a) in away.enumerated() where i > 0 {
            let prev = away[i - 1]
            // Heimweg vom vorigen Anker, dann Fertigmachen und Weg hierher: passt das nicht, wird gekettet.
            let homeAt = prev.end + prev.drive
            let leaveHome = a.minute - a.travel - prep
            if leaveHome < homeAt && prev.end <= a.minute { out[a.id] = prev }
        }
        return out
    }

    static func plan(anchors all: [TWDayAnchor],
                     fixed: [TWPlanItem],
                     flexible: [TWPlanItem],
                     buffer: Double,
                     prep: Int,
                     from start: Int,
                     to end: Int,
                     now: Int?) -> TWDayPlan {
        let anchors = all.filter { !$0.hidden }
        let chained = chains(anchors, prep: prep)
        let chainedFrom = Set(chained.values.map(\.id))

        // Belegte Zeiten
        var busy: [(Int, Int)] = []
        for a in anchors where !a.optional {
            let before: Int
            if let prev = chained[a.id] {
                before = a.minute - prev.end
            } else {
                before = a.travel > 0 ? a.travel + prep : 0
            }
            // Geht es danach direkt weiter, zählt kein Heimweg.
            let back = (a.travel > 0 && !chainedFrom.contains(a.id)) ? a.drive : 0
            busy.append((a.minute - before, a.end + back))
        }
        for t in fixed {
            if let m = t.minute { busy.append((m, m + max(t.minutes, 15))) }
        }
        busy.sort { $0.0 < $1.0 }
        var merged: [(Int, Int)] = []
        for b in busy {
            if let last = merged.last, b.0 <= last.1 {
                merged[merged.count - 1].1 = max(last.1, b.1)
            } else {
                merged.append(b)
            }
        }

        // Freie Fenster
        var windows: [TWFreeWindow] = []
        var cursor = start
        for b in merged {
            if b.0 - cursor >= 10 && b.0 > start { windows.append(TWFreeWindow(start: max(cursor, start), end: min(b.0, end))) }
            cursor = max(cursor, b.1)
            if cursor >= end { break }
        }
        if end - cursor >= 10 { windows.append(TWFreeWindow(start: max(cursor, start), end: end)) }
        windows = windows.filter { $0.length >= 10 }

        // Aufgaben verteilen: Wichtiges zuerst, dann Großes vor Kleinem, jeweils ins kleinste passende Fenster
        let order = flexible.sorted { a, b in
            if a.important != b.important { return a.important }
            return a.minutes > b.minutes
        }
        var unplaced: [TWPlanItem] = []
        var placements: [Int: [TWPlanItem]] = [:]
        var rest = windows.map { $0.length }
        for t in order {
            let need = Int((Double(max(t.minutes, 5)) * buffer).rounded(.up))
            var best: Int? = nil
            for (i, r) in rest.enumerated() where r >= need {
                if best == nil || r < rest[best!] { best = i }
            }
            if let i = best {
                rest[i] -= need
                placements[i, default: []].append(t)
            } else {
                unplaced.append(t)
            }
        }
        for i in windows.indices {
            var c = windows[i].start
            let list = (placements[i] ?? []).sorted { a, b in
                if a.important != b.important { return a.important }
                return a.minutes < b.minutes
            }
            for t in list {
                let need = Int((Double(max(t.minutes, 5)) * buffer).rounded(.up))
                windows[i].tasks.append(TWPlannedTask(id: t.id, title: t.title, start: c, minutes: need))
                c += need
            }
        }

        // Zeitstrahl
        var rows: [TWTimelineRow] = []
        for a in anchors {
            if a.travel > 0 && !a.optional {
                if let prev = chained[a.id] {
                    let at = max(prev.end, a.minute - a.travel)
                    rows.append(TWTimelineRow(id: "leave-\(a.id)", minute: at, kind: .leave(a, at: at, chained: true)))
                } else {
                    let at = a.minute - a.travel - prep
                    rows.append(TWTimelineRow(id: "leave-\(a.id)", minute: at, kind: .leave(a, at: at, chained: false)))
                }
            }
            rows.append(TWTimelineRow(id: "a-\(a.id)", minute: a.minute, kind: .anchor(a)))
        }
        for t in fixed {
            rows.append(TWTimelineRow(id: "f-\(t.id)", minute: t.minute ?? 0, kind: .fixed(t)))
        }
        for w in windows {
            rows.append(TWTimelineRow(id: "w-\(w.start)", minute: w.start, kind: .window(w)))
        }
        rows.sort { $0.minute < $1.minute }

        let next = anchors.filter { a in
            if a.optional { return false }
            guard let now else { return true }
            return a.minute > now
        }.min { $0.minute < $1.minute }

        return TWDayPlan(rows: rows, windows: windows, unplaced: unplaced, nextAnchor: next)
    }
}
