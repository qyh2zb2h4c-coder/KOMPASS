import SwiftUI

// Cinematic appointment reading surface. Editing/linking remains connected to the
// tested AppointmentEditSheet / AppointmentDetailView, using the same entry UUID.
struct KConstellationAppointmentDetail: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var calendar = CalendarStore.shared
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @State private var edit = false
    let id: UUID

    private var world: KWorld { KWorld(state.settings.theme) }
    private var item: KAppointment? { calendar.entries.first(where: { $0.id == id }) }
    private var linkedTasks: [TaskItem] {
        guard let item else { return [] }
        return item.taskIDs.compactMap { id in state.tasks.first(where: { $0.id == id }) }
    }
    private var linkedThoughts: [CapturedThought] {
        guard let item else { return [] }
        return item.thoughtIDs.compactMap { id in thoughts.entries.first(where: { $0.id == id }) }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 19) {
                if let item {
                    KDetailAtmosphere(world: world,
                                      kicker: item.isAnnualBirthday ? "WIEDERKEHRENDER MOMENT" : "DEIN KALENDER",
                                      title: item.isAnnualBirthday ? "🎂 \(item.title)" : item.title,
                                      subtitle: item.appleEventIdentifier == nil ? "In KOMPASS gespeichert" : "Manuell aus Apple-Kalender übernommen",
                                      symbol: item.isAnnualBirthday ? "gift.fill" : "calendar.badge.clock")
                    KGlassCard(world: world, padding: 23) {
                        Text(item.displayedStart.formatted(.dateTime.weekday(.wide)).uppercased())
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .tracking(2.2).foregroundStyle(world.accent)
                        HStack(alignment: .firstTextBaseline, spacing: 13) {
                            Text(item.displayedStart.formatted(.dateTime.day()))
                                .font(.system(size: 70, weight: .light, design: .rounded))
                                .foregroundStyle(world.ink)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.displayedStart.formatted(.dateTime.month(.wide)))
                                    .font(.system(size: 22, weight: .bold, design: .rounded))
                                Text(item.displayedStart.formatted(.dateTime.year()))
                                    .font(.subheadline).foregroundStyle(world.muted)
                            }
                            .foregroundStyle(world.ink)
                        }
                        HStack(spacing: 9) {
                            Image(systemName: item.isAnnualBirthday ? "repeat" : "clock.fill")
                                .foregroundStyle(world.accent)
                            Text(item.isAnnualBirthday ? "Jedes Jahr" : item.displayedStart.formatted(date: .omitted, time: .shortened))
                                .foregroundStyle(world.ink)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    if !item.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        KGlassCard(world: world) {
                            Label("Deine Notiz", systemImage: "note.text")
                                .font(.caption.weight(.semibold)).foregroundStyle(world.accent)
                            Text(item.notes)
                                .font(.body).foregroundStyle(world.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if item.reminderMinutesBefore != nil || !item.additionalReminderMinutesBefore.isEmpty || item.birthdayNotificationEnabled || item.snoozedReminderAt != nil {
                        KGlassCard(world: world) {
                            Label(item.isAnnualBirthday ? "Jährliche Erinnerung aktiv" : "Erinnerung eingerichtet", systemImage: "bell.badge")
                                .foregroundStyle(world.ink)
                            Text("Benachrichtigungen bleiben lokal auf deinem iPhone.")
                                .font(.caption).foregroundStyle(world.muted)
                        }
                    }
                    if !linkedTasks.isEmpty {
                        KSectionHeading("Verknüpfte Aufgaben", detail: "\(linkedTasks.count)")
                        KGlassCard(world: world) {
                            ForEach(linkedTasks) { task in
                                HStack(spacing: 11) {
                                    Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(world.accent)
                                    Text(task.title)
                                        .foregroundStyle(world.ink)
                                        .strikethrough(task.done)
                                    Spacer(minLength: 0)
                                }
                                .font(.subheadline)
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                    if !linkedThoughts.isEmpty {
                        KSectionHeading("Verknüpfte Gedanken", detail: "\(linkedThoughts.count)")
                        KGlassCard(world: world) {
                            ForEach(linkedThoughts) { thought in
                                Label(thought.text, systemImage: thought.forAppointment ? "cross.case" : "brain.head.profile")
                                    .font(.subheadline)
                                    .lineLimit(3)
                                    .foregroundStyle(world.ink)
                            }
                        }
                    }
                    let linkedJournal = state.journal.filter { $0.linkedAppointmentID == id }
                    if !linkedJournal.isEmpty {
                        KSectionHeading("Verknüpfte Journaleinträge", detail: "\(linkedJournal.count)")
                        KGlassCard(world: world) {
                            ForEach(linkedJournal) { entry in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(entry.title.isEmpty ? "Journaleintrag" : entry.title)
                                        .font(.headline).foregroundStyle(world.ink)
                                    Text(entry.body).font(.subheadline).foregroundStyle(world.muted)
                                }
                            }
                        }
                    }
                    Button { edit = true } label: {
                        Label("Termin bearbeiten", systemImage: "pencil")
                    }.buttonStyle(KLuminousButtonStyle(world: world))
                    NavigationLink { AppointmentDetailView(id: id) } label: {
                        KActionTile(icon: "link", title: "Verknüpfungen verwalten", subtitle: "Aufgaben und Gedanken verknüpfen, ändern oder lösen; Termin löschen", world: world)
                    }.buttonStyle(.plain)
                    if item.appleEventIdentifier != nil {
                        Text("Der originale Apple-Kalender-Eintrag wird durch Bearbeitungen hier nicht verändert. Es gibt keine automatische Synchronisierung.")
                            .font(.caption).foregroundStyle(world.muted)
                    }
                } else {
                    KGlassCard(world: world) {
                        Label("Dieser Termin existiert nicht mehr.", systemImage: "calendar.badge.exclamationmark")
                            .foregroundStyle(world.ink)
                    }
                }
            }
            .padding(20)
            .padding(.bottom, 18)
        }
        .background(KWorldBackground(world: world))
        .tint(world.accent)
        .navigationTitle("Termin")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $edit) {
            if let item { AppointmentEditSheet(existing: item) }
        }
    }
}
