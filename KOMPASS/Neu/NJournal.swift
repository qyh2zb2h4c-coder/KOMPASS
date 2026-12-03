import SwiftUI

// 2.2: Journal neu. Schreiben zuerst, Stimmung freiwillig, darunter die Woche auf
// einen Blick und die Eintraege. Gleiche Daten (state.journal) und Funktionen wie bisher:
// Arzt-Vormerkung, Termin verknuepfen, bearbeiten, loeschen, KI-Gespraech auf Wunsch.

struct NJournalView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    @ObservedObject private var calendarStore = CalendarStore.shared
    @State private var mood: Int?
    @State private var title = ""
    @State private var note = ""
    @State private var saved = false
    @State private var search = ""
    @State private var editEntry: JournalEntry?
    @State private var adviceEntry: JournalEntry?
    @State private var deleteEntry: JournalEntry?
    @State private var linkEntry: UUID?
    @State private var calm = false
    @State private var expanded: Set<UUID> = []
    @FocusState private var writing: Bool
    // 2.6
    @AppStorage("kompass.n.journalTab.v1") private var tab = 0
    @AppStorage(NJournalSettings.lockKey) private var lockOn = false
    @State private var unlocked = false
    @State private var diary: NWriteRequest?
    @State private var diaryHand = false
    @State private var promptShift = 0

    static let faces = ["😞", "😕", "😐", "🙂", "😊"]

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || mood != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("", selection: $tab) {
                    Text("Tagebuch").tag(0)
                    Text("Für mich").tag(1)
                }
                .pickerStyle(.segmented)
                if tab == 1 {
                    NForMeView()
                } else {
                diaryCard
                writeCard
                Button { calm = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "wind").font(.title3).foregroundStyle(p.accent2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Gerade zu viel?").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                            Text("Eine Minute atmen, dann ein kleiner nächster Schritt").font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(p.sub)
                    }
                    .nCard()
                }
                .buttonStyle(.plain)
                if !state.journal.isEmpty { week }
                entries
                }
            }
            .padding(16)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Journal")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { JournalAIArchiveView().nSkin() } label: { Image(systemName: "archivebox") }
                    .accessibilityLabel("Frühere KI-Gespräche")
            }
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fertig") { writing = false } }
        }
        .fullScreenCover(isPresented: $calm) { NCalmView() }
        .sheet(item: $diary) { r in NDiaryEditor(prompt: r.prompt, kind: .diary, startHandwriting: diaryHand).nSkin() }
        .overlay { if lockOn && !unlocked { lockScreen } }
        .task { if lockOn && !unlocked { unlocked = await NJournalSettings.unlock() } }
        .sheet(item: $adviceEntry) { entry in JournalAIAdviceView(entryID: entry.id).nSkin() }
        .sheet(item: $editEntry) { entry in
            JournalEditSheet(entry: entry) { updated in
                update(entry.id) { $0.title = updated.title; $0.body = updated.body; $0.mood = updated.mood }
            }
            .nSkin()
        }
        .sheet(isPresented: Binding(get: { linkEntry != nil }, set: { if !$0 { linkEntry = nil } })) { linkSheet.nSkin() }
        .alert("Eintrag löschen?", isPresented: Binding(get: { deleteEntry != nil }, set: { if !$0 { deleteEntry = nil } })) {
            Button("Löschen", role: .destructive) {
                if let id = deleteEntry?.id { state.journal.removeAll { $0.id == id }; NJournalMeta.remove(id) }
                deleteEntry = nil
            }
            Button("Abbrechen", role: .cancel) { deleteEntry = nil }
        } message: {
            Text("Das lässt sich nicht rückgängig machen. Deine Sicherungen bleiben unverändert.")
        }
    }

    // MARK: Tagebuch (2.6)

    private var diaryCard: some View {
        let prompt = NSWContent.diaryPrompt(shift: promptShift)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Liebes Tagebuch").font(.system(size: 26, weight: .bold, design: .serif)).foregroundStyle(p.ink)
                Spacer()
                Text(Date().formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "de_DE"))))
                    .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(p.sub)
            }
            Button { withAnimation(.spring(response: 0.35)) { promptShift += 1 }; NHaptic.tap() } label: {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(p.accent2)
                    Text(prompt).font(.system(size: 16, design: .serif)).italic().foregroundStyle(p.ink)
                        .multilineTextAlignment(.leading).id(prompt).transition(.opacity)
                    Spacer(minLength: 0)
                    Image(systemName: "shuffle").font(.system(size: 12, weight: .bold)).foregroundStyle(p.faint)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Zeigt einen anderen Impuls")
            HStack(spacing: 10) {
                Button { diaryHand = false; diary = NWriteRequest(prompt: prompt, kind: .diary, ref: "") } label: {
                    Label("Schreiben", systemImage: "square.and.pencil")
                }
                .buttonStyle(NPrimaryButtonStyle(height: 50))
                Button { diaryHand = true; diary = NWriteRequest(prompt: nil, kind: .diary, ref: "") } label: {
                    Image(systemName: "pencil.and.scribble").font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(p.ink).frame(width: 58, height: 50)
                        .background(p.chip, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .accessibilityLabel("Mit der Hand schreiben")
            }
            Button { diaryHand = false; diary = NWriteRequest(prompt: nil, kind: .diary, ref: "") } label: {
                Text("Ohne Impuls frei schreiben").font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(p.sub)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(
            ZStack(alignment: .topTrailing) {
                p.card
                Image(systemName: "book.closed.fill").font(.system(size: 90)).foregroundStyle(p.accent.opacity(0.08)).offset(x: 14, y: -10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(p.cardBorder))
    }

    private var lockScreen: some View {
        ZStack {
            Rectangle().fill(.ultraThickMaterial).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill").font(.system(size: 40)).foregroundStyle(p.accent2)
                Text("Dein Journal ist geschützt").font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                Button("Entsperren") { Task { unlocked = await NJournalSettings.unlock() } }
                    .buttonStyle(NPrimaryButtonStyle(height: 50)).frame(maxWidth: 240)
            }
        }
    }

    // MARK: Schreiben

    private var writeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Kurz festhalten: Wie geht's dir?").font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundStyle(p.ink)
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { n in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { mood = mood == n ? nil : n }
                        NHaptic.tap()
                    } label: {
                        Text(Self.faces[n - 1]).font(.system(size: 30))
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(mood == n ? p.selected.opacity(0.25) : p.chip, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(mood == n ? p.accent2 : .clear, lineWidth: 2))
                            .scaleEffect(mood == n ? 1.06 : 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Stimmung \(n) von 5")
                    .accessibilityAddTraits(mood == n ? .isSelected : [])
                }
            }
            Text("Freiwillig. Du kannst auch nur schreiben.").font(.system(size: 12, design: .rounded)).foregroundStyle(p.sub)
            TextField("Überschrift (optional)", text: $title)
                .focused($writing)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .padding(12).background(p.chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            TextField("Was beschäftigt dich?", text: $note, axis: .vertical)
                .focused($writing)
                .lineLimit(3...8)
                .font(.system(size: 16, design: .rounded))
                .padding(12).background(p.chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Button(saved ? "Gespeichert" : "Speichern") { save() }
                .buttonStyle(NPrimaryButtonStyle(height: 50))
                .disabled(!canSave)
                .opacity(canSave || saved ? 1 : 0.5)
        }
        .nCard(radius: 24, padding: 18)
    }

    private func save() {
        state.journal.insert(JournalEntry(mood: mood, title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                          body: note.trimmingCharacters(in: .whitespacesAndNewlines)), at: 0)
        title = ""; note = ""; mood = nil; writing = false
        NHaptic.success(); NSound.shared.play(.save)
        withAnimation { saved = true }
        Task { try? await Task.sleep(for: .seconds(1.6)); withAnimation { saved = false } }
    }

    // MARK: Woche

    private var week: some View {
        let cal = Calendar.current
        let days = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: cal.startOfDay(for: Date())) }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Deine Woche").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
            HStack(spacing: 6) {
                ForEach(days, id: \.self) { day in
                    let moods = state.journal.filter { cal.isDate($0.date, inSameDayAs: day) }.compactMap(\.mood)
                    let count = state.journal.filter { cal.isDate($0.date, inSameDayAs: day) }.count
                    VStack(spacing: 4) {
                        Text(moods.isEmpty ? (count > 0 ? "✏️" : "·") : Self.faces[max(0, min(4, Int((Double(moods.reduce(0, +)) / Double(moods.count)).rounded()) - 1))])
                            .font(.system(size: moods.isEmpty && count == 0 ? 22 : 24)).foregroundStyle(p.sub)
                            .frame(height: 30)
                        Text(day.formatted(.dateTime.weekday(.narrow).locale(Locale(identifier: "de_DE"))))
                            .font(.system(size: 11, weight: cal.isDateInToday(day) ? .heavy : .semibold, design: .rounded))
                            .foregroundStyle(cal.isDateInToday(day) ? p.accent2 : p.sub)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day.formatted(date: .complete, time: .omitted)): \(moods.isEmpty ? (count > 0 ? "Eintrag ohne Stimmung" : "kein Eintrag") : "Stimmung \(moods.reduce(0, +) / moods.count) von 5")")
                }
            }
        }
        .nCard()
    }

    // MARK: Eintraege

    private var filtered: [JournalEntry] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return state.journal.filter { q.isEmpty || $0.title.localizedCaseInsensitiveContains(q) || $0.body.localizedCaseInsensitiveContains(q) }
            .sorted { $0.date > $1.date }
    }

    @ViewBuilder private var entries: some View {
        if state.journal.isEmpty {
            Text("Noch keine Einträge. Ein Satz reicht.").font(.system(size: 14, design: .rounded)).foregroundStyle(p.sub).padding(.horizontal, 4)
        } else {
            NSectionLabel(text: "Einträge")
            if state.journal.count > 4 {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(p.sub)
                    TextField("Durchsuchen", text: $search).font(.system(size: 15, design: .rounded))
                }
                .padding(12).background(p.chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            ForEach(filtered) { entry in entryCard(entry) }
        }
    }

    private func entryCard(_ entry: JournalEntry) -> some View {
        let open = expanded.contains(entry.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let m = entry.mood, (1...5).contains(m) { Text(Self.faces[m - 1]).font(.title3) }
                Text(entry.date.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute().locale(Locale(identifier: "de_DE"))))
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(p.sub)
                Spacer()
                Menu {
                    Button { update(entry.id) { $0.markedForDoctor.toggle() } } label: {
                        Label(entry.markedForDoctor ? "Arzt-Vormerkung entfernen" : "Für Arztgespräch vormerken", systemImage: "stethoscope")
                    }
                    Button { linkEntry = entry.id } label: { Label("Mit Termin verknüpfen", systemImage: "calendar.badge.plus") }
                    if entry.linkedAppointmentID != nil {
                        Button { update(entry.id) { $0.linkedAppointmentID = nil } } label: { Label("Termin lösen", systemImage: "link.badge.minus") }
                    }
                    Button { adviceEntry = entry } label: { Label(entry.adviceMessages.isEmpty ? "KI um Rat fragen" : "KI-Gespräch öffnen", systemImage: "sparkles") }
                    Divider()
                    Button { editEntry = entry } label: { Label("Bearbeiten", systemImage: "pencil") }
                    Button(role: .destructive) { deleteEntry = entry } label: { Label("Löschen", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold)).foregroundStyle(p.sub)
                        .frame(width: 40, height: 32).contentShape(Rectangle())
                }
                .accessibilityLabel("Optionen für diesen Eintrag")
            }
            if !entry.title.isEmpty { Text(entry.title).font(.system(size: 17, weight: .bold, design: .serif)).foregroundStyle(p.ink) }
            if NJournalMeta.hasHandwriting(entry.id), let img = NHandwriting.image(entry.id, width: 340) {
                Image(uiImage: img).resizable().scaledToFit()
                    .frame(maxHeight: open ? nil : 160, alignment: .top).clipped()
                    .background(Color.white.opacity(p.dark ? 0.04 : 1), in: RoundedRectangle(cornerRadius: 12))
                    .onTapGesture { withAnimation { if open { expanded.remove(entry.id) } else { expanded.insert(entry.id) } } }
                    .accessibilityLabel("Handschriftliche Seite")
            }
            if !entry.body.isEmpty {
                Text(entry.body).font(.system(size: 15, design: .rounded)).foregroundStyle(p.ink.opacity(0.9))
                    .lineLimit(open ? nil : 4)
                    .onTapGesture { withAnimation { if open { expanded.remove(entry.id) } else { expanded.insert(entry.id) } } }
            }
            let tags = tags(entry)
            if !tags.isEmpty {
                HStack(spacing: 6) { ForEach(tags, id: \.self) { NChip(text: $0) } }
            }
        }
        .nCard()
    }

    private func tags(_ entry: JournalEntry) -> [String] {
        var out: [String] = []
        if let label = NJournalMeta.label(entry.id) { out.append(label) }
        if entry.markedForDoctor { out.append("Für den Arzt") }
        if let id = entry.linkedAppointmentID {
            out.append(calendarStore.entries.first(where: { $0.id == id }).map { "Termin: \($0.title)" } ?? "Termin entfernt")
        }
        if !entry.adviceMessages.isEmpty { out.append("KI-Gespräch") }
        return out
    }

    private var linkSheet: some View {
        NavigationStack {
            List {
                Section {
                    if calendarStore.entries.isEmpty {
                        Text("Noch keine Termine. Du kannst den Eintrag stattdessen für den Arzt vormerken.").foregroundStyle(.secondary)
                    }
                    ForEach(calendarStore.entries.sorted { $0.start < $1.start }) { appointment in
                        Button {
                            if let id = linkEntry { update(id) { $0.linkedAppointmentID = appointment.id } }
                            linkEntry = nil
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(appointment.title)
                                Text(appointment.start.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    Text("Der Eintrag wird nicht in den Termin kopiert, nur verknüpft.")
                }
            }
            .navigationTitle("Termin wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { linkEntry = nil } } }
        }
    }

    private func update(_ id: UUID, change: (inout JournalEntry) -> Void) {
        guard let index = state.journal.firstIndex(where: { $0.id == id }) else { return }
        var updated = state.journal[index]
        change(&updated)
        state.journal[index] = updated
    }
}
