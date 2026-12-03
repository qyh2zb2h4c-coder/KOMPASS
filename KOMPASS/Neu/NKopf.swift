import SwiftUI

// 2.0: "Kopf" – der Eingang fuer Unsortiertes, Journal, Arztzettel, Haushalt-Tipps (2.8, statt Begleiter) und
// der Notausgang "Zu viel gerade". Die bestehenden Ansichten bleiben dahinter erreichbar.

struct NKopfScreen: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @Environment(\.nPalette) private var p
    let showMe: () -> Void
    let capture: () -> Void
    @State private var calm = false
    @State private var specialties = false

    private var inbox: [CapturedThought] {
        thoughts.entries.filter { !$0.archived && !$0.forAppointment && $0.category == "Ohne Kategorie" && $0.linkedTaskID == nil }
    }
    private var doctorCount: Int {
        thoughts.entries.filter { $0.forAppointment && !$0.archived && !$0.discussed }.count
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                NHeader(title: "Kopf", subtitle: "Gedanken, Journal, Arzt", onMe: showMe)
                NSectionLabel(text: inbox.isEmpty ? "Eingang ist leer" : "Eingang, \(inbox.count) unsortiert")
                if inbox.isEmpty {
                    Button(action: capture) {
                        HStack {
                            Text("Was geht dir durch den Kopf?").foregroundStyle(p.sub)
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundStyle(p.accent2)
                        }
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .nCard()
                    }
                    .buttonStyle(.plain)
                } else {
                    VStack(spacing: 0) {
                        ForEach(inbox.prefix(5)) { inboxRow($0) }
                        if inbox.count > 5 {
                            NavigationLink { ThoughtsView().nSkin() } label: {
                                Text("Alle \(inbox.count) ansehen").font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(p.heroTop).padding(.top, 10)
                            }
                        }
                    }
                    .nCard(padding: 14)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    NavigationLink { NJournalView().nSkin() } label: { tile("Journal", "Wie war dein Tag?", "book.closed") }
                    NavigationLink { NArztzettel().nSkin() } label: { tile("Arztzettel", doctorCount == 0 ? "Nichts offen" : "\(doctorCount) offene Punkte", "list.clipboard") }
                    NavigationLink { NBrainDumpView().nSkin() } label: { tile("Kopf leeren", "Schreiben, sprechen, reden", "sparkles") }
                    NavigationLink { NHouseTipsView().nSkin() } label: { tile("Haushalt-Tipps", "Anleitungen und Fragen", "house") }
                    NavigationLink { ThoughtsView().nSkin() } label: { tile("Alle Gedanken", "Nach Thema", "tray.full") }
                }
                .buttonStyle(.plain)
                Button { specialties = true } label: {
                    HStack {
                        Image(systemName: "stethoscope").foregroundStyle(p.heroTop)
                        Text("Arztgespräche und Fachrichtungen").foregroundStyle(p.ink)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(p.faint)
                    }
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .nCard(padding: 14)
                }
                .buttonStyle(.plain)
                Button { calm = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "wind").font(.title3).foregroundStyle(p.warm)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Zu viel gerade").font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                            Text("Alles ausblenden, nur atmen und eine Mini-Sache").font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub)
                        }
                        Spacer()
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.accent2.opacity(0.13), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(p.accent2.opacity(0.4)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
        .fullScreenCover(isPresented: $calm) { NCalmView() }
        .sheet(isPresented: $specialties) { MedicalSpecialtiesView().nSkin() }
    }

    private func tile(_ title: String, _ subtitle: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(p.accent2)
            Text(title).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
            Text(subtitle).font(.system(size: 12, design: .rounded)).foregroundStyle(p.sub).lineLimit(1)
        }
        .nCard(padding: 14)
    }

    private func inboxRow(_ thought: CapturedThought) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(thought.text).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(p.ink).lineLimit(3)
            HStack(spacing: 6) {
                sortButton("Zur Aufgabe", strong: true) {
                    var task = TaskItem(title: thought.text)
                    task.created = Date()
                    state.tasks.append(task)
                    var updated = thought
                    updated.linkedTaskID = task.id
                    updated.archived = true
                    thoughts.update(updated)
                }
                sortButton("Zum Arzt") {
                    var updated = thought
                    updated.forAppointment = true
                    thoughts.update(updated)
                }
                sortButton("Behalten") {
                    var updated = thought
                    updated.category = "Sonstiges"
                    thoughts.update(updated)
                }
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sortButton(_ title: String, strong: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { action() }
            NHaptic.tap(); NSound.shared.play(.tick)
        } label: {
            Text(title).font(.system(size: 12, weight: .semibold, design: .rounded))
                .padding(.horizontal, 10).padding(.vertical, 7)
                .foregroundStyle(strong ? p.heroInk : p.chipInk)
                .background(strong ? p.heroTop : p.chip, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Arztzettel

/// Ein Bildschirm zum Vorzeigen: alle offenen Punkte fuer den naechsten Arzttermin.
struct NArztzettel: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @ObservedObject private var medical = MedicalSpecialtyStore.shared
    @State private var large = false

    private var open: [CapturedThought] { thoughts.entries.filter { $0.forAppointment && !$0.archived && !$0.discussed } }
    private var topics: [MedicalTopic] { medical.topics.filter { !$0.discussed } }
    private var journal: [JournalEntry] { state.journal.filter(\.markedForDoctor).sorted { $0.date > $1.date } }

    private func specialtyName(_ id: UUID?) -> String {
        guard let id, let item = medical.specialties.first(where: { $0.id == id }) else { return "Allgemein" }
        return item.name
    }

    var body: some View {
        List {
            Section {
                Toggle("Große Schrift zum Vorzeigen", isOn: $large)
            }
            if open.isEmpty && topics.isEmpty && journal.isEmpty {
                Section { Text("Gerade ist nichts offen. Punkte kommen über Festhalten („Arztthema“) oder aus dem Eingang hierher.") }
            }
            let groups = Dictionary(grouping: open, by: { specialtyName($0.specialtyID) })
            ForEach(groups.keys.sorted(), id: \.self) { name in
                Section(name) {
                    ForEach(groups[name] ?? []) { item in
                        Button {
                            var updated = item
                            updated.discussed = true
                            thoughts.update(updated)
                            NHaptic.tap()
                        } label: {
                            HStack(alignment: .top) {
                                Text(item.text).font(large ? .title2.weight(.semibold) : .body)
                                Spacer()
                                Image(systemName: "circle").foregroundStyle(.secondary)
                            }
                        }
                        .foregroundStyle(.primary)
                        .accessibilityHint("Als besprochen markieren")
                    }
                }
            }
            if !topics.isEmpty {
                Section("Dauerhafte Themen") {
                    ForEach(topics) { topic in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(topic.text).font(large ? .title2.weight(.semibold) : .body)
                            Text(specialtyName(topic.specialtyID)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !journal.isEmpty {
                Section("Aus dem Journal markiert") {
                    ForEach(journal) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.title.isEmpty ? "Eintrag" : entry.title).font(large ? .title3.weight(.semibold) : .headline)
                            Text(entry.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                            if !entry.body.isEmpty { Text(entry.body).font(large ? .title3 : .subheadline).lineLimit(large ? nil : 3) }
                        }
                    }
                }
            }
            Section {
                Text("Tippen markiert einen Punkt als besprochen. Archiviert wird erst über „Arztgespräche“ nach dem Termin.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Arztzettel")
    }
}

// MARK: - Zu viel gerade

struct NCalmView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breatheIn = false
    @State private var miniDone = false
    @State private var phase = "Ruhig atmen"

    private var mini: String {
        if let task = NToday.next(state.tasks, energy: "low"), let step = task.steps.first(where: { !$0.done }) {
            return step.text
        }
        return "Ein Glas Wasser trinken"
    }

    var body: some View {
        ZStack {
            nColor(0x050A1C).ignoresSafeArea()
            VStack(spacing: 28) {
                HStack {
                    Spacer()
                    Button("Zurück") { dismiss() }
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(nColor(0xA9B6E6))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
                Spacer()
                ZStack {
                    Circle().fill(nColor(0x3D6BFF, 0.18)).frame(width: 240, height: 240)
                        .scaleEffect(breatheIn ? 1 : 0.62)
                    Circle().fill(nColor(0x3D6BFF, 0.35)).frame(width: 150, height: 150)
                        .scaleEffect(breatheIn ? 1 : 0.7)
                    Text(phase)
                        .font(.system(size: 20, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                }
                .accessibilityElement().accessibilityLabel("Atemkreis: einatmen, ausatmen")
                Text("Alles andere ist gerade ausgeblendet.")
                    .font(.system(size: 15, design: .rounded)).foregroundStyle(nColor(0xA9B6E6))
                Spacer()
                VStack(spacing: 10) {
                    Text("Eine Mini-Sache, nur wenn du magst").font(.system(size: 13, design: .rounded)).foregroundStyle(nColor(0x7F8DC0))
                    Text(mini).font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(.white).multilineTextAlignment(.center)
                    Button(miniDone ? "Gut gemacht" : "Erledigt") {
                        miniDone = true; NHaptic.success(); NSound.shared.play(.tick)
                    }
                    .buttonStyle(NPrimaryButtonStyle(height: 50))
                    .disabled(miniDone)
                }
                .padding(18)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .padding(20)
        }
        .environment(\.nPalette, .night)
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                phase = "Einatmen"
                withAnimation(.easeInOut(duration: 4)) { breatheIn = true }
                try? await Task.sleep(for: .seconds(4))
                phase = "Ausatmen"
                withAnimation(.easeInOut(duration: 6)) { breatheIn = false }
                try? await Task.sleep(for: .seconds(6))
            }
        }
    }
}
