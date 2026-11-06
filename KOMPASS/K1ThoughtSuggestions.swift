import Foundation

// K1: Deterministische, rein lokale Orientierung ohne Netzwerk oder Speicherung.
// Ein Treffer ist nur ein Vorschlag; der Nutzer bestätigt jede Weiterverarbeitung.
enum K1ThoughtSuggestion: String {
    case task
    case routine
    case calendar
    case medical

    var title: String {
        switch self {
        case .task: return "Als Aufgabe übernehmen"
        case .routine: return "Als Routine übernehmen"
        case .calendar: return "Termin daraus machen"
        case .medical: return "Als Arztgesprächspunkt markieren"
        }
    }

    var explanation: String {
        switch self {
        case .task: return "Du kannst daraus eine einmalige Aufgabe erstellen."
        case .routine: return "Du kannst daraus eine wiederkehrende Aufgabe erstellen."
        case .calendar: return "Du kannst Datum und Uhrzeit selbst festlegen."
        case .medical: return "Du kannst den Punkt später einer Fachrichtung oder einem Arzttermin zuordnen."
        }
    }

    private static func normalized(_ input: String) -> String {
        let folded = input.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
        let words = folded.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        return " " + words.joined(separator: " ") + " "
    }

    private static func matches(_ text: String, _ phrases: [String]) -> Bool {
        phrases.contains { text.contains(" " + $0 + " ") }
    }

    static func propose(for input: String) -> K1ThoughtSuggestion? {
        let text = normalized(input)
        guard text.trimmingCharacters(in: .whitespaces).count >= 5 else { return nil }

        // Bewusst konservativ: Eine Verneinung am Satzanfang wird nicht
        // versehentlich als Handlungsauftrag interpretiert.
        if matches(text, ["nicht erledigen", "nicht machen", "nicht kaufen", "kein termin", "keine aufgabe"]) {
            return nil
        }
        // Eine Terminvereinbarung bleibt eine Aufgabe – auch beim Arzt.
        // Sonst würde "Psychiatertermin vereinbaren" fälschlich zum Gesprächsthema.
        let bookingWords = ["vereinbaren", "ausmachen", "buchen", "anrufen", "termin machen", "termin holen"]
        let appointmentWords = ["termin", "arzttermin", "psychiatertermin", "hausarzttermin", "sprechstundentermin"]
        if matches(text, bookingWords) && matches(text, appointmentWords) {
            return .task
        }
        if matches(text, ["psychiater", "psychiaterin", "arzt", "arztin", "medikament", "medikamente", "nebenwirkung", "nebenwirkungen", "sprechstunde", "hausarzt"]) {
            return .medical
        }
        if matches(text, ["jeden tag", "taglich", "jede woche", "wochentlich", "jeden morgen", "jeden abend", "jeden montag", "jeden dienstag", "jeden mittwoch", "jeden donnerstag", "jeden freitag", "jeden samstag", "jeden sonntag"]) {
            return .routine
        }
        // "Termin vereinbaren" ist zunächst eine Aufgabe, kein schon feststehender Termin.
        if matches(text, ["termin"]) && matches(text, ["vereinbaren", "ausmachen", "buchen"]) {
            return .task
        }
        if matches(text, ["termin", "treffen", "verabredung", "am montag", "am dienstag", "am mittwoch", "am donnerstag", "am freitag", "am samstag", "am sonntag"]) {
            return .calendar
        }
        if matches(text, ["muss noch", "erledigen", "einkaufen", "aufraumen", "putzen", "anrufen", "besorgen", "machen", "abholen", "kaufen"]) {
            return .task
        }
        return nil
    }
}
