import SwiftUI
import UniformTypeIdentifiers

// 4.1 Fusion: Ich › Umzug aus Tagwerk. Datei wählen, Vorschau ansehen, abwählen, übernehmen.
// Vor dem Übernehmen legt Anchor automatisch eine Sicherung an. Ohne Sicherung kein Umzug.

struct TWUmzugView: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var store = TWStore.shared
    @State private var picking = false
    @State private var plan: TWImportPlan?
    @State private var groups: Set<TWImportPlan.Group> = Set(TWImportPlan.Group.allCases)
    @State private var trips: Set<UUID> = []
    @State private var error: String?
    @State private var result: String?
    @State private var working = false

    var body: some View {
        List {
            if let result {
                Section {
                    Label(result, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    NavigationLink { TWAnkerArbeitView().nSkin() } label: { Text("Anker und Arbeit ansehen") }
                }
            } else if let plan {
                preview(plan)
            } else {
                intro
            }
            if let error {
                Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
            }
        }
        .navigationTitle("Umzug aus Tagwerk")
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { pick($0) }
    }

    // MARK: Ohne Datei

    private var intro: some View {
        Group {
            Section {
                Text("Hol deine Anker, Schichten, Nebenjob, gelernten Zeiten und offenen Besorgungen aus Tagwerk. Deine Aufgaben und Routinen in Anchor bleiben, wie sie sind.")
                Button { picking = true } label: { Label("Tagwerk-Datei wählen", systemImage: "doc.badge.arrow.up") }
            } footer: {
                Text("In Tagwerk unter Ich › Umzug zu Anchor die Datei erstellen und in der Dateien-App sichern. Anchor zeigt dir erst, was mitkommt, und übernimmt nichts ungefragt.")
            }
            if let at = store.importedAt {
                Section {
                    Label("Zuletzt umgezogen am \(at.formatted(date: .abbreviated, time: .shortened))", systemImage: "clock.arrow.circlepath")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Vorschau

    @ViewBuilder
    private func preview(_ plan: TWImportPlan) -> some View {
        Section {
            ForEach(TWImportPlan.Group.allCases.filter { !plan.isEmpty($0) }) { g in
                Toggle(isOn: binding(g)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.title(g))
                        Text(plan.detail(g)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .tint(NAnchorColor.orangeB)
            }
        } header: {
            Text("Das kommt aus Tagwerk dazu")
        } footer: {
            Text("\(plan.fileName). Abwählen, was nicht mitkommen soll.")
        }

        if !plan.trips.isEmpty || plan.droppedTrips > 0 {
            Section {
                ForEach(plan.trips) { t in
                    Toggle(isOn: Binding(get: { trips.contains(t.id) },
                                         set: { on in if on { trips.insert(t.id) } else { trips.remove(t.id) } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(t.label): \(t.title)")
                            Text(plan.tripDetail(t)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .tint(NAnchorColor.orangeB)
                }
            } header: {
                Text("Offene Besorgungen und Ausflüge")
            } footer: {
                Text(plan.droppedTrips > 0 ? "Nur ab heute. \(plan.droppedTrips) ältere weggelassen." : "Nur ab heute.")
            }
        }

        let overlaps = plan.merged(into: store.setup, groups: groups).overlaps(from: Date())
        if !overlaps.isEmpty {
            Section {
                ForEach(overlaps.prefix(6)) { o in
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(o.text)
                            if o.resolved {
                                Text("\(o.first.byOther ? o.first.title : o.second.title) macht jemand anderes, das passt.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    } icon: {
                        Image(systemName: o.resolved ? "checkmark.circle" : "exclamationmark.triangle.fill")
                            .foregroundStyle(o.resolved ? Color.green : Color.orange)
                    }
                }
            } header: {
                Text("Überschneidungen")
            } footer: {
                Text("Nur ein Hinweis. Du kannst das danach unter Anker und Arbeit ändern.")
            }
        }

        Section {
            Button {
                apply(plan)
            } label: {
                HStack {
                    Spacer()
                    if working { ProgressView() } else { Text("Sichern und übernehmen").bold() }
                    Spacer()
                }
            }
            .disabled(working || (groups.isEmpty && trips.isEmpty))
            Button("Andere Datei wählen") { picking = true }
            Button("Abbrechen", role: .cancel) { self.plan = nil }
        } footer: {
            Text("Vorher legt Anchor automatisch eine Sicherung an. Kein Google-Schlüssel, keine Clocki-Anmeldung, kein Napper-Kurzbefehl: die richtest du in Anchor neu ein.")
        }
    }

    private func binding(_ g: TWImportPlan.Group) -> Binding<Bool> {
        Binding(get: { groups.contains(g) }, set: { on in if on { groups.insert(g) } else { groups.remove(g) } })
    }

    // MARK: Datei

    private func pick(_ res: Result<URL, Error>) {
        error = nil
        result = nil
        guard case .success(let url) = res else {
            error = "Die Datei konnte nicht geöffnet werden."
            return
        }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            error = "Die Datei konnte nicht gelesen werden."
            return
        }
        do {
            let p = try TWImportPlan.read(data, fileName: url.lastPathComponent)
            plan = p
            groups = Set(TWImportPlan.Group.allCases.filter { !p.isEmpty($0) })
            trips = Set(p.trips.map(\.id))
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: Übernehmen

    private func apply(_ plan: TWImportPlan) {
        working = true
        defer { working = false }
        // Erst sichern. Schlägt das fehl, wird nichts übernommen.
        let backup = NAutoBackup.run(state)
        guard !backup.hasPrefix("Sicherung konnte nicht") else {
            error = "Sicherung vorher hat nicht geklappt (\(backup)). Es wurde nichts übernommen."
            return
        }
        store.setup = plan.merged(into: store.setup, groups: groups)

        var added = 0
        for t in plan.trips where trips.contains(t.id) {
            guard !state.tasks.contains(where: { $0.id == t.id }) else { continue }
            var item = TaskItem(title: t.title)
            item.id = t.id
            item.plannedDay = t.day.map { Calendar.current.startOfDay(for: $0) }
            item.plannedMinute = t.time
            item.tripStops = t.stops
            item.withKid = t.withKid
            item.kidRide = t.kidRide
            item.packed = t.packed
            item.kindHint = (t.kind == "termin") ? "termin" : "besorgung"
            item.steps = (t.stops ?? []).filter { !$0.todo.isEmpty }.map { CoachStep(text: "\($0.displayName): \($0.todo)") }
            if let m = t.minutes { NStats.setEstimate(item.id, minutes: m) }
            state.tasks.append(item)
            added += 1
        }
        store.markImported()
        NHaptic.success()

        var parts: [String] = []
        let s = store.setup
        parts.append("\(s.anchors.count) Anker")
        if !s.quotas.isEmpty { parts.append("Nebenjob") }
        if added > 0 { parts.append(added == 1 ? "1 Besorgung" : "\(added) Besorgungen und Ausflüge") }
        result = "Übernommen: " + parts.joined(separator: ", ") + ". Gesichert wurde vorher."
        self.plan = nil
    }
}
