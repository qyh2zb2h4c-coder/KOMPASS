import Foundation

// 2.8: Gepruefte Haushalt-Anleitungen. Fest in der App, damit sie verlaesslich sind.
// Die KI beantwortet nur Nachfragen dazu.

struct NHouseTip: Identifiable, Hashable {
    enum Area: String, CaseIterable {
        case kueche = "Küche", bad = "Bad", waesche = "Wäsche", wohnen = "Wohnen"
        var symbol: String {
            switch self {
            case .kueche: return "fork.knife"
            case .bad: return "shower"
            case .waesche: return "washer"
            case .wohnen: return "sofa"
            }
        }
    }
    let id: String
    let area: Area
    let title: String
    let symbol: String
    /// Ungefaehre Zeit, in der du aktiv etwas tust (ohne Einwirken).
    let minutes: Int
    let need: [String]
    let steps: [String]
    var gentle: String? = nil
    var tip: String? = nil
    var caution: String? = nil

    var searchText: String { ([title, area.rawValue] + need + steps).joined(separator: " ").lowercased() }

    var asContext: String {
        var t = "Anleitung „\(title)“\nDu brauchst: \(need.joined(separator: ", "))\nSchritte:\n"
        t += steps.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        if let gentle { t += "\nSanfte Variante: \(gentle)" }
        if let caution { t += "\nAchtung: \(caution)" }
        return t
    }
}

enum NHouseContent {
    static let safety: [String] = [
        "Reiniger nie mischen. Chlorreiniger mit Essig, Zitronensäure oder WC-Reiniger ergibt giftiges Gas.",
        "Beim Putzen lüften und bei Reinigern Handschuhe tragen.",
        "Reiniger in der Originalflasche lassen und hoch oder abgeschlossen lagern, außer Reichweite von Kindern.",
        "Elektrische Geräte vor dem Reinigen ausstecken.",
        "Wurde etwas verschluckt oder ist etwas ins Auge gekommen: Giftnotruf anrufen, im Notfall 112."
    ]

    static let tips: [NHouseTip] = [
        // MARK: Kueche
        NHouseTip(id: "wasserkocher", area: .kueche, title: "Wasserkocher entkalken", symbol: "drop", minutes: 5,
                  need: ["Zitronensäure (Pulver, Drogerie)", "Esslöffel", "Warmes Wasser"],
                  steps: ["Wasserkocher vom Sockel nehmen.",
                          "Halb mit warmem Leitungswasser füllen, sodass der Kalk bedeckt ist.",
                          "2 Esslöffel Zitronensäure einrühren. Nicht kochen lassen.",
                          "30 bis 60 Minuten einwirken lassen.",
                          "Ausgießen und gründlich ausspülen.",
                          "Einmal frisches Wasser aufkochen und weggießen."],
                  gentle: "Zitronensäure riecht kaum und reizt die Atemwege viel weniger als Essig.",
                  tip: "Heiß oder kochend bildet Zitronensäure mit dem Kalk neue, schwer lösliche Flecken. Deshalb nur warm verwenden. Bei dickem Kalk einfach wiederholen.",
                  caution: "Zitronensäure nie mit Chlorreiniger zusammenbringen."),
        NHouseTip(id: "kaffeemaschine", area: .kueche, title: "Kaffeemaschine entkalken", symbol: "cup.and.saucer", minutes: 10,
                  need: ["Flüssiger Entkalker, am besten auf Milchsäure-Basis", "Wasser"],
                  steps: ["Vollautomat oder Kapselmaschine: Entkalkungsprogramm starten und dem Display folgen.",
                          "Filtermaschine: Entkalker nach Packungsangabe mit Wasser in den Tank geben.",
                          "Die Hälfte durchlaufen lassen, ausschalten und 15 Minuten warten.",
                          "Den Rest durchlaufen lassen.",
                          "Zweimal mit klarem Wasser nachspülen."],
                  gentle: "Entkalker mit Milchsäure riechen kaum und vertragen Hitze. Essig riecht stark und kann Dichtungen angreifen.",
                  tip: "Was der Hersteller in der Anleitung schreibt, geht immer vor. Manche Geräte vertragen nur ihr eigenes Mittel."),
        NHouseTip(id: "mikrowelle", area: .kueche, title: "Mikrowelle reinigen", symbol: "microwave", minutes: 10,
                  need: ["Mikrowellengeeignete Schüssel", "Wasser", "Zitronensaft oder eine halbe Zitrone", "Lappen"],
                  steps: ["Schüssel mit etwa 300 ml Wasser füllen, Zitronensaft dazu.",
                          "Einen Holzlöffel hineinstellen, damit nichts plötzlich hochkocht.",
                          "3 bis 5 Minuten auf voller Stufe erhitzen.",
                          "Tür 5 Minuten geschlossen lassen, der Dampf löst den Schmutz.",
                          "Schüssel vorsichtig herausnehmen, sie ist heiß.",
                          "Innen alles mit dem Lappen auswischen, auch die Tür."],
                  gentle: "Nur Wasser und Zitrone, kein Spray nötig.",
                  caution: "Heißer Dampf: Gesicht weg, wenn du die Tür öffnest."),
        NHouseTip(id: "backofen", area: .kueche, title: "Backofen reinigen", symbol: "oven", minutes: 20,
                  need: ["Natron", "Wasser", "Schwamm", "Schaber oder alte Plastikkarte"],
                  steps: ["Ofen ausschalten und ganz abkühlen lassen.",
                          "Natron mit etwas Wasser zu einer Paste rühren.",
                          "Paste auf die schmutzigen Stellen streichen, Heizstäbe aussparen.",
                          "Mehrere Stunden oder über Nacht einwirken lassen.",
                          "Mit Schaber und feuchtem Schwamm abnehmen.",
                          "Mit klarem Wasser nachwischen, bis keine weißen Reste bleiben."],
                  gentle: "Natron ist geruchlos. Backofensprays enthalten oft Lauge und reizen Atemwege und Haut stark.",
                  tip: "Hat dein Ofen eine Reinigungsfunktion wie Pyrolyse, schau zuerst in die Anleitung.",
                  caution: "Backofenspray ist ätzend. Wenn doch: Handschuhe, Fenster auf, Kinder raus aus der Küche."),
        NHouseTip(id: "kuehlschrank", area: .kueche, title: "Kühlschrank sauber und ohne Geruch", symbol: "refrigerator", minutes: 25,
                  need: ["Warmes Wasser", "Spülmittel", "Lappen", "Natron gegen Geruch"],
                  steps: ["Lebensmittel ausräumen, Empfindliches in eine Kühltasche.",
                          "Abgelaufenes gleich wegwerfen.",
                          "Fächer und Wände mit warmem Wasser und etwas Spülmittel auswischen.",
                          "Gemüsefächer herausnehmen und im Spülbecken waschen.",
                          "Alles trocken wischen und wieder einräumen.",
                          "Gegen Geruch ein offenes Schälchen mit 2 Esslöffeln Natron hineinstellen."],
                  gentle: "Spülmittel und Natron reichen völlig.",
                  tip: "Die kleine Abflussrinne an der Rückwand mit einem Wattestäbchen frei machen, sonst sammelt sich Wasser."),
        NHouseTip(id: "spuelmaschine", area: .kueche, title: "Spülmaschine reinigen", symbol: "dishwasher", minutes: 15,
                  need: ["Alte Zahnbürste", "Lappen", "Maschinenreiniger (nur bei Bedarf)"],
                  steps: ["Unteren Korb herausziehen und das Sieb am Boden herausdrehen.",
                          "Sieb unter warmem Wasser ausbürsten.",
                          "Sprüharme ansehen: verstopfte Löcher mit einem Zahnstocher frei machen.",
                          "Türdichtung mit einem feuchten Lappen abwischen.",
                          "Leer bei der höchsten Temperatur laufen lassen, bei Bedarf mit Maschinenreiniger."],
                  tip: "Einmal im Monat das Sieb reinigen verhindert die meisten Gerüche."),
        NHouseTip(id: "topf", area: .kueche, title: "Angebrannten Topf retten", symbol: "frying.pan", minutes: 15,
                  need: ["Wasser", "Natron", "Holzspatel"],
                  steps: ["Den Boden mit Wasser bedecken.",
                          "2 Esslöffel Natron hineingeben.",
                          "Aufkochen und 10 Minuten leise köcheln lassen.",
                          "Abkühlen lassen.",
                          "Angebranntes mit dem Holzspatel lösen, dann normal spülen."],
                  gentle: "Kein Scheuermittel nötig, Natron ist geruchlos.",
                  caution: "Nicht bei Aluminiumtöpfen, die laufen davon dunkel an. Beschichtete Pfannen nie mit Stahlwolle schrubben."),
        NHouseTip(id: "lappen", area: .kueche, title: "Lappen und Schwämme hygienisch", symbol: "hands.sparkles", minutes: 5,
                  need: ["Waschmaschine", "Neue Schwämme"],
                  steps: ["Spüllappen und Geschirrtücher mehrmals pro Woche wechseln.",
                          "Benutzte Lappen bei 60 Grad waschen.",
                          "Nach dem Benutzen auswringen und ausgebreitet trocknen lassen.",
                          "Spülschwämme etwa jede Woche ersetzen."],
                  tip: "Schwämme in der Mikrowelle oder Spülmaschine zu „desinfizieren“ bringt wenig. Lieber regelmäßig neue nehmen."),
        NHouseTip(id: "ceranfeld", area: .kueche, title: "Ceranfeld sauber machen", symbol: "flame", minutes: 10,
                  need: ["Glaskeramikschaber", "Spülmittel", "Mikrofasertuch"],
                  steps: ["Kochfeld abkühlen lassen. Nur Zucker oder geschmolzenes Plastik sofort und vorsichtig mit dem Schaber entfernen.",
                          "Eingebranntes mit einem nassen Tuch 10 Minuten einweichen.",
                          "Schaber flach ansetzen und den Schmutz abschieben.",
                          "Mit Wasser und etwas Spülmittel abwischen.",
                          "Mit einem trockenen Mikrofasertuch nachpolieren."],
                  gentle: "Spülmittel reicht, kein Spezialspray nötig.",
                  caution: "Keine Scheuermittel und keine kratzigen Schwämme, die zerkratzen das Glas."),

        // MARK: Bad
        NHouseTip(id: "duschkopf", area: .bad, title: "Duschkopf entkalken", symbol: "shower", minutes: 10,
                  need: ["Zitronensäure", "Schüssel oder Gefrierbeutel", "Gummiband", "Alte Zahnbürste"],
                  steps: ["Duschkopf abschrauben und in eine Schüssel legen.",
                          "Mit warmem Wasser bedecken und 2 bis 3 Esslöffel Zitronensäure einrühren.",
                          "30 bis 60 Minuten einwirken lassen.",
                          "Düsen mit dem Finger oder der Zahnbürste abreiben.",
                          "Gut abspülen und wieder anschrauben."],
                  gentle: "Zitronensäure riecht kaum. Weiche Gummidüsen regelmäßig kurz mit dem Daumen abrubbeln, dann setzt sich wenig Kalk fest.",
                  tip: "Fest montiert? Gefrierbeutel mit der Lösung füllen, über den Duschkopf ziehen und mit dem Gummiband festmachen.",
                  caution: "Bei vergoldeten oder farbig beschichteten Duschköpfen erst in die Anleitung schauen."),
        NHouseTip(id: "wc", area: .bad, title: "WC: Kalk und Urinstein", symbol: "toilet", minutes: 10,
                  need: ["Zitronensäure", "Klobürste", "Handschuhe"],
                  steps: ["Abends 3 bis 4 Esslöffel Zitronensäure ins Becken streuen.",
                          "Etwas warmes Wasser mit Zitronensäure unter den Rand gießen.",
                          "Deckel zu und über Nacht einwirken lassen, nicht spülen.",
                          "Morgens gründlich bürsten und spülen.",
                          "Bei hartnäckigem Rand wiederholen."],
                  gentle: "Zitronensäure ist geruchsarm. Duftsteine und Sprays kannst du weglassen.",
                  caution: "Niemals zusammen mit chlorhaltigem WC-Reiniger oder Chlortabs verwenden, dabei entsteht giftiges Gas. War vorher Chlorreiniger drin: erst mehrmals spülen."),
        NHouseTip(id: "fugen", area: .bad, title: "Graue Fugen aufhellen", symbol: "square.grid.3x3", minutes: 20,
                  need: ["Natron", "Wasser", "Alte Zahnbürste"],
                  steps: ["Natron mit wenig Wasser zu einer dicken Paste rühren.",
                          "Mit der Zahnbürste in die Fugen reiben.",
                          "15 Minuten einwirken lassen.",
                          "Mit klarem Wasser abspülen und trocken wischen."],
                  gentle: "Natron ist geruchlos.",
                  tip: "Schwarze Punkte, die immer wiederkommen, sind meist Schimmel. Dafür gibt es eine eigene Anleitung."),
        NHouseTip(id: "schimmel", area: .bad, title: "Kleiner Schimmelfleck", symbol: "aqi.medium", minutes: 15,
                  need: ["Ethanol 70 bis 80 Prozent (Apotheke)", "Einweghandschuhe", "FFP2-Maske", "Einweglappen", "Müllbeutel"],
                  steps: ["Kinder und Haustiere aus dem Raum, Fenster weit auf.",
                          "Handschuhe und Maske anziehen.",
                          "Den Fleck nicht trocken abwischen, das verteilt Sporen.",
                          "Alkohol auf einen Lappen geben und die Stelle damit abtupfen.",
                          "Lappen gleich in den Beutel und weg damit.",
                          "Gut lüften.",
                          "Ursache angehen: mehrmals täglich stoßlüften, Möbel etwas von Außenwänden abrücken."],
                  gentle: "Alkohol verfliegt schnell und hinterlässt nichts. Der Geruch ist kurz stark, deshalb gut lüften.",
                  caution: "Nur für kleine Stellen bis höchstens einen halben Quadratmeter. Größere Flächen, Schimmel in der Wand oder schnell wiederkehrend: Vermieter oder Fachleute. Alkohol ist brennbar: keine Kerzen, nicht rauchen. Keinen Chlorreiniger und keinen Essig verwenden."),
        NHouseTip(id: "abfluss", area: .bad, title: "Abfluss langsam oder riecht", symbol: "drop.circle", minutes: 15,
                  need: ["Saugglocke (Pümpel)", "Eimer", "Handschuhe", "Heißes Wasser"],
                  steps: ["Sieb oder Stöpsel herausnehmen und Haare entfernen.",
                          "Einen Topf heißes, nicht kochendes Wasser hineingießen.",
                          "Überlauf mit einem nassen Lappen zuhalten und kräftig pümpeln.",
                          "Hilft das nicht: Eimer unter das Waschbecken stellen und den Siphon von Hand abschrauben.",
                          "Siphon ausspülen, wieder fest anschrauben, Wasser laufen lassen und auf Tropfen prüfen."],
                  gentle: "Alles ohne Chemie.",
                  tip: "Ein Haarsieb im Abfluss erspart das meiste.",
                  caution: "Chemische Rohrreiniger sind stark ätzend. Mit Kind im Haushalt besser gar nicht erst kaufen."),
        NHouseTip(id: "armaturen", area: .bad, title: "Kalk an Wasserhahn und Becken", symbol: "drop.halffull", minutes: 10,
                  need: ["Zitronensäure", "Küchenpapier", "Mikrofasertuch"],
                  steps: ["Warmes Wasser mit 1 bis 2 Esslöffeln Zitronensäure mischen.",
                          "Küchenpapier damit tränken und um den Wasserhahn wickeln.",
                          "15 bis 30 Minuten einwirken lassen.",
                          "Abnehmen und mit klarem Wasser abspülen.",
                          "Mit dem Mikrofasertuch trocken polieren."],
                  gentle: "Zitronensäure statt Essig: kaum Geruch.",
                  tip: "Nach dem Duschen kurz trocken wischen erspart das Entkalken fast ganz.",
                  caution: "Nicht auf Marmor oder anderem Naturstein, Säure greift ihn an. Bei Messing oder vergoldeten Armaturen erst an einer kleinen Stelle testen."),
        NHouseTip(id: "spiegel", area: .bad, title: "Spiegel und Glas ohne Streifen", symbol: "rectangle.portrait", minutes: 5,
                  need: ["Warmes Wasser", "1 Tropfen Spülmittel", "2 Mikrofasertücher"],
                  steps: ["Wasser mit einem Tropfen Spülmittel mischen.",
                          "Mit dem feuchten Tuch abwischen.",
                          "Sofort mit dem zweiten, trockenen Tuch nachpolieren."],
                  gentle: "Kein Glasreiniger-Spray nötig."),

        // MARK: Waesche
        NHouseTip(id: "waschmaschine", area: .waesche, title: "Waschmaschine riecht", symbol: "washer", minutes: 20,
                  need: ["Vollwaschmittel als Pulver", "Lappen", "Alte Zahnbürste", "Handtuch und flache Schale"],
                  steps: ["Flusensieb unten vorne öffnen. Vorher Handtuch und Schale drunter, es kommt Wasser.",
                          "Sieb ausspülen und wieder fest eindrehen.",
                          "Waschmittelschublade herausziehen und auswaschen.",
                          "Gummidichtung an der Tür auswischen, auch in der Falte.",
                          "Eine leere Wäsche bei 60 Grad oder mehr mit Vollwaschmittel-Pulver laufen lassen.",
                          "Ab jetzt Tür und Schublade nach dem Waschen offen lassen."],
                  gentle: "Kein Spezialreiniger nötig, Vollwaschmittel bei 60 Grad reicht meist.",
                  tip: "Wer fast nur kalt oder mit Flüssigwaschmittel wäscht, bekommt eher Geruch. Einmal im Monat 60 Grad hilft.",
                  caution: "Tür nur offen lassen, wenn kein Kind hineinklettern kann. Kindersicherung nutzen."),
        NHouseTip(id: "flecken", area: .waesche, title: "Flecken: erste Hilfe", symbol: "drop", minutes: 5,
                  need: ["Kaltes Wasser", "Gallseife", "Spülmittel"],
                  steps: ["Schnell sein und tupfen, nicht reiben.",
                          "Blut, Ei, Milch: nur kalt ausspülen, warm macht sie fest.",
                          "Fett und Öl: einen Tropfen Spülmittel einmassieren und kurz wirken lassen.",
                          "Gras, Obst, Rotwein: Gallseife anfeuchten und einreiben.",
                          "Danach normal waschen und vor dem Trocknen prüfen, ob der Fleck weg ist."],
                  gentle: "Gallseife und Spülmittel sind mild und riechen kaum.",
                  tip: "Ein Fleck, der im Trockner war, geht kaum noch raus.",
                  caution: "Erst an einer versteckten Stelle testen, besonders bei bunten Sachen."),
        NHouseTip(id: "muffig", area: .waesche, title: "Wäsche riecht muffig", symbol: "wind", minutes: 5,
                  need: ["Vollwaschmittel", "Wäscheständer"],
                  steps: ["Wäsche direkt nach dem Waschen aus der Maschine nehmen.",
                          "Die Trommel nur zu etwa drei Vierteln füllen.",
                          "Locker und mit Abstand aufhängen, am besten in einem gut gelüfteten Raum.",
                          "Handtücher und Bettwäsche bei 60 Grad waschen.",
                          "Riecht sie trotzdem: Waschmaschine reinigen, dafür gibt es eine eigene Anleitung."],
                  gentle: "Weichspüler und Duftperlen kannst du weglassen. Sie reizen empfindliche Atemwege und Haut."),

        // MARK: Wohnen
        NHouseTip(id: "matratze", area: .wohnen, title: "Matratze auffrischen", symbol: "bed.double", minutes: 15,
                  need: ["Natron", "Feines Sieb", "Staubsauger"],
                  steps: ["Bettzeug abziehen und waschen.",
                          "Natron mit dem Sieb dünn auf die Matratze streuen.",
                          "Ein paar Stunden einwirken lassen, Fenster auf.",
                          "Gründlich absaugen.",
                          "Matratze beim Neubeziehen wenden oder drehen."],
                  gentle: "Natron bindet Gerüche ohne Duftstoffe."),
        NHouseTip(id: "staub", area: .wohnen, title: "Staub wischen ohne Aufwirbeln", symbol: "aqi.low", minutes: 15,
                  need: ["Mikrofasertuch, leicht feucht", "Staubsauger, am besten mit HEPA-Filter"],
                  steps: ["Fenster auf.",
                          "Von oben nach unten arbeiten: Regale, dann Möbel, zuletzt der Boden.",
                          "Mit dem leicht feuchten Tuch wischen, nicht trocken.",
                          "Tuch zwischendurch ausspülen.",
                          "Zum Schluss saugen oder feucht wischen."],
                  gentle: "Feucht wischen wirbelt kaum Staub auf. Staubwedel und Sprays lieber weglassen."),
        NHouseTip(id: "polster", area: .wohnen, title: "Fleck im Teppich oder Sofa", symbol: "sofa", minutes: 10,
                  need: ["Küchenpapier", "Kaltes Wasser", "Spülmittel"],
                  steps: ["Flüssigkeit sofort mit Küchenpapier auftupfen, nicht reiben.",
                          "Ein Glas kaltes Wasser mit einem Tropfen Spülmittel mischen.",
                          "Damit von außen nach innen tupfen.",
                          "Mit klarem Wasser nachtupfen.",
                          "Trocken tupfen und gut trocknen lassen."],
                  gentle: "Spülmittel und Wasser reichen meist, kein Polsterspray nötig.",
                  caution: "Erst an einer versteckten Stelle testen. Beim Sofa auf das Pflegeetikett schauen."),
        NHouseTip(id: "fenster", area: .wohnen, title: "Fenster putzen", symbol: "window.vertical.closed", minutes: 15,
                  need: ["Eimer warmes Wasser", "Spritzer Spülmittel", "Abzieher", "Mikrofasertücher"],
                  steps: ["Rahmen zuerst abwischen.",
                          "Scheibe mit dem nassen Tuch einwaschen.",
                          "Mit dem Abzieher von oben nach unten abziehen, Gummi nach jeder Bahn abwischen.",
                          "Ränder mit dem trockenen Tuch nachwischen."],
                  gentle: "Spülmittelwasser statt Glasreiniger-Spray.",
                  tip: "Nicht in praller Sonne putzen, sonst gibt es Streifen.",
                  caution: "Mit Kind in der Nähe: offene Fenster nie unbeaufsichtigt lassen.")
    ]
}
