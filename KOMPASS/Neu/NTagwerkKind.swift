import SwiftUI

// 4.3 Fusion Phase 4: Kind-Karte auf Jetzt und Einstellungen für Kind und Napper.

struct NTWKidCard: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    @ObservedObject private var kid = TWKidStore.shared
    @ObservedObject private var store = TWStore.shared
    @State private var hideLong = false
    @State private var setup = false

    var body: some View {
        if kid.napperOn {
            VStack(alignment: .leading, spacing: 12) {
                if kid.data.fetched == nil {
                    setupCard
                } else {
                    statusCard
                    if kid.sleepsLong(state.tasks) && !hideLong { longCard }
                    ForEach(kid.waiting(state.tasks)) { t in waitingCard(t) }
                    if kid.data.asleep == true && !kid.nightSleep { sleepIdeas }
                }
            }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { kid.now = $0 }
            .sheet(isPresented: $setup) { NavigationStack { NTWKidSettingsView() }.nSkin() }
        }
    }

    private var setupCard: some View {
        Button { setup = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "moon.zzz.fill").font(.title2).foregroundStyle(p.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Napper ist noch nicht verbunden").font(.system(size: 16, weight: .bold)).foregroundStyle(p.ink)
                    Text("Tippen: So geht der Kurzbefehl.").font(.system(size: 13)).foregroundStyle(p.sub)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(p.sub)
            }
            .nCard(radius: 22, padding: 16)
        }
        .buttonStyle(NPressStyle())
    }

    private var statusCard: some View {
        let d = kid.data
        let asleep = d.asleep == true
        let name = kid.kidLabel
        var title = asleep ? "\(name) schläft" : "\(name) ist wach"
        if let s = d.since { title += " seit \(TWTime.hm(TWTime.minuteOfDay(s)))" }
        var sub = ""
        if asleep {
            if let w = kid.expectedWake {
                let at = TWTime.hm(TWTime.minuteOfDay(w))
                if kid.nightSleep {
                    sub = "Nachtschlaf · wach ca. \(at)"
                } else {
                    sub = kid.now > w ? "schläft länger als sonst" : "wach ca. ab \(at) · gut für Ruhiges: Anrufe, Papierkram"
                }
            } else { sub = "schläft" }
        } else if let n = d.nextSleep, n > kid.now {
            sub = "nächster Schlaf ca. \(TWTime.hm(TWTime.minuteOfDay(n))) · Napper-Prognose"
        } else {
            sub = "nächsten Schlaf kennt Napper gerade nicht"
        }
        let fetched = TWTime.hm(TWTime.minuteOfDay(d.fetched ?? kid.now))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: asleep ? "moon.zzz.fill" : "sun.max.fill")
                    .font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(asleep ? nColor(0x3B4A8C) : p.accent2, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(p.ink)
                    Text(sub).font(.system(size: 13)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if !asleep, NTWToday.next()?.leave != nil {
                    Link(destination: URL(string: "\(KWidgetConstants.scheme)://aufbruch")!) {
                        Text("Aufbruch").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 12).frame(height: 32).background(p.accent2, in: Capsule())
                    }
                }
            }
            NTWKidStrip()
            HStack(spacing: 6) {
                Circle().fill(kid.isStale ? p.warm : p.good).frame(width: 8, height: 8)
                Text(kid.isStale ? "Zuletzt aus Napper um \(fetched). Läuft der Kurzbefehl?" : "Live aus Napper · zuletzt \(fetched)")
                    .font(.system(size: 12)).foregroundStyle(p.sub)
            }
        }
        .nCard(radius: 22, padding: 16)
    }

    private var longCard: some View {
        let first = kid.waiting(state.tasks).first
        return VStack(alignment: .leading, spacing: 10) {
            Text("\(kid.kidLabel) schläft noch. \(first?.title ?? "Der Termin") wird heute knapp.")
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(p.ink)
            Text("Kein Problem, du entscheidest. Anchor wartet sonst einfach weiter.").font(.system(size: 13)).foregroundStyle(p.sub)
            HStack(spacing: 8) {
                Button("Weiter warten") { hideLong = true }.buttonStyle(NQuietButtonStyle(height: 40))
                if let t = first, let i = state.tasks.firstIndex(where: { $0.id == t.id }) {
                    Button("Morgen") { state.tasks[i].plannedDay = NTWToday.tomorrow; NHaptic.tap() }
                        .buttonStyle(NQuietButtonStyle(height: 40))
                    Button("Auslassen") { NLaterBox.put([t.id]); NHaptic.tap() }
                        .buttonStyle(NQuietButtonStyle(height: 40))
                }
            }
            .font(.system(size: 14, weight: .semibold))
        }
        .nCard(radius: 22, padding: 16)
    }

    private func waitingCard(_ t: TaskItem) -> some View {
        let lead = kid.lead(t)
        let prep = store.setup.learned.prepMinutes
        var leaveText = "Wartet auf \(kid.kidLabel)"
        if kid.data.asleep == true, let w = kid.expectedWake {
            leaveText = "Los ca. \(TWTime.hm(TWTime.minuteOfDay(w) + lead.lead - lead.travel))"
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text("Wenn \(kid.kidLabel) wach ist").font(.system(size: 12)).foregroundStyle(p.sub)
            Text(t.title).font(.system(size: 16, weight: .bold)).foregroundStyle(p.ink)
            Text(leaveText).font(.system(size: 24, weight: .heavy)).foregroundStyle(p.ink)
            Text(lead.travel > 0
                 ? "Fahrt und Puffer \(lead.travel) Min, Fertigmachen \(prep) Min. Die genaue Zeit kommt, sobald \(kid.kidLabel) aufwacht."
                 : "Fertigmachen \(prep) Min. Die genaue Zeit kommt, sobald \(kid.kidLabel) aufwacht.")
                .font(.system(size: 13)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(p.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(p.accent2, lineWidth: 2))
    }

    /// Ruhige Aufgaben, die in den Schlaf passen
    @ViewBuilder private var sleepIdeas: some View {
        let left = kid.expectedWake.map { max(10, Int($0.timeIntervalSince(kid.now) / 60)) } ?? 45
        let list = NToday.available(state.tasks).filter { $0.afterNap != true && !$0.isTrip && NToday.size($0) <= left }
            .sorted { NToday.size($0) < NToday.size($1) }
        if kid.expectedWake != nil, !list.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Passt in den Schlaf").font(.system(size: 13, weight: .bold)).foregroundStyle(p.sub)
                    Spacer()
                    Text("ca. \(left) Min").font(.system(size: 12)).foregroundStyle(p.sub)
                }
                ForEach(Array(list.prefix(2))) { t in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(p.ink)
                            Text("\(NToday.size(t)) Min").font(.system(size: 12)).foregroundStyle(p.sub)
                        }
                        Spacer()
                        Button("Jetzt") { NTaskActions.pick(t.id); NHaptic.tap() }
                            .font(.system(size: 13, weight: .bold)).foregroundStyle(p.accent2)
                    }
                    .padding(.vertical, 4)
                }
                Text("Nur Vorschläge. Pause machen zählt genauso.").font(.system(size: 12)).foregroundStyle(p.sub)
            }
            .nCard(radius: 22, padding: 16)
        }
    }
}

/// Tagesstreifen: wach und schlafen, von Tagesbeginn bis Tagesende
struct NTWKidStrip: View {
    @Environment(\.nPalette) private var p
    @ObservedObject private var kid = TWKidStore.shared

    private struct Seg: Identifiable {
        let id = UUID()
        var from: Int
        var to: Int
        var guess: Bool
    }

    var body: some View {
        let prefs = TWStore.shared.setup.prefs
        let start = prefs.dayStart
        let end = max(prefs.dayEnd, start + 60)
        let segs = segments(start: start, end: end)
        let nowM = TWTime.minuteOfDay(kid.now)
        let blue = nColor(0x3B4A8C)
        GeometryReader { g in
            let w = g.size.width
            let x: (Int) -> CGFloat = { m in CGFloat(min(max(m, start), end) - start) / CGFloat(end - start) * w }
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 8).fill(p.accent2.opacity(0.18))
                ForEach(segs) { s in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(s.guess ? blue.opacity(0.25) : blue)
                        .frame(width: max(3, x(s.to) - x(s.from)))
                        .offset(x: x(s.from))
                }
                if nowM >= start && nowM <= end {
                    Capsule().fill(p.ink).frame(width: 3).offset(x: x(nowM) - 1.5)
                }
            }
        }
        .frame(height: 22)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityLabel("Tagesstreifen mit Schlaf und Wachzeiten")
    }

    private func segments(start: Int, end: Int) -> [Seg] {
        let cal = Calendar.twGerman
        let day = cal.startOfDay(for: kid.now)
        let nowM = TWTime.minuteOfDay(kid.now)
        func m(_ d: Date) -> Int {
            if d < day { return 0 }
            if !cal.isDate(d, inSameDayAs: day) { return 24 * 60 }
            return TWTime.minuteOfDay(d)
        }
        var out: [Seg] = []
        for s in kid.data.sleeps ?? [] {
            let a = m(s.start)
            if let e = s.end {
                let b = m(e)
                if b > start && a < end { out.append(Seg(from: a, to: b, guess: false)) }
            } else {
                out.append(Seg(from: a, to: nowM, guess: false))
                if let w = kid.expectedWake, m(w) > nowM { out.append(Seg(from: nowM, to: m(w), guess: true)) }
            }
        }
        if kid.data.asleep != true, let n = kid.data.nextSleep, n > kid.now, cal.isDate(n, inSameDayAs: day) {
            let a = m(n)
            out.append(Seg(from: a, to: a + kid.nextNapMinutes, guess: true))
        }
        return out
    }
}

// MARK: - Ich › Kind und Napper

struct NTWKidSettingsView: View {
    @ObservedObject private var store = TWStore.shared
    @ObservedObject private var kid = TWKidStore.shared

    private var name: String { kid.kidLabel }

    var body: some View {
        Form {
            Section {
                TextField("Name des Kindes", text: Binding(get: { store.setup.prefs.kidName ?? "" },
                                                            set: { store.setup.prefs.kidName = $0.isEmpty ? nil : $0 }))
                DatePicker("Geburtstag", selection: Binding(get: { store.setup.prefs.kidBirth ?? Date() },
                                                            set: { store.setup.prefs.kidBirth = $0 }),
                           displayedComponents: .date)
                Picker("Unterwegs", selection: Binding(get: { store.setup.prefs.kidRide ?? .wagen },
                                                      set: { store.setup.prefs.kidRide = $0 })) {
                    ForEach(TWKidRide.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Kalte Hände (Handschuhe vorschlagen)", isOn: Binding(get: { store.setup.prefs.coldHands ?? false },
                                                                         set: { store.setup.prefs.coldHands = $0 }))
            } header: { Text("Kind") } footer: { Text("Name und Geburtstag bleiben nur auf diesem iPhone. Sie helfen bei Kleidung, Packliste und Meldungen.") }

            Section {
                Toggle("Napper-Verbindung", isOn: Binding(get: { store.setup.prefs.napperOn ?? false },
                                                          set: { store.setup.prefs.napperOn = $0 }))
                if kid.napperOn {
                    Picker("Aufwach-Meldung", selection: Binding(get: { store.setup.prefs.napperAlert ?? .immer },
                                                                set: { store.setup.prefs.napperAlert = $0 })) {
                        ForEach(TWNapperAlert.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("An Arbeitstagen nur Status", isOn: Binding(get: { store.setup.prefs.napperQuietWork ?? true },
                                                                       set: { store.setup.prefs.napperQuietWork = $0 }))
                }
            } header: { Text("Napper") } footer: {
                Text("Anchor liest den Schlafstatus über einen Kurzbefehl aus Napper und plant den Tag um Schlaf und Wachphasen. Anchor trägt nie etwas in Napper ein. Zwischen 19 und 6 Uhr kommt keine Meldung.")
            }

            Section {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(i + 1)").font(.caption.weight(.heavy)).frame(width: 24, height: 24)
                            .background(Color.orange.opacity(0.3), in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.0).font(.body.weight(.semibold))
                            Text(s.1).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            } header: { Text("Kurzbefehl einrichten") } footer: {
                Text("Kommst du von Tagwerk: Im Kurzbefehl nur die Aktion „Schlafstatus melden“ von Tagwerk durch die von Anchor ersetzen. Name und Werte sind gleich.")
            }

            Section("Angekommen") {
                if let f = kid.data.fetched {
                    LabeledContent("Status", value: kid.data.state ?? "–")
                    LabeledContent("Seit", value: kid.data.since.map { TWTime.hm(TWTime.minuteOfDay($0)) } ?? "–")
                    LabeledContent("Nächster Schlaf", value: kid.data.nextSleep.map { TWTime.hm(TWTime.minuteOfDay($0)) } ?? "–")
                    LabeledContent("Geplante Dauer", value: kid.data.nextPlanMinutes.map { TWTime.duration($0) } ?? "nicht erkannt")
                    LabeledContent("Abgerufen", value: TWTime.hm(TWTime.minuteOfDay(f)))
                    LabeledContent("Erkannt als", value: kid.data.asleep == true ? "schläft" : "wach")
                } else {
                    Text("Noch nichts. Starte den Kurzbefehl einmal.").foregroundStyle(.secondary)
                }
                Button("Test-Meldung schicken") {
                    TWKidStore.notifyNow(id: "kompass.n.tw.kidtest", title: "\(name) ist wach!",
                                         body: "So sieht die Meldung aus. Echt kommt sie nur, wenn Napper den Wechsel meldet.")
                }
            }
        }
        .navigationTitle("Kind und Napper")
    }

    private var steps: [(String, String)] {
        [
            ("Kurzbefehl anlegen", "Kurzbefehle öffnen › Plus › neuer Kurzbefehl. Name: „Schlaf für Anchor“."),
            ("Napper-Aktion", "Aktion „Aktueller Schlafstatus“ von Napper hinzufügen. „Beim Ausführen anzeigen“ ausschalten."),
            ("Anchor-Aktion", "Aktion „Schlafstatus melden“ von Anchor darunter. Bei Status die Variable „Schlafstatus“ › „State“, bei Seit „Since“, bei Nächster Schlaf „Next sleep at“, über den Pfeil bei Details „Next sleep“."),
            ("Eine Automation für alles", "Automation › Plus › App › „Wird geöffnet“. Anchor und Apps wählen, die du oft öffnest. „Sofort ausführen“ an › Kurzbefehl „Schlaf für Anchor“."),
            ("Testen", "Kurzbefehl einmal antippen. Unten steht dann, was angekommen ist.")
        ]
    }
}
