// KZentrale.swift – KOMPASS B210 / 1.9.20
// Meine Zentrale: F1 + FCN + Schnellzugriff
// Jolpica F1 API (api.jolpi.ca/ergast/f1) - Ergast-Nachfolger
// OpenLigaDB (api.openligadb.de) fuer FCN / 2. Bundesliga
// EventKit fuer abonnierte Kalender
// Keine Authentifizierung erforderlich – komplett frei nutzbar

import SwiftUI
import EventKit
import Foundation

// MARK: - Models

struct F1RaceResult: Identifiable {
    let id = UUID()
    let race: String
    let circuit: String
    let date: Date
    let results: [F1DriverResult]
}

struct F1DriverResult: Identifiable {
    let id = UUID()
    let position: Int
    let driverName: String
    let team: String
    let time: String
    let fastestLap: Bool
}

struct F1DriverStanding: Identifiable {
    let id = UUID()
    let position: Int
    let driverName: String
    let team: String
    let points: Int
    let wins: Int
}

struct FCNMatchResult: Identifiable {
    let id = UUID()
    let homeTeam: String
    let awayTeam: String
    let homeGoals: Int
    let awayGoals: Int
    let date: Date
    let matchDay: Int
    let isFinished: Bool
}

struct FCNTableEntry: Identifiable {
    let id = UUID()
    let position: Int
    let teamName: String
    let shortName: String
    let played: Int
    let won: Int
    let draw: Int
    let lost: Int
    let goalsFor: Int
    let goalsAgainst: Int
    let points: Int
    var isFCN: Bool { shortName == "FCN" || teamName.contains("Nürnberg") || teamName.contains("Nuernberg") || teamName.contains("1. FC N") }
}

struct KZentraleEvent: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let date: Date
    let type: KZentraleEventType
    var countdown: TimeInterval { date.timeIntervalSinceNow }
    var countdownText: String {
        let s = Int(max(0, countdown))
        if s < 60 { return "Jetzt!" }
        let m = s / 60
        if m < 60 { return "in \(m) Min." }
        let h = s / 3600
        if h < 24 { return "in \(h) Std." }
        let d = s / 86400
        return "in \(d) Tag\(d == 1 ? "" : "en")"
    }
    var shortCountdown: String {
        let s = Int(max(0, countdown))
        if s < 60 { return "LIVE" }
        let m = s / 60
        if m < 60 { return "\(m)m" }
        let h = s / 3600
        if h < 24 { return "\(h)h" }
        let d = s / 86400
        return "\(d)d"
    }
    var isLive: Bool { countdown < 0 && countdown > -10800 }
    var isUpcoming: Bool { countdown > 0 }
    var isPast: Bool { countdown < -10800 }
}

enum KZentraleEventType {
    case f1Race, f1Quali, f1Sprint, f1Practice, fcnHome, fcnAway, fcnNeutral
    var color: Color {
        switch self {
        case .f1Race: return Color(red: 0.9, green: 0.1, blue: 0.1)
        case .f1Quali: return Color(red: 0.9, green: 0.5, blue: 0.1)
        case .f1Sprint: return Color(red: 0.8, green: 0.3, blue: 0.9)
        case .f1Practice: return Color(red: 0.3, green: 0.6, blue: 0.9)
        case .fcnHome, .fcnAway, .fcnNeutral: return Color(red: 0.85, green: 0.1, blue: 0.1)
        }
    }
    var symbol: String {
        switch self {
        case .f1Race: return "flag.checkered"
        case .f1Quali: return "stopwatch"
        case .f1Sprint: return "bolt.fill"
        case .f1Practice: return "wrench.and.screwdriver"
        case .fcnHome: return "house.fill"
        case .fcnAway: return "airplane"
        case .fcnNeutral: return "soccerball"
        }
    }
    var label: String {
        switch self {
        case .f1Race: return "RENNEN"
        case .f1Quali: return "QUALIFYING"
        case .f1Sprint: return "SPRINT"
        case .f1Practice: return "TRAINING"
        case .fcnHome: return "HEIMSPIEL"
        case .fcnAway: return "AUSWARTS"
        case .fcnNeutral: return "SPIEL"
        }
    }
}

// MARK: - APIs

enum ErgastAPI {
    static let base = "https://api.jolpi.ca/ergast/f1"
    static let fallbackDrivers: [String] = [
        "Max Verstappen", "Sergio Perez", "Lewis Hamilton", "George Russell",
        "Charles Leclerc", "Carlos Sainz", "Lando Norris", "Oscar Piastri",
        "Fernando Alonso", "Lance Stroll", "Esteban Ocon", "Pierre Gasly",
        "Valtteri Bottas", "Zhou Guanyu", "Alex Albon", "Logan Sargeant",
        "Yuki Tsunoda", "Daniel Ricciardo", "Kevin Magnussen", "Nico Hulkenberg"
    ]

    static func fetchLastRaceResults() async -> F1RaceResult? {
        guard let url = URL(string: "\(base)/current/last/results.json") else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let mrData = json["MRData"] as? [String: Any],
              let raceTable = mrData["RaceTable"] as? [String: Any],
              let races = raceTable["Races"] as? [[String: Any]],
              let race = races.first else { return nil }

        let raceName = race["raceName"] as? String ?? "Unbekannt"
        let circuit = (race["Circuit"] as? [String: Any])?["circuitName"] as? String ?? ""
        let dateStr = race["date"] as? String ?? ""
        let timeStr = race["time"] as? String ?? "T00:00:00Z"
        let formatter = ISO8601DateFormatter()
        let date = formatter.date(from: "\(dateStr)T\(timeStr.trimmingCharacters(in: .letters))") ?? Date()

        let resultsRaw = race["Results"] as? [[String: Any]] ?? []
        var results: [F1DriverResult] = []
        for r in resultsRaw.prefix(10) {
            let pos = Int(r["position"] as? String ?? "0") ?? 0
            let driver = r["Driver"] as? [String: Any] ?? [:]
            let firstName = driver["givenName"] as? String ?? ""
            let lastName = driver["familyName"] as? String ?? ""
            let name = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces)
            let constr = r["Constructor"] as? [String: Any] ?? [:]
            let team = constr["name"] as? String ?? ""
            let time = (r["Time"] as? [String: Any])?["time"] as? String ?? (r["status"] as? String ?? "")
            let fastestLap = (r["FastestLap"] as? [String: Any])?["rank"] as? String == "1"
            results.append(F1DriverResult(position: pos, driverName: name, team: team, time: time, fastestLap: fastestLap))
        }
        return F1RaceResult(race: raceName, circuit: circuit, date: date, results: results)
    }

    static func fetchDriverStandings() async -> [F1DriverStanding] {
        guard let url = URL(string: "\(base)/current/driverStandings.json") else { return [] }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return [] }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let mrData = json["MRData"] as? [String: Any],
              let standingsTable = mrData["StandingsTable"] as? [String: Any],
              let standingsLists = standingsTable["StandingsLists"] as? [[String: Any]],
              let list = standingsLists.first,
              let standings = list["DriverStandings"] as? [[String: Any]] else { return [] }

        return standings.prefix(20).compactMap { s in
            let pos = Int(s["position"] as? String ?? "0") ?? 0
            let pts = Int(Double(s["points"] as? String ?? "0") ?? 0)
            let wins = Int(s["wins"] as? String ?? "0") ?? 0
            let driver = s["Driver"] as? [String: Any] ?? [:]
            let firstName = driver["givenName"] as? String ?? ""
            let lastName = driver["familyName"] as? String ?? ""
            let name = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces)
            let constructs = s["Constructors"] as? [[String: Any]] ?? []
            let team = constructs.first?["name"] as? String ?? ""
            return F1DriverStanding(position: pos, driverName: name, team: team, points: pts, wins: wins)
        }
    }

    static func fetchCurrentDrivers() async -> [String] {
        guard let url = URL(string: "\(base)/current/drivers.json?limit=30") else { return fallbackDrivers }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return fallbackDrivers }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let mrData = json["MRData"] as? [String: Any],
              let driverTable = mrData["DriverTable"] as? [String: Any],
              let drivers = driverTable["Drivers"] as? [[String: Any]] else { return fallbackDrivers }

        let names = drivers.compactMap { d -> String? in
            let first = d["givenName"] as? String ?? ""
            let last = d["familyName"] as? String ?? ""
            let full = "\(first) \(last)".trimmingCharacters(in: .whitespaces)
            return full.isEmpty ? nil : full
        }.sorted()
        return names.isEmpty ? fallbackDrivers : names
    }
}

enum OpenLigaAPI {
    static let base = "https://api.openligadb.de"
    // Saison automatisch erkennen: ab Juli des laufenden Jahres neue Saison
    static let season: String = {
        let year = Calendar.current.component(.year, from: Date())
        let month = Calendar.current.component(.month, from: Date())
        return month >= 7 ? "\(year)" : "\(year - 1)"
    }()
    static let league = "bl2" // 2. Bundesliga

    static func fetchLastMatches(teamId: Int = 55) async -> [FCNMatchResult] {
        // Aktuelle Saison versuchen, bei leerem Ergebnis Vorjahr
        let seasons = [season, String((Int(season) ?? 2025) - 1)]
        for s in seasons {
            let result = await fetchMatchesForSeason(s, teamId: teamId)
            if !result.isEmpty { return result }
        }
        return []
    }

    private static func fetchMatchesForSeason(_ s: String, teamId: Int) async -> [FCNMatchResult] {
        guard let url = URL(string: "\(base)/getmatchdata/\(league)/\(s)") else { return [] }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return [] }
        guard let matches = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }

        var results: [FCNMatchResult] = []
        for m in matches {
            let team1 = m["Team1"] as? [String: Any] ?? [:]
            let team2 = m["Team2"] as? [String: Any] ?? [:]
            let t1Id = team1["TeamId"] as? Int ?? 0
            let t2Id = team2["TeamId"] as? Int ?? 0
            guard t1Id == teamId || t2Id == teamId else { continue }

            let t1Name = team1["TeamName"] as? String ?? ""
            let t2Name = team2["TeamName"] as? String ?? ""
            let matchResults = m["MatchResults"] as? [[String: Any]] ?? []
            let finalResult = matchResults.first(where: { ($0["ResultTypeID"] as? Int ?? 0) == 2 })
                ?? matchResults.last

            let homeGoals = finalResult?["PointsTeam1"] as? Int ?? 0
            let awayGoals = finalResult?["PointsTeam2"] as? Int ?? 0
            let matchDay = m["Group"] as? [String: Any]
            let dayNum = matchDay?["GroupOrderID"] as? Int ?? 0
            let isFinished = m["MatchIsFinished"] as? Bool ?? false

            let dateStr = m["MatchDateTimeUTC"] as? String ?? ""
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            let date = formatter.date(from: dateStr) ?? Date()

            results.append(FCNMatchResult(
                homeTeam: t1Name, awayTeam: t2Name,
                homeGoals: homeGoals, awayGoals: awayGoals,
                date: date, matchDay: dayNum, isFinished: isFinished
            ))
        }
        // Letzte 5 Spiele (abgeschlossen) + naechstes
        let finished = results.filter { $0.isFinished }.sorted { $0.date > $1.date }
        let upcoming = results.filter { !$0.isFinished }.sorted { $0.date < $1.date }
        return Array((upcoming.prefix(1) + finished.prefix(5)).sorted { $0.date > $1.date })
    }

    static func fetchTable() async -> [FCNTableEntry] {
        // Erst aktuelle Saison probieren, bei leerer Antwort Vorjahr
        let seasons = [season, String((Int(season) ?? 2025) - 1)]
        for s in seasons {
            if let result = await fetchTableForSeason(s), !result.isEmpty {
                return result
            }
        }
        return []
    }

    private static func fetchTableForSeason(_ s: String) async -> [FCNTableEntry]? {
        guard let url = URL(string: "\(base)/getbltable/\(league)/\(s)") else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        guard let table = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              !table.isEmpty else { return nil }

        // Hilfsfunktion: Int aus JSON holen (kommt manchmal als Double oder String)
        func intVal(_ dict: [String: Any], _ key: String) -> Int {
            if let v = dict[key] as? Int { return v }
            if let v = dict[key] as? Double { return Int(v) }
            if let v = dict[key] as? String { return Int(v) ?? 0 }
            return 0
        }

        let entries = table.enumerated().compactMap { idx, t -> FCNTableEntry? in
            let name  = t["TeamName"]  as? String ?? (t["ShortName"] as? String ?? "")
            let short = t["ShortName"] as? String ?? ""
            guard !name.isEmpty else { return nil }
            return FCNTableEntry(
                position:    idx + 1,
                teamName:    name,
                shortName:   short,
                played:      intVal(t, "Matches"),
                won:         intVal(t, "Won"),
                draw:        intVal(t, "Draw"),
                lost:        intVal(t, "Lost"),
                goalsFor:    intVal(t, "Goals"),
                goalsAgainst: intVal(t, "OpponentGoals"),
                points:      intVal(t, "Points")
            )
        }
        return entries.isEmpty ? nil : entries
    }
}

// MARK: - Calendar Reader

enum KZentraleCalendarReader {
    static func fetchEvents(store: EKEventStore, days: Int = 60) async -> [KZentraleEvent] {
        let status = EKEventStore.authorizationStatus(for: .event)
        guard status == .authorized || status == .fullAccess else { return [] }

        let now = Date()
        guard let end = Calendar.current.date(byAdding: .day, value: days, to: now) else { return [] }
        let pred = store.predicateForEvents(withStart: now.addingTimeInterval(-86400 * 7), end: end, calendars: nil)
        let ekEvents = store.events(matching: pred)

        return ekEvents.compactMap { e -> KZentraleEvent? in
            let title = e.title ?? ""
            let calTitle = e.calendar?.title ?? ""
            let isF1 = calTitle.contains("Formel 1") || calTitle.contains("Formula 1") || title.contains("Grand Prix") || title.contains("Qualifying") || title.contains("Training")
            let isFCN = calTitle.contains("Nürnberg") || calTitle.contains("FCN") || title.contains("Nürnberg") || title.contains("FCN")
            guard isF1 || isFCN else { return nil }

            let type: KZentraleEventType
            if isF1 {
                let lower = title.lowercased()
                if lower.contains("race") || lower.contains("rennen") || lower.contains("grand prix") { type = .f1Race }
                else if lower.contains("qualifying") || lower.contains("qualif") { type = .f1Quali }
                else if lower.contains("sprint") { type = .f1Sprint }
                else { type = .f1Practice }
            } else {
                type = .fcnNeutral
            }

            let locationHint = e.location ?? ""
            let subtitle = locationHint.isEmpty ? (e.calendar?.title ?? "") : locationHint
            return KZentraleEvent(title: title, subtitle: subtitle, date: e.startDate, type: type)
        }.sorted { $0.date < $1.date }
    }
}

// MARK: - ViewModel

@MainActor
class KZentraleVM: ObservableObject {
    @Published var calendarEvents: [KZentraleEvent] = []
    @Published var f1LastRace: F1RaceResult?
    @Published var f1Standings: [F1DriverStanding] = []
    @Published var f1Drivers: [String] = ErgastAPI.fallbackDrivers
    @Published var fcnMatches: [FCNMatchResult] = []
    @Published var fcnTable: [FCNTableEntry] = []
    @Published var isLoadingF1 = false
    @Published var isLoadingFCN = false
    @Published var calendarPermission: EKAuthorizationStatus = .notDetermined
    @Published var predictionInput: String = ""
    @Published var predictedWinner: String = ""
    @Published var predictionStreak: Int = 0
    @Published var predictionCorrect: Bool = false
    @Published var showPredictionSheet = false
    @Published var ampelPhase: Int = 0 // 0=aus, 1-5=Lichter, 6=Start!
    @Published var ampelActive = false

    private let store = EKEventStore()
    private let streakKey = "kompass.zentrale.predStreak.v1"
    private let predKey = "kompass.zentrale.lastPred.v1"

    init() {
        predictionStreak = UserDefaults.standard.integer(forKey: streakKey)
        predictedWinner = UserDefaults.standard.string(forKey: predKey) ?? ""
    }

    func load() async {
        calendarPermission = EKEventStore.authorizationStatus(for: .event)
        if calendarPermission == .notDetermined {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            calendarPermission = granted ? .fullAccess : .denied
        }
        calendarEvents = await KZentraleCalendarReader.fetchEvents(store: store)
        await loadF1()
        await loadFCN()
    }

    func loadF1() async {
        isLoadingF1 = true
        async let race = ErgastAPI.fetchLastRaceResults()
        async let standings = ErgastAPI.fetchDriverStandings()
        async let drivers = ErgastAPI.fetchCurrentDrivers()
        f1LastRace = await race
        f1Standings = await standings
        f1Drivers = await drivers
        isLoadingF1 = false
    }

    func loadFCN() async {
        isLoadingFCN = true
        async let matches = OpenLigaAPI.fetchLastMatches()
        async let table = OpenLigaAPI.fetchTable()
        fcnMatches = await matches
        fcnTable = await table
        isLoadingFCN = false
    }

    func savePrediction(_ name: String) {
        predictedWinner = name
        UserDefaults.standard.set(name, forKey: predKey)
    }

    func checkPrediction() {
        guard !predictedWinner.isEmpty, let result = f1LastRace?.results.first else { return }
        if result.driverName.contains(predictedWinner.split(separator: " ").last ?? "") {
            predictionStreak += 1
            predictionCorrect = true
        } else {
            predictionStreak = 0
            predictionCorrect = false
        }
        UserDefaults.standard.set(predictionStreak, forKey: streakKey)
    }

    func startAmpel() {
        guard !ampelActive else { return }
        ampelActive = true
        ampelPhase = 0
        for i in 1...5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.9) { [weak self] in
                self?.ampelPhase = i
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.5) { [weak self] in
            self?.ampelPhase = 6
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0) { [weak self] in
            self?.ampelPhase = 0
            self?.ampelActive = false
        }
    }

    var nextF1Event: KZentraleEvent? { calendarEvents.first(where: { $0.type != .fcnHome && $0.type != .fcnAway && $0.type != .fcnNeutral && $0.isUpcoming }) }
    var nextFCNEvent: KZentraleEvent? { calendarEvents.first(where: { $0.type == .fcnHome || $0.type == .fcnAway || $0.type == .fcnNeutral }) }
    var fcnPosition: Int? { fcnTable.first(where: { $0.isFCN })?.position }
    var nextFCNMatch: FCNMatchResult? { fcnMatches.first(where: { !$0.isFinished }) }
    var lastFCNMatch: FCNMatchResult? { fcnMatches.first(where: { $0.isFinished }) }
}

// MARK: - Main Screen

private enum ZentraleSubTab: String, CaseIterable {
    case f1    = "F1"
    case fcn   = "FCN"
    case links = "Links"

    var symbol: String {
        switch self {
        case .f1:    return "flag.checkered"
        case .fcn:   return "soccerball"
        case .links: return "bolt.fill"
        }
    }
}

struct KZentraleScreen: View {
    let style: K2Style
    @StateObject private var vm = KZentraleVM()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var subTab: ZentraleSubTab = .f1

    var body: some View {
        VStack(spacing: 0) {
            // Header
            ZentraleHeader(style: style, subTab: subTab)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

            // Sub-Tab-Leiste
            ZentraleTabBar(selected: $subTab, style: style)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

            // Inhalt
            ScrollView {
                VStack(spacing: 20) {
                    switch subTab {
                    case .f1:
                        F1Panel(vm: vm, style: style, reduceMotion: reduceMotion)
                    case .fcn:
                        FCNPanel(vm: vm, style: style, reduceMotion: reduceMotion)
                    case .links:
                        LinksPanel(style: style)
                    }
                    Spacer(minLength: 30)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
            }
        }
        .background(style.background.ignoresSafeArea())
        .task { await vm.load() }
        .sheet(isPresented: $vm.showPredictionSheet) {
            F1PredictionSheet(vm: vm, style: style)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: subTab)
    }
}

// MARK: - Sub-Tab-Leiste

struct ZentraleTabBar: View {
    @Binding var selected: ZentraleSubTab
    let style: K2Style

    var body: some View {
        HStack(spacing: 8) {
            ForEach(ZentraleSubTab.allCases, id: \.self) { tab in
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                        selected = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 13, weight: .semibold))
                        Text(tab.rawValue)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(selected == tab ? (style.dark ? Color.black : Color.white) : style.secondaryInk)
                    .background(
                        selected == tab
                            ? style.accent
                            : style.surface,
                        in: RoundedRectangle(cornerRadius: 12)
                    )
                }
                .buttonStyle(KR1PressStyle())
            }
        }
    }
}

// MARK: - Header

struct ZentraleHeader: View {
    let style: K2Style
    let subTab: ZentraleSubTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    private var subtitle: String {
        switch subTab {
        case .f1:    return "Formel 1"
        case .fcn:   return "1. FC Nurnberg"
        case .links: return "Schnellzugriff"
        }
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Meine Zentrale")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(style.ink)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(style.secondaryInk)
                    .animation(.easeInOut(duration: 0.2), value: subTab)
            }
            Spacer()
            ZStack {
                Circle()
                    .fill(Color(red: 0.9, green: 0.1, blue: 0.1).opacity(0.15))
                    .frame(width: 48, height: 48)
                    .scaleEffect(pulse ? 1.25 : 1.0)
                    .opacity(pulse ? 0.0 : 0.6)
                Image(systemName: "bolt.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color(red: 0.9, green: 0.1, blue: 0.1))
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: false)) {
                    pulse = true
                }
            }
        }
    }
}

// MARK: - F1 Panel

struct F1Panel: View {
    @ObservedObject var vm: KZentraleVM
    let style: K2Style
    let reduceMotion: Bool
    @State private var showResults = false
    @State private var showStandings = false
    @State private var flagWave = false

    private let f1Red = Color(red: 0.9, green: 0.1, blue: 0.1)

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack {
                Image(systemName: "flag.checkered.2.crossed")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(f1Red)
                    .rotationEffect(.degrees(flagWave ? 8 : -8))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: flagWave)
                    .onAppear { flagWave = true }
                Text("Formel 1")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(style.ink)
                Spacer()
                if vm.isLoadingF1 {
                    ProgressView().tint(f1Red).scaleEffect(0.8)
                } else {
                    Button {
                        Task { await vm.loadF1() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                            .foregroundStyle(style.secondaryInk)
                    }
                }
            }

            // Naechstes Event aus Kalender
            if let event = vm.nextF1Event {
                F1HeroCard(event: event, style: style, reduceMotion: reduceMotion, vm: vm)
            } else {
                Text("Kein F1-Termin im Kalender\nAbonniere 'einzelne Sessions - Formel 1' in der Kalender-App.")
                    .font(.caption)
                    .foregroundStyle(style.secondaryInk)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
            }

            // Startampel
            StartAmpel(vm: vm, style: style, reduceMotion: reduceMotion)

            // Letztes Rennen (aufklappbar)
            if let race = vm.f1LastRace {
                F1ResultsCard(race: race, style: style, expanded: $showResults)
            } else if !vm.isLoadingF1 {
                Text("Keine Rennergebnisse verfuegbar")
                    .font(.caption)
                    .foregroundStyle(style.secondaryInk)
                    .padding(.vertical, 4)
            }

            // WM-Stand (aufklappbar)
            if !vm.f1Standings.isEmpty {
                F1StandingsCard(standings: vm.f1Standings, style: style, expanded: $showStandings)
            }

            // Vorhersage
            F1PredictionCard(vm: vm, style: style)
        }
        .padding(16)
        .background(style.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(f1Red.opacity(0.18), lineWidth: 1))
    }
}

// MARK: - F1 Hero Card

struct F1HeroCard: View {
    let event: KZentraleEvent
    let style: K2Style
    let reduceMotion: Bool
    @ObservedObject var vm: KZentraleVM
    @State private var glow = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(
                    colors: [Color(red: 0.9, green: 0.1, blue: 0.1).opacity(0.9), Color(red: 0.6, green: 0.0, blue: 0.0)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
            if !reduceMotion {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.white.opacity(glow ? 0.35 : 0.1), lineWidth: 1.5)
                    .scaleEffect(glow ? 1.01 : 1.0)
                    .animation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true), value: glow)
                    .onAppear { glow = true }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(event.type.label, systemImage: event.type.symbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.white.opacity(0.2), in: Capsule())
                    Spacer()
                    if event.isLive {
                        LiveDot()
                    } else {
                        Text(event.countdownText)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                }
                Text(event.title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text(event.subtitle.isEmpty ? formatDate(event.date) : "\(event.subtitle) - \(formatDate(event.date))")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(14)
        }
        .frame(height: 110)
    }

    func formatDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "E dd.MM. HH:mm"
        f.locale = Locale(identifier: "de_DE")
        return f.string(from: date)
    }
}

// MARK: - Startampel

struct StartAmpel: View {
    @ObservedObject var vm: KZentraleVM
    let style: K2Style
    let reduceMotion: Bool

    private let f1Red = Color(red: 0.9, green: 0.1, blue: 0.1)

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { i in
                    Circle()
                        .fill(vm.ampelPhase >= i ? f1Red : Color.gray.opacity(0.25))
                        .frame(width: 26, height: 26)
                        .overlay(
                            Circle().stroke(f1Red.opacity(0.4), lineWidth: 1)
                        )
                        .scaleEffect(vm.ampelPhase == i && !reduceMotion ? 1.2 : 1.0)
                        .animation(reduceMotion ? nil : .spring(response: 0.3), value: vm.ampelPhase)
                        .shadow(color: vm.ampelPhase >= i ? f1Red.opacity(0.6) : .clear, radius: 6)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 12)
            .background(Color.black.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))

            if vm.ampelPhase == 6 {
                Text("GO GO GO!")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(f1Red)
                    .transition(.scale.combined(with: .opacity))
            } else if !vm.ampelActive {
                Button {
                    vm.startAmpel()
                } label: {
                    Text("Startampel starten")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(f1Red)
                }
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.4), value: vm.ampelPhase)
    }
}

// MARK: - F1 Results Card (aufklappbar, Spoiler-sicher)

struct F1ResultsCard: View {
    let race: F1RaceResult
    let style: K2Style
    @Binding var expanded: Bool

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.35)) { expanded.toggle() }
            } label: {
                HStack {
                    Image(systemName: "flag.checkered")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(style.secondaryInk)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Letztes Rennen")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(style.secondaryInk)
                        Text(race.race)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(style.ink)
                    }
                    Spacer()
                    if expanded {
                        Text("Ausblenden")
                            .font(.caption2)
                            .foregroundStyle(style.secondaryInk)
                    } else {
                        Label("Ergebnis anzeigen", systemImage: "eye")
                            .font(.caption2)
                            .foregroundStyle(Color(red: 0.9, green: 0.1, blue: 0.1))
                    }
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(style.secondaryInk)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(style.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(KR1PressStyle())

            if expanded {
                VStack(spacing: 4) {
                    ForEach(race.results.prefix(10)) { r in
                        HStack(spacing: 8) {
                            Text("\(r.position)")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(r.position <= 3 ? Color(red: 0.9, green: 0.7, blue: 0.1) : style.secondaryInk)
                                .frame(width: 20, alignment: .trailing)
                            Text(r.driverName)
                                .font(.system(size: 13, weight: r.position == 1 ? .bold : .regular))
                                .foregroundStyle(style.ink)
                            if r.fastestLap {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.purple)
                            }
                            Spacer()
                            Text(r.time)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(style.secondaryInk)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 3)
                        if r.position < race.results.prefix(10).count {
                            Divider().padding(.horizontal, 12).opacity(0.3)
                        }
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 8)
                .background(style.background.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }
}

// MARK: - F1 Standings Card (aufklappbar)

struct F1StandingsCard: View {
    let standings: [F1DriverStanding]
    let style: K2Style
    @Binding var expanded: Bool

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.35)) { expanded.toggle() }
            } label: {
                HStack {
                    Image(systemName: "trophy")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(red: 0.9, green: 0.7, blue: 0.1))
                    Text("WM-Stand Fahrer")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(style.ink)
                    Spacer()
                    Text(expanded ? "Ausblenden" : "Anzeigen")
                        .font(.caption2)
                        .foregroundStyle(style.secondaryInk)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(style.secondaryInk)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(style.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(KR1PressStyle())

            if expanded {
                VStack(spacing: 4) {
                    ForEach(standings.prefix(10)) { s in
                        HStack(spacing: 8) {
                            Text("\(s.position)")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(s.position <= 3 ? Color(red: 0.9, green: 0.7, blue: 0.1) : style.secondaryInk)
                                .frame(width: 20, alignment: .trailing)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(s.driverName)
                                    .font(.system(size: 13, weight: s.position == 1 ? .bold : .regular))
                                    .foregroundStyle(style.ink)
                                Text(s.team)
                                    .font(.system(size: 10))
                                    .foregroundStyle(style.secondaryInk)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 0) {
                                Text("\(s.points) Pkt")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(style.ink)
                                if s.wins > 0 {
                                    Text("\(s.wins) Siege")
                                        .font(.system(size: 9))
                                        .foregroundStyle(style.secondaryInk)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 3)
                        if s.position < standings.prefix(10).count {
                            Divider().padding(.horizontal, 12).opacity(0.3)
                        }
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 8)
                .background(style.background.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }
}

// MARK: - F1 Prediction Card

struct F1PredictionCard: View {
    @ObservedObject var vm: KZentraleVM
    let style: K2Style

    var body: some View {
        Button {
            vm.showPredictionSheet = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(Color(red: 0.9, green: 0.7, blue: 0.1))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Rennvorhersage")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(style.ink)
                    if vm.predictedWinner.isEmpty {
                        Text("Tippe den Rennsieger")
                            .font(.caption)
                            .foregroundStyle(style.secondaryInk)
                    } else {
                        Text(vm.predictedWinner)
                            .font(.caption)
                            .foregroundStyle(style.secondaryInk)
                    }
                }
                Spacer()
                if vm.predictionStreak > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "flame.fill")
                            .font(.caption)
                            .foregroundStyle(Color(red: 0.9, green: 0.5, blue: 0.1))
                        Text("\(vm.predictionStreak)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(style.ink)
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(style.secondaryInk)
            }
            .padding(12)
            .background(style.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(KR1PressStyle())
    }
}

// MARK: - F1 Prediction Sheet

struct F1PredictionSheet: View {
    @ObservedObject var vm: KZentraleVM
    let style: K2Style
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [String] {
        if query.isEmpty { return vm.f1Drivers }
        return vm.f1Drivers.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextField("Fahrer suchen...", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .padding()
                List(filtered, id: \.self) { driver in
                    Button {
                        vm.savePrediction(driver)
                        dismiss()
                    } label: {
                        HStack {
                            Text(driver)
                                .foregroundStyle(style.ink)
                            Spacer()
                            if driver == vm.predictedWinner {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color(red: 0.9, green: 0.1, blue: 0.1))
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Siegervorhersage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - FCN Panel

struct FCNPanel: View {
    @ObservedObject var vm: KZentraleVM
    let style: K2Style
    let reduceMotion: Bool
    @State private var showResults = false
    @State private var showTable = false
    @State private var ringPulse = false

    private let fcnRed = Color(red: 0.85, green: 0.05, blue: 0.05)
    private let fcnBlack = Color(red: 0.08, green: 0.08, blue: 0.08)

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack {
                ZStack {
                    Circle()
                        .stroke(fcnRed, lineWidth: 2.5)
                        .frame(width: 32, height: 32)
                        .scaleEffect(ringPulse ? 1.15 : 1.0)
                        .opacity(ringPulse ? 0.3 : 0.9)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: ringPulse)
                        .onAppear { ringPulse = true }
                    Text("FCN")
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(fcnRed)
                }
                Text("1. FC Nürnberg")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(style.ink)
                Spacer()
                if let pos = vm.fcnPosition {
                    Text("Platz \(pos)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(fcnRed, in: Capsule())
                }
                if vm.isLoadingFCN {
                    ProgressView().tint(fcnRed).scaleEffect(0.8)
                } else {
                    Button {
                        Task { await vm.loadFCN() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                            .foregroundStyle(style.secondaryInk)
                    }
                }
            }

            // Naechstes oder letztes Spiel Hero
            if let next = vm.nextFCNMatch {
                FCNHeroCard(match: next, isFCNHome: next.homeTeam.contains("Nürnberg"), style: style, reduceMotion: reduceMotion, isUpcoming: true)
            } else if let last = vm.lastFCNMatch {
                FCNHeroCard(match: last, isFCNHome: last.homeTeam.contains("Nürnberg"), style: style, reduceMotion: reduceMotion, isUpcoming: false)
            } else if let event = vm.nextFCNEvent {
                FCNCalEventCard(event: event, style: style, reduceMotion: reduceMotion)
            } else if !vm.isLoadingFCN {
                Text("Kein FCN-Termin im Kalender\nAbonniere '1. FC Nuernberg' in der Kalender-App.")
                    .font(.caption)
                    .foregroundStyle(style.secondaryInk)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
            }

            // Letzte Spiele (aufklappbar, Spoiler-sicher)
            let finishedMatches = vm.fcnMatches.filter { $0.isFinished }
            if !finishedMatches.isEmpty {
                FCNResultsCard(matches: finishedMatches, style: style, expanded: $showResults)
            }

            // Tabelle (aufklappbar)
            if !vm.fcnTable.isEmpty {
                FCNTableCard(table: vm.fcnTable, style: style, expanded: $showTable)
            }

            // Chronik
            FCNChronikCard(style: style)
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [fcnBlack.opacity(0.03), fcnRed.opacity(0.04)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ), in: RoundedRectangle(cornerRadius: 20)
        )
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(fcnRed.opacity(0.2), lineWidth: 1))
    }
}

// MARK: - FCN Hero Card

struct FCNHeroCard: View {
    let match: FCNMatchResult
    let isFCNHome: Bool
    let style: K2Style
    let reduceMotion: Bool
    let isUpcoming: Bool
    @State private var glow = false

    private let fcnRed = Color(red: 0.85, green: 0.05, blue: 0.05)

    var fcnGoals: Int { isFCNHome ? match.homeGoals : match.awayGoals }
    var oppGoals: Int { isFCNHome ? match.awayGoals : match.homeGoals }
    var opponent: String { isFCNHome ? match.awayTeam : match.homeTeam }
    var resultColor: Color {
        guard match.isFinished else { return .gray }
        if fcnGoals > oppGoals { return Color(red: 0.1, green: 0.7, blue: 0.3) }
        if fcnGoals < oppGoals { return fcnRed }
        return Color.orange
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(
                    colors: [Color(red: 0.08, green: 0.08, blue: 0.08), fcnRed.opacity(0.85)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
            if !reduceMotion {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(fcnRed.opacity(glow ? 0.6 : 0.2), lineWidth: 1.5)
                    .animation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true), value: glow)
                    .onAppear { glow = true }
            }
            VStack(spacing: 6) {
                HStack {
                    Text(isFCNHome ? "HEIMSPIEL" : "AUSWARTSSPIEL")
                        .font(.system(size: 10, weight: .black))
                        .foregroundStyle(fcnRed)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(.white.opacity(0.12), in: Capsule())
                    Spacer()
                    if isUpcoming {
                        Text(countdownText(match.date))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                    } else if match.isFinished {
                        Text(resultLabel)
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(resultColor)
                    }
                }
                Spacer()
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("FCN")
                            .font(.system(size: 16, weight: .black))
                            .foregroundStyle(.white)
                        Text("vs \(opponent)")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                    Spacer()
                    if match.isFinished {
                        Text("\(fcnGoals) : \(oppGoals)")
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    } else {
                        Text(formatDate(match.date))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
            }
            .padding(14)
        }
        .frame(height: 100)
    }

    var resultLabel: String {
        if fcnGoals > oppGoals { return "SIEG" }
        if fcnGoals < oppGoals { return "NIEDERLAGE" }
        return "UNENTSCHIEDEN"
    }

    func countdownText(_ date: Date) -> String {
        let s = Int(max(0, date.timeIntervalSinceNow))
        if s < 60 { return "Jetzt!" }
        let m = s / 60
        if m < 60 { return "in \(m) Min." }
        let h = s / 3600
        if h < 24 { return "in \(h) Std." }
        let d = s / 86400
        return "in \(d) Tag\(d == 1 ? "" : "en")"
    }

    func formatDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "E dd.MM. HH:mm"
        f.locale = Locale(identifier: "de_DE")
        return f.string(from: date)
    }
}

// MARK: - FCN Kalender-Event Card (Fallback)

struct FCNCalEventCard: View {
    let event: KZentraleEvent
    let style: K2Style
    let reduceMotion: Bool

    private let fcnRed = Color(red: 0.85, green: 0.05, blue: 0.05)

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "soccerball")
                .font(.system(size: 20))
                .foregroundStyle(fcnRed)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(style.ink)
                    .lineLimit(1)
                Text(event.subtitle)
                    .font(.caption)
                    .foregroundStyle(style.secondaryInk)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(event.countdownText)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(fcnRed)
            }
        }
        .padding(12)
        .background(fcnRed.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - FCN Results Card (aufklappbar, Spoiler-sicher)

struct FCNResultsCard: View {
    let matches: [FCNMatchResult]
    let style: K2Style
    @Binding var expanded: Bool

    private let fcnRed = Color(red: 0.85, green: 0.05, blue: 0.05)

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.35)) { expanded.toggle() }
            } label: {
                HStack {
                    Image(systemName: "soccerball")
                        .font(.system(size: 13))
                        .foregroundStyle(fcnRed)
                    Text("Letzte Spiele")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(style.ink)
                    Spacer()
                    if expanded {
                        Text("Ausblenden")
                            .font(.caption2)
                            .foregroundStyle(style.secondaryInk)
                    } else {
                        Label("Ergebnisse anzeigen", systemImage: "eye")
                            .font(.caption2)
                            .foregroundStyle(fcnRed)
                    }
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(style.secondaryInk)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(style.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(KR1PressStyle())

            if expanded {
                VStack(spacing: 6) {
                    ForEach(matches.prefix(5)) { m in
                        let isFCNHome = m.homeTeam.contains("Nürnberg") || m.homeTeam.contains("FCN")
                        let fcnGoals = isFCNHome ? m.homeGoals : m.awayGoals
                        let oppGoals = isFCNHome ? m.awayGoals : m.homeGoals
                        let opponent = isFCNHome ? m.awayTeam : m.homeTeam
                        let resultColor: Color = fcnGoals > oppGoals ? Color(red: 0.1, green: 0.7, blue: 0.3) : (fcnGoals < oppGoals ? fcnRed : .orange)

                        HStack {
                            Text("S\(m.matchDay)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(style.secondaryInk)
                                .frame(width: 24)
                            Text(isFCNHome ? "H" : "A")
                                .font(.system(size: 10, weight: .black))
                                .foregroundStyle(isFCNHome ? style.secondaryInk : fcnRed)
                                .frame(width: 14)
                            Text(opponent)
                                .font(.system(size: 12))
                                .foregroundStyle(style.ink)
                                .lineLimit(1)
                            Spacer()
                            Text("\(fcnGoals):\(oppGoals)")
                                .font(.system(size: 13, weight: .black, design: .rounded))
                                .foregroundStyle(resultColor)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        if m.id != matches.prefix(5).last?.id {
                            Divider().padding(.horizontal, 12).opacity(0.3)
                        }
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 8)
                .background(style.background.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }
}

// MARK: - FCN Table Card (aufklappbar)

struct FCNTableCard: View {
    let table: [FCNTableEntry]
    let style: K2Style
    @Binding var expanded: Bool

    private let fcnRed = Color(red: 0.85, green: 0.05, blue: 0.05)

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.35)) { expanded.toggle() }
            } label: {
                HStack {
                    Image(systemName: "list.number")
                        .font(.system(size: 13))
                        .foregroundStyle(fcnRed)
                    Text("2. Bundesliga Tabelle")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(style.ink)
                    Spacer()
                    Text(expanded ? "Ausblenden" : "Anzeigen")
                        .font(.caption2)
                        .foregroundStyle(style.secondaryInk)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(style.secondaryInk)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(style.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(KR1PressStyle())

            if expanded {
                VStack(spacing: 0) {
                    // Tabellenkopf
                    HStack {
                        Text("#")
                            .frame(width: 20)
                        Text("Team")
                        Spacer()
                        Text("Sp").frame(width: 22)
                        Text("S").frame(width: 18)
                        Text("U").frame(width: 18)
                        Text("N").frame(width: 18)
                        Text("Pkt").frame(width: 28)
                    }
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(style.secondaryInk)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 4)

                    Divider().padding(.horizontal, 12).opacity(0.4)

                    ForEach(table.prefix(18)) { entry in
                        HStack {
                            Text("\(entry.position)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(tablePositionColor(entry.position))
                                .frame(width: 20)
                            Text(entry.shortName.isEmpty ? String(entry.teamName.prefix(12)) : entry.shortName)
                                .font(.system(size: 12, weight: entry.isFCN ? .black : .regular))
                                .foregroundStyle(entry.isFCN ? fcnRed : style.ink)
                                .lineLimit(1)
                            Spacer()
                            Text("\(entry.played)").font(.system(size: 11)).foregroundStyle(style.secondaryInk).frame(width: 22)
                            Text("\(entry.won)").font(.system(size: 11)).foregroundStyle(Color(red: 0.1, green: 0.7, blue: 0.3)).frame(width: 18)
                            Text("\(entry.draw)").font(.system(size: 11)).foregroundStyle(.orange).frame(width: 18)
                            Text("\(entry.lost)").font(.system(size: 11)).foregroundStyle(fcnRed).frame(width: 18)
                            Text("\(entry.points)")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(entry.isFCN ? fcnRed : style.ink)
                                .frame(width: 28)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(entry.isFCN ? fcnRed.opacity(0.1) : .clear)
                        Divider().padding(.horizontal, 12).opacity(0.2)
                    }
                }
                .padding(.bottom, 6)
                .background(style.background.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    func tablePositionColor(_ pos: Int) -> Color {
        switch pos {
        case 1...2: return Color(red: 0.1, green: 0.7, blue: 0.3)   // Aufstieg
        case 3: return Color(red: 0.1, green: 0.5, blue: 0.9)       // Relegation oben
        case 16: return Color.orange                                   // Relegation unten
        case 17...18: return Color(red: 0.9, green: 0.1, blue: 0.1) // Abstieg
        default: return style.secondaryInk
        }
    }
}

// MARK: - FCN Chronik Card

struct FCNChronikCard: View {
    let style: K2Style
    @State private var expanded = false

    private let fcnRed = Color(red: 0.85, green: 0.05, blue: 0.05)
    private let milestones = [
        ("1900", "Gruendung 1. FC Nuernberg"),
        ("1920", "Erster Deutscher Meister"),
        ("1927", "Meister - Goldenes Jahrzehnt"),
        ("1968", "Letzter Meistertitel bisher"),
        ("2007", "DFB-Pokalsieger"),
        ("heute", "Dein Verein, deine Leidenschaft")
    ]

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.35)) { expanded.toggle() }
            } label: {
                HStack {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 13))
                        .foregroundStyle(fcnRed)
                    Text("FCN-Chronik")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(style.ink)
                    Spacer()
                    Text(expanded ? "Ausblenden" : "Anzeigen")
                        .font(.caption2)
                        .foregroundStyle(style.secondaryInk)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(style.secondaryInk)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(style.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(KR1PressStyle())

            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(milestones, id: \.0) { year, text in
                        HStack(alignment: .top, spacing: 10) {
                            Text(year)
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundStyle(fcnRed)
                                .frame(width: 38, alignment: .leading)
                            Text(text)
                                .font(.system(size: 12))
                                .foregroundStyle(style.ink)
                        }
                    }
                }
                .padding(12)
                .background(style.background.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }
}

// MARK: - Links Panel

struct LinksPanel: View {
    let style: K2Style

    private let links: [(String, String, String, Color)] = [
        ("Spotify", "music.note", "spotify://", Color(red: 0.1, green: 0.7, blue: 0.3)),
        ("WhatsApp", "message.fill", "whatsapp://", Color(red: 0.1, green: 0.75, blue: 0.35)),
        ("YouTube", "play.rectangle.fill", "youtube://", Color(red: 0.9, green: 0.1, blue: 0.1)),
        ("Maps", "map.fill", "maps://", Color(red: 0.0, green: 0.48, blue: 1.0)),
        ("KOMPASS Suche", "magnifyingglass", "kompass://search", .purple),
        ("Mein Jetzt", "house.fill", "kompass://now", .orange)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Schnellzugriff")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(style.ink)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(links, id: \.0) { name, symbol, urlStr, color in
                    LinkTile(name: name, symbol: symbol, urlStr: urlStr, color: color, style: style)
                }
            }
        }
        .padding(16)
        .background(style.surface, in: RoundedRectangle(cornerRadius: 20))
    }
}

struct LinkTile: View {
    let name: String
    let symbol: String
    let urlStr: String
    let color: Color
    let style: K2Style
    @State private var pressed = false

    var body: some View {
        Button {
            if let url = URL(string: urlStr) {
                UIApplication.shared.open(url)
            }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 44, height: 44)
                    .background(color.opacity(0.12), in: Circle())
                Text(name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(style.secondaryInk)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(style.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(KR1PressStyle())
    }
}

// MARK: - Live Dot

struct LiveDot: View {
    @State private var pulsing = false

    var body: some View {
        HStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(Color.red.opacity(0.4))
                    .frame(width: 14, height: 14)
                    .scaleEffect(pulsing ? 1.6 : 1.0)
                    .opacity(pulsing ? 0.0 : 0.6)
                    .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: false), value: pulsing)
                Circle()
                    .fill(Color.red)
                    .frame(width: 8, height: 8)
            }
            .onAppear { pulsing = true }
            Text("LIVE")
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(.red)
        }
    }
}
