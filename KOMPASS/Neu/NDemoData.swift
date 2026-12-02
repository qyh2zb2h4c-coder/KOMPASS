import Foundation

// Nur fuer Bildschirmfotos im Simulator. Auf dem iPhone wird nichts davon ausgefuehrt.
enum NDemoData {
    @MainActor static func seed(_ state: AppState) {
        #if targetEnvironment(simulator)
        guard state.tasks.isEmpty else { return }
        let cal = Calendar.current
        var wash = TaskItem(title: "Wäsche")
        wash.repeatEveryDays = 3
        wash.steps = ["Waschmittel ins Fach geben", "Weichspüler einfüllen", "Auf täglich 60 stellen, 30°",
                      "Stickerscan: Waschmaschine starten", "Trockner entfusseln", "Wasser aus dem Trockner ausgießen",
                      "Müll prüfen, ggfs. Müllsack entnehmen", "Gelben Sack auf dem Balkon wechseln"].map { CoachStep(text: $0) }
        var bath = TaskItem(title: "Badezimmer putzen")
        bath.repeatEveryDays = 7
        bath.steps = ["WC-Pulver in die Toilette", "Spiegel putzen", "Waschbecken wischen"].map { CoachStep(text: $0) }
        var tax = TaskItem(title: "Steuerunterlagen sortieren")
        tax.created = Date().addingTimeInterval(-3600)
        var done1 = TaskItem(title: "Rezept abholen")
        done1.done = true; done1.lastCompletedDate = Date().addingTimeInterval(-7200)
        var done2 = TaskItem(title: "Müll rausbringen")
        done2.done = true; done2.lastCompletedDate = Date().addingTimeInterval(-5000)
        var done3 = TaskItem(title: "Spülmaschine ausräumen")
        done3.done = true; done3.lastCompletedDate = Date().addingTimeInterval(-3000)
        var later = TaskItem(title: "Fahrrad aufpumpen")
        later.nextDueDate = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: Date()))
        state.tasks = [wash, bath, tax, done1, done2, done3, later]
        NStats.setEstimate(tax.id, minutes: 30)
        if state.journal.isEmpty {
            var a = JournalEntry(mood: 4, title: "Guter Vormittag", body: "Wäsche ohne Aufschieben geschafft. Der Splash am Morgen hilft irgendwie.")
            a.date = Date().addingTimeInterval(-3 * 3600)
            var b = JournalEntry(mood: 2, title: "", body: "Viel zu viel im Kopf, Termin beim Arzt vergessen einzutragen.")
            b.date = Date().addingTimeInterval(-26 * 3600); b.markedForDoctor = true
            var c = JournalEntry(mood: 3, title: "Ok", body: "")
            c.date = Date().addingTimeInterval(-3 * 86400)
            state.journal = [a, b, c]
        }
        ThoughtsStore.shared.add("Schuhe zum Schuster bringen")
        ThoughtsStore.shared.add("Idee: Fahrrad wieder fit machen")
        ThoughtsStore.shared.add("Schlafprobleme seit zwei Wochen", forAppointment: true)
        if CalendarStore.shared.entries.isEmpty {
            CalendarStore.shared.save(KAppointment(title: "Zahnarzt", start: Date().addingTimeInterval(50 * 60)))
            CalendarStore.shared.save(KAppointment(title: "Physio", start: cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()))
        }
        let records = [KTimerRecord(id: "appliance.Waschmaschine", title: "Waschmaschine", endsAt: Date().addingTimeInterval(41 * 60), minutes: 60),
                       KTimerRecord(id: "appliance.Spülmaschine", title: "Spülmaschine", endsAt: Date().addingTimeInterval(12 * 60), minutes: 65)]
        if let data = try? JSONEncoder().encode(records) { UserDefaults.standard.set(data, forKey: "kompass.b5.timers.v1") }
        var settings = state.settings
        settings.lastTakenDay = AppState.dayString(Date())
        state.settings = settings
        NMedication.recordTaken(Date().addingTimeInterval(-3 * 3600))
        UserDefaults.standard.set(10, forKey: NPrefs.medHours)
        #endif
    }
}
