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
        case "widgets", "widgets-dunkel": NWidgetGallery().environment(\.colorScheme, name == "widgets" ? .light : .dark)
        case "willkommen": NWillkommen {}
        case "comeback": NComebackSheet(days: 9, boxed: 12) { _ in }
        case "kiste": NLaterBoxView()
        case "elfmeter": NPenaltyGame {}
        case "nfc-popup": KApplianceScanView(scan: KApplianceScan(device: "Waschmaschine")) {}
        case "stuck": if let task { NStuckSheet(taskID: task.id).environment(\.nPalette, .day) }
        case "tagescheck": NDayCheckSheet(suggest: Array(state.tasks.filter { !$0.done }.prefix(3)), need: 240, usable: 150) {}.environment(\.nPalette, .day)
        default: Text(name)
        }
    }
}

/// 3.3: Widgets im Simulator als Bild pruefen (gleiche Inhalte wie in der Extension).
private struct NWidgetGallery: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let now = Date()
        let task = KWidgetTask(id: UUID(), title: "Bad putzen", nextStep: "Spiegel einsprühen", dueDate: nil, created: now)
        let snap = KWidgetSnapshot(generatedAt: now, tasks: [task], preferredTaskID: task.id,
                                   appointments: [KWidgetAppointment(id: UUID(), title: "Zahnarzt", date: now.addingTimeInterval(5400), birthday: false)],
                                   lastTakenDay: "", medicationReminderEnabled: true, medicationStockAvailable: true,
                                   lockShowsTitles: true, lapsDone: 2, lapsTotal: 5)
        let timers = [KWidgetTimer(id: "appliance.Waschmaschine", title: "Waschmaschine", endsAt: now.addingTimeInterval(1800), minutes: 60)]
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    tile(KWOverviewContent(snapshot: snap, timers: timers, date: now, layout: .small), w: 170, h: 170)
                    tile(KWDevicesContent(timers: timers, date: now, layout: .small), w: 170, h: 170)
                }
                tile(KWOverviewContent(snapshot: snap, timers: timers, date: now, layout: .medium), w: 354, h: 170)
                tile(KWDevicesContent(timers: timers, date: now, layout: .medium), w: 354, h: 170)
                tile(KWOverviewContent(snapshot: snap, timers: timers, date: now, layout: .large), w: 354, h: 376)
            }
            .padding(.vertical, 60)
        }
        .frame(maxWidth: .infinity)
        .background(scheme == .dark ? Color.black : Color(white: 0.8))
    }
    private func tile<V: View>(_ v: V, w: CGFloat, h: CGFloat) -> some View {
        v.frame(width: w, height: h, alignment: .topLeading)
            .background(KWidgetBackdrop())
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
