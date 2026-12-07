import SwiftUI

// Nur fuer Bildschirmfotos im Simulator: zeigt einzelne Seiten direkt an.
struct NLegacyShot: Identifiable {
    let id: String
}

struct NLegacyShotView: View {
    @EnvironmentObject private var state: AppState
    let name: String

    private var task: TaskItem? { state.tasks.first(where: { $0.steps.count > 2 }) ?? state.tasks.first }

    var body: some View {
        switch name {
        case "medikation": NavigationStack { NMedikationView() }.nSkin()
        case "kalender": NavigationStack { CalendarView() }.nSkin()
        case "termin":
            if let id = CalendarStore.shared.entries.first?.id { NavigationStack { AppointmentDetailView(id: id) }.nSkin() }
        case "termin-neu": AppointmentEditSheet(existing: nil).nSkin()
        case "neu": AddTaskSheet().nSkin()
        case "bearbeiten": if let task { EditTaskSheet(taskID: task.id).nSkin() }
        case "erinnerung": if let task { TaskReminderSheet(taskID: task.id).nSkin() }
        case "coach": if let task { NavigationStack { TaskCoachView(taskID: task.id) }.nSkin() }
        case "timer": NHaushaltView().nSkin()
        case "journal": NavigationStack { NJournalView() }.nSkin()
        case "gedanken": NavigationStack { ThoughtsView() }.nSkin()
        case "begleiter": NavigationStack { LocalCompanionView() }.nSkin()
        case "arzt": NavigationStack { NArztzettel() }.nSkin()
        case "fachrichtungen": MedicalSpecialtiesView().nSkin()
        case "suche": KGlobalSearchView().nSkin()
        case "sicherung": NavigationStack { BackupView() }.nSkin()
        case "einstellungen": NavigationStack { NDatenView() }.nSkin()
        case "nfc": NavigationStack { NNfcInfo() }.nSkin()
        case "fokus": if let task { NStepFocusView(taskID: task.id) {} }
        case "fokus-8bit": if let task { NFocusView(taskID: task.id) {} }
        case "story": NDayStory {}
        case "kopfleeren", "kopfleeren-sprechen", "kopfleeren-gespraech":
            NavigationStack { NBrainDumpView() }.nSkin()
                .onAppear { UserDefaults.standard.set(name == "kopfleeren" ? 0 : (name == "kopfleeren-sprechen" ? 1 : 2), forKey: "kompass.n.dumpMode.v1") }
        case "haushalt": NavigationStack { NHouseTipsView() }.nSkin()
        case "haushalt-tipp": NavigationStack { NHouseTipView(tip: NHouseContent.tips[0]) }.nSkin()
        case "haushalt-frage": NavigationStack { NHouseAskView(tip: NHouseContent.tips[0]) }.nSkin()
        case "stimme": NavigationStack { NVoicePickerView() }.nSkin()
        case "journal-einstellungen": NavigationStack { NJournalSettingsView() }.nSkin()
        default: Text(name)
        }
    }
}
