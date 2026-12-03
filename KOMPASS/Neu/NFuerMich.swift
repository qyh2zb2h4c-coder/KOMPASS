import SwiftUI

// 2.6: "Fuer mich". Selbstwert, Selbstachtung, Selbstmitgefuehl.
// Heute: eine Bewusstmachung, eine Frage, eine Uebung. Darunter Bereiche, alle Uebungen,
// Bewusstmachungen zum Blaettern und die Sammlung "Was fuer mich spricht".

struct NForMeView: View {
    @Environment(\.nPalette) private var p
    @Environment(\.nMotion) private var motion
    @State private var reminderShift = 0
    @State private var questionShift = 0
    @State private var write: NWriteRequest?
    @State private var exercise: NSWExercise?
    @State private var favRevision = 0

    var body: some View {
        let _ = favRevision
        VStack(alignment: .leading, spacing: 14) {
            reminderCard
            questionCard
            NSectionLabel(text: "Übung für heute")
            exerciseCard(NSWContent.exerciseOfDay(), big: true)
            NSectionLabel(text: "Bereiche")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(NSWContent.areas) { area in
                    NavigationLink { NAreaView(area: area).nSkin() } label: { areaTile(area) }.buttonStyle(.plain)
                }
            }
            NSectionLabel(text: "Alle Übungen")
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(NSWContent.exercises) { e in exerciseCard(e, big: false).frame(width: 220) }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            NavigationLink { NJarView().nSkin() } label: { jarCard }.buttonStyle(.plain)
            NavigationLink { NMessageHelperView().nSkin() } label: {
                row("Nachricht formulieren", "Hilfe bei einem Nein, einer Grenze oder einer schwierigen Bitte", "envelope.badge.shield.half.filled")
            }
            .buttonStyle(.plain)
            NWeekStoryCard()
            NavigationLink { NRemindersBrowser().nSkin() } label: {
                row("Bewusstmachungen", "\(NSWContent.reminders.count) Sätze zum Blättern, Favoriten merken", "text.quote")
            }
            .buttonStyle(.plain)
            NavigationLink { NJournalSettingsView().nSkin() } label: {
                row("Einstellungen und iPad", "Abend-Impuls, Face ID, Tagebuch vom iPad", "gearshape.fill")
            }
            .buttonStyle(.plain)
            helpLine
        }
        .sheet(item: $write) { r in NDiaryEditor(prompt: r.prompt, kind: r.kind, ref: r.ref).nSkin() }
        .fullScreenCover(item: $exercise) { e in NExerciseRun(exercise: e).nSkin() }
    }

    // MARK: Karten

    private var reminderCard: some View {
        let text = NSWContent.reminderOfDay(shift: reminderShift)
        let fav = NSelfCareLog.favorites.contains(text)
        return VStack(alignment: .leading, spacing: 14) {
            Text("Heute für dich").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.8))
            Text(text)
                .font(.system(size: 26, weight: .semibold, design: .serif))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .id(text)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            HStack(spacing: 10) {
                Button { NSelfCareLog.toggleFavorite(text); favRevision += 1; NHaptic.tap() } label: {
                    Label(fav ? "Gemerkt" : "Merken", systemImage: fav ? "heart.fill" : "heart")
                }
                Button { withAnimation(motion.any ? .spring(response: 0.45) : nil) { reminderShift += 1 }; NHaptic.tap() } label: {
                    Label("Anderer Satz", systemImage: "arrow.triangle.2.circlepath")
                }
                Spacer()
            }
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .buttonStyle(.plain)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack {
                LinearGradient(colors: [nColor(0xFF6B8A), nColor(0xB57BFF), nColor(0x5B8CFF)], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [.white.opacity(0.25), .clear], center: .topTrailing, startRadius: 0, endRadius: 220)
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)))
        .shadow(color: nColor(0xB57BFF, 0.35), radius: 18, y: 8)
        .accessibilityElement(children: .contain)
    }

    private var questionCard: some View {
        let q = NSWContent.questionOfDay(shift: questionShift)
        let area = NSWContent.area(q.area)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Frage des Tages", systemImage: "questionmark.bubble.fill").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(nColor(area.tint))
                Spacer()
                Button { withAnimation(motion.any ? .spring(response: 0.4) : nil) { questionShift += 1 }; NHaptic.tap() } label: {
                    Image(systemName: "shuffle").font(.system(size: 13, weight: .bold)).foregroundStyle(p.sub)
                        .frame(width: 32, height: 32).background(p.chip, in: Circle())
                }
                .accessibilityLabel("Andere Frage")
            }
            Text(q.text).font(.system(size: 20, weight: .semibold, design: .serif)).foregroundStyle(p.ink)
                .fixedSize(horizontal: false, vertical: true)
                .id(q.text).transition(.opacity)
            Button("Beantworten") { write = NWriteRequest(prompt: q.text, kind: .question, ref: q.area) }
                .buttonStyle(NPrimaryButtonStyle(height: 46))
        }
        .nCard(radius: 22, padding: 16)
    }

    private func exerciseCard(_ e: NSWExercise, big: Bool) -> some View {
        let area = NSWContent.area(e.area)
        let done = NSelfCareLog.timesDone(e.id)
        return Button { exercise = e } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: area.symbol).foregroundStyle(nColor(area.tint))
                    Text(area.name).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(nColor(area.tint))
                    Spacer()
                    Text("\(e.minutes) Min.").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(p.sub)
                }
                Text(e.title).font(.system(size: big ? 22 : 17, weight: .bold, design: .serif)).foregroundStyle(p.ink)
                    .multilineTextAlignment(.leading).lineLimit(2)
                if big { Text(e.intro).font(.system(size: 14, design: .rounded)).foregroundStyle(p.sub).lineLimit(3).multilineTextAlignment(.leading) }
                if done > 0 { Text(done == 1 ? "Einmal gemacht" : "\(done)-mal gemacht").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(p.good) }
            }
            .frame(maxWidth: .infinity, minHeight: big ? 0 : 118, alignment: .topLeading)
            .padding(16)
            .background(p.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(alignment: .leading) { Capsule().fill(nColor(area.tint)).frame(width: 4).padding(.vertical, 16) }
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(p.cardBorder))
        }
        .buttonStyle(.plain)
    }

    private func areaTile(_ a: NSWArea) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: a.symbol).font(.system(size: 22)).foregroundStyle(nColor(a.tint))
            Text(a.name).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink).lineLimit(1).minimumScaleFactor(0.8)
            Text(a.line).font(.system(size: 12, design: .rounded)).foregroundStyle(p.sub).lineLimit(2).multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .padding(14)
        .background(LinearGradient(colors: [nColor(a.tint, p.dark ? 0.2 : 0.12), p.card], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.cardBorder))
    }

    private var jarCard: some View {
        let items = NWorthJar.items
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "sparkles.rectangle.stack.fill").font(.title2).foregroundStyle(p.warm)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Was für mich spricht").font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                    Text(items.isEmpty ? "Sammle Erfolge, Komplimente und gute Momente" : "\(items.count) Dinge gesammelt")
                        .font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(p.sub)
            }
            if let one = items.randomElement() {
                Text("„\(one.text)“").font(.system(size: 15, design: .serif)).italic().foregroundStyle(p.ink).lineLimit(3)
            }
        }
        .nCard()
    }

    private func row(_ title: String, _ sub: String, _ symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(p.accent2).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                Text(sub).font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(p.sub)
        }
        .nCard()
    }

    private var helpLine: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Wenn es dir richtig schlecht geht").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(p.sub)
            Text("Du musst das nicht allein tragen. Die TelefonSeelsorge ist rund um die Uhr kostenlos erreichbar: 0800 111 0 111 oder 0800 111 0 222.")
                .font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub)
            Link("Anrufen", destination: URL(string: "tel:08001110111")!).font(.system(size: 13, weight: .bold, design: .rounded))
        }
        .padding(.horizontal, 4).padding(.top, 8)
    }
}

struct NWriteRequest: Identifiable {
    let id = UUID()
    let prompt: String?
    let kind: NJournalMeta.Kind
    let ref: String
}

// MARK: - Bereich

struct NAreaView: View {
    @Environment(\.nPalette) private var p
    let area: NSWArea
    @State private var write: NWriteRequest?
    @State private var exercise: NSWExercise?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: area.symbol).font(.system(size: 34)).foregroundStyle(nColor(area.tint))
                    Text(area.line).font(.system(size: 16, design: .serif)).foregroundStyle(p.ink)
                }
                .padding(.bottom, 4)
                let ex = NSWContent.exercises(in: area.id)
                if !ex.isEmpty {
                    NSectionLabel(text: "Übungen")
                    ForEach(ex) { e in
                        Button { exercise = e } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(e.title).font(.system(size: 17, weight: .bold, design: .serif)).foregroundStyle(p.ink)
                                    Text("\(e.minutes) Minuten, \(e.steps.count) Schritte").font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub)
                                }
                                Spacer()
                                Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(nColor(area.tint))
                            }
                            .nCard()
                        }
                        .buttonStyle(.plain)
                    }
                }
                NSectionLabel(text: "Fragen zum Schreiben")
                ForEach(NSWContent.questions[area.id] ?? [], id: \.self) { q in
                    Button { write = NWriteRequest(prompt: q, kind: .question, ref: area.id) } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "pencil.line").foregroundStyle(nColor(area.tint)).padding(.top, 2)
                            Text(q).font(.system(size: 16, design: .serif)).foregroundStyle(p.ink).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .nCard(radius: 16, padding: 14)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16).padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(LinearGradient(colors: [nColor(area.tint, p.dark ? 0.18 : 0.1), p.bg], startPoint: .top, endPoint: .center).ignoresSafeArea())
        .navigationTitle(area.name)
        .sheet(item: $write) { r in NDiaryEditor(prompt: r.prompt, kind: r.kind, ref: r.ref).nSkin() }
        .fullScreenCover(item: $exercise) { e in NExerciseRun(exercise: e).nSkin() }
    }
}

// MARK: - Bewusstmachungen

struct NRemindersBrowser: View {
    @Environment(\.nPalette) private var p
    @State private var onlyFav = false
    @State private var index = NSWContent.reminders.firstIndex(of: NSWContent.reminderOfDay()) ?? 0
    @State private var rev = 0

    private var list: [String] { onlyFav ? NSelfCareLog.favorites : NSWContent.reminders }

    var body: some View {
        let _ = rev
        VStack(spacing: 16) {
            Picker("", selection: $onlyFav) {
                Text("Alle").tag(false)
                Text("Gemerkt (\(NSelfCareLog.favorites.count))").tag(true)
            }
            .pickerStyle(.segmented).padding(.horizontal, 16)
            if list.isEmpty {
                Spacer()
                Text("Tippe auf das Herz, um Sätze zu merken, die dir guttun.").font(.system(size: 16, design: .serif)).foregroundStyle(p.sub)
                    .multilineTextAlignment(.center).padding(30)
                Spacer()
            } else {
                TabView(selection: $index) {
                    ForEach(Array(list.enumerated()), id: \.offset) { i, s in
                        VStack(spacing: 24) {
                            Spacer()
                            Text(s).font(.system(size: 30, weight: .semibold, design: .serif)).foregroundStyle(p.ink)
                                .multilineTextAlignment(.center).padding(.horizontal, 28)
                            Button {
                                NSelfCareLog.toggleFavorite(s); rev += 1; NHaptic.tap()
                            } label: {
                                Image(systemName: NSelfCareLog.favorites.contains(s) ? "heart.fill" : "heart")
                                    .font(.system(size: 26)).foregroundStyle(nColor(0xFF6B8A))
                                    .frame(width: 60, height: 60).background(p.chip, in: Circle())
                            }
                            .accessibilityLabel(NSelfCareLog.favorites.contains(s) ? "Nicht mehr merken" : "Merken")
                            Spacer()
                        }
                        .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                Text("Wischen für den nächsten Satz").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(p.faint).padding(.bottom, 20)
            }
        }
        .background(LinearGradient(colors: [nColor(0xB57BFF, p.dark ? 0.2 : 0.12), p.bg], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .navigationTitle("Bewusstmachungen")
        .onChange(of: onlyFav) { _, _ in index = 0 }
    }
}

// MARK: - Sammlung

struct NJarView: View {
    @Environment(\.nPalette) private var p
    @State private var items = NWorthJar.items
    @State private var new = ""
    @State private var pick: NJarItem?
    @FocusState private var focus: Bool

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Was spricht für dich? Ein Erfolg, ein Kompliment …", text: $new, axis: .vertical)
                        .focused($focus).lineLimit(1...4)
                    Button { add() } label: { Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(p.accent2) }
                        .disabled(new.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("Hinzufügen")
                }
                .listRowBackground(p.card)
            } footer: {
                Text("Für Tage, an denen die innere Stimme lauter ist: Hier sammelst du Beweise, dass du wertvoll bist.")
            }
            if !items.isEmpty {
                Section {
                    Button { withAnimation(.spring(response: 0.4)) { pick = items.randomElement() }; NHaptic.tap() } label: {
                        Label("Zeig mir etwas Gutes über mich", systemImage: "sparkles")
                    }
                    .listRowBackground(p.card)
                    if let pick {
                        Text("„\(pick.text)“").font(.system(size: 20, weight: .semibold, design: .serif)).foregroundStyle(p.ink)
                            .padding(.vertical, 8).listRowBackground(nColor(0xFFB547, p.dark ? 0.18 : 0.14))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                Section("Gesammelt") {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.text).foregroundStyle(p.ink)
                            Text(item.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(p.sub)
                        }
                        .listRowBackground(p.card)
                    }
                    .onDelete { idx in
                        for i in idx { NWorthJar.remove(items[i].id) }
                        items = NWorthJar.items
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Was für mich spricht")
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fertig") { focus = false } } }
    }

    private func add() {
        NWorthJar.add(new)
        new = ""
        withAnimation { items = NWorthJar.items }
        NHaptic.success(); NSound.shared.play(.save)
    }
}

// MARK: - Einstellungen

struct NJournalSettingsView: View {
    @Environment(\.nPalette) private var p
    @AppStorage(NJournalSettings.eveningKey) private var evening = false
    @AppStorage(NJournalSettings.eveningTimeKey) private var minutes = 21 * 60
    @AppStorage(NJournalSettings.lockKey) private var lock = false

    private var time: Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date() },
                set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); minutes = (c.hour ?? 21) * 60 + (c.minute ?? 0) })
    }

    var body: some View {
        List {
            NIPadSettingsSection()
            Section {
                Toggle("Abend-Impuls", isOn: $evening)
                if evening { DatePicker("Uhrzeit", selection: time, displayedComponents: .hourAndMinute) }
            } footer: {
                Text("Eine leise Mitteilung pro Tag: drei Minuten für dich. Der Text verrät nichts über deine Einträge.")
            }
            Section {
                Toggle("Journal mit Face ID schützen", isOn: $lock)
            } footer: {
                Text("Beim Öffnen des Journals fragt KOMPASS nach Face ID oder deinem Code.")
            }
            Section {
                Text("Deine Einträge bleiben auf deinem iPhone. Sie sind in deiner Sicherung enthalten, auch die handschriftlichen Seiten.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Journal-Einstellungen")
        .onChange(of: evening) { _, _ in Task { await NJournalSettings.scheduleEvening() } }
        .onChange(of: minutes) { _, _ in Task { await NJournalSettings.scheduleEvening() } }
    }
}
