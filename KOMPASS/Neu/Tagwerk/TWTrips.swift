import Foundation

// 4.1 Fusion: Ausflug-Rechnung, „Habe ich alles?“ und Kleidungs-Tipp aus Tagwerk 2.3.0.
// Ohne Bezug auf Tagwerks Aufgabentyp: Anchor reicht die nötigen Angaben direkt herein.

/// Was der Planer über einen Ausflug oder eine Besorgung wissen muss.
struct TWTripInfo: Hashable {
    var id: UUID
    var title: String
    /// Ankunft am ersten Halt, Minute des Tages
    var arrive: Int?
    var stops: [TWTripStop]
    var withKid: Bool
    var kidRide: TWKidRide?
    var isErrand: Bool
    /// Ohne Kind ist es eine Besorgung, mit Kind ein Ausflug.
    var wayLabel: String { withKid ? "Ausflug" : "Besorgung" }
}

/// Ein Halt mit errechneten Zeiten.
struct TWTripLeg: Identifiable, Hashable {
    var id: UUID { stop.id }
    var index: Int
    var stop: TWTripStop
    var drive: Int
    var live: Bool
    var arrive: Int
    var leave: Int
}

struct TWTripPlan: Hashable {
    /// Losfahren an der Haustür (ohne Fertigmachen)
    var leaveHome: Int
    var firstDrive: Int
    var firstLive: Bool
    var early: Int
    var kidBuffer: Int
    var legs: [TWTripLeg]
    var homeDrive: Int
    var homeAt: Int
    var lastLeave: Int
}

enum TWTripMath {
    static let early = 5
    static let kidBuffer = 10
    static let guessFirst = 20
    static let guessBetween = 15

    static func key(_ id: UUID, _ leg: Int, _ day: Date) -> String {
        "trip|\(id)|\(leg)|\(TWTime.dayKey(day))"
    }

    /// Zeitplan eines Ausflugs. Uhrzeit = Ankunft am ersten Halt.
    static func plan(_ t: TWTripInfo, day: Date, cache: [String: Int]) -> TWTripPlan? {
        guard let arrive0 = t.arrive, !t.stops.isEmpty else { return nil }
        let kid = t.withKid ? kidBuffer : 0
        let k0 = cache[key(t.id, 0, day)]
        let d0 = k0 ?? guessFirst
        var legs: [TWTripLeg] = []
        var prevLeave = 0
        for (i, s) in t.stops.enumerated() {
            if i == 0 {
                let leave = arrive0 + s.minutes + kid
                legs.append(TWTripLeg(index: 0, stop: s, drive: d0, live: k0 != nil, arrive: arrive0, leave: leave))
                prevLeave = leave
            } else {
                let c = cache[key(t.id, i, day)]
                let d = c ?? guessBetween
                let arrive = prevLeave + d
                let leave = arrive + s.minutes + kid
                legs.append(TWTripLeg(index: i, stop: s, drive: d, live: c != nil, arrive: arrive, leave: leave))
                prevLeave = leave
            }
        }
        let back = cache[key(t.id, t.stops.count, day)] ?? d0
        return TWTripPlan(leaveHome: arrive0 - d0 - early - kid, firstDrive: d0, firstLive: k0 != nil,
                          early: early, kidBuffer: kid, legs: legs, homeDrive: back,
                          homeAt: prevLeave + back, lastLeave: prevLeave)
    }
}

// MARK: - „Habe ich alles?“

struct TWPackItem: Hashable, Identifiable {
    var id: String { title }
    var title: String
    var note: String = ""
}

struct TWPackGroup: Identifiable {
    var id: String { title }
    var title: String
    var items: [TWPackItem]
}

enum TWPackList {
    static func groups(for t: TWTripInfo, prefs: TWPrefs, feels: Double?, errands: Int, memory: [String: [String]]) -> [TWPackGroup] {
        var out: [TWPackGroup] = []
        let kidName = (prefs.kidName?.isEmpty == false) ? prefs.kidName! : "dein Kind"
        let cold = feels.map { $0 < 10 } ?? isWinter
        if t.withKid {
            let ride = t.kidRide ?? prefs.kidRide ?? .wagen
            var items: [TWPackItem] = [
                TWPackItem(title: "Windeln und Feuchttücher"),
                TWPackItem(title: "Wechselkleidung, ein Satz"),
                TWPackItem(title: "Snack und Trinkflasche", note: "Ein halber Vormittag ohne Snack wird lang."),
                TWPackItem(title: "Schnuller oder Kuscheltier")
            ]
            switch ride {
            case .wagen: items.append(TWPackItem(title: cold ? "Kinderwagen mit Fußsack" : "Kinderwagen"))
            case .trage: items.append(TWPackItem(title: cold ? "Trage und Tragecover" : "Trage"))
            case .laufen: items.append(TWPackItem(title: "Buggy für den Rückweg", note: "Falls die Beine müde werden."))
            }
            if cold {
                items.append(TWPackItem(title: "Dicke Jacke im Autositz aus", note: "Gurt eng, Decke drüber. Beim Aussteigen wieder an."))
            }
            out.append(TWPackGroup(title: "Für \(kidName)", items: items))
        }
        var shop: [TWPackItem] = []
        let names = t.stops.map { ($0.place + " " + ($0.mapName ?? "")).lowercased() }
        let todos = t.stops.map { $0.todo.lowercased() }.joined(separator: " ")
        if names.contains(where: { $0.contains("selgros") }) {
            shop.append(TWPackItem(title: "Selgros-Kundenkarte", note: "Ohne Karte kein Einkauf bei Selgros."))
        }
        if names.contains(where: { $0.contains("metro") }) {
            shop.append(TWPackItem(title: "Metro-Kundenkarte"))
        }
        let isShopping = t.isErrand || TWRx.test("einkauf|besorg|kaufen|holen", todos)
            || names.contains(where: { TWRx.test("ikea|selgros|metro|markt|kaufland|edeka|rewe|aldi|lidl|netto|penny|dm|rossmann|baumarkt", $0) })
        if isShopping {
            shop.append(TWPackItem(title: "Einkaufstaschen oder Kiste"))
            if errands > 0 { shop.append(TWPackItem(title: "Einkaufsliste (\(errands) \(errands == 1 ? "Sache" : "Sachen"))", note: "Aus deinen Besorgungen in Anchor.")) }
        }
        if names.contains(where: { $0.contains("ikea") }) {
            shop.append(TWPackItem(title: "Maße und Fotos, falls etwas passen muss"))
        }
        if !shop.isEmpty { out.append(TWPackGroup(title: "Für den Einkauf", items: shop)) }

        var me: [TWPackItem] = []
        if (prefs.coldHands ?? true) && cold {
            me.append(TWPackItem(title: "Handschuhe und Handwärmer", note: "Hände warm halten, bevor sie kalt werden."))
        }
        me.append(TWPackItem(title: "Schlüssel, Handy, Geldbeutel"))
        out.append(TWPackGroup(title: "Für dich", items: me))

        var extra: [TWPackItem] = []
        for s in t.stops {
            for x in memory[memoryKey(s)] ?? [] where !extra.contains(where: { $0.title == x }) {
                extra.append(TWPackItem(title: x, note: "Gemerkt für \(s.displayName)"))
            }
        }
        if !extra.isEmpty { out.append(TWPackGroup(title: "Von dir ergänzt", items: extra)) }
        return out
    }

    static func memoryKey(_ s: TWTripStop) -> String {
        s.displayName.lowercased().trimmingCharacters(in: .whitespaces)
    }

    static var isWinter: Bool {
        let m = Calendar.twGerman.component(.month, from: Date())
        return m >= 11 || m <= 3
    }
}

// MARK: - Wetter und Kleidung

struct TWWeatherSummary: Hashable {
    var temp: Double
    /// Gefühlt, das Kälteste im Fenster
    var feels: Double
    var rainProb: Int
    var precip: Double
    var code: Int
    var wind: Double

    var rainy: Bool { rainProb >= 50 || precip >= 0.3 || TWWeatherText.isRain(code) }
    var snowy: Bool { TWWeatherText.isSnow(code) }
    var text: String { TWWeatherText.text(code) }
    var symbol: String { TWWeatherText.symbol(code) }
    var tempText: String { "\(Int(temp.rounded()))°" }
    var feelsText: String { "gefühlt \(Int(feels.rounded()))°" }
}

enum TWWeatherText {
    static func isRain(_ c: Int) -> Bool { (51...67).contains(c) || (80...82).contains(c) || c >= 95 }
    static func isSnow(_ c: Int) -> Bool { (71...77).contains(c) || (85...86).contains(c) }

    static func text(_ c: Int) -> String {
        switch c {
        case 0: return "Klar"
        case 1: return "Überwiegend klar"
        case 2: return "Teils bewölkt"
        case 3: return "Bewölkt"
        case 45, 48: return "Nebel"
        case 51...55: return "Nieselregen"
        case 56, 57: return "Gefrierender Niesel, glatt"
        case 61...65: return "Regen"
        case 66, 67: return "Gefrierender Regen, glatt"
        case 71...75: return "Schnee"
        case 77: return "Schneegriesel"
        case 80...82: return "Regenschauer"
        case 85, 86: return "Schneeschauer"
        case 95...99: return "Gewitter"
        default: return "Wechselhaft"
        }
    }

    static func symbol(_ c: Int) -> String {
        switch c {
        case 0, 1: return "sun.max.fill"
        case 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    /// Je höher, desto ungemütlicher. Für „schlimmstes Wetter im Fenster“.
    static func severity(_ c: Int) -> Int {
        if c >= 95 { return 9 }
        if (66...67).contains(c) || (56...57).contains(c) { return 8 }
        if isSnow(c) { return 7 }
        if (61...65).contains(c) || (80...82).contains(c) { return 6 }
        if (51...55).contains(c) { return 5 }
        if c == 45 || c == 48 { return 4 }
        return min(c, 3)
    }
}

/// Kleidungs-Tipp fürs Kind aus gefühlter Temperatur, Regen, Wind, Alter und wie es unterwegs ist.
struct TWWearAdvice {
    var layers: [String]
    var tips: [(String, String)]
    var carSeat: Bool
}

enum TWKidWear {
    static func months(_ birth: Date?, at date: Date = Date()) -> Int? {
        guard let birth else { return nil }
        return Calendar.twGerman.dateComponents([.month], from: birth, to: date).month
    }

    static func ageText(_ birth: Date?) -> String? {
        guard let m = months(birth) else { return nil }
        if m < 24 { return "\(m) Monate" }
        let y = m / 12
        return y == 1 ? "1 Jahr" : "\(y) Jahre"
    }

    static func advice(_ w: TWWeatherSummary, ride: TWKidRide, months: Int?) -> TWWearAdvice {
        let f = w.feels
        let baby = (months ?? 24) < 12
        var L: [String]
        if f >= 22 { L = ["Body kurzarm", "Dünne Hose oder Kleid", "Sonnenhut"] }
        else if f >= 16 { L = ["Body kurzarm", "Langarmshirt", "Dünne Hose", "Leichte Jacke dabei"] }
        else if f >= 11 { L = ["Body langarm", "Pulli", "Hose", "Übergangsjacke", "Dünne Mütze"] }
        else if f >= 5 { L = ["Body langarm", "Strumpfhose", "Pulli", "Hose", "Gefütterte Jacke", "Mütze und Halstuch", "Feste Schuhe"] }
        else if f >= -2 { L = ["Body langarm, gern Wolle oder Wolle-Seide", "Strumpfhose", "Pulli", "Hose", "Schneeanzug oder Winteroverall", "Mütze über die Ohren", "Fäustlinge", "Gefütterte Winterschuhe"] }
        else { L = ["Wolle-Seide-Body und Strumpfhose", "Fleece oder Wollpulli", "Hose", "Dicker Winteroverall", "Mütze und Schlauchschal", "Gefütterte Fäustlinge", "Gefütterte Winterschuhe"] }

        var tips: [(String, String)] = []
        switch ride {
        case .wagen:
            if f < 12 { tips.append(("Fußsack oder Decke im Kinderwagen", "Im Wagen sitzt das Kind still und kühlt schneller aus als du.")) }
        case .trage:
            L = L.filter { !$0.contains("Overall") && !$0.contains("Schneeanzug") }
            if f < 12 { tips.append(("Tragecover oder deine Jacke drüber", "In der Trage wärmst du mit, eine Schicht weniger. Füße und Kopf gut einpacken.")) }
        case .laufen:
            if f < 10 { tips.append(("Matsch- oder Schneehose zum Rumstapfen", "Beim Laufen wird ihr wärmer, eine Schicht zum Ausziehen einplanen.")) }
        }
        if baby && f < 18 { tips.append(("Eine Schicht mehr als du", "Babys unter einem Jahr brauchen etwas mehr, vor allem im Wagen.")) }
        if w.rainy && !w.snowy { tips.append(("Regenjacke und Matschhose", "\(w.text): Nässe macht Kälte schneller spürbar.")) }
        if w.snowy { tips.append(("Wasserfeste Handschuhe und Schuhe", "Schnee: Wolle wird nass schnell kalt.")) }
        if w.wind >= 30 && f < 15 { tips.append(("Ohren und Hals gut schützen", "Wind bis \(Int(w.wind)) km/h.")) }
        if f >= 20 && w.code <= 2 { tips.append(("Sonnencreme LSF 50 und Schatten", "Mittags lieber drinnen oder im Schatten.")) }
        return TWWearAdvice(layers: L, tips: tips, carSeat: f < 12)
    }
}

