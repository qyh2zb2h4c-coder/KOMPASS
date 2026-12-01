import Foundation

// B221: Ablauflogik der Bad-Vorschau. Arbeitet ausschliesslich auf einer Kopie
// der Schritte; Aufgaben, Timer und Mitteilungen der App bleiben unberuehrt.

enum KBathTarget: String, CaseIterable {
    case trockner, regal, spiegel, waschbecken, heizung, wc, scheibe, duscharmatur, abfluss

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
        }
    }
}

enum KBathAction: String {
    case wischen, spruehen, einfuellen, streuen, abziehen, buersten, schrauben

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
}

enum KBathClassifier {
    private static func has(_ text: String, _ words: [String]) -> Bool {
        words.contains { text.contains($0) }
    }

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

    // Ohne erkannten Ort bleibt die Figur dort, wo der Schritt davor stattfindet.
    static func classify(_ steps: [KBathStep]) -> [KBathStep] {
        var last: KBathTarget = .regal
        return steps.map { original in
            var step = original
            step.target = target(for: step.text) ?? last
            step.action = action(for: step.text)
            last = step.target
            return step
        }
    }
}

struct KBathSoak: Identifiable {
    var id: UUID
    var target: KBathTarget
    var remaining: TimeInterval
    var hasOpenFollowUp: Bool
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
    // 1 = echte Zeit, 30 = Zeitraffer (10 Minuten in 20 Sekunden)
    let speed: Double
    private(set) var queue: [UUID]
    private(set) var doneOrder: [UUID] = []
    private(set) var soakStart: [UUID: Date] = [:]
    private(set) var released: Set<UUID> = []
    private(set) var currentID: UUID? = nil
    private var history: [Snapshot] = []

    init(steps: [KBathStep], speed: Double, now: Date = Date()) {
        self.steps = steps
        self.speed = max(1, speed)
        self.queue = steps.map(\.id)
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
        steps.compactMap { item in
            guard let remaining = soakRemaining(item.id, now: now) else { return nil }
            let followUp = steps.contains { $0.waitsFor == item.id && !isDone($0.id) }
            return KBathSoak(id: item.id, target: item.target, remaining: remaining, hasOpenFollowUp: followUp)
        }
    }

    mutating func pick(now: Date) {
        currentID = availableSteps(now: now).first?.id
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

// Beispiel, falls in der App keine Bad-Aufgabe mit Schritten gefunden wird.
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
}
