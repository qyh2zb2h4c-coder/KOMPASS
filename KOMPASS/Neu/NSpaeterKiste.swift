import SwiftUI

// Anchor 4.0: Rueckkehr ohne Scham.
// Wer ein paar Tage nicht in Anchor war, bekommt keinen Berg Ueberfaelliges, sondern eine
// freundliche Begruessung und drei Dinge fuer heute. Aeltere einmalige Aufgaben wandern leise
// in die Spaeter-Kiste (im Plan). Nichts wird geloescht, alles kann mit einem Tipp zurueck.

enum NLaterBox {
    static let key = "kompass.n.laterBox.v1"        // Aufgaben-ID -> Tag, an dem sie in die Kiste kam
    static let lastOpenKey = "kompass.n.lastOpen.v1"
    static let pauseDays = 3

    private static var cache: [String: String]?
    static var map: [String: String] {
        get {
            if let cache { return cache }
            let value = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
            cache = value
            return value
        }
        set {
            cache = newValue
            UserDefaults.standard.set(newValue, forKey: key)
            NotificationCenter.default.post(name: .nLaterBoxChanged, object: nil)
        }
    }

    static func contains(_ id: UUID) -> Bool { map[id.uuidString] != nil }

    @MainActor static func put(_ ids: [UUID], now: Date = Date()) {
        var m = map
        for id in ids { m[id.uuidString] = AppState.dayString(now) }
        map = m
    }

    static func take(_ id: UUID) {
        var m = map
        m.removeValue(forKey: id.uuidString)
        map = m
    }

    @MainActor static func items(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.filter { contains($0.id) && !$0.done }.sorted { $0.created < $1.created }
    }

    /// Beim Oeffnen der App: Nach mindestens drei Tagen Pause Ueberfaelliges einsammeln.
    /// Gibt die Tage der Pause und die Anzahl in der Kiste zurueck, sonst nil.
    @MainActor static func comeback(_ state: AppState, now: Date = Date()) -> (days: Int, boxed: Int)? {
        let today = AppState.dayString(now)
        let last = UserDefaults.standard.string(forKey: lastOpenKey)
        UserDefaults.standard.set(today, forKey: lastOpenKey)
        guard let last, last != today else { return nil }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let lastDate = f.date(from: last) else { return nil }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: lastDate),
                                                   to: Calendar.current.startOfDay(for: now)).day ?? 0
        guard days >= pauseDays else { return nil }
        let startOfToday = Calendar.current.startOfDay(for: now)
        // Die ersten drei fuer heute bleiben stehen, aeltere einmalige Aufgaben ruhen in der Kiste.
        let keep = Set(NToday.available(state.tasks, now: now).prefix(3).map(\.id))
        let old = state.tasks.filter { task in
            !task.done && (task.repeatEveryDays ?? 0) == 0 && !keep.contains(task.id) && !contains(task.id)
                && (task.nextDueDate ?? task.created) < startOfToday
        }
        put(old.map(\.id), now: now)
        return (days, items(state.tasks).count)
    }
}

extension Notification.Name {
    static let nLaterBoxChanged = Notification.Name("kompass.n.laterBoxChanged")
}

/// Begruessung nach einer Pause.
struct NComebackSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    let days: Int
    let boxed: Int
    var start: (UUID) -> Void
    @State private var showBox = false

    var body: some View {
        let three = Array(NToday.available(state.tasks).prefix(3))
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                NAnchorLogo(size: 44, ink: p.ink).padding(.top, 8)
                Text("Schön, dass du wieder da bist.")
                    .font(.system(size: 32, weight: .bold)).tracking(-0.8).foregroundStyle(p.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(days) Tage Pause. Das ist okay, so etwas passiert. Du musst nichts aufholen.")
                    .font(.system(size: 16)).foregroundStyle(p.sub)
                    .fixedSize(horizontal: false, vertical: true)
                if boxed > 0 {
                    Button { showBox = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "archivebox").font(.system(size: 20, weight: .semibold)).foregroundStyle(p.accent2)
                                .frame(width: 48, height: 48).background(p.bg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            Text("\(boxed) \(boxed == 1 ? "Ding liegt" : "Dinge liegen") ruhig in der Später-Kiste. Nichts ist verloren.")
                                .font(.system(size: 15)).foregroundStyle(p.ink).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .nCard(radius: 24, padding: 14)
                    }
                    .buttonStyle(NPressStyle())
                }
                if !three.isEmpty {
                    Text(three.count == 1 ? "Heute zählt nur das" : "Heute zählen nur diese \(three.count == 2 ? "zwei" : "drei")")
                        .font(.system(size: 13, weight: .bold)).tracking(0.8).textCase(.uppercase)
                        .foregroundStyle(p.accent2).padding(.top, 6)
                    VStack(spacing: 10) {
                        ForEach(Array(three.enumerated()), id: \.element.id) { pair in
                            HStack(spacing: 14) {
                                Text("\(pair.offset + 1)").font(.system(size: 22, weight: .bold)).foregroundStyle(p.accent2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pair.element.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(p.ink).lineLimit(2)
                                    Text("ca. \(NDayCheck.text(NDayCheck.minutes(pair.element)))").font(.system(size: 13)).foregroundStyle(p.sub)
                                }
                                Spacer(minLength: 0)
                            }
                            .nCard(radius: 22, padding: 14)
                        }
                    }
                    Button {
                        let first = three[0].id
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { start(first) }
                    } label: { Text("Mit dem ersten anfangen") }
                    .buttonStyle(NPrimaryButtonStyle())
                    .padding(.top, 6)
                }
                Button("Erst mal nur ankommen") { dismiss() }
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(p.sub)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .padding(22)
        }
        .background(p.bg.ignoresSafeArea())
        .sheet(isPresented: $showBox) { NLaterBoxView().environment(\.nPalette, p) }
    }
}

/// Die Spaeter-Kiste: alles, was gerade ruhen darf.
struct NLaterBoxView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @State private var revision = 0

    var body: some View {
        let _ = revision
        let items = NLaterBox.items(state.tasks)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Was hier liegt, darf ruhen. Hol dir einzelne Dinge zurück, wenn du Platz hast.")
                        .font(.system(size: 15)).foregroundStyle(p.sub)
                    if items.isEmpty {
                        Text("Die Kiste ist leer.").font(.system(size: 17, weight: .semibold)).foregroundStyle(p.ink).padding(.top, 20)
                    }
                    ForEach(items) { task in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(task.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(p.ink).lineLimit(2)
                                Text("angelegt am \(task.created.formatted(date: .abbreviated, time: .omitted))").font(.system(size: 12)).foregroundStyle(p.sub)
                            }
                            Spacer(minLength: 0)
                            Button {
                                NLaterBox.take(task.id)
                                if let i = state.tasks.firstIndex(where: { $0.id == task.id }) {
                                    state.tasks[i].nextDueDate = Calendar.current.startOfDay(for: Date())
                                }
                                NHaptic.tap()
                                revision += 1
                            } label: {
                                Label("Heute", systemImage: "arrow.uturn.up").font(.system(size: 14, weight: .semibold))
                                    .padding(.horizontal, 12).frame(height: 36)
                                    .background(p.bg, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(p.ink)
                        }
                        .nCard(radius: 22, padding: 14)
                    }
                }
                .padding(20)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Später-Kiste")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}

/// Kleine Zeile im Plan, nur wenn die Kiste nicht leer ist.
struct NLaterBoxRow: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    @State private var open = false
    @State private var revision = 0

    var body: some View {
        let _ = revision
        let count = NLaterBox.items(state.tasks).count
        Group {
            if count > 0 {
                Button { open = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "archivebox").font(.system(size: 16, weight: .semibold)).foregroundStyle(p.accent2)
                            .frame(width: 40, height: 40).background(p.bg, in: Circle())
                        Text("Später-Kiste").font(.system(size: 16, weight: .semibold)).foregroundStyle(p.ink)
                        Spacer()
                        Text("\(count)").font(.system(size: 15, weight: .semibold)).foregroundStyle(p.sub)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(p.faint)
                    }
                    .nCard(radius: 22, padding: 12)
                }
                .buttonStyle(NPressStyle())
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .nLaterBoxChanged)) { _ in revision += 1 }
        .sheet(isPresented: $open, onDismiss: { revision += 1 }) { NLaterBoxView().environment(\.nPalette, p) }
    }
}
