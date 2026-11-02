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
    @State private var showNew = false
    @State private var newName = ""
    var body: some View {
        NavigationStack {
            List {
                if store.specialties.isEmpty {
                    ContentUnavailableView("Noch keine Fachrichtungen", systemImage: "stethoscope",
                                           description: Text("Lege zum Beispiel Psychiatrie oder Hausarzt an. Deine bisherigen Arzt-Notizen bleiben unverändert."))
                }
                ForEach(store.specialties) { specialty in
                    NavigationLink {
                        MedicalSpecialtyDetailView(specialtyID: specialty.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(specialty.name)
                            Text("\(store.topics.filter { $0.specialtyID == specialty.id && !$0.discussed }.count) offene Gesprächspunkte")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Meine Fachrichtungen")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { newName = ""; showNew = true } label: { Image(systemName: "plus") }
                }
            }
            .alert("Fachrichtung hinzufügen", isPresented: $showNew) {
                TextField("Name", text: $newName)
                Button("Hinzufügen") { store.addSpecialty(newName) }
                Button("Abbrechen", role: .cancel) {}
            } message: { Text("Deine Fachrichtungen bleiben dauerhaft gespeichert.") }
        }
    }
}

struct MedicalSpecialtyDetailView: View {
    let specialtyID: UUID
    @ObservedObject private var store = MedicalSpecialtyStore.shared
    @State private var newTopic = ""
    @State private var renameText = ""
    @State private var showRename = false
    private var specialty: MedicalSpecialty? { store.specialties.first { $0.id == specialtyID } }
    private var points: [MedicalTopic] { store.topics.filter { $0.specialtyID == specialtyID } }
    var body: some View {
        List {
            Section("Gesprächspunkt hinzufügen") {
                TextField("Was möchtest du ansprechen?", text: $newTopic, axis: .vertical)
                    .lineLimit(2...5)
                Button("Gesprächspunkt speichern") {
                    store.addTopic(newTopic, specialtyID: specialtyID)
                    newTopic = ""
                }
                .disabled(newTopic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Section("Offene Punkte") {
                let open = points.filter { !$0.discussed }
                if open.isEmpty { Text("Keine offenen Punkte").foregroundStyle(.secondary) }
                ForEach(open) { point in
                    Button { store.toggleDiscussed(point.id) } label: {
                        Label(point.text, systemImage: "circle").foregroundStyle(.primary)
                    }
                }
            }
            if points.contains(where: { $0.discussed }) {
                Section("Besprochen") {
                    ForEach(points.filter(\.discussed)) { point in
                        Button { store.toggleDiscussed(point.id) } label: {
                            Label(point.text, systemImage: "checkmark.circle.fill").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section {
                Text("Offene Punkte bleiben dauerhaft erhalten. Die Zuordnung zu einzelnen Kalenderterminen folgt in J2.2.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(specialty?.name ?? "Fachrichtung")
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
