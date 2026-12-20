import SwiftUI

// 4.1 Fusion: Ich › Anker und Arbeit. Feste Punkte im Tag, Schichten, Nebenjob,
// krank oder Urlaub. Alles andere plant Anchor später drumherum (Phase 3).

struct TWAnkerArbeitView: View {
    @ObservedObject private var store = TWStore.shared
    @State private var editing: TWAnchor?
    @State private var editingQuota: TWQuota?
    @State private var googleKey = TWKeychain.get(TWKeychain.googlePlaces) ?? ""
    @State private var keySaved = false

    private var today: Date { store.today }

    var body: some View {
        List {
            Section {
                ForEach(store.setup.anchors.filter { $0.isWork != true }.sorted { $0.minute(on: today) < $1.minute(on: today) }) { a in
                    Button { editing = a } label: { TWAnchorRow(anchor: a, setup: store.setup, day: today) }
                        .foregroundStyle(.primary)
                }
                .onDelete { idx in delete(idx, work: false) }
                Button {
                    editing = TWAnchor(title: "", minute: 12 * 60, weekdays: [1, 2, 3, 4, 5, 6, 7])
                } label: { Label("Anker hinzufügen", systemImage: "plus") }
            } header: {
                Text("Feste Anker")
            } footer: {
                Text("Feste Punkte im Tag, zum Beispiel Mittag, Abendessen oder Abholen. Alles andere plant Anchor drumherum.")
            }

            Section {
                ForEach(store.setup.anchors.filter { $0.isWork == true }.sorted { $0.minute(on: today) < $1.minute(on: today) }) { a in
                    Button { editing = a } label: { TWAnchorRow(anchor: a, setup: store.setup, day: today) }
                        .foregroundStyle(.primary)
                }
                .onDelete { idx in delete(idx, work: true) }
                Button {
                    var a = TWAnchor(title: "Arbeit", minute: 8 * 60, weekdays: [2], travel: 20, duration: 8 * 60)
                    a.isWork = true
                    a.holidayRule = .frei
                    editing = a
                } label: { Label("Feste Schicht hinzufügen", systemImage: "plus") }
                ForEach(store.setup.quotas) { q in
                    Button { editingQuota = q } label: { quotaRow(q) }
                        .foregroundStyle(.primary)
                }
                .onDelete { idx in
                    let ids = idx.map { store.setup.quotas[$0].id }
                    ids.forEach { store.delete(quota: $0) }
                }
                Button {
                    editingQuota = TWQuota(title: "Nebenjob", weeklyMinutes: 6 * 60)
                } label: { Label("Nebenjob mit Wochenstunden", systemImage: "plus") }
                offToggle
            } header: {
                Text("Arbeit")
            } footer: {
                Text("Krank oder Urlaub nimmt alle Schichten aus dem Plan und bringt sie danach von selbst zurück. Der Nebenjob gilt auch an Feiertagen.")
            }

            let overlaps = store.overlaps
            if !overlaps.isEmpty {
                Section("Überschneidungen") {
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
                }
            }

            if let phase = store.setup.phase, phase.end >= today {
                Section("Übergangsphase") {
                    LabeledContent(phase.title, value: "\(TWTime.shortDate(phase.start)) bis \(TWTime.shortDate(phase.end))")
                    Button("Übergangsphase beenden", role: .destructive) { store.setup.phase = nil }
                }
            }

            TWClockiSection()

            Section {
                SecureField("Eigener Google-Schlüssel (optional)", text: $googleKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(keySaved ? "Gespeichert" : "Im Schlüsselbund speichern") {
                    keySaved = TWKeychain.set(TWKeychain.googlePlaces, googleKey)
                    NHaptic.tap()
                }
                .disabled(keySaved)
            } header: {
                Text("Öffnungszeiten")
            } footer: {
                Text("Ohne Schlüssel kommen Öffnungszeiten kostenlos aus OpenStreetMap. Der Schlüssel liegt nur im Schlüsselbund dieses iPhones und kommt nie in eine Sicherung.")
            }

            Section {
                NavigationLink { TWUmzugView().nSkin() } label: { Label("Umzug aus Tagwerk", systemImage: "arrow.down.doc") }
            }
        }
        .navigationTitle("Anker und Arbeit")
        .onChange(of: googleKey) { _, _ in keySaved = false }
        .sheet(item: $editing) { a in TWAnchorEditor(anchor: a).nSkin() }
        .sheet(item: $editingQuota) { q in TWQuotaEditor(quota: q).nSkin() }
    }

    private var offToggle: some View {
        let on = store.setup.prefs.offUntil.map { $0 >= today } ?? false
        return Group {
            Toggle("Krank oder Urlaub", isOn: Binding(get: { on }, set: { store.setup.prefs.offUntil = $0 ? today : nil }))
                .tint(NAnchorColor.orangeB)
            if on, let until = store.setup.prefs.offUntil {
                DatePicker("bis einschließlich", selection: Binding(get: { until }, set: { store.setup.prefs.offUntil = Calendar.twGerman.startOfDay(for: $0) }),
                           in: today..., displayedComponents: .date)
                    .environment(\.locale, Locale(identifier: "de_DE"))
            }
        }
    }

    private func quotaRow(_ q: TWQuota) -> some View {
        let rest = store.setup.restMinutes(q, week: today)
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(q.title) · \(TWTime.duration(q.weeklyMinutes)) pro Woche")
            Text("noch \(TWTime.duration(rest)) diese Woche · gilt auch an Feiertagen")
                .font(.caption).foregroundStyle(rest > 0 ? NAnchorColor.orangeB : .secondary)
        }
    }

    private func delete(_ idx: IndexSet, work: Bool) {
        let list = store.setup.anchors.filter { ($0.isWork == true) == work }.sorted { $0.minute(on: today) < $1.minute(on: today) }
        idx.map { list[$0].id }.forEach { store.delete(anchor: $0) }
    }
}

struct TWAnchorRow: View {
    let anchor: TWAnchor
    let setup: TWSetup
    let day: Date

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(anchor.paused == true ? Color.secondary : Color.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            if anchor.paused == true {
                badge("pausiert")
            } else if anchor.byOther == true {
                badge("nur Info")
            }
        }
        .contentShape(Rectangle())
    }

    private var title: String {
        let m = anchor.minute(on: day)
        let name = anchor.title.isEmpty ? "Anker" : anchor.title
        if anchor.duration >= 60 { return "\(name) · \(TWTime.hm(m)) bis \(TWTime.hm(m + anchor.duration))" }
        return "\(name) · \(TWTime.hm(m))"
    }

    private var detail: String {
        var parts = [TWTime.weekdaysText(anchor.weekdays)]
        if anchor.isHome {
            parts.append(anchor.isWork == true ? "Homeoffice, kein Weg" : "zu Hause")
        } else if anchor.travel > 0 {
            parts.append("\(anchor.travel) Min Fahrt")
        }
        if anchor.effectiveHolidayRule == .frei { parts.append("an Feiertagen frei") }
        if let next = (anchor.minuteChanges ?? []).first(where: { $0.from > day }) {
            parts.append("ab \(TWTime.shortDate(next.from)) \(TWTime.hm(next.minute))")
        }
        if anchor.byOther == true, setup.takesOver(anchor: anchor.id, day: day) { parts.append("heute machst du das") }
        return parts.joined(separator: " · ")
    }

    private func badge(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Color.secondary.opacity(0.15), in: Capsule())
            .foregroundStyle(.secondary)
    }
}

// MARK: - Anker bearbeiten

struct TWAnchorEditor: View {
    @ObservedObject private var store = TWStore.shared
    @Environment(\.dismiss) private var dismiss
    @State var anchor: TWAnchor
    @State private var days: Set<Int> = []
    @State private var time = Date()
    @State private var today = false
    @State private var newFrom = Date()
    @State private var newTo = Date()
    @State private var addClosed = false
    @State private var changeOn = false
    @State private var changeFrom = Date()
    @State private var changeTime = Date()
    @State private var loaded = false
    @State private var confirmDelete = false

    private var isNew: Bool { !store.setup.anchors.contains { $0.id == anchor.id } }
    private var day: Date { store.today }

    var body: some View {
        NavigationStack {
            Form {
                basics
                who
                way
                rules
                timeChange
                if !isNew {
                    Section {
                        Button("Anker löschen", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "Neuer Anker" : "Anker bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { save() }
                        .disabled(anchor.title.trimmingCharacters(in: .whitespaces).isEmpty || days.isEmpty)
                }
            }
            .confirmationDialog("Anker löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { store.delete(anchor: anchor.id); dismiss() }
                Button("Abbrechen", role: .cancel) {}
            }
            .onAppear(perform: load)
        }
    }

    private var basics: some View {
        Section {
            TextField("Name, z. B. Abholen", text: $anchor.title)
            DatePicker("Uhrzeit", selection: $time, displayedComponents: .hourAndMinute)
                .environment(\.locale, Locale(identifier: "de_DE"))
            Stepper(value: $anchor.duration, in: 5...720, step: anchor.duration >= 60 ? 30 : 5) {
                LabeledContent("Dauer", value: TWTime.duration(anchor.duration))
            }
            TWWeekdayPicker(days: $days)
                .padding(.vertical, 4)
            Toggle("Gehört zur Arbeit", isOn: Binding(get: { anchor.isWork == true }, set: { anchor.isWork = $0 ? true : nil }))
                .tint(NAnchorColor.orangeB)
        } footer: {
            Text(anchor.isWork == true ? "Arbeit fällt bei krank oder Urlaub weg." : "")
        }
    }

    private var who: some View {
        Section {
            Picker("Wer macht das?", selection: Binding(get: { anchor.byOther == true }, set: { anchor.byOther = $0 ? true : nil })) {
                Text("Ich").tag(false)
                Text("Jemand anderes").tag(true)
            }
            .pickerStyle(.segmented)
            if anchor.byOther == true {
                Toggle("Heute mache ich das", isOn: $today).tint(NAnchorColor.orangeB)
            }
        } header: {
            Text("Wer macht das?")
        } footer: {
            if anchor.byOther == true {
                Text(today ? "Heute gilt der Anker für dich: Weg, Aufbruch und Hinweise sind an." : "Nur Info im Tag: keine geblockte Zeit, kein Aufbruch-Hinweis.")
            } else {
                Text("Der Anker blockiert Zeit, mit Weg und Aufbruch-Hinweisen.")
            }
        }
    }

    private var way: some View {
        Section {
            Toggle(anchor.isWork == true ? "Zu Hause oder Homeoffice" : "Zu Hause", isOn: Binding(get: { anchor.isHome }, set: { on in
                anchor.atHome = on ? true : nil
                if on { anchor.travel = 0; anchor.address = nil } else if anchor.travel == 0 { anchor.travel = 15 }
            }))
            .tint(NAnchorColor.orangeB)
            if !anchor.isHome {
                Stepper(value: $anchor.travel, in: 0...180, step: 5) {
                    LabeledContent("Weg", value: "\(anchor.travel) Min")
                }
                Stepper(value: Binding(get: { anchor.earlyMinutes ?? 5 }, set: { anchor.earlyMinutes = $0 }), in: 0...30, step: 5) {
                    LabeledContent("Früher da", value: "\(anchor.earlyMinutes ?? 5) Min")
                }
                TextField("Adresse für Fahrzeit mit Verkehr (optional)", text: Binding(get: { anchor.address ?? "" }, set: { anchor.address = $0.isEmpty ? nil : $0 }))
                    .textContentType(.fullStreetAddress)
            }
        } header: {
            Text("Weg")
        } footer: {
            Text(anchor.isHome ? "Kein Weg, keine Kartensuche." : "Die Adresse bleibt nur auf diesem iPhone.")
        }
    }

    private var rules: some View {
        Section {
            Picker("Feiertage", selection: Binding(get: { anchor.effectiveHolidayRule }, set: { anchor.holidayRule = $0 })) {
                ForEach(TWHolidayRule.allCases) { r in Text(r.label).tag(r) }
            }
            Toggle("Pausiert", isOn: Binding(get: { anchor.paused == true }, set: { anchor.paused = $0 ? true : nil }))
                .tint(NAnchorColor.orangeB)
            ForEach(anchor.closedRanges ?? []) { r in
                LabeledContent("Geschlossen", value: r.text)
            }
            .onDelete { idx in
                var list = anchor.closedRanges ?? []
                list.remove(atOffsets: idx)
                anchor.closedRanges = list.isEmpty ? nil : list
            }
            if addClosed {
                DatePicker("Von", selection: $newFrom, displayedComponents: .date)
                DatePicker("Bis", selection: $newTo, in: newFrom..., displayedComponents: .date)
                Button("Schließtage übernehmen") {
                    var list = anchor.closedRanges ?? []
                    list.append(TWDateRange(from: Calendar.twGerman.startOfDay(for: newFrom), to: Calendar.twGerman.startOfDay(for: max(newFrom, newTo))))
                    anchor.closedRanges = list.sorted { $0.from < $1.from }
                    addClosed = false
                }
            } else {
                Button("Eigene Schließtage hinzufügen") { newFrom = day; newTo = day; addClosed = true }
            }
        } header: {
            Text("Wann fällt er aus?")
        } footer: {
            Text("Feiertage in Bayern. Schließtage sind zum Beispiel Ferien der Krippe. Ein Nebenjob gilt immer.")
        }
        .environment(\.locale, Locale(identifier: "de_DE"))
    }

    private var timeChange: some View {
        Section {
            ForEach((anchor.minuteChanges ?? []).sorted { $0.from < $1.from }) { c in
                LabeledContent("ab \(TWTime.shortDate(c.from))", value: TWTime.hm(c.minute))
            }
            .onDelete { idx in
                let sorted = (anchor.minuteChanges ?? []).sorted { $0.from < $1.from }
                let ids = Set(idx.map { sorted[$0].id })
                anchor.minuteChanges = (anchor.minuteChanges ?? []).filter { !ids.contains($0.id) }
            }
            Toggle("Uhrzeit ab Datum ändern", isOn: $changeOn).tint(NAnchorColor.orangeB)
            if changeOn {
                DatePicker("ab", selection: $changeFrom, in: day..., displayedComponents: .date)
                DatePicker("neue Uhrzeit", selection: $changeTime, displayedComponents: .hourAndMinute)
            }
        } footer: {
            Text("Bis dahin bleibt die alte Uhrzeit, danach gilt die neue.")
        }
        .environment(\.locale, Locale(identifier: "de_DE"))
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        days = Set(anchor.weekdays)
        time = TWTime.date(day, minute: anchor.minute)
        today = store.setup.takesOver(anchor: anchor.id, day: day)
        changeFrom = Calendar.twGerman.date(byAdding: .day, value: 7, to: day) ?? day
        changeTime = time
    }

    private func save() {
        anchor.title = anchor.title.trimmingCharacters(in: .whitespaces)
        anchor.weekdays = TWTime.order.filter { days.contains($0) }
        anchor.minute = TWTime.minuteOfDay(time)
        var s = store.setup
        if let i = s.anchors.firstIndex(where: { $0.id == anchor.id }) { s.anchors[i] = anchor } else { s.anchors.append(anchor) }
        if changeOn {
            s.changeMinute(anchor: anchor.id, to: TWTime.minuteOfDay(changeTime), from: changeFrom)
        }
        if anchor.byOther == true || s.takesOver(anchor: anchor.id, day: day) {
            s.setTakeOver(anchor.byOther == true && today, anchor: anchor.id, day: day)
        }
        store.setup = s
        NHaptic.success()
        dismiss()
    }
}

// MARK: - Nebenjob bearbeiten

struct TWQuotaEditor: View {
    @ObservedObject private var store = TWStore.shared
    @Environment(\.dismiss) private var dismiss
    @State var quota: TWQuota
    @State private var hasEnd = false
    @State private var end = Date()
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $quota.title)
                    Stepper(value: $quota.weeklyMinutes, in: 30...(40 * 60), step: 30) {
                        LabeledContent("Pro Woche", value: TWTime.duration(quota.weeklyMinutes))
                    }
                    Stepper(value: $quota.travel, in: 0...120, step: 5) {
                        LabeledContent("Weg", value: quota.travel == 0 ? "zu Hause" : "\(quota.travel) Min")
                    }
                } footer: {
                    Text("Die Stunden buchst du später an freien Tagen. Anchor zeigt, wie viel diese Woche noch offen ist.")
                }
                Section {
                    Toggle("Endet am", isOn: $hasEnd).tint(NAnchorColor.orangeB)
                    if hasEnd {
                        DatePicker("Letzter Tag", selection: $end, displayedComponents: .date)
                            .environment(\.locale, Locale(identifier: "de_DE"))
                    }
                }
            }
            .navigationTitle("Nebenjob")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        quota.validUntil = hasEnd ? Calendar.twGerman.startOfDay(for: end) : nil
                        quota.title = quota.title.trimmingCharacters(in: .whitespaces)
                        store.upsert(quota)
                        NHaptic.success()
                        dismiss()
                    }
                    .disabled(quota.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                hasEnd = quota.validUntil != nil
                end = quota.validUntil ?? Date()
            }
        }
    }
}
