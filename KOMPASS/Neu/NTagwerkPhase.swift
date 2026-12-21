import SwiftUI
import UserNotifications

// 4.2 Fusion: Freizeit-Modus und Uebergangsphase aus Tagwerk, dazu die Planungs-Einstellungen.
// Freizeit: Zocken, Video, Handy oder Pause. Dann erinnert Anchor oefter und deutlicher an den naechsten Anker.
// Uebergangsphase: weniger Erwartungen, gleicher Rahmen. Wochenziel statt Tagesziel, Routinen in Mini-Version.

enum NTWFreeKind: String, Codable, CaseIterable, Identifiable {
    case zocken, video, handy, pause
    var id: String { rawValue }
    var label: String {
        switch self {
        case .zocken: return "Zocken"
        case .video: return "YouTube / Serie"
        case .handy: return "Handy"
        case .pause: return "Einfach Pause"
        }
    }
    var icon: String {
        switch self {
        case .zocken: return "gamecontroller.fill"
        case .video: return "play.tv.fill"
        case .handy: return "iphone"
        case .pause: return "cup.and.saucer.fill"
        }
    }
    /// Was man zum Aufhoeren tut
    var stop: String {
        switch self {
        case .zocken: return "Controller weg"
        case .video: return "Video aus"
        case .handy: return "Handy weg"
        case .pause: return "Pause beenden"
        }
    }
    var noNew: String {
        switch self {
        case .zocken: return "Kein neues Spiel mehr starten."
        case .video: return "Keine neue Folge mehr anfangen."
        case .handy: return "Nichts Neues mehr anfangen."
        case .pause: return "Langsam zum Ende kommen."
        }
    }
    var lastBit: String {
        switch self {
        case .zocken: return "Runde zu Ende spielen, nicht die nächste."
        case .video: return "Video jetzt pausieren, nicht das nächste."
        case .handy: return "Noch eine Sache, dann weglegen."
        case .pause: return "Noch kurz durchatmen."
        }
    }
}

struct NTWFree: Codable, Hashable {
    var kind: NTWFreeKind
    var started: Date
}

@MainActor
enum NTWFreeTime {
    static let key = "kompass.n.tw.freizeit.v1"
    static let changed = Notification.Name("kompass.n.tw.freizeitChanged")
    private static let notePrefix = "kompass.n.tw.leave.free."

    static var active: NTWFree? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let f = try? JSONDecoder().decode(NTWFree.self, from: data) else { return nil }
        let now = Date()
        if !Calendar.current.isDate(f.started, inSameDayAs: now) || now.timeIntervalSince(f.started) > 6 * 3600 { return nil }
        return f
    }

    /// Wann aufhoeren: mit Weg vor dem Fertigmachen, sonst 5 Minuten vor Beginn.
    static func stopMinute(_ n: NTWNext) -> Int {
        if let leave = n.leave { return n.prepFrom ?? leave }
        return n.anchor.minute - 5
    }

    static func start(_ kind: NTWFreeKind) {
        let f = NTWFree(kind: kind, started: Date())
        if let data = try? JSONEncoder().encode(f) { UserDefaults.standard.set(data, forKey: key) }
        NHaptic.tap()
        schedule(f)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static func end() {
        UserDefaults.standard.removeObject(forKey: key)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: (0..<3).map { notePrefix + "\($0)" })
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// In der Freizeit kommen drei deutliche Hinweise: 15 und 5 Minuten vorher und zum Aufhoeren.
    private static func schedule(_ f: NTWFree) {
        guard let n = NTWToday.next() else { return }
        let stop = stopMinute(n)
        let steps: [(Int, String)] = [
            (-15, "Noch 15 Minuten, dann \(f.kind.stop.lowercased()). \(f.kind.noNew)"),
            (-5, "Noch 5 Minuten. \(f.kind.lastBit)"),
            (0, "Jetzt: \(f.kind.stop). \(n.anchor.title) um \(TWTime.hm(n.anchor.minute)).")
        ]
        for (i, step) in steps.enumerated() {
            let when = NTWToday.date(stop + step.0)
            guard when > Date() else { continue }
            let content = UNMutableNotificationContent()
            content.title = n.anchor.title
            content.body = step.1
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            content.userInfo = ["url": "\(KWidgetConstants.scheme)://aufbruch"]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: when)
            NNotify.add(UNNotificationRequest(identifier: notePrefix + "\(i)", content: content,
                                              trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)),
                        priority: .critical)
        }
    }
}

/// Karte auf Jetzt: Freizeit starten oder laufende Freizeit mit Ende.
struct NTWFreeCard: View {
    @Environment(\.nPalette) private var p
    @State private var revision = 0

    var body: some View {
        let _ = revision
        Group {
            if let f = NTWFreeTime.active {
                HStack(spacing: 12) {
                    Image(systemName: f.kind.icon).font(.title2).foregroundStyle(p.accent2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Freizeit: \(f.kind.label)").font(.system(size: 16, weight: .bold)).foregroundStyle(p.ink)
                        Text(line(f)).font(.system(size: 13)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button("Beenden") { NTWFreeTime.end() }
                        .font(.system(size: 14, weight: .bold)).foregroundStyle(p.accent2)
                }
                .nCard(radius: 20, padding: 14)
            } else {
                Menu {
                    ForEach(NTWFreeKind.allCases) { k in
                        Button { NTWFreeTime.start(k) } label: { Label(k.label, systemImage: k.icon) }
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles").foregroundStyle(p.accent2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Freizeit starten").font(.system(size: 15, weight: .semibold)).foregroundStyle(p.ink)
                            Text("Zocken, Video, Handy? Dann erinnert Anchor deutlicher an den nächsten Termin.")
                                .font(.system(size: 12)).foregroundStyle(p.sub).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(p.sub)
                    }
                    .nCard(radius: 20, padding: 14)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NTWFreeTime.changed)) { _ in revision += 1 }
    }

    private func line(_ f: NTWFree) -> String {
        guard let n = NTWToday.next() else { return "Kein fester Termin mehr heute. Genieß es." }
        return "Bis \(TWTime.hm(NTWFreeTime.stopMinute(n))), dann \(f.kind.stop.lowercased()) für \(n.anchor.title). Anchor erinnert dich öfter."
    }
}

// MARK: - Uebergangsphase

enum NTWMini {
    static let key = "kompass.n.tw.miniDone.v1"
    static func doneSet() -> Set<String> { Set((UserDefaults.standard.string(forKey: key) ?? "").split(separator: "\n").map(String.init)) }
    static func toggle(_ k: String) {
        let today = TWTime.dayKey(Date())
        var s = doneSet().filter { $0.hasPrefix(today) }
        if s.contains(k) { s.remove(k) } else { s.insert(k) }
        UserDefaults.standard.set(s.joined(separator: "\n"), forKey: key)
    }
    static func key(_ r: TWMiniRoutine, _ step: String) -> String { "\(TWTime.dayKey(Date()))|\(r.id)|\(step)" }
}

extension TWPhase {
    var isActive: Bool { covers(Calendar.twGerman.startOfDay(for: Date())) }
    var totalDays: Int { (Calendar.twGerman.dateComponents([.day], from: Calendar.twGerman.startOfDay(for: start), to: Calendar.twGerman.startOfDay(for: end)).day ?? 0) + 1 }
    var dayNumber: Int { (Calendar.twGerman.dateComponents([.day], from: Calendar.twGerman.startOfDay(for: start), to: Calendar.twGerman.startOfDay(for: Date())).day ?? 0) + 1 }
}

struct NTWPhaseCard: View {
    @Environment(\.nPalette) private var p
    @ObservedObject private var store = TWStore.shared
    @State private var open = false

    var body: some View {
        if let phase = store.setup.phase, phase.isActive {
            Button { open = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "leaf.fill").foregroundStyle(p.good)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(phase.title) · Tag \(phase.dayNumber) von \(phase.totalDays)").font(.system(size: 15, weight: .semibold)).foregroundStyle(p.ink)
                        Text("Wochenziel statt Tagesziel. Routinen in Mini-Version.").font(.system(size: 12)).foregroundStyle(p.sub)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(p.sub)
                }
                .nCard(radius: 20, padding: 14)
            }
            .buttonStyle(NPressStyle())
            .sheet(isPresented: $open) { NTWPhaseView().environment(\.nPalette, p).nSkin() }
        }
    }
}

struct NTWPhaseView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @ObservedObject private var store = TWStore.shared
    @State private var newTitle = "Übergangsphase"
    @State private var newDays = 14
    @State private var revision = 0

    private var weekDone: Int {
        guard let start = Calendar.twGerman.dateInterval(of: .weekOfYear, for: Date())?.start else { return 0 }
        return state.tasks.filter { ($0.lastCompletedDate ?? .distantPast) >= start }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let phase = store.setup.phase, phase.isActive { active(phase) } else { startCard }
                }
                .padding(18)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Übergangsphase")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }

    @ViewBuilder private func active(_ phase: TWPhase) -> some View {
        let _ = revision
        let done = NTWMini.doneSet()
        Text(phase.title).nHeadline(28).foregroundStyle(p.ink)
        Text("Tag \(phase.dayNumber) von \(phase.totalDays). Weniger Erwartungen, gleicher Rahmen. Endet am \(TWTime.shortDate(phase.end)).")
            .font(.system(size: 15)).foregroundStyle(p.sub)
        VStack(alignment: .leading, spacing: 8) {
            Text("Wochenziel statt Tagesziel").font(.system(size: 16, weight: .bold)).foregroundStyle(p.ink)
            Text("Ein schlechter Tag ist kein Scheitern. Die Woche gleicht aus.").font(.system(size: 13)).foregroundStyle(p.sub)
            ProgressView(value: Double(min(weekDone, phase.weeklyGoal)), total: Double(max(1, phase.weeklyGoal))).tint(p.accent2)
            Text("\(weekDone) von \(phase.weeklyGoal) diese Woche").font(.system(size: 12, weight: .bold)).foregroundStyle(p.sub)
            Stepper("Ziel: \(phase.weeklyGoal) pro Woche", value: Binding(
                get: { store.setup.phase?.weeklyGoal ?? 10 },
                set: { store.setup.phase?.weeklyGoal = $0 }), in: 3...30)
                .font(.system(size: 14))
        }
        .nCard(radius: 20, padding: 14)
        Text("Routinen in Mini-Version").font(.system(size: 13, weight: .bold)).foregroundStyle(p.sub)
        ForEach(phase.miniRoutines) { r in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(r.name).font(.system(size: 16, weight: .bold)).foregroundStyle(p.ink)
                    Spacer()
                    Text("\(r.steps.filter { done.contains(NTWMini.key(r, $0)) }.count) von \(r.steps.count)")
                        .font(.system(size: 12, weight: .bold)).foregroundStyle(p.sub)
                }
                ForEach(r.steps, id: \.self) { s in
                    let on = done.contains(NTWMini.key(r, s))
                    Button { NTWMini.toggle(NTWMini.key(r, s)); NHaptic.tap(); revision += 1 } label: {
                        HStack {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? p.accent2 : p.faint)
                            Text(s).foregroundStyle(p.ink).strikethrough(on)
                            Spacer()
                        }
                        .font(.system(size: 15))
                    }
                    .buttonStyle(.plain)
                }
            }
            .nCard(radius: 20, padding: 14)
        }
        Button("Phase früher beenden") {
            store.setup.phase?.end = Calendar.twGerman.date(byAdding: .day, value: -1, to: Calendar.twGerman.startOfDay(for: Date())) ?? Date()
            dismiss()
        }
        .foregroundStyle(p.warm)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var startCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Übergangsphase starten").nHeadline(22).foregroundStyle(p.ink)
            Text("Für Zeiten, in denen alles anders läuft: Eingewöhnung, Krankheit, Umzug. Anchor erwartet dann weniger und zählt pro Woche statt pro Tag.")
                .font(.system(size: 14)).foregroundStyle(p.sub)
            TextField("Name der Phase", text: $newTitle).textFieldStyle(.roundedBorder)
            Stepper("Dauer: \(newDays) Tage", value: $newDays, in: 3...60)
            Button("Phase starten") {
                let start = Calendar.twGerman.startOfDay(for: Date())
                let end = Calendar.twGerman.date(byAdding: .day, value: newDays - 1, to: start) ?? start
                let routines = store.setup.phase?.miniRoutines ?? [
                    TWMiniRoutine(name: "Morgen-Mini", steps: ["Zähne", "Anziehen", "Tasche"]),
                    TWMiniRoutine(name: "Abend-Mini", steps: ["Tasche an die Tür", "Handy laden"])
                ]
                store.setup.phase = TWPhase(title: newTitle, start: start, end: end, miniRoutines: routines,
                                            weeklyGoal: store.setup.phase?.weeklyGoal ?? 10)
                NHaptic.success()
            }
            .buttonStyle(NPrimaryButtonStyle(height: 52))
        }
        .nCard(radius: 20, padding: 16)
    }
}

// MARK: - Einstellungen zur Planung

struct NTWPlanSettingsView: View {
    @ObservedObject private var store = TWStore.shared
    @AppStorage(NDrift.key) private var stall = 10

    var body: some View {
        Form {
            Section {
                Picker("Morgenplanung ab", selection: hour(\.morningHour, 7)) {
                    ForEach(5..<12, id: \.self) { Text("\($0):00").tag($0) }
                }
                Toggle("Erinnern", isOn: flag(\.morningReminder))
            } header: { Text("Morgen") } footer: { Text("Die Morgenplanung kommt beim Öffnen, bis sie gemacht ist. „Später“ schiebt sie bis zum nächsten Öffnen.") }
            Section {
                Picker("Abendplanung ab", selection: hour(\.eveningHour, 19)) {
                    ForEach(16..<24, id: \.self) { Text("\($0):00").tag($0) }
                }
                Toggle("Erinnern", isOn: flag(\.eveningReminder))
            } header: { Text("Abend") } footer: { Text("Erst die Rückblick-Story, dann drei Dinge für morgen und die Startrampe.") }
            Section {
                TextField("Zuhause-Adresse", text: Binding(get: { store.setup.prefs.homeAddress ?? "" },
                                                          set: { store.setup.prefs.homeAddress = $0.isEmpty ? nil : $0 }))
                    .textContentType(.fullStreetAddress)
            } header: { Text("Zuhause") } footer: { Text("Für Fahrzeit und Wetter. Ohne Adresse nimmt Anchor deinen Standort. Bleibt nur auf diesem iPhone.") }
            Section("Tag") {
                Picker("Tag beginnt", selection: hour(\.dayStartHour, 7)) {
                    ForEach(4..<12, id: \.self) { Text("\($0):00").tag($0) }
                }
                Picker("Tag endet", selection: hour(\.dayEndHour, 21)) {
                    ForEach(17..<24, id: \.self) { Text("\($0):00").tag($0) }
                }
                Toggle("Aufbruch-Hinweise", isOn: flag(\.leaveWarnings))
            }
            NTWArrivalSettings()
            Section {
                Picker("Stillstand-Nachfrage", selection: $stall) {
                    ForEach([5, 10, 15, 20, 30], id: \.self) { Text("nach \($0) Min").tag($0) }
                }
            } footer: { Text("Fragt im Fokus nach, wenn so lange kein Schritt abgehakt wurde. Auch als Mitteilung, wenn Anchor im Hintergrund ist.") }
            Section {
                NavigationLink { NTWPhaseView().nSkin() } label: { Text("Übergangsphase") }
            }
        }
        .navigationTitle("Planung")
        .onDisappear { NTWToday.syncNotes([]) }
    }

    private func hour(_ path: WritableKeyPath<TWPrefs, Int?>, _ fallback: Int) -> Binding<Int> {
        Binding(get: { store.setup.prefs[keyPath: path] ?? fallback },
                set: { store.setup.prefs[keyPath: path] = $0 })
    }

    private func flag(_ path: WritableKeyPath<TWPrefs, Bool?>) -> Binding<Bool> {
        Binding(get: { store.setup.prefs[keyPath: path] ?? true },
                set: { store.setup.prefs[keyPath: path] = $0 })
    }
}
