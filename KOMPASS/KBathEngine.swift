import Foundation

// B221/B223: Ablauflogik der 8-Bit-Szenen. Die Engine arbeitet auf einer Kopie der
// Schritte. Was davon in die App zurueckgeschrieben wird, entscheidet allein die
// Host-Schicht (KSceneHost), und das nur im Modus "Echte Zeit".

enum KBathRoomKind { case bad, haushalt }

enum KBathTarget: String, CaseIterable {
    case trockner, regal, spiegel, waschbecken, heizung, wc, scheibe, duscharmatur, abfluss
    case waschmaschine, waeschetrockner, spuelmaschine, muelleimer, gelberSack, aufgabe

    var room: KBathRoomKind {
        switch self {
        case .waschmaschine, .waeschetrockner, .spuelmaschine, .muelleimer, .gelberSack, .aufgabe: return .haushalt
        default: return .bad
        }
    }

    static func targets(in room: KBathRoomKind) -> [KBathTarget] { allCases.filter { $0.room == room } }

    var title: String {
        switch self {
        case .trockner: return "Trockner"
        case .regal: return "Oberflächen"
        case .spiegel: return "Spiegel"
        case .waschbecken: return "Waschbecken"
        case .heizung: return "Heizung"
        case .wc: return "Toilette"
        case .scheibe: return "Duschscheibe"
        case .duscharmatur: return "Dusche"
        case .abfluss: return "Abfluss"
        case .waschmaschine: return "Waschmaschine"
        case .waeschetrockner: return "Trockner"
        case .spuelmaschine: return "Spülmaschine"
        case .muelleimer: return "Mülleimer"
        case .gelberSack: return "Gelber Sack"
        case .aufgabe: return "Aufgabe"
        }
    }

    /// Name des Haushaltstimers (NFC-Sticker), falls das Geraet einen hat.
    var appliance: String? {
        switch self {
        case .waschmaschine: return "Waschmaschine"
        case .waeschetrockner: return "Trockner"
        case .spuelmaschine: return "Spülmaschine"
        default: return nil
        }
    }
}

enum KBathAction: String {
    case wischen, spruehen, einfuellen, streuen, abziehen, buersten, schrauben
    case einstellen, raeumen, wechseln, erledigen

    // Mittel bleiben sichtbar, bis an derselben Stelle gereinigt wird.
    var appliesProduct: Bool { self == .spruehen || self == .einfuellen || self == .streuen }
}

struct KBathStep: Identifiable, Equatable {
    var id: UUID = UUID()
    var text: String
    var waitMinutes: Int? = nil
    var waitsFor: UUID? = nil
    var target: KBathTarget = .regal
    var action: KBathAction = .wischen
    /// 2.1: in der Aufgabenseite gesetzt ("Sticker-Scan", "Darf ausfallen").
    var scanFlag = false
    var optionalFlag = false

    /// "Stickerscan: Waschmaschine starten" wartet, bis der NFC-Timer des Geraets laeuft.
    var waitsForScan: Bool {
        let lower = text.lowercased()
        return (scanFlag || ["scan", "nfc", "sticker"].contains { lower.contains($0) }) && target.appliance != nil
    }

    /// "ggfs", "falls nötig" und "prüfen" duerfen ohne schlechtes Gewissen uebersprungen werden.
    var isOptional: Bool {
        if optionalFlag { return true }
        let lower = text.lowercased()
        return ["ggf", "falls", "wenn nötig", "wenn noetig", "gegebenenfalls", "prüf", "optional"].contains { lower.contains($0) }
    }
}

enum KBathClassifier {
    private static func has(_ text: String, _ words: [String]) -> Bool {
        words.contains { text.contains($0) }
    }

    // MARK: Raum

    private static let bathWords = ["wc", "toilette", "klo", "dusch", "spiegel", "waschbecken", "abfluss",
                                   "heizung", "heizkörper", "badezimmer"]

    static func room(title: String, texts: [String]) -> KBathRoomKind {
        let name = title.lowercased()
        if name.contains("bad") || has(name, ["dusch", "toilette", "wc"]) { return .bad }
        let joined = texts.joined(separator: " ").lowercased()
        return has(joined, bathWords) ? .bad : .haushalt
    }

    // MARK: Bad

    static func target(for raw: String) -> KBathTarget? {
        let text = raw.lowercased()
        if text.contains("abfluss") { return .abfluss }
        if has(text, ["trockner", "flusen"]) { return .trockner }
        if has(text, ["heizung", "heizkörper"]) { return .heizung }
        if text.contains("spiegel") { return .spiegel }
        if has(text, ["wc", "toilette", "klo"]) { return .wc }
        if has(text, ["scheibe", "duschwand"]) { return .scheibe }
        let armature = has(text, ["armatur", "amatur", "wasserhahn"])
        if text.contains("dusch") { return armature ? .duscharmatur : .scheibe }
        if armature || has(text, ["waschbecken", "waschtisch"]) { return .waschbecken }
        if has(text, ["oberfläche", "regal", "ablage", "schrank", "staub"]) { return .regal }
        return nil
    }

    static func action(for raw: String) -> KBathAction {
        let text = raw.lowercased()
        if has(text, ["schraub", "öffnen", "aufmachen"]) { return .schrauben }
        if has(text, ["bürst", "flusen", "schrubb"]) { return .buersten }
        if has(text, ["pulver", "streu"]) { return .streuen }
        if has(text, ["sprüh", "schaum"]) { return .spruehen }
        if text.contains("abzieh") { return .abziehen }
        if has(text, ["putz", "wisch", "lappen", "zewa", "tuch", "sauber", "oberfläche"]) { return .wischen }
        if has(text, ["reiniger", "einfüll", "gieß", "bref", " in "]) { return .einfuellen }
        return .wischen
    }

    // MARK: Haushalt

    static func homeTarget(for raw: String) -> KBathTarget? {
        let text = raw.lowercased()
        if has(text, ["gelb", "balkon"]) { return .gelberSack }
        if has(text, ["müll", "muell", "beutel", "tonne"]) { return .muelleimer }
        if has(text, ["spülmaschine", "spuelmaschine", "geschirr", "spültab", "besteck", "teller", "tasse"]) { return .spuelmaschine }
        if has(text, ["trockner", "flusen", "entfuss", "kondens"]) { return .waeschetrockner }
        if has(text, ["waschmaschine", "waschmittel", "weichspül", "wäsche", "waesche", "30°", "täglich", "waschen"]) { return .waschmaschine }
        return nil
    }

    static func homeAction(for raw: String, target: KBathTarget) -> KBathAction {
        let text = raw.lowercased()
        if has(text, ["scan", "nfc", "sticker"]) { return .einstellen }
        if has(text, ["stellen", "einstell", "programm", "täglich", "startknopf", "drücken", "starten"]) { return .einstellen }
        if target == .spuelmaschine && has(text, ["einräum", "ausräum", "räum", "geschirr"]) { return .raeumen }
        if has(text, ["entfuss", "flusen", "sieb"]) { return .buersten }
        if has(text, ["entnehm", "herausnehm", "rausnehm", "wechsel", "neuen beutel", "neuer beutel", "neue tüte",
                      "rein tun", "reintun", "müllsack", "abbinden"]) { return .wechseln }
        if has(text, ["waschmittel", "weichspül", "einfüll", "füll", "gieß", "wasser", "tab", "pulver", "fach"]) { return .einfuellen }
        if has(text, ["prüf", "check", "nachsehen", "schau"]) || target == .aufgabe { return .erledigen }
        return .erledigen
    }

    // Ohne erkannten Ort bleibt die Figur dort, wo der Schritt davor stattfindet.
    static func classify(_ steps: [KBathStep], room: KBathRoomKind = .bad) -> [KBathStep] {
        var last: KBathTarget = room == .bad ? .regal : .aufgabe
        return steps.map { original in
            var step = original
            if room == .bad {
                step.target = target(for: step.text) ?? last
                step.action = action(for: step.text)
            } else {
                step.target = homeTarget(for: step.text) ?? last
                step.action = homeAction(for: step.text, target: step.target)
            }
            last = step.target
            return step
        }
    }
}

struct KBathSoak: Identifiable {
    var id: String
    var target: KBathTarget
    var remaining: TimeInterval
    var hasOpenFollowUp: Bool
}

/// Ein Geraetetimer (NFC-Sticker), der ausserhalb der Szene gestartet wurde.
struct KBathExternal: Equatable {
    var start: Date
    var end: Date
}

struct KBathRun {
    private struct Snapshot {
        var queue: [UUID]
        var doneOrder: [UUID]
        var soakStart: [UUID: Date]
        var released: Set<UUID>
        var currentID: UUID?
    }

    let steps: [KBathStep]
    let room: KBathRoomKind
    // 1 = echte Zeit, 30 = Zeitraffer (10 Minuten in 20 Sekunden)
    let speed: Double
    private(set) var queue: [UUID]
    private(set) var doneOrder: [UUID] = []
    private(set) var soakStart: [UUID: Date] = [:]
    private(set) var released: Set<UUID> = []
    private(set) var currentID: UUID? = nil
    private(set) var currentSince: Date = Date()
    private var history: [Snapshot] = []
    var external: [KBathTarget: KBathExternal] = [:]

    init(steps: [KBathStep], speed: Double, now: Date = Date(), room: KBathRoomKind? = nil,
         done: Set<UUID> = [], soakStarts: [UUID: Date] = [:], released: Set<UUID> = []) {
        self.steps = steps
        self.room = room ?? steps.first?.target.room ?? .bad
        self.speed = max(1, speed)
        self.queue = steps.map(\.id)
        self.doneOrder = steps.map(\.id).filter { done.contains($0) }
        self.soakStart = soakStarts
        self.released = released
        pick(now: now)
    }

    func step(_ id: UUID?) -> KBathStep? { steps.first { $0.id == id } }
    var current: KBathStep? { step(currentID) }
    var isFinished: Bool { !steps.isEmpty && doneOrder.count == steps.count }
    var canUndo: Bool { !history.isEmpty }
    func isDone(_ id: UUID) -> Bool { doneOrder.contains(id) }

    // Restzeit in Minuten-Sekunden der Aufgabe, also unabhaengig vom Zeitraffer.
    func soakRemaining(_ id: UUID, now: Date) -> TimeInterval? {
        guard let start = soakStart[id], let minutes = step(id)?.waitMinutes, minutes > 0 else { return nil }
        return max(0, Double(minutes * 60) - now.timeIntervalSince(start) * speed)
    }

    // Gleiche Regel wie in der App: Ein abhaengiger Schritt wartet, bis die
    // Einwirkzeit seiner Quelle gestartet und abgelaufen ist.
    func isBlocked(_ item: KBathStep, now: Date) -> Bool {
        guard let sourceID = item.waitsFor, !released.contains(item.id),
              let source = step(sourceID), let minutes = source.waitMinutes, minutes > 0 else { return false }
        // Wie in der App: Ohne gestartete Einwirkzeit bleibt der Folgeschritt gesperrt.
        guard let remaining = soakRemaining(sourceID, now: now) else { return true }
        return remaining > 0
    }

    private var openSteps: [KBathStep] {
        queue.compactMap { step($0) }.filter { !isDone($0.id) }
    }
    func availableSteps(now: Date) -> [KBathStep] {
        openSteps.filter { !isBlocked($0, now: now) }
    }
    // Was nach dem jetzigen Schritt kommt, wenn es gerade fertig eingewirkt ist.
    func readyNext(now: Date) -> KBathStep? {
        guard let next = availableSteps(now: now).first(where: { $0.id != currentID }),
              next.waitsFor != nil else { return nil }
        return next
    }
    func shortestWait(now: Date) -> KBathSoak? {
        soaks(now: now).filter { $0.remaining > 0 && $0.hasOpenFollowUp }.min { $0.remaining < $1.remaining }
    }
    func soaks(now: Date) -> [KBathSoak] {
        var result: [KBathSoak] = steps.compactMap { item in
            guard let remaining = soakRemaining(item.id, now: now) else { return nil }
            let followUp = steps.contains { $0.waitsFor == item.id && !isDone($0.id) }
            return KBathSoak(id: item.id.uuidString, target: item.target, remaining: remaining, hasOpenFollowUp: followUp)
        }
        for (target, timer) in external where timer.end > now {
            result.append(KBathSoak(id: "geraet." + target.rawValue, target: target,
                                    remaining: timer.end.timeIntervalSince(now), hasOpenFollowUp: false))
        }
        return result
    }

    /// Laeuft das Geraet (Waschmaschine, Trockner, Spuelmaschine) gerade?
    func isRunning(_ target: KBathTarget, now: Date) -> Bool {
        (external[target].map { $0.end > now } ?? false)
    }

    /// Wartet der aktuelle Schritt auf einen Scan, und ist der Timer des Geraets seitdem gestartet worden?
    func scanArrived(now: Date) -> Bool {
        guard let step = current, step.waitsForScan, let timer = external[step.target] else { return false }
        return timer.start >= currentSince.addingTimeInterval(-1) && timer.end > now
    }

    mutating func pick(now: Date) {
        let before = currentID
        currentID = availableSteps(now: now).first?.id
        if currentID != before { currentSince = now }
    }

    private mutating func remember() {
        history.append(Snapshot(queue: queue, doneOrder: doneOrder, soakStart: soakStart,
                                released: released, currentID: currentID))
        if history.count > 60 { history.removeFirst() }
    }

    // Ein Tipp erledigt den Schritt und startet zugleich seine Einwirkzeit.
    mutating func finishCurrent(now: Date) {
        guard let item = current else { return }
        remember()
        doneOrder.append(item.id)
        if (item.waitMinutes ?? 0) > 0 { soakStart[item.id] = now }
        pick(now: now)
    }

    /// "Heute nicht nötig": zaehlt als erledigt, startet aber keine Einwirkzeit.
    /// 2.2: Alles, was (auch ueber Umwege) auf diesen Schritt wartet, entfaellt heute mit.
    mutating func skipCurrent(now: Date) {
        guard let item = current else { return }
        remember()
        var skipped: [UUID] = [item.id]
        var frontier: [UUID] = [item.id]
        while let source = frontier.popLast() {
            for other in steps where other.waitsFor == source && !isDone(other.id) && !skipped.contains(other.id) {
                skipped.append(other.id)
                frontier.append(other.id)
            }
        }
        doneOrder.append(contentsOf: skipped)
        pick(now: now)
    }

    func canPostpone(now: Date) -> Bool {
        availableSteps(now: now).contains { $0.id != currentID }
    }
    mutating func postpone(now: Date) {
        guard let id = currentID, canPostpone(now: now) else { return }
        remember()
        queue.removeAll { $0 == id }
        queue.append(id)
        pick(now: now)
    }

    // "Trotzdem weiter": gibt frei, was am wenigsten lange warten muesste.
    mutating func releaseNext(now: Date) {
        let blocked = openSteps.filter { isBlocked($0, now: now) }
        let best = blocked.min {
            (soakRemaining($0.waitsFor ?? $0.id, now: now) ?? .greatestFiniteMagnitude)
                < (soakRemaining($1.waitsFor ?? $1.id, now: now) ?? .greatestFiniteMagnitude)
        }
        guard let chosen = best else { return }
        remember()
        released.insert(chosen.id)
        currentID = chosen.id
        currentSince = now
    }

    mutating func undo() {
        guard let last = history.popLast() else { return }
        queue = last.queue
        doneOrder = last.doneOrder
        soakStart = last.soakStart
        released = last.released
        currentID = last.currentID
    }
}

// Beispiel, falls in der App keine Aufgabe mit Schritten gefunden wird.
enum KBathSample {
    static var steps: [KBathStep] {
        let powder = UUID()
        return [
            KBathStep(text: "Toilette: blauer WC-Reiniger unter den Rand", waitsFor: powder),
            KBathStep(text: "WC-Schaum unter den Rand", waitsFor: powder),
            KBathStep(id: powder, text: "WC-Pulver in die Toilette", waitMinutes: 10),
            KBathStep(text: "Die Armaturen der Dusche einsprühen", waitMinutes: 5),
            KBathStep(text: "Reiniger auf die Duschscheibe sprühen", waitMinutes: 5),
            KBathStep(text: "Waschbeckenarmatur einsprühen", waitMinutes: 5),
            KBathStep(text: "Spiegel putzen mit Glasreiniger"),
            KBathStep(text: "Alle Oberflächen mit Glasreiniger und Zewa"),
            KBathStep(text: "Heizung mit feuchtem Lappen"),
            KBathStep(text: "Abfluss mit Schraubschlüssel öffnen"),
            KBathStep(text: "Reiniger in den Abfluss der Dusche"),
            KBathStep(text: "Trockner-Flusensieb mit der Zahnbürste"),
            KBathStep(text: "Mit Feuchttuch sauber machen")
        ]
    }

    static var laundry: [KBathStep] {
        [
            KBathStep(text: "Waschmittel ins Fach geben"),
            KBathStep(text: "Weichspüler einfüllen"),
            KBathStep(text: "Auf täglich 60 stellen, 30°"),
            KBathStep(text: "Stickerscan: Waschmaschine starten"),
            KBathStep(text: "Trockner entfusseln"),
            KBathStep(text: "Wasser aus dem Trockner ausgießen"),
            KBathStep(text: "Müll prüfen, ggfs. Müllsack entnehmen"),
            KBathStep(text: "Gelben Sack auf dem Balkon wechseln, ggfs. neuen Beutel rein")
        ]
    }
}
