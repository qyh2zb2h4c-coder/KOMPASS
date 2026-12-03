import Foundation

// 2.6: Inhalte fuer "Fuer mich" – Selbstwert, Selbstachtung, Selbstmitgefuehl.
// Eigene Texte, warm und erwachsen, ohne Druck. Keine Serien, kein "du musst".

struct NSWArea: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String
    let line: String
    let tint: UInt32
}

struct NSWExercise: Identifiable, Hashable {
    let id: String
    let area: String
    let title: String
    let minutes: Int
    let intro: String
    let steps: [String]          // jede Stufe ist eine Frage oder Anleitung mit Schreibfeld
    let closing: String
}

enum NSWContent {

    static let areas: [NSWArea] = [
        NSWArea(id: "wert", name: "Mein Wert", symbol: "heart.fill", line: "Was dich ausmacht, unabhängig von Leistung", tint: 0xFF6B8A),
        NSWArea(id: "achtung", name: "Selbstachtung", symbol: "shield.lefthalf.filled", line: "Grenzen, Nein sagen, für dich einstehen", tint: 0x5B8CFF),
        NSWArea(id: "mitgefuehl", name: "Selbstmitgefühl", symbol: "hands.and.sparkles.fill", line: "Freundlich mit dir sein, wenn es schwer ist", tint: 0xB57BFF),
        NSWArea(id: "staerken", name: "Stärken und Erfolge", symbol: "star.fill", line: "Was du kannst und schon geschafft hast", tint: 0xFFB547),
        NSWArea(id: "fuersorge", name: "Fürsorge", symbol: "leaf.fill", line: "Körper, Ruhe, Bedürfnisse", tint: 0x3CCB8C),
        NSWArea(id: "werte", name: "Werte und Richtung", symbol: "location.north.line.fill", line: "Was dir wichtig ist und wohin du willst", tint: 0x2FC6D6),
        NSWArea(id: "adhs", name: "ADHS und ich", symbol: "bolt.heart.fill", line: "Dein Kopf ist anders, nicht falsch", tint: 0xFF8A2B),
        NSWArea(id: "beziehung", name: "Ich und andere", symbol: "person.2.fill", line: "Wie du behandelt werden willst", tint: 0xE8607A),
    ]

    static func area(_ id: String) -> NSWArea { areas.first { $0.id == id } ?? areas[0] }

    // MARK: Fragen

    static let questions: [String: [String]] = [
        "wert": [
            "Was mag ich an mir, das nichts mit Leistung zu tun hat?",
            "Wann habe ich mich zuletzt wertvoll gefühlt, ohne etwas dafür getan zu haben?",
            "Welche drei Eigenschaften würden Menschen, die mich mögen, über mich sagen?",
            "Woran merke ich, dass ich mich selbst klein mache?",
            "Was würde sich ändern, wenn ich glauben würde, dass ich genug bin?",
            "Welcher Satz über mich selbst begleitet mich seit der Kindheit, und stimmt er heute noch?",
            "Was habe ich anderen schon gegeben, ohne dass es mir bewusst war?",
            "Wofür bin ich mir heute dankbar?",
            "Wie würde ich einen Menschen beschreiben, der genau so ist wie ich, wenn ich ihn mögen würde?",
            "Was an mir ist einzigartig, auch wenn es mir selbst normal vorkommt?",
            "Welche Meinung über mich habe ich von jemand anderem übernommen, ohne sie zu prüfen?",
            "Was würde ich mir erlauben, wenn ich mich selbst wichtig nehmen würde?",
        ],
        "achtung": [
            "Wo habe ich zuletzt Ja gesagt, obwohl ich Nein meinte?",
            "Welche Grenze ist mir wichtig, auch wenn ich sie selten ausspreche?",
            "Was lasse ich mir gefallen, das ich bei einem Freund nicht akzeptieren würde?",
            "Wie fühlt sich mein Körper an, wenn eine Grenze überschritten wird?",
            "Welches Nein würde mir diese Woche guttun?",
            "Wofür muss ich mich nicht mehr entschuldigen?",
            "Wann habe ich zuletzt für mich eingestanden, und wie war das?",
            "Was verdiene ich in meinen Beziehungen, ohne es mir erst verdienen zu müssen?",
            "Welche Versprechen an mich selbst habe ich gehalten?",
            "Was würde ein Mensch, der sich selbst achtet, heute anders machen?",
            "Wo gebe ich mehr, als ich habe?",
            "Welche Erwartung anderer darf ich heute enttäuschen?",
        ],
        "mitgefuehl": [
            "Was sagt mein innerer Kritiker gerade, und würde ich so mit einem Freund reden?",
            "Was brauche ich jetzt gerade, ganz ehrlich?",
            "Welchen Fehler trage ich noch mit mir herum, den ich mir verzeihen darf?",
            "Was würde ich einem Freund in meiner Lage sagen?",
            "Wofür war ich heute zu streng mit mir?",
            "Was habe ich heute trotz allem geschafft, auch wenn es klein war?",
            "Wie kann ich mich heute ein bisschen besser behandeln?",
            "Was darf heute unperfekt bleiben?",
            "Welcher Teil von mir braucht gerade Verständnis statt Druck?",
            "Wann war ich zuletzt geduldig mit mir, und was hat das bewirkt?",
            "Was ist menschlich an dem, was mir gerade schwerfällt?",
            "Welche Worte hätte ich als Kind gebraucht, und kann ich sie mir heute sagen?",
        ],
        "staerken": [
            "Was ist mir in letzter Zeit gut gelungen?",
            "Welche Schwierigkeit habe ich gemeistert, auf die ich stolz sein darf?",
            "Was fällt mir leicht, was anderen schwerfällt?",
            "Für welche Fähigkeit fragen mich andere um Hilfe?",
            "Welche Stärke hat mir durch eine schwere Zeit geholfen?",
            "Was habe ich mir selbst beigebracht?",
            "Wann war ich mutig, auch wenn es niemand gesehen hat?",
            "Welches Kompliment habe ich bekommen und kleingeredet?",
            "Was habe ich dieses Jahr geschafft, das ich letztes Jahr nicht konnte?",
            "In welchen Momenten bin ich ganz in meinem Element?",
            "Welche meiner Eigenschaften war früher ein Problem und ist heute eine Stärke?",
            "Worauf bin ich stolz, auch wenn es klein klingt?",
        ],
        "fuersorge": [
            "Wie geht es meinem Körper gerade, wenn ich kurz hinspüre?",
            "Habe ich heute genug getrunken, gegessen und mich bewegt?",
            "Was tut mir wirklich gut, und wann habe ich es zuletzt gemacht?",
            "Wovon brauche ich mehr: Ruhe, Bewegung, Menschen oder Alleinsein?",
            "Was raubt mir gerade Energie, und was davon kann ich lassen?",
            "Wie würde ein liebevoller Abend für mich aussehen?",
            "Welche kleine Gewohnheit wäre ein Geschenk an mein zukünftiges Ich?",
            "Wann habe ich zuletzt richtig gut geschlafen, und was war da anders?",
            "Was darf ich heute weglassen, damit ich mich nicht überfordere?",
            "Welcher Ort gibt mir Kraft?",
            "Wie kann ich mir heute etwas Gutes tun, das weniger als fünf Minuten dauert?",
            "Was sagt mir mein Körper schon länger, das ich überhört habe?",
        ],
        "werte": [
            "Was ist mir im Leben wirklich wichtig?",
            "Woran möchte ich mich am Ende dieses Jahres erinnern?",
            "Welcher Mensch inspiriert mich, und was davon steckt auch in mir?",
            "Wann habe ich zuletzt im Einklang mit meinen Werten gehandelt?",
            "Wofür möchte ich mehr Zeit haben?",
            "Was würde ich tun, wenn ich keine Angst vor dem Urteil anderer hätte?",
            "Welche Art Mensch möchte ich sein, wenn es schwierig wird?",
            "Was soll in fünf Jahren anders sein, und was soll genau so bleiben?",
            "Wofür lohnt es sich für mich, auch mal unbequem zu sein?",
            "Welche Entscheidung habe ich getroffen, die zu mir passt, auch wenn andere sie nicht verstanden?",
            "Was gibt meinem Alltag Sinn?",
            "Welchen kleinen Schritt kann ich heute in die Richtung gehen, die mir wichtig ist?",
        ],
        "adhs": [
            "Was kann mein Kopf besonders gut, gerade weil er anders funktioniert?",
            "Wofür habe ich mich früher geschämt, das eigentlich mit ADHS zu tun hatte?",
            "Welche Hilfsmittel und Tricks funktionieren für mich, und darf ich stolz darauf sein?",
            "Wann hat mir mein Hyperfokus schon etwas Großartiges ermöglicht?",
            "Was würde ich meinem jüngeren Ich über ADHS sagen?",
            "Welche Aufgabe habe ich erledigt, obwohl es mir richtig schwerfiel?",
            "Wo erwarte ich von mir, wie ein Gehirn ohne ADHS zu funktionieren?",
            "Was brauche ich, damit mein Alltag zu meinem Kopf passt, statt umgekehrt?",
            "Welche Stärke zeigt sich in meiner Spontaneität, Kreativität oder Energie?",
            "Wie kann ich mir heute einen vergessenen Termin oder ein Chaos verzeihen?",
            "Wer in meinem Leben versteht mich, so wie ich bin?",
            "Was habe ich trotz ADHS aufgebaut, und was gerade deswegen?",
        ],
        "beziehung": [
            "Wie möchte ich von anderen behandelt werden?",
            "Bei wem kann ich ganz ich selbst sein?",
            "Welche Beziehung tut mir gut, und warum?",
            "Wo passe ich mich so sehr an, dass ich mich selbst verliere?",
            "Wem möchte ich mehr Zeit schenken, und wem weniger?",
            "Was schätzen andere an mir, das ich selbst übersehe?",
            "Wann habe ich mich zuletzt verstanden gefühlt?",
            "Welche Art Freundschaft gebe ich, und bekomme ich sie auch zurück?",
            "Was darf ich von anderen erwarten?",
            "Wofür möchte ich mich bei jemandem bedanken?",
            "Wen bewundere ich für die Art, wie er mit sich selbst umgeht?",
            "Was möchte ich jemandem endlich sagen?",
        ],
    ]

    static var allQuestions: [(area: String, text: String)] {
        areas.flatMap { a in (questions[a.id] ?? []).map { (a.id, $0) } }
    }

    // MARK: Bewusstmachungen

    static let reminders: [String] = [
        "Dein Wert hängt nicht davon ab, wie viel du heute geschafft hast.",
        "Du musst dir Ruhe nicht verdienen.",
        "Du darfst Nein sagen, ohne es zu begründen.",
        "Ein schwerer Tag macht dich nicht zu einem schwachen Menschen.",
        "Du bist nicht zu viel. Manche Räume sind nur zu klein.",
        "Fehler zeigen, dass du etwas versuchst.",
        "Du darfst dich so behandeln, wie du einen guten Freund behandelst.",
        "Dein Kopf funktioniert anders, nicht falsch.",
        "Fortschritt zählt auch, wenn ihn niemand sieht.",
        "Du darfst Hilfe annehmen. Das ist keine Schwäche.",
        "Gefühle sind Botschaften, keine Urteile über dich.",
        "Du bist mehr als deine To-do-Liste.",
        "Pausen gehören zum Weg, sie sind kein Umweg.",
        "Was andere über dich denken, sagt oft mehr über sie.",
        "Du darfst dich verändern und trotzdem du bleiben.",
        "Du hast schon viele Tage überstanden, die du für unmöglich gehalten hast.",
        "Du darfst stolz auf dich sein, ohne zu vergleichen.",
        "Klein anfangen ist auch anfangen.",
        "Deine Bedürfnisse sind nicht weniger wichtig als die der anderen.",
        "Du musst nicht perfekt sein, um geliebt zu werden.",
        "Es ist in Ordnung, heute nur das Nötigste zu schaffen.",
        "Du darfst Raum einnehmen.",
        "Freundlichkeit dir selbst gegenüber macht dich nicht faul, sie macht dich stabil.",
        "Du bist nicht allein mit dem, was dir schwerfällt.",
        "Deine Geschichte ist noch nicht zu Ende geschrieben.",
        "Vergleiche dich mit dem, der du gestern warst, nicht mit anderen.",
        "Es ist mutig, ehrlich zu sich selbst zu sein.",
        "Was du fühlst, ist berechtigt, auch wenn andere es nicht verstehen.",
        "Du darfst Menschen loslassen, die dir nicht guttun.",
        "Jeder erledigte Schritt ist ein Beweis, dass du es kannst.",
        "Du bist es wert, dass man dir zuhört, auch du selbst.",
        "Ein Neuanfang ist an jedem Tag erlaubt, auch mittags.",
        "Deine Sensibilität ist eine Stärke, kein Makel.",
        "Du darfst Dinge anders machen als alle anderen.",
        "Wer dich wirklich mag, mag auch deine chaotischen Seiten.",
        "Du hast Gutes verdient, einfach weil du da bist.",
        "Grenzen sind keine Mauern, sondern Türen mit Schlüssel.",
        "Du darfst müde sein.",
        "Was du heute für dich tust, spürt dein zukünftiges Ich.",
        "Du bist nicht dein schlechtester Moment.",
        "Langsam ist auch eine Geschwindigkeit.",
        "Du darfst dich selbst an die erste Stelle setzen, ohne egoistisch zu sein.",
        "Dein Leben muss für niemanden außer dir Sinn ergeben.",
        "Es ist okay, nicht alles zu verstehen, auch dich selbst nicht.",
        "Du hast das Recht, dich zu irren und es besser zu machen.",
        "Du bist liebenswert, auch an Tagen, an denen du es nicht fühlst.",
        "Dein Durchhalten ist bemerkenswert.",
        "Du darfst feiern, was gut läuft.",
        "Achtsam mit dir zu sein ist eine Fähigkeit, die man üben kann.",
        "Du bist genug. Heute, so wie du bist.",
    ]

    // MARK: Tagebuch-Impulse

    static let diaryPrompts: [String] = [
        "Was hat mich heute bewegt?",
        "Was war heute gut, auch wenn es klein war?",
        "Was ging mir heute nicht aus dem Kopf?",
        "Wofür bin ich heute dankbar?",
        "Was hat mich heute Energie gekostet, und was hat mir welche gegeben?",
        "Welcher Moment heute war nur für mich?",
        "Was möchte ich morgen anders machen, und was genau so?",
        "Was habe ich heute über mich gelernt?",
        "Mit wem habe ich heute gesprochen, und wie ging es mir dabei?",
        "Was hat mich heute zum Lachen gebracht?",
        "Was liegt mir auf dem Herzen?",
        "Welches Gefühl war heute am stärksten?",
        "Was würde ich heute gern loslassen?",
        "Worauf freue ich mich?",
        "Was war heute schwer, und wie bin ich damit umgegangen?",
        "Was habe ich heute für mich getan?",
        "Welcher Gedanke hat mich heute begleitet?",
        "Wenn heute ein Wetter wäre, welches und warum?",
        "Was habe ich heute geschafft, obwohl ich keine Lust hatte?",
        "Was möchte ich mir für morgen vornehmen, ganz klein?",
        "Welche Begegnung heute war besonders?",
        "Was hat mich heute überrascht?",
        "Was hätte ich heute gebraucht?",
        "Was nehme ich aus diesem Tag mit?",
    ]

    // MARK: Uebungen

    static let exercises: [NSWExercise] = [
        NSWExercise(id: "freundesbrief", area: "mitgefuehl", title: "Brief wie an einen Freund", minutes: 10,
                    intro: "Wir sind oft viel strenger mit uns als mit Menschen, die wir mögen. In dieser Übung schreibst du dir selbst, so wie ein guter Freund es tun würde.",
                    steps: ["Was macht dir gerade zu schaffen? Beschreib es ehrlich, ohne es kleinzureden.",
                            "Stell dir einen Freund vor, der dich gut kennt und dich mag. Was würde er dir dazu sagen?",
                            "Was würde er an dir schätzen, gerade in dieser Lage?",
                            "Welchen freundlichen Rat würde er dir für die nächsten Tage geben?"],
                    closing: "Lies dir den Brief in ein paar Tagen noch einmal durch. Die Worte gelten auch dann."),
        NSWExercise(id: "kritiker", area: "mitgefuehl", title: "Den inneren Kritiker umformulieren", minutes: 8,
                    intro: "Die kritische Stimme im Kopf will dich oft schützen, wählt aber harte Worte. Hier übersetzt du sie in eine Sprache, die dir hilft.",
                    steps: ["Was sagt dein innerer Kritiker gerade? Schreib es wörtlich auf.",
                            "Wovor will er dich vielleicht schützen?",
                            "Formuliere denselben Gedanken neu, freundlich und hilfreich.",
                            "Was ist ein kleiner nächster Schritt, der zu dieser freundlichen Stimme passt?"],
                    closing: "Du musst den Kritiker nicht loswerden. Es reicht, ihm nicht immer das letzte Wort zu lassen."),
        NSWExercise(id: "pause", area: "mitgefuehl", title: "Drei-Schritte-Pause", minutes: 3,
                    intro: "Eine kurze Übung für Momente, in denen es schwer wird. Atme vor jedem Schritt einmal tief durch.",
                    steps: ["Benenne, was gerade los ist: Was fühlst du, und wo im Körper spürst du es?",
                            "Erinnere dich: Anderen geht es auch so. Schreib einen Satz, der dich daran erinnert, dass du damit nicht allein bist.",
                            "Was würdest du dir jetzt gern sagen? Schreib einen freundlichen Satz an dich."],
                    closing: "Leg kurz eine Hand auf die Brust oder den Bauch, wenn du magst, und atme noch dreimal ruhig."),
        NSWExercise(id: "dreigute", area: "wert", title: "Drei gute Dinge über mich", minutes: 5,
                    intro: "Wir merken uns Fehler leichter als Gutes. Diese Übung dreht das um. Sie wirkt am besten, wenn du sie öfter machst.",
                    steps: ["Eine Sache, die ich heute oder in letzter Zeit gut gemacht habe:",
                            "Eine Eigenschaft, die ich an mir mag:",
                            "Etwas, das ich für einen anderen Menschen getan habe:"],
                    closing: "Diese drei Dinge kannst du auch in deine Sammlung übernehmen, damit du sie an schweren Tagen findest."),
        NSWExercise(id: "wertliste", area: "wert", title: "Mein Wert ohne Leistung", minutes: 8,
                    intro: "Viele Menschen mit ADHS haben gelernt, sich über Leistung zu definieren. Hier geht es um das, was dich ausmacht, auch an Tagen, an denen nichts klappt.",
                    steps: ["Was mögen Menschen an dir, das nichts mit Leistung zu tun hat?",
                            "Welche deiner Eigenschaften wären auch an einem schlechten Tag noch da?",
                            "Wie würdest du dich beschreiben, wenn du nur deine Art, nicht deine Ergebnisse beschreiben dürftest?",
                            "Schreib einen Satz, den du dir an schlechten Tagen vorlesen möchtest."],
                    closing: "Dein Wert war vor dieser Übung schon da. Du hast ihn nur sichtbar gemacht."),
        NSWExercise(id: "glaubenssatz", area: "wert", title: "Einen alten Glaubenssatz prüfen", minutes: 10,
                    intro: "Manche Sätze über uns haben wir früh gelernt und nie hinterfragt. Hier schaust du dir einen davon genauer an.",
                    steps: ["Welcher Satz über dich taucht immer wieder auf? Zum Beispiel: Ich bin faul, ich bin zu viel, ich schaffe nichts.",
                            "Woher kommt dieser Satz? Wer hat das gesagt oder gezeigt?",
                            "Welche Erfahrungen sprechen gegen diesen Satz? Sammle mindestens drei.",
                            "Wie lautet ein fairer, ehrlicher Satz, der besser zu dir passt?"],
                    closing: "Ein neuer Satz fühlt sich am Anfang ungewohnt an. Das ist normal. Er wird mit jeder Wiederholung vertrauter."),
        NSWExercise(id: "grenzen", area: "achtung", title: "Grenzen-Check", minutes: 8,
                    intro: "Grenzen schützen deine Energie und deine Selbstachtung. Diese Übung hilft dir, eine Grenze zu finden und in Worte zu fassen.",
                    steps: ["In welcher Situation fühlst du dich gerade ausgenutzt, überfordert oder übergangen?",
                            "Was genau ist dir dabei zu viel?",
                            "Welche Grenze möchtest du ziehen? Schreib sie als klaren Satz.",
                            "Wie könntest du sie freundlich und klar aussprechen? Formuliere einen Satz, den du sagen könntest."],
                    closing: "Eine Grenze muss nicht perfekt formuliert sein. Es reicht, sie ernst zu nehmen."),
        NSWExercise(id: "neinsagen", area: "achtung", title: "Nein sagen üben", minutes: 5,
                    intro: "Nein zu anderen ist oft Ja zu dir. Hier bereitest du ein Nein vor, damit es im echten Moment leichter fällt.",
                    steps: ["Wozu möchtest du demnächst Nein sagen?",
                            "Was befürchtest du, wenn du Nein sagst?",
                            "Was gewinnst du, wenn du Nein sagst?",
                            "Schreib dein Nein in einem kurzen, freundlichen Satz. Ohne lange Begründung."],
                    closing: "Du darfst dir Zeit lassen. Ein \u{201E}Ich melde mich dazu\u{201C} ist auch ein guter Anfang."),
        NSWExercise(id: "versprechen", area: "achtung", title: "Versprechen an mich", minutes: 5,
                    intro: "Selbstachtung wächst, wenn wir kleine Versprechen an uns selbst halten. Wähle eines, das wirklich machbar ist.",
                    steps: ["Was möchtest du dir diese Woche versprechen? Klein und konkret.",
                            "Warum ist dir das wichtig?",
                            "Was hilft dir, es zu halten? Eine Erinnerung, ein fester Ort, eine Uhrzeit?"],
                    closing: "Wenn es nicht klappt, ist das kein Versagen. Dann wird das Versprechen einfach kleiner."),
        NSWExercise(id: "erfolge", area: "staerken", title: "Meine Erfolgsliste", minutes: 10,
                    intro: "Mit ADHS gehen Erfolge oft im nächsten Chaos unter. Hier holst du sie zurück ans Licht, große wie kleine.",
                    steps: ["Was hast du in diesem Jahr geschafft? Alles zählt.",
                            "Welche Hürde hast du überwunden, die dir am Anfang unüberwindbar vorkam?",
                            "Wann warst du mutig?",
                            "Welcher dieser Erfolge macht dich am meisten stolz, und warum?"],
                    closing: "Diese Liste ist ein Beweis. Hol sie raus, wenn dir die Stimme sagt, dass du nichts schaffst."),
        NSWExercise(id: "staerkenfinder", area: "staerken", title: "Stärken finden", minutes: 8,
                    intro: "Stärken fühlen sich oft selbstverständlich an, deshalb übersehen wir sie. Diese Fragen helfen beim Finden.",
                    steps: ["Wofür fragen dich andere um Rat oder Hilfe?",
                            "Was machst du so gern, dass du die Zeit vergisst?",
                            "Welche Eigenschaft hat dich durch eine schwere Zeit getragen?",
                            "Wie könntest du eine dieser Stärken diese Woche bewusst einsetzen?"],
                    closing: "Stärken werden stärker, wenn man sie bemerkt."),
        NSWExercise(id: "koerper", area: "fuersorge", title: "Körper-Check-in", minutes: 4,
                    intro: "Dein Körper sendet ständig Signale. Mit ADHS gehen sie im Alltag oft unter. Nimm dir kurz Zeit zum Hinspüren.",
                    steps: ["Wie fühlen sich gerade Kopf, Schultern, Bauch und Beine an?",
                            "Hast du Hunger, Durst, bist du müde oder brauchst du Bewegung?",
                            "Was würde deinem Körper jetzt gerade guttun?"],
                    closing: "Wenn möglich: Tu das eine Kleine jetzt gleich. Ein Glas Wasser zählt."),
        NSWExercise(id: "beduerfnis", area: "fuersorge", title: "Das Bedürfnis hinter dem Gefühl", minutes: 6,
                    intro: "Hinter starken Gefühlen steckt oft ein Bedürfnis, das gerade zu kurz kommt. Wenn du es kennst, kannst du gezielter für dich sorgen.",
                    steps: ["Welches Gefühl ist gerade am stärksten?",
                            "Was fehlt dir gerade? Ruhe, Nähe, Anerkennung, Klarheit, Sicherheit, Freiheit oder etwas anderes?",
                            "Wie könntest du dir dieses Bedürfnis heute ein kleines Stück erfüllen?"],
                    closing: "Bedürfnisse sind nicht zu viel verlangt. Sie gehören zu dir."),
        NSWExercise(id: "werte", area: "werte", title: "Mein Wertekompass", minutes: 10,
                    intro: "Werte geben Richtung, gerade wenn vieles gleichzeitig wichtig scheint. Hier findest du heraus, was dir wirklich zählt.",
                    steps: ["Denk an einen Moment, in dem du richtig zufrieden mit dir warst. Was war da wichtig?",
                            "Welche drei Werte sind dir im Leben am wichtigsten? Zum Beispiel Ehrlichkeit, Freiheit, Familie, Kreativität.",
                            "Wo lebst du diese Werte schon?",
                            "Was wäre ein kleiner Schritt, um einen davon diese Woche mehr zu leben?"],
                    closing: "Wenn du unsicher bist, was du tun sollst, frag dich: Welche Wahl passt zu meinen Werten?"),
        NSWExercise(id: "zukunft", area: "werte", title: "Brief von meinem zukünftigen Ich", minutes: 10,
                    intro: "Stell dir vor, du bist fünf Jahre älter, und es geht dir gut. Dieses Ich schreibt dir heute einen Brief.",
                    steps: ["Wie geht es deinem zukünftigen Ich? Wie sieht sein Alltag aus?",
                            "Wofür ist es dir heute dankbar?",
                            "Welchen Rat gibt es dir für die nächsten Monate?",
                            "Was möchte es dir unbedingt noch sagen?"],
                    closing: "Dein zukünftiges Ich ist auf deiner Seite."),
        NSWExercise(id: "adhsfrieden", area: "adhs", title: "Frieden mit meinem ADHS-Kopf", minutes: 10,
                    intro: "ADHS bringt Schwierigkeiten mit sich, aber auch Fähigkeiten. Diese Übung hilft dir, beides fair zu sehen.",
                    steps: ["Was fällt dir wegen ADHS schwer, und wofür hast du dich deshalb schon verurteilt?",
                            "Welche Stärken bringt dein Kopf mit? Zum Beispiel Kreativität, Begeisterung, schnelles Denken, Mitgefühl.",
                            "Welche Hilfen und Tricks hast du dir schon aufgebaut? Auch KOMPASS gehört dazu.",
                            "Schreib dir einen Satz, der beides anerkennt: das Schwere und das Starke."],
                    closing: "Du bist nicht dein ADHS, aber es gehört zu dir. Beides darf freundlich behandelt werden."),
        NSWExercise(id: "trotzdem", area: "adhs", title: "Was ich trotzdem geschafft habe", minutes: 6,
                    intro: "Mit ADHS kosten manche Aufgaben viel mehr Kraft als bei anderen. Das verdient Anerkennung.",
                    steps: ["Welche Aufgabe hast du zuletzt erledigt, obwohl sie dir richtig schwerfiel?",
                            "Was hat dir geholfen, sie trotzdem zu schaffen?",
                            "Was sagt das über dich aus?"],
                    closing: "Das, was dir schwerfällt und du trotzdem tust, zählt doppelt."),
        NSWExercise(id: "lobannehmen", area: "beziehung", title: "Ein Lob annehmen", minutes: 5,
                    intro: "Viele wehren Komplimente reflexartig ab. Diese Übung hilft, sie einmal richtig ankommen zu lassen.",
                    steps: ["Welches Kompliment oder Lob hast du in letzter Zeit bekommen?",
                            "Wie hast du reagiert, und was hast du dabei gedacht?",
                            "Was, wenn es einfach stimmt? Schreib auf, was daran wahr sein könnte."],
                    closing: "Ein einfaches \u{201E}Danke, das freut mich\u{201C} reicht als Antwort völlig."),
        NSWExercise(id: "menschen", area: "beziehung", title: "Menschen, die mir guttun", minutes: 8,
                    intro: "Wie wir uns selbst sehen, hängt auch davon ab, mit wem wir Zeit verbringen.",
                    steps: ["Bei welchen Menschen fühlst du dich wohl und angenommen?",
                            "Was machen diese Menschen anders?",
                            "Gibt es Beziehungen, die dich eher klein machen? Was brauchst du dort?",
                            "Wem möchtest du diese Woche schreiben oder Zeit schenken?"],
                    closing: "Du darfst dir aussuchen, wem du Platz in deinem Leben gibst."),
        NSWExercise(id: "abend", area: "fuersorge", title: "Liebevoller Tagesabschluss", minutes: 4,
                    intro: "Ein kurzer Rückblick, der den Tag freundlich abschließt, egal wie er war.",
                    steps: ["Was war heute gut, auch wenn es klein war?",
                            "Was war schwer, und wie bist du damit umgegangen?",
                            "Was darf heute einfach liegen bleiben?",
                            "Ein freundlicher Satz an dich für die Nacht:"],
                    closing: "Gute Nacht. Morgen ist ein neuer Anfang."),
    ]

    static func exercises(in area: String) -> [NSWExercise] { exercises.filter { $0.area == area } }

    // MARK: Taegliche Auswahl (fest pro Tag, damit nichts beim Neuladen springt)

    static func dayIndex(_ date: Date = Date(), salt: Int = 0) -> Int {
        let cal = Calendar.current
        let d = cal.ordinality(of: .day, in: .era, for: date) ?? 0
        return d &* 31 &+ salt
    }
    static func reminderOfDay(_ date: Date = Date(), shift: Int = 0) -> String {
        reminders[abs(dayIndex(date) + shift) % reminders.count]
    }
    static func questionOfDay(_ date: Date = Date(), shift: Int = 0) -> (area: String, text: String) {
        let all = allQuestions
        return all[abs(dayIndex(date, salt: 7) &* 13 + shift) % all.count]
    }
    static func exerciseOfDay(_ date: Date = Date()) -> NSWExercise {
        exercises[abs(dayIndex(date, salt: 3)) % exercises.count]
    }
    static func diaryPrompt(_ date: Date = Date(), shift: Int = 0) -> String {
        diaryPrompts[abs(dayIndex(date, salt: 11) + shift) % diaryPrompts.count]
    }
}
