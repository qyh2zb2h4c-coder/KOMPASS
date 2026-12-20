import Foundation

// 4.1 Fusion: Textparser aus Tagwerk 2.3.0 (Regeln, laufen immer, auch ohne KI).
// Wird in Phase 3 von "Mehrere Gedanken auf einmal" genutzt, zusammen mit Anchors KI.

/// Art eines erkannten Eintrags.
enum TWKind: String, Codable, CaseIterable, Identifiable {
    case aufgabe, termin, besorgung, gedanke
    var id: String { rawValue }
    var label: String {
        switch self {
        case .aufgabe: return "Aufgabe"
        case .termin: return "Termin"
        case .besorgung: return "Besorgung"
        case .gedanke: return "Gedanke"
        }
    }
    var next: TWKind {
        let all = TWKind.allCases
        let i = all.firstIndex(of: self) ?? 0
        return all[(i + 1) % all.count]
    }
}
/// Kleine Regex-Hilfe ohne Swift-Regex-Literale.
enum TWRx {
    static func match(_ pattern: String, in text: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var out: [String] = []
        for i in 0..<m.numberOfRanges {
            let r = m.range(at: i)
            out.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        return out
    }
    /// Alle Treffer, jeweils mit Gruppen
    static func all(_ pattern: String, in text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }
    /// Position des ersten Treffers
    static func position(_ pattern: String, in text: String) -> Int? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        return re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length))?.range.location
    }
    static func test(_ pattern: String, _ text: String) -> Bool {
        match(pattern, in: text) != nil
    }
    static func replace(_ pattern: String, in text: String, with tpl: String = "") -> String {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        let ns = text as NSString
        return re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length), withTemplate: tpl)
    }
    static func split(_ pattern: String, _ text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [text] }
        let ns = text as NSString
        var parts: [String] = []
        var last = 0
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            parts.append(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
            last = m.range.location + m.range.length
        }
        parts.append(ns.substring(from: last))
        return parts
    }
}

/// Liest Uhrzeiten aus einem Betreff wie „Friseur 14:30“ oder „Arzt um 9 Uhr“.
enum TWTitleTime {
    static func minute(in title: String) -> Int? {
        let t = title.lowercased()
        let patterns = [
            "\\b([01]?\\d|2[0-3])[:.]([0-5]\\d)\\b",
            "\\b(?:um|ab|gegen)\\s+([01]?\\d|2[0-3])\\s*(?:uhr|h)?\\b",
            "\\b([01]?\\d|2[0-3])\\s*(?:uhr|h)\\b"
        ]
        for p in patterns {
            if let m = TWRx.match(p, in: t), let h = Int(m[1]) {
                let mm = m.count > 2 ? Int(m[2]) ?? 0 : 0
                return h * 60 + mm
            }
        }
        return nil
    }

    /// Betreff ohne Uhrzeit, für eine ruhige Anzeige.
    static func cleaned(_ title: String) -> String {
        var t = TWRx.replace("\\b(um|ab|gegen)\\s+([01]?\\d|2[0-3])([:.][0-5]\\d)?\\s*(uhr|h)?\\b", in: title)
        t = TWRx.replace("\\b([01]?\\d|2[0-3])[:.]([0-5]\\d)\\s*(uhr|h)?\\b", in: t)
        t = TWRx.replace("\\b([01]?\\d|2[0-3])\\s*(uhr|h)\\b", in: t)
        t = TWRx.replace("\\s{2,}", in: t, with: " ")
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " -–,:"))
        return t.isEmpty ? title : t
    }
}

/// Ein erkannter Eintrag aus „Kopf leeren“.
struct TWThoughtItem: Identifiable, Hashable {
    var id = UUID()
    var title: String
    var kind: TWKind
    var when: String?
    var questions: [String]
    var source: String
    /// Ausflug: Halte in dieser Reihenfolge
    var stops: [TWTripStop] = []
    var withKid = false
}

/// Regel-Parser: läuft immer, auch ohne Apple Intelligence.
enum TWThoughtParser {
    static func cap(_ s: String) -> String {
        guard let f = s.first else { return s }
        return String(f).uppercased() + s.dropFirst()
    }

    static func shorten(_ s: String, _ n: Int) -> String {
        s.count > n ? String(s.prefix(n - 3)) + " …" : s
    }

    /// Nur nach Sätzen trennen (wenn die KI aus ist).
    static func sentences(_ text: String) -> [TWThoughtItem] {
        let clean = text.replacingOccurrences(of: "„", with: "").replacingOccurrences(of: "“", with: "").replacingOccurrences(of: "\"", with: "")
        return TWRx.split("[.!?\\n]+", clean)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 2 }
            .map { TWThoughtItem(title: cap(shorten($0, 60)), kind: .gedanke, when: nil, questions: [], source: $0) }
    }

    /// „jetzt gleich“, „sofort“: es geht gleich los
    static let nowPattern = "\\b(jetzt gleich|gleich jetzt|jetzt sofort|sofort|gleich los|jetzt los|gleich mit|jetzt mit|jetzt)\\b"

    /// „heute Morgen“ ist heute, nicht morgen.
    static func normalizeDay(_ s: String) -> String {
        TWRx.replace("\\bheute\\s+(morgen|früh|frueh)\\b", in: s.lowercased(), with: "heute vormittag")
    }

    static func whenLabel(_ low0: String) -> String? {
        let low = normalizeDay(low0)
        if let m = TWRx.match("(?:um|ab|gegen)\\s+(\\d{1,2})(?:[:.](\\d{2}))?\\s*(?:uhr)?", in: low)
            ?? TWRx.match("\\b(\\d{1,2})[:.](\\d{2})\\b", in: low)
            ?? TWRx.match("\\b(\\d{1,2})\\s*uhr\\b", in: low) {
            let mm = (m.count > 2 && !m[2].isEmpty) ? m[2] : "00"
            if low.contains("übermorgen") { return "Übermorgen \(m[1]):\(mm)" }
            return (TWRx.test("\\bmorgen\\b", low) ? "Morgen " : "Heute ") + "\(m[1]):\(mm)"
        }
        if TWRx.test(TWThoughtParser.nowPattern, low) { return "Jetzt gleich" }
        if low.contains("heute abend") { return "Heute Abend" }
        if low.contains("morgen früh") { return "Morgen früh" }
        if low.contains("übermorgen") { return "Übermorgen" }
        if TWRx.test("\\bmorgen\\b", low) { return "Morgen" }
        if TWRx.test("\\bheute\\b", low) { return "Heute" }
        if TWRx.test("\\bwochenende\\b", low) { return "Wochenende" }
        return nil
    }

    static let chores: [(String, String)] = [
        ("bad", "Bad putzen"), ("küche", "Küche aufräumen"), ("wäsche", "Wäsche machen"),
        ("müll", "Müll rausbringen"), ("staubsaugen", "Staubsaugen"), ("keller", "Keller aufräumen"),
        ("spülmaschine", "Spülmaschine ausräumen"), ("auto", "Auto waschen")
    ]

    static func parse(_ text: String) -> [TWThoughtItem] {
        let clean = text.replacingOccurrences(of: "„", with: "").replacingOccurrences(of: "“", with: "").replacingOccurrences(of: "\"", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }
        let pieces = TWRx.split("[.,;!?\\n]+|\\s(?:und dann|und|aber|dann|außerdem|sowie)\\s", clean)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 2 }
        let fill = "^(und\\s+|dann\\s+|außerdem\\s+|aber\\s+)*(ich\\s+)?(muss|müsste|sollte|soll|wollte|will|möchte|hab|habe|darf)?\\s*(ich\\s+)?((noch|ja|auch|mal|unbedingt|endlich)\\s+)*"
        var out: [TWThoughtItem] = []
        for raw in pieces {
            let low = raw.lowercased()
            var t = TWRx.replace(fill, in: raw).trimmingCharacters(in: .whitespaces)
            let when = whenLabel(low)
            t = TWRx.replace("\\b(heute abend|heute|morgen früh|übermorgen|morgen|am wochenende)\\b", in: t)
            t = TWRx.replace("\\b(um|ab|gegen)\\s+\\d{1,2}([:.]\\d{2})?\\s*(uhr)?", in: t)
            t = TWRx.replace("\\s{2,}", in: t, with: " ").trimmingCharacters(in: .whitespaces)
            var kind: TWKind = .gedanke
            var q: [String] = []
            var title = t
            let appt = TWRx.match("termin\\s+(?:beim|bei der|bei|zum|zur)\\s+([\\wäöüß-]+)", in: low)
                ?? TWRx.match("\\b(zahnarzt|arzt|friseur|elternabend|physio|tierarzt|kinderarzt)\\b", in: low)
            if appt != nil || TWRx.test("\\btermin\\b", low) {
                kind = .termin
                title = appt.map { cap($0[1]) + "-Termin" } ?? cap(t)
                if when == nil || !(when ?? "").contains(":") { q.append(when == nil ? "Wann genau?" : "Uhrzeit?") }
            } else if TWRx.test("\\b(holen|kaufen|besorgen|abholen|bestellen)\\b", low) || TWRx.test("\\b(baumarkt|apotheke|supermarkt|drogerie|einkauf|einkaufen)\\b", low) {
                kind = .besorgung
                if let shop = TWRx.match("aus (?:dem|der) ([\\wäöüß-]+)", in: low), TWRx.test("\\b(was|etwas|irgendwas)\\b", low) {
                    title = cap(shop[1])
                    q.append("Was genau?")
                } else {
                    title = cap(TWRx.replace("^(ein|eine|einen|noch)\\s+", in: t))
                }
                if low.contains("geschenk") { q.append("Für wen, bis wann?") }
            } else if let c = chores.first(where: { low.contains($0.0) }), TWRx.test("\\b(an|steht|muss|machen|putzen|aufräumen)\\b", low) {
                kind = .aufgabe
                title = c.1
            } else if TWRx.test("\\b(anrufen|zahlen|bezahlen|überweisen|putzen|aufräumen|schreiben|antworten|erledigen|machen|reparieren|sortieren|waschen|packen|kündigen|buchen)\\b", low) {
                kind = .aufgabe
                title = cap(t)
            } else {
                kind = .gedanke
                title = cap(t)
                q.append("Unsicher, als Gedanke gemerkt")
            }
            out.append(TWThoughtItem(title: shorten(title, 48), kind: kind, when: when, questions: q, source: raw))
        }
        return out
    }

    /// Wandelt eine Zeitangabe in Tag und Minute um.
    static func resolve(_ when: String?, now: Date = Date()) -> (day: Date?, minute: Int?, label: String?) {
        guard let when, !when.isEmpty else { return (nil, nil, nil) }
        let cal = Calendar.twGerman
        let low = normalizeDay(when)
        let today = cal.startOfDay(for: now)
        var day: Date? = nil
        if low.contains("übermorgen") { day = cal.date(byAdding: .day, value: 2, to: today) }
        else if low.contains("morgen") { day = cal.date(byAdding: .day, value: 1, to: today) }
        else if low.contains("heute") { day = today }
        else if low.contains("wochenende") { day = TWTime.next(weekday: 7, onOrAfter: today, cal: cal) }
        var minute = TWTitleTime.minute(in: low)
        // „Jetzt gleich“: Ankunft in etwa einer halben Stunde, Anchor rechnet die Fahrt dann live
        if minute == nil && TWRx.test(nowPattern, low) {
            day = today
            let m = TWTime.minuteOfDay(now) + 25
            minute = min(((m + 4) / 5) * 5, 23 * 60 + 55)
        }
        if day == nil && minute != nil { day = today }
        var label: String? = nil
        if minute == nil {
            if low.contains("abend") { label = "Abends" }
            else if low.contains("früh") { label = "Früh" }
        }
        return (day, minute, label)
    }
}

/// Erkennt einen Ausflug: „erst zu IKEA in Fürth, danach zu Selgros“ wird EIN Eintrag mit zwei Halten,
/// und was man dort kauft, gehört zum jeweiligen Halt.
enum TWTripParser {
    private static let notPlaces: Set<String> = [
        "hause", "haus", "fuß", "fuss", "mir", "dir", "ihm", "ihr", "uns", "euch", "ende", "schluss", "beispiel",
        "arbeit", "schule", "krippe", "kita", "bett", "spät", "früh", "mittag", "abend", "morgen", "zeit", "viel",
        "wenig", "hilfe", "besuch", "anfang", "essen", "tisch", "glück", "dem", "der", "den", "die", "das", "einem", "einer",
        "küche", "bad", "badewanne", "keller", "garten", "wohnzimmer", "kinderzimmer", "dusche", "stadt", "ruhe", "pause"
    ]

    static let goVerbs = "\\b(fahren|fahre|fährt|hinfahren|rausfahren|losfahren|gehen|gehe|geh|gehst|laufen)\\b"
    static let buyVerbs = "(besorgen|kaufen|einkaufen|holen|abholen|erledigen|bestellen|tauschen|umtauschen|zurückgeben|mitnehmen)"

    static func detect(_ text: String, kidName: String?) -> TWThoughtItem? {
        let clean = text.replacingOccurrences(of: "„", with: "").replacingOccurrences(of: "“", with: "").replacingOccurrences(of: "\"", with: "")
        let sentences = TWRx.split("[.!?\\n]+", clean).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var stops: [TWTripStop] = []
        var used: [String] = []
        // Auch „und danach …“ ist ein neuer Abschnitt
        let parts = sentences.flatMap { TWRx.split(",?\\s+(?=(?:und\\s+)?(?:danach|dann|anschließend|im anschluss)\\b)", $0) }
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let re = try? NSRegularExpression(pattern: "\\b(zu|zum|zur|nach|ins|in\\s+die|in\\s+den|in\\s+das)\\s+([\\w&'-]{2,}(?:\\s+[\\w&'-]+)?)", options: [.caseInsensitive]) else { return nil }
        for s in parts {
            var found: [(pos: Int, end: Int, stop: TWTripStop)] = []
            let ns = s as NSString
            for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                let prep = ns.substring(with: m.range(at: 1)).lowercased()
                var cand = ns.substring(with: m.range(at: 2))
                var end = m.range.location + m.range.length
                let words = cand.split(separator: " ").map(String.init)
                // Zweites Wort nur behalten, wenn es großgeschrieben und kein Verb ist
                if words.count > 1, words[1].first?.isLowercase == true || TWRx.test("^(fahren|gehen|laufen|fahre|gehe)$", words[1]) {
                    cand = words[0]
                    end = m.range(at: 2).location + (words[0] as NSString).length
                }
                let low = cand.lowercased()
                let first = cand.first.map { String($0) } ?? ""
                if notPlaces.contains(low) { continue }
                if let k = kidName?.lowercased(), !k.isEmpty, low == k { continue }
                // „zu besorgen“: kleingeschriebene Verben sind keine Orte
                if first == first.lowercased() && TWRx.test("(en|ern|eln)$", low) { continue }
                // „in die Ikea nach Fürth“: nach + Stadt direkt hinter einem Ort gehört zum Ort
                if prep == "nach", let last = found.last,
                   ns.substring(with: NSRange(location: last.end, length: max(0, m.range.location - last.end))).trimmingCharacters(in: .whitespaces).isEmpty {
                    found[found.count - 1].stop.place += " " + TWThoughtParser.cap(cand)
                    found[found.count - 1].end = end
                    continue
                }
                var name = TWThoughtParser.cap(cand)
                if let city = TWRx.match("\\bin\\s+([\\wäöüß-]{3,})", in: s), city[1].first?.isUppercase == true,
                   !["Der", "Die", "Den", "Dem", "Das"].contains(city[1]),
                   city[1].lowercased() != low, !name.contains(city[1]) {
                    name += " " + city[1]
                }
                found.append((m.range.location, end, TWTripStop(place: name, minutes: 30)))
            }
            if found.isEmpty { continue }
            used.append(s)
            // Was dort erledigt wird: „um zwei Eulen zu besorgen“ oder „und muss noch zwei Eulen besorgen“
            let purposes = [
                "\\bum\\s+(?!\\d)(?:noch\\s+|dort\\s+|da\\s+)?(.+?)\\s+zu\\s+" + buyVerbs + "\\b",
                "\\bund\\s+(?:muss\\s+|will\\s+|möchte\\s+|soll\\s+|werde\\s+|würde\\s+)?(?:ich\\s+|wir\\s+)?(?:dort\\s+|da\\s+|noch\\s+)*(.+?)\\s+(?:zu\\s+)?" + buyVerbs + "\\b"
            ]
            // Nur im Text hinter dem jeweiligen Ort suchen, bis zum nächsten Ort
            for idx in found.indices {
                let from = found[idx].end
                let to = idx + 1 < found.count ? found[idx + 1].pos : ns.length
                guard to > from else { continue }
                let seg = ns.substring(with: NSRange(location: from, length: to - from))
                for pat in purposes {
                    guard found[idx].stop.todo.isEmpty, let p = TWRx.match(pat, in: seg) else { continue }
                    let what = p[1].trimmingCharacters(in: .whitespaces)
                    if !what.isEmpty && !TWRx.test(goVerbs, what) {
                        found[idx].stop.todo = TWThoughtParser.cap(what)
                    }
                }
            }
            for f in found where !stops.contains(where: { $0.place.lowercased() == f.stop.place.lowercased() }) {
                stops.append(f.stop)
            }
        }
        let low = clean.lowercased()
        guard stops.count >= 2 || (stops.count == 1 && TWRx.test(goVerbs, low)) else { return nil }
        let when = TWThoughtParser.whenLabel(low)
        var trip = TWThoughtItem(title: "", kind: .besorgung, when: when, questions: [], source: used.joined(separator: ". "),
                               stops: stops, withKid: kidAlong(low, kidName: kidName))
        finish(&trip, text: low)
        return trip
    }

    static func kidAlong(_ low: String, kidName: String?) -> Bool {
        if let k = kidName?.lowercased(), !k.isEmpty, low.contains(k), TWRx.test("mitnehm|\\bmit\\b|dabei", low) { return true }
        return TWRx.test("\\b(kind|kleine|kleinen|tochter|sohn|baby)\\b.*\\b(mit|mitnehm\\w*|dabei)\\b|\\bmit\\s+(der|dem|meiner|meinem)\\s+(kleinen|tochter|sohn|kind|baby)\\b", low)
    }

    /// Titel, Art und Rückfragen eines Ausflugs passend setzen.
    static func finish(_ trip: inout TWThoughtItem, text low: String) {
        var seen = Set<String>()
        trip.stops = trip.stops.filter { seen.insert($0.place.lowercased()).inserted }
        if (trip.when ?? "").isEmpty || !((trip.when ?? "").contains(":") || (trip.when ?? "").lowercased().contains("jetzt")) {
            if TWRx.test(TWThoughtParser.nowPattern, low) { trip.when = "Jetzt gleich" }
        }
        let timed = (trip.when ?? "").contains(":") || (trip.when ?? "").lowercased().contains("jetzt")
        trip.kind = timed ? .termin : .besorgung
        trip.questions = trip.questions.filter { !["Uhrzeit?", "Wann?", "Wann genau?"].contains($0) }
        if !timed { trip.questions.append(trip.when == nil ? "Wann?" : "Uhrzeit?") }
        trip.title = TWThoughtParser.shorten(trip.stops.map(\.place).joined(separator: ", dann "), 60)
    }

    /// Fasst alles zu EINEM Ausflug zusammen: mehrere erkannte Ausflüge werden Halte eines Ausflugs,
    /// Einkäufe hängen am Halt davor, Einzelteile wie „mit Kind“ oder „Zu Hause bleiben“ fallen weg.
    static func merge(_ text: String, items: [TWThoughtItem], kidName: String?) -> [TWThoughtItem] {
        let low = TWThoughtParser.normalizeDay(text)
        var list = items
        if !list.contains(where: { !$0.stops.isEmpty }) {
            guard let trip = detect(text, kidName: kidName) else { return items }
            // Ausflug an die Stelle des ersten Teils setzen, der einen seiner Orte nennt
            let at = list.firstIndex { mentionsStop($0, trip) } ?? 0
            list = list.filter { !mentionsStop($0, trip) }
            list.insert(trip, at: min(at, list.count))
        }
        var out: [TWThoughtItem] = []
        var trip: TWThoughtItem? = nil
        var tripAt = 0
        var current = 0
        var before: [TWThoughtItem] = []
        for it in list {
            if !it.stops.isEmpty {
                if var t = trip {
                    for s in it.stops where !t.stops.contains(where: { $0.place.lowercased() == s.place.lowercased() }) {
                        t.stops.append(s)
                    }
                    t.withKid = t.withKid || it.withKid
                    if t.when == nil || !(t.when ?? "").contains(":") { t.when = it.when ?? t.when }
                    t.source += " " + it.source
                    current = max(0, t.stops.count - 1)
                    trip = t
                } else {
                    var t = it
                    // Einkäufe, die vor dem ersten Ort genannt wurden, gehören zum ersten Halt
                    for b in before { attach(b, to: &t, stop: 0) }
                    out.removeAll { b in before.contains { $0.id == b.id } }
                    before = []
                    trip = t
                    tripAt = out.count
                    current = max(0, t.stops.count - 1)
                    out.append(it)
                }
                continue
            }
            if var t = trip {
                if isShopping(it) && sameDay(it, t) {
                    attach(it, to: &t, stop: current)
                    trip = t
                    continue
                }
                if isFragment(it, t, kidName: kidName) { continue }
            } else if isShopping(it) {
                before.append(it)
            }
            out.append(it)
        }
        guard var t = trip else { return items }
        if !t.withKid { t.withKid = kidAlong(low, kidName: kidName) }
        if t.when == nil { t.when = TWThoughtParser.whenLabel(low) }
        finish(&t, text: low)
        out[tripAt] = t
        return out
    }

    private static func attach(_ it: TWThoughtItem, to t: inout TWThoughtItem, stop i: Int) {
        guard t.stops.indices.contains(i) else { return }
        var what = TWRx.replace("\\s+(zu\\s+)?" + buyVerbs + "$", in: it.title.trimmingCharacters(in: .whitespaces))
        what = TWThoughtParser.cap(what.trimmingCharacters(in: .whitespaces))
        guard !what.isEmpty else { return }
        let key = what.lowercased().split(separator: " ").first { $0.count >= 4 }.map(String.init) ?? what.lowercased()
        if t.stops.contains(where: { $0.todo.lowercased().contains(key) }) { return }
        t.stops[i].todo = t.stops[i].todo.isEmpty ? what : t.stops[i].todo + ", " + what
    }

    private static func isShopping(_ it: TWThoughtItem) -> Bool {
        it.kind == .besorgung || TWRx.test("\\b" + buyVerbs + "\\b|\\beinkauf", (it.title + " " + it.source).lowercased())
    }

    /// Nicht anhängen, was ausdrücklich an einem anderen Tag ist.
    private static func sameDay(_ it: TWThoughtItem, _ t: TWThoughtItem) -> Bool {
        let a = (it.when ?? "").lowercased(), b = (t.when ?? "").lowercased()
        if a.isEmpty { return true }
        for w in ["übermorgen", "morgen", "wochenende"] where a.contains(w) != b.contains(w) { return false }
        return true
    }

    private static func mentionsStop(_ it: TWThoughtItem, _ trip: TWThoughtItem) -> Bool {
        let hay = (it.title + " " + it.source).lowercased()
        return trip.stops.contains { s in
            let w = s.place.lowercased().split(separator: " ").first.map(String.init) ?? ""
            return w.count >= 3 && hay.contains(w)
        }
    }

    private static func isFragment(_ it: TWThoughtItem, _ trip: TWThoughtItem, kidName: String?) -> Bool {
        let hay = (it.title + " " + it.source).lowercased()
        if TWRx.test("zu hause bleiben|daheim bleiben|mitnehmen", hay) && !trip.source.lowercased().contains("zu hause bleib") { return true }
        if mentionsStop(it, trip) && it.kind != .termin { return true }
        if let k = kidName?.lowercased(), !k.isEmpty, hay.contains(k), it.kind == .gedanke { return true }
        return false
    }
}
