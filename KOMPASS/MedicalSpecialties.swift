import SwiftUI
import Foundation

// J2.1: Fachrichtungen und dauerhafte Gesprächspunkte.
// Die vorhandene Arztgesprächshistorie und der Kalender bleiben unverändert.
struct MedicalSpecialty: Identifiable, Codable {
    var id: UUID = UUID()
    var name: String
}

struct MedicalTopic: Identifiable, Codable {
    var id: UUID = UUID()
    var specialtyID: UUID
    var text: String
    var discussed: Bool = false
    var createdAt: Date = Date()
}

@MainActor final class MedicalSpecialtyStore: ObservableObject {
    static let shared = MedicalSpecialtyStore()
    @Published private(set) var specialties: [MedicalSpecialty] = []
    @Published private(set) var topics: [MedicalTopic] = []
    private let specialtiesKey = "kompass.medical.specialties.v1"
    private let topicsKey = "kompass.medical.topics.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: specialtiesKey),
           let saved = try? JSONDecoder().decode([MedicalSpecialty].self, from: data) { specialties = saved }
        if let data = UserDefaults.standard.data(forKey: topicsKey),
           let saved = try? JSONDecoder().decode([MedicalTopic].self, from: data) { topics = saved }
    }
    func addSpecialty(_ name: String) {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !specialties.contains(where: { $0.name.localizedCaseInsensitiveCompare(value) == .orderedSame }) else { return }
        specialties.append(MedicalSpecialty(name: value))
        save()
    }
    func rename(_ id: UUID, to name: String) {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, let index = specialties.firstIndex(where: { $0.id == id }),
              !specialties.contains(where: { $0.id != id && $0.name.localizedCaseInsensitiveCompare(value) == .orderedSame }) else { return }
        specialties[index].name = value
        save()
    }
    func addTopic(_ text: String, specialtyID: UUID) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, specialties.contains(where: { $0.id == specialtyID }) else { return }
        topics.append(MedicalTopic(specialtyID: specialtyID, text: value))
        save()
    }
    func toggleDiscussed(_ id: UUID) {
        guard let index = topics.firstIndex(where: { $0.id == id }) else { return }
        topics[index].discussed.toggle()
        save()
    }
    func restore(specialties: [MedicalSpecialty], topics: [MedicalTopic]) {
        self.specialties = specialties
        self.topics = topics
        save()
    }
    private func save() {
        if let data = try? JSONEncoder().encode(specialties) { UserDefaults.standard.set(data, forKey: specialtiesKey) }
        if let data = try? JSONEncoder().encode(topics) { UserDefaults.standard.set(data, forKey: topicsKey) }
    }
}

struct MedicalSpecialtiesView: View {
    @ObservedObject private var store = MedicalSpecialtyStore.shared
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @State private var showAppointmentMode = false
    @State private var showNew = false
    @State private var newName = ""
    private var unassignedEntries: [CapturedThought] {
        thoughts.entries.filter { $0.forAppointment && !$0.archived && $0.specialtyID == nil }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    KR1HeroFrame {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 7) {
                                KR1Brow(text: "DEINE ARZTGESPRÄCHE")
                                Text("Gut vorbereitet. In deinem Tempo.")
                                    .font(.system(size: 23, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                Text("Notizen bleiben bei dir und sind für jeden Termin griffbereit.")
                                    .font(.subheadline).foregroundStyle(KR1Palette.silver)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "stethoscope")
                                .font(.system(size: 34))
                                .foregroundStyle(KR1Palette.cyan)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                appointmentSection
                if !unassignedEntries.isEmpty {
                    UnassignedMedicalThoughtsSection(entries: unassignedEntries)
                }
                specialtiesSection
            }
            .navigationTitle("Meine Arztgespräche")
            .kompassCanvas()
            .sheet(isPresented: $showAppointmentMode) { AppointmentModeView() }
            .onAppear { thoughts.migrateLegacyMedicalTopics(store.topics) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        newName = ""
                        showNew = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .alert("Fachrichtung hinzufügen", isPresented: $showNew) {
                TextField("Name", text: $newName)
                Button("Hinzufügen") { store.addSpecialty(newName) }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("Deine Fachrichtungen bleiben dauerhaft gespeichert.")
            }
        }
    }

    private var appointmentSection: some View {
        Section {
            Button {
                showAppointmentMode = true
            } label: {
                Label("Arztterminmodus öffnen", systemImage: "stethoscope")
            }
        } footer: {
            Text("Fachrichtung und vorhandenen Kalendertermin auswählen, dann Gesprächspunkte abhaken.")
        }
    }

    @ViewBuilder private var specialtiesSection: some View {
        if store.specialties.isEmpty {
            ContentUnavailableView(
                "Noch keine Fachrichtungen",
                systemImage: "stethoscope",
                description: Text("Lege zum Beispiel Psychiatrie oder Hausarzt an. Deine bisherigen Arzt-Notizen bleiben unverändert.")
            )
        }
        ForEach(store.specialties) { specialty in
            MedicalSpecialtyRow(specialty: specialty)
        }
    }
}

private struct UnassignedMedicalThoughtsSection: View {
    let entries: [CapturedThought]

    var body: some View {
        Section {
            ForEach(entries) { entry in
                UnassignedMedicalThoughtRow(entry: entry)
            }
        } header: {
            Text("Noch nicht zugeordnet · \(entries.count)")
        } footer: {
            Text("Bestehende Notizen werden nur zugeordnet, nicht kopiert oder gelöscht. Fehlt die passende Fachrichtung, lege sie zuerst über + an.")
        }
    }
}

private struct UnassignedMedicalThoughtRow: View {
    let entry: CapturedThought
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @ObservedObject private var specialties = MedicalSpecialtyStore.shared

    private var selectedSpecialty: Binding<UUID?> {
        Binding<UUID?>(
            get: { thoughts.entries.first(where: { $0.id == entry.id })?.specialtyID },
            set: { newID in
                guard let newID else { return }
                thoughts.assignSpecialty(thoughtID: entry.id, specialtyID: newID)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.text).font(.body)
            Picker("Fachrichtung zuweisen", selection: selectedSpecialty) {
                Text("Bitte auswählen").tag(nil as UUID?)
                ForEach(specialties.specialties) { specialty in
                    Text(specialty.name).tag(Optional(specialty.id))
                }
            }
            .disabled(specialties.specialties.isEmpty)
        }
    }
}

private struct MedicalSpecialtyRow: View {
    let specialty: MedicalSpecialty
    @ObservedObject private var thoughts = ThoughtsStore.shared

    private var openCount: Int {
        thoughts.entries.filter {
            $0.forAppointment && !$0.archived && $0.specialtyID == specialty.id && !$0.discussed
        }.count
    }

    var body: some View {
        NavigationLink {
            MedicalSpecialtyDetailView(specialtyID: specialty.id)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(specialty.name)
                Text("\(openCount) offene Gesprächspunkte")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

}

struct MedicalSpecialtyDetailView: View {
    let specialtyID: UUID
    @ObservedObject private var store = MedicalSpecialtyStore.shared
    @ObservedObject private var thoughts = ThoughtsStore.shared
    @State private var newTopic = ""
    @State private var renameText = ""
    @State private var showRename = false
    private var specialty: MedicalSpecialty? { store.specialties.first { $0.id == specialtyID } }
    private var points: [CapturedThought] { thoughts.entries.filter { $0.forAppointment && $0.specialtyID == specialtyID } }
    @State private var makeRecurring = false
    var body: some View {
        List {
            Section {
                KR1HeroFrame {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 9) {
                            KR1Brow(text: "DEIN ÄRZTLICHER GESPRÄCHSRAUM")
                            Text(specialty?.name ?? "Meine Fachrichtung")
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text("Fragen sammeln. Vorbereitet sein.")
                                .font(.subheadline).foregroundStyle(KR1Palette.silver)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "cross.case")
                            .font(.system(size: 27))
                            .foregroundStyle(KR1Palette.cyan)
                    }
                }
                .listRowBackground(Color.clear)
            }
            Section("Gesprächspunkt hinzufügen") {
                TextField("Was möchtest du ansprechen?", text: $newTopic, axis: .vertical)
                    .lineLimit(2...5)
                Toggle("Dauerhaftes Thema (bei jedem Termin)", isOn: $makeRecurring)
                Button("Gesprächspunkt speichern") {
                    var thought = CapturedThought(text: newTopic, forAppointment: true)
                    thought.specialtyID = specialtyID
                    thought.recurringMedicalTopic = makeRecurring
                    thoughts.updateOrInsert(thought)
                    newTopic = ""
                    makeRecurring = false
                }
                .disabled(newTopic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Section("Offene Punkte") {
                let open = points.filter { !$0.discussed && !$0.archived }
                if open.isEmpty { Text("Keine offenen Punkte").foregroundStyle(.secondary) }
                ForEach(open) { point in
                    Button { if point.archived { thoughts.reopen(thoughtID: point.id) }
                        else {
                            var changed = point
                            changed.discussed.toggle()
                            thoughts.update(changed)
                        } } label: {
                        Label(point.text, systemImage: "circle").foregroundStyle(.primary)
                    }
                    Button(point.recurringMedicalTopic ? "Dauerthema entfernen" : "Als Dauerthema markieren") {
                        var changed = point
                        changed.recurringMedicalTopic.toggle()
                        if changed.recurringMedicalTopic { changed.medicalAppointmentID = nil }
                        thoughts.update(changed)
                    }
                    .font(.caption)
                }
            }
            if points.contains(where: { $0.discussed || $0.archived }) {
                Section("Besprochen") {
                    ForEach(points.filter { $0.discussed || $0.archived }) { point in
                        Button { if point.archived { thoughts.reopen(thoughtID: point.id) }
                        else {
                            var changed = point
                            changed.discussed.toggle()
                            thoughts.update(changed)
                        } } label: {
                            Label(point.text, systemImage: "checkmark.circle.fill").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section {
                Text("Offene Punkte bleiben erhalten. Besprochene Punkte können erneut geöffnet werden. Arzttermine wählst du im bestehenden Terminmodus aus.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(specialty?.name ?? "Fachrichtung")
        .kompassCanvas()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Umbenennen") {
                    renameText = specialty?.name ?? ""
                    showRename = true
                }
            }
        }
        .alert("Fachrichtung umbenennen", isPresented: $showRename) {
            TextField("Name", text: $renameText)
            Button("Speichern") { store.rename(specialtyID, to: renameText) }
            Button("Abbrechen", role: .cancel) {}
        }
    }
}
