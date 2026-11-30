// KZentrale.swift – KOMPASS B214 / 1.9.24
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

struct F1CircuitInfo {
    let circuitId: String  // z.B. "yas_marina", "monaco" – fuer Track-Map
    let name: String
    let locality: String
    let country: String
    let laps: Int
    let length: String   // z.B. "5.303 km"
    let layoutEmoji: String // stellvertretendes Emoji fuer Land-Flagge
}

struct OpenF1LivePosition: Identifiable {
    let id = UUID()
    let driverNumber: Int
    let driverAbbr: String
    let position: Int
    let teamColor: String
    let gap: String
    let tyre: String
}

struct FCNLiveMatch {
    let homeTeam: String
    let awayTeam: String
    let homeGoals: Int
    let awayGoals: Int
    let matchMinute: Int   // 0 wenn noch nicht live
    let isLive: Bool
    let matchDay: Int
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

    // Naechstes Rennen mit Strecken-Infos (Jolpica)
    static func fetchNextRaceInfo() async -> F1CircuitInfo? {
        guard let url = URL(string: "\(base)/current/next.json") else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let mrData = json["MRData"] as? [String: Any],
              let raceTable = mrData["RaceTable"] as? [String: Any],
              let races = raceTable["Races"] as? [[String: Any]],
              let race = races.first else { return nil }
        let circuit = race["Circuit"] as? [String: Any] ?? [:]
        let loc = circuit["Location"] as? [String: Any] ?? [:]
        let name = circuit["circuitName"] as? String ?? "Unbekannte Strecke"
        let locality = loc["locality"] as? String ?? ""
        let country = loc["country"] as? String ?? ""
        let emoji = countryEmoji(country)
        // Runden / Laenge – Jolpica hat keine eigenen Felder dafuer, daher Fallback-Map
        let circuitId = circuit["circuitId"] as? String ?? ""
        let (laps, length) = circuitDetails(circuitId)
        return F1CircuitInfo(circuitId: circuitId, name: name, locality: locality, country: country, laps: laps, length: length, layoutEmoji: emoji)
    }

    private static func countryEmoji(_ country: String) -> String {
        let map: [String: String] = [
            "Australia": "🇦🇺", "Bahrain": "🇧🇭", "Saudi Arabia": "🇸🇦", "Japan": "🇯🇵",
            "China": "🇨🇳", "USA": "🇺🇸", "United States": "🇺🇸", "Italy": "🇮🇹",
            "Monaco": "🇲🇨", "Canada": "🇨🇦", "Spain": "🇪🇸", "Austria": "🇦🇹",
            "UK": "🇬🇧", "United Kingdom": "🇬🇧", "Hungary": "🇭🇺", "Belgium": "🇧🇪",
            "Netherlands": "🇳🇱", "Azerbaijan": "🇦🇿", "Singapore": "🇸🇬", "Mexico": "🇲🇽",
            "Brazil": "🇧🇷", "Las Vegas": "🇺🇸", "Qatar": "🇶🇦", "UAE": "🇦🇪",
            "United Arab Emirates": "🇦🇪"
        ]
        return map[country] ?? "🏎️"
    }

    private static func circuitDetails(_ id: String) -> (Int, String) {
        let details: [String: (Int, String)] = [
            "albert_park": (58, "5.278 km"), "bahrain": (57, "5.412 km"),
            "jeddah": (50, "6.174 km"), "suzuka": (53, "5.807 km"),
            "shanghai": (56, "5.451 km"), "miami": (57, "5.412 km"),
            "imola": (63, "4.909 km"), "monaco": (78, "3.337 km"),
            "catalunya": (66, "4.675 km"), "villeneuve": (70, "4.361 km"),
            "red_bull_ring": (71, "4.318 km"), "silverstone": (52, "5.891 km"),
            "hungaroring": (70, "4.381 km"), "spa": (44, "7.004 km"),
            "zandvoort": (72, "4.259 km"), "monza": (53, "5.793 km"),
            "baku": (51, "6.003 km"), "marina_bay": (61, "4.940 km"),
            "americas": (56, "5.513 km"), "rodriguez": (71, "4.304 km"),
            "interlagos": (71, "4.309 km"), "las_vegas": (50, "6.120 km"),
            "losail": (57, "5.380 km"), "yas_marina": (58, "5.281 km")
        ]
        return details[id] ?? (0, "")
    }
}

// MARK: - OpenF1 Live API

enum OpenF1API {
    static let base = "https://api.openf1.org/v1"

    // Prueft ob gerade eine RACE-Session aktiv ist (nicht Quali/Training)
    // OpenF1 /sessions?session_key=latest gibt session_type zurueck
    static func isRaceSessionLive() async -> Bool {
        guard let url = URL(string: "\(base)/sessions?session_key=latest") else { return false }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return false }
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let session = arr.last else { return false }

        let sessionType = (session["session_type"] as? String ?? "").lowercased()
        // Nur "race" oder "sprint" anzeigen
        guard sessionType == "race" || sessionType == "sprint" else { return false }

        // Session muss in den letzten 4h gestartet sein und noch nicht abgeschlossen
        let isoFmt = ISO8601DateFormatter()
        isoFmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoFmt2 = ISO8601DateFormatter()
        isoFmt2.formatOptions = [.withInternetDateTime]

        let startStr = session["date_start"] as? String ?? ""
        let endStr   = session["date_end"]   as? String ?? ""
        let start = isoFmt.date(from: startStr) ?? isoFmt2.date(from: startStr)
        let end   = isoFmt.date(from: endStr)   ?? isoFmt2.date(from: endStr)

        let now = Date()
        if let s = start, let e = end {
            return now >= s && now <= e.addingTimeInterval(600) // 10min Puffer
        }
        // Kein End-Datum: Session laeuft wenn sie max. 4h zurueck gestartet ist
        if let s = start {
            return now >= s && now.timeIntervalSince(s) < 14400
        }
        return false
    }

    static func fetchLivePositions() async -> [OpenF1LivePosition] {
        // Erst pruefen ob ueberhaupt ein Rennen laeuft
        guard await isRaceSessionLive() else { return [] }

        guard let url = URL(string: "\(base)/position?session_key=latest") else { return [] }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return [] }
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }

        // Neueste Position pro Fahrer
        var latestByDriver: [Int: [String: Any]] = [:]
        for item in arr {
            if let num = item["driver_number"] as? Int {
                latestByDriver[num] = item
            }
        }
        let positions = latestByDriver.values.compactMap { item -> OpenF1LivePosition? in
            guard let num = item["driver_number"] as? Int,
                  let pos = item["position"] as? Int else { return nil }
            let abbr  = item["name_acronym"]  as? String ?? "???"
            let color = item["team_colour"]   as? String ?? "CCCCCC"
            let gap   = item["gap_to_leader"] as? String ?? ""
            let tyre  = item["compound"]      as? String ?? ""
            return OpenF1LivePosition(driverNumber: num, driverAbbr: abbr, position: pos,
                                      teamColor: color, gap: gap, tyre: tyre)
        }.sorted { $0.position < $1.position }

        // Mindestens 10 Fahrer = echtes Rennen, sonst Testsession o.ä.
        return positions.count >= 10 ? positions : []
    }
}

enum OpenLigaAPI {
    static let base = "https://api.openligadb.de"
    // OpenLigaDB-Saison: Fussball-Saison startet im Sommer.
    // 2. Bundesliga 2025/26 → Bezeichnung "2025" bei OpenLigaDB
    // d.h. im Nov 2026 laueft noch Saison "2026" (2026/27), sonst "2025"
    static let season: String = {
        let year = Calendar.current.component(.year, from: Date())
        let month = Calendar.current.component(.month, from: Date())
        // Neue Saison ab August
        return month >= 8 ? "\(year)" : "\(year - 1)"
    }()
    static let league = "bl2" // 2. Bundesliga

    // Alle Fallback-Saisons in Reihenfolge probieren
    // Reihenfolge: aktuelle Saison zuerst, dann Vorjahr, dann Folgejahr
    // Wichtig: OpenLigaDB nennt Saison 2025/26 → "2025"
    // Bei month >= 8 laueft Saison "year", sonst Saison "year-1"
    // Aber auch "year-1" muss immer versucht werden (sicherer Fallback)
    static var seasonCandidates: [String] {
        let y = Int(season) ?? 2025
        return ["\(y)", "\(y-1)", "\(y+1)", "\(y-2)"]
    }

    static func fetchLastMatches(teamId: Int = 55) async -> [FCNMatchResult] {
        for s in seasonCandidates {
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
        for s in seasonCandidates {
            if let result = await fetchTableForSeason(s), !result.isEmpty {
                return result
            }
        }
        return []
    }

    private static func fetchTableForSeason(_ s: String) async -> [FCNTableEntry]? {
        guard let url = URL(string: "\(base)/getbltable/\(league)/\(s)") else { return nil }
        guard let (data, resp) = try? await URLSession.shared.data(from: url) else { return nil }
        // HTTP-Fehler abfangen
        if let http = resp as? HTTPURLResponse, http.statusCode != 200 { return nil }

        // OpenLigaDB liefert manchmal [] fuer unbekannte Saisons statt Fehler
        guard let table = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              table.count >= 10 else { return nil }  // Mindestens 10 Teams = echte Tabelle

        // Int aus JSON: OpenLigaDB nutzt Gross-Schreibung (TeamName, Won, etc.)
        func intVal(_ dict: [String: Any], _ key: String) -> Int {
            // Versuche beide Schreibweisen (Gross + Klein) fuer Robustheit
            for k in [key, key.prefix(1).lowercased() + key.dropFirst()] {
                if let v = dict[String(k)] as? Int { return v }
                if let v = dict[String(k)] as? Double { return Int(v) }
                if let v = dict[String(k)] as? String { return Int(v) ?? 0 }
            }
            return 0
        }
        func strVal(_ dict: [String: Any], _ keys: [String]) -> String {
            for k in keys {
                if let v = dict[k] as? String, !v.isEmpty { return v }
            }
            return ""
        }

        let entries = table.enumerated().compactMap { idx, t -> FCNTableEntry? in
            // OpenLigaDB: "TeamName" und "ShortName" (Gross)
            let name  = strVal(t, ["TeamName", "teamName", "ShortName", "shortName"])
            let short = strVal(t, ["ShortName", "shortName", "TeamName", "teamName"])
            guard !name.isEmpty else { return nil }
            return FCNTableEntry(
                position:     idx + 1,
                teamName:     name,
                shortName:    short,
                played:       intVal(t, "Matches"),
                won:          intVal(t, "Won"),
                draw:         intVal(t, "Draw"),
                lost:         intVal(t, "Lost"),
                goalsFor:     intVal(t, "Goals"),
                goalsAgainst: intVal(t, "OpponentGoals"),
                points:       intVal(t, "Points")
            )
        }
        return entries.count >= 10 ? entries : nil
    }

    // MARK: Live-Spiel
    // OpenLigaDB: aktueller Spieltag → pruefen ob FCN gerade spielt
    static func fetchLiveMatch(teamId: Int = 55) async -> FCNLiveMatch? {
        // Hole aktuellen Spieltag
        guard let url = URL(string: "\(base)/getmatchdata/\(league)") else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        guard let matches = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }

        let now = Date()
        for m in matches {
            let team1 = m["Team1"] as? [String: Any] ?? [:]
            let team2 = m["Team2"] as? [String: Any] ?? [:]
            let t1Id = team1["TeamId"] as? Int ?? 0
            let t2Id = team2["TeamId"] as? Int ?? 0
            guard t1Id == teamId || t2Id == teamId else { continue }

            let isFinished = m["MatchIsFinished"] as? Bool ?? false
            if isFinished { continue }

            let dateStr = m["MatchDateTimeUTC"] as? String ?? ""
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            let kickoff = formatter.date(from: dateStr) ?? Date.distantFuture

            // Spiel laueft wenn Anpfiff max. 2h zurueck
            let timeSinceKickoff = now.timeIntervalSince(kickoff)
            guard timeSinceKickoff >= 0 && timeSinceKickoff < 7200 else { continue }

            let t1Name = team1["TeamName"] as? String ?? ""
            let t2Name = team2["TeamName"] as? String ?? ""
            let matchResults = m["MatchResults"] as? [[String: Any]] ?? []
            // ResultTypeID=1 = Halbzeit, =2 = Endergebnis, keins = live laufend
            let liveResult = matchResults.max(by: { ($0["ResultTypeID"] as? Int ?? 0) < ($1["ResultTypeID"] as? Int ?? 0) })
            let homeGoals = liveResult?["PointsTeam1"] as? Int ?? 0
            let awayGoals = liveResult?["PointsTeam2"] as? Int ?? 0
            let matchMinute = Int(timeSinceKickoff / 60)
            let matchDay = (m["Group"] as? [String: Any])?["GroupOrderID"] as? Int ?? 0

            return FCNLiveMatch(
                homeTeam: t1Name, awayTeam: t2Name,
                homeGoals: homeGoals, awayGoals: awayGoals,
                matchMinute: min(matchMinute, 90),
                isLive: true,
                matchDay: matchDay
            )
        }
        return nil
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
    @Published var f1CircuitInfo: F1CircuitInfo?           // Naechste Strecke
    @Published var f1LivePositions: [OpenF1LivePosition] = [] // Live-Rennpositionen
    @Published var isLoadingLiveF1 = false
    @Published var fcnMatches: [FCNMatchResult] = []
    @Published var fcnTable: [FCNTableEntry] = []
    @Published var fcnLiveMatch: FCNLiveMatch?             // Aktuelles Live-Spiel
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
    private var livePollingTask: Task<Void, Never>?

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
        async let circuit = ErgastAPI.fetchNextRaceInfo()
        f1LastRace = await race
        f1Standings = await standings
        f1Drivers = await drivers
        f1CircuitInfo = await circuit
        isLoadingF1 = false
        // Live-Positionen separat laden (laeuft auch ausserhalb von Rennen, gibt dann nur leere Liste)
        await refreshF1LivePositions()
    }

    func refreshF1LivePositions() async {
        isLoadingLiveF1 = true
        f1LivePositions = await OpenF1API.fetchLivePositions()
        isLoadingLiveF1 = false
    }

    func loadFCN() async {
        isLoadingFCN = true
        async let matches = OpenLigaAPI.fetchLastMatches()
        async let table = OpenLigaAPI.fetchTable()
        async let live = OpenLigaAPI.fetchLiveMatch()
        fcnMatches = await matches
        fcnTable = await table
        fcnLiveMatch = await live
        isLoadingFCN = false
    }

    func refreshFCNLive() async {
        fcnLiveMatch = await OpenLigaAPI.fetchLiveMatch()
    }

    // Live-Polling starten (alle 30s)
    func startLivePolling() {
        livePollingTask?.cancel()
        livePollingTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                if Task.isCancelled { break }
                await refreshFCNLive()
                await refreshF1LivePositions()
            }
        }
    }

    func stopLivePolling() {
        livePollingTask?.cancel()
        livePollingTask = nil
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

    var nextF1Event: KZentraleEvent? { calendarEvents.first(where: { $0.type != .fcnHome && $0.type != .fcnAway && $0.type != .fcnNeutral && ($0.isUpcoming || $0.isLive) }) }
    // Nur zukuenftige oder gerade laufende FCN-Events (nicht laengst vorbei)
    var nextFCNEvent: KZentraleEvent? { calendarEvents.first(where: { ($0.type == .fcnHome || $0.type == .fcnAway || $0.type == .fcnNeutral) && ($0.isUpcoming || $0.isLive) }) }
    var fcnPosition: Int? { fcnTable.first(where: { $0.isFCN })?.position }
    var nextFCNMatch: FCNMatchResult? { fcnMatches.first(where: { !$0.isFinished }) }
    var lastFCNMatch: FCNMatchResult? { fcnMatches.first(where: { $0.isFinished }) }
}

// MARK: - Main Screen

enum ZentraleSubTab: String, CaseIterable {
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
                    Group {
                        switch subTab {
                        case .f1:
                            F1Panel(vm: vm, style: style, reduceMotion: reduceMotion)
                        case .fcn:
                            FCNPanel(vm: vm, style: style, reduceMotion: reduceMotion)
                        case .links:
                            LinksPanel(style: style)
                        }
                    }
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal:   .move(edge: .leading).combined(with: .opacity)
                        )
                    )
                    .id(subTab)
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
        .animation(.spring(response: 0.35, dampingFraction: 0.78), value: subTab)
    }
}

// MARK: - Sub-Tab-Leiste

struct ZentraleTabBar: View {
    @Binding var selected: ZentraleSubTab
    let style: K2Style
    @Namespace private var tabNS

    private func tabColor(_ tab: ZentraleSubTab) -> Color {
        switch tab {
        case .f1:    return Color(red: 0.9, green: 0.1, blue: 0.1)
        case .fcn:   return Color(red: 0.85, green: 0.05, blue: 0.05)
        case .links: return style.accent
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(ZentraleSubTab.allCases, id: \.self) { tab in
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.68)) {
                        selected = tab
                    }
                } label: {
                    ZStack {
                        if selected == tab {
                            RoundedRectangle(cornerRadius: 13)
                                .fill(
                                    LinearGradient(
                                        colors: [tabColor(tab), tabColor(tab).opacity(0.75)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing
                                    )
                                )
                                .matchedGeometryEffect(id: "TAB_BG", in: tabNS)
                                .shadow(color: tabColor(tab).opacity(0.45), radius: 8, y: 3)
                        } else {
                            RoundedRectangle(cornerRadius: 13)
                                .fill(style.surface)
                        }
                        HStack(spacing: 5) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 13, weight: .bold))
                            Text(tab.rawValue)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(selected == tab ? .white : style.secondaryInk)
                        .scaleEffect(selected == tab ? 1.04 : 1.0)
                    }
                    .frame(height: 40)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(KR1PressStyle())
            }
        }
        .padding(4)
        .background(style.surface.opacity(0.5), in: RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).stroke(style.border.opacity(0.3), lineWidth: 0.5))
    }
}

// MARK: - Header

struct ZentraleHeader: View {
    let style: K2Style
    let subTab: ZentraleSubTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    @State private var shimmer = false

    private var subtitle: String {
        switch subTab {
        case .f1:    return "Formel 1 · Saison 2025"
        case .fcn:   return "1. FC Nürnberg · 2. Bundesliga"
        case .links: return "Schnellzugriff"
        }
    }

    private var accentColor: Color {
        switch subTab {
        case .f1:    return Color(red: 0.9, green: 0.1, blue: 0.1)
        case .fcn:   return Color(red: 0.85, green: 0.05, blue: 0.05)
        case .links: return style.accent
        }
    }

    private var headerIcon: String {
        switch subTab {
        case .f1:    return "flag.checkered.2.crossed"
        case .fcn:   return "soccerball.inverse"
        case .links: return "bolt.fill"
        }
    }

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Meine Zentrale")
                    .font(.system(size: 27, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [style.ink, style.ink.opacity(0.85)],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                HStack(spacing: 5) {
                    Circle()
                        .fill(accentColor)
                        .frame(width: 6, height: 6)
                        .scaleEffect(pulse ? 1.5 : 1.0)
                        .opacity(pulse ? 0.4 : 1.0)
                    Text(subtitle)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(accentColor.opacity(0.9))
                }
                .animation(.easeInOut(duration: 0.25), value: subTab)
            }
            Spacer()
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.15))
                    .frame(width: 50, height: 50)
                    .scaleEffect(pulse ? 1.35 : 1.0)
                    .opacity(pulse ? 0.0 : 0.7)
                Circle()
                    .fill(accentColor.opacity(0.08))
                    .frame(width: 50, height: 50)
                Image(systemName: headerIcon)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(accentColor)
                    .scaleEffect(pulse ? 0.95 : 1.0)
            }
            .animation(.easeInOut(duration: 0.3), value: subTab)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: false)) {
                    pulse = true
                }
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: accentColor)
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

            // Naechstes Rennen – Streckeninfo + optionale Live-Dots
            if let circuit = vm.f1CircuitInfo {
                F1CircuitCard(
                    circuit: circuit,
                    style: style,
                    reduceMotion: reduceMotion,
                    livePositions: vm.f1LivePositions
                )
            }

            // Live-Rennpositionen Tabelle (nur wenn Daten vorhanden)
            if !vm.f1LivePositions.isEmpty {
                F1LivePositionsCard(positions: vm.f1LivePositions, style: style, isLoading: vm.isLoadingLiveF1) {
                    Task { await vm.refreshF1LivePositions() }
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
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 22)
                    .fill(style.surface)
                // Racing-Streifen oben links
                VStack(spacing: 3) {
                    Rectangle().fill(f1Red.opacity(0.55)).frame(height: 3)
                    Rectangle().fill(.clear).frame(height: 2)
                    Rectangle().fill(f1Red.opacity(0.22)).frame(height: 1.5)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipShape(RoundedRectangle(cornerRadius: 22))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(
                    LinearGradient(colors: [f1Red.opacity(0.4), f1Red.opacity(0.1)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }
}

// MARK: - F1 Circuit Card

struct F1CircuitCard: View {
    let circuit: F1CircuitInfo
    let style: K2Style
    let reduceMotion: Bool
    var livePositions: [OpenF1LivePosition] = []
    @State private var appear = false

    private let f1Red = Color(red: 0.9, green: 0.1, blue: 0.1)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Titel-Zeile
            HStack(spacing: 8) {
                Text(circuit.layoutEmoji)
                    .font(.system(size: 22))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Nächstes Rennen")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(f1Red.opacity(0.8))
                        .textCase(.uppercase)
                    Text(circuit.name)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(circuit.locality)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                    Text(circuit.country)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

            // Strecken-Stats
            if circuit.laps > 0 || !circuit.length.isEmpty {
                HStack(spacing: 0) {
                    if circuit.laps > 0 {
                        CircuitStat(icon: "repeat.circle.fill", value: "\(circuit.laps)", label: "Runden", color: f1Red)
                        Divider().frame(height: 32).overlay(.white.opacity(0.15))
                    }
                    if !circuit.length.isEmpty {
                        CircuitStat(icon: "ruler.fill", value: circuit.length, label: "Länge", color: f1Red)
                        if circuit.laps > 0 {
                            // Gesamtdistanz
                            Divider().frame(height: 32).overlay(.white.opacity(0.15))
                            let distanceKm = (Double(circuit.length.replacingOccurrences(of: " km", with: "").replacingOccurrences(of: ",", with: ".")) ?? 0) * Double(circuit.laps)
                            CircuitStat(icon: "arrow.triangle.2.circlepath", value: String(format: "%.1f km", distanceKm), label: "Gesamtdistanz", color: .orange)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
            }

            // Strecken-Layout mit Fahrer-Dots (live) oder nur Kontur
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: livePositions.isEmpty ? "map.fill" : "dot.radiowaves.left.and.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(livePositions.isEmpty ? .white.opacity(0.4) : f1Red)
                    Text(livePositions.isEmpty ? "Streckenkontur" : "Live-Positionen auf der Strecke")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(livePositions.isEmpty ? .white.opacity(0.4) : f1Red)
                        .textCase(.uppercase)
                    if !livePositions.isEmpty {
                        Circle()
                            .fill(f1Red)
                            .frame(width: 5, height: 5)
                            .modifier(PulsingDot())
                    }
                }

                F1TrackMapView(
                    circuitId: circuit.circuitId,
                    livePositions: livePositions
                )
            }
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [Color(red: 0.18, green: 0.03, blue: 0.03), Color(red: 0.12, green: 0.01, blue: 0.01)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(LinearGradient(colors: [f1Red.opacity(0.6), f1Red.opacity(0.1)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        )
        .scaleEffect(appear ? 1.0 : 0.95)
        .opacity(appear ? 1.0 : 0.0)
        .onAppear {
            guard !reduceMotion else { appear = true; return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7).delay(0.05)) { appear = true }
        }
    }
}

private struct CircuitStat: View {
    let icon: String
    let value: String
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundStyle(.white)
            Text(label)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
                .textCase(.uppercase)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

// MARK: - Pulsing Dot Modifier (wiederverwendbar)

struct PulsingDot: ViewModifier {
    @State private var pulsing = false
    func body(content: Content) -> some View {
        content
            .scaleEffect(pulsing ? 1.6 : 1.0)
            .opacity(pulsing ? 0.0 : 1.0)
            .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: false), value: pulsing)
            .onAppear { pulsing = true }
    }
}

// MARK: - F1 Track Map

struct F1TrackMapView: View {
    let circuitId: String          // z.B. "yas_marina", "monaco"
    let livePositions: [OpenF1LivePosition]  // Dots drauf zeichnen (leer = nur Strecke)
    let f1Red = Color(red: 0.9, green: 0.1, blue: 0.1)

    // Normalisierte Streckenpunkte (0…1) – an echten Track-Layouts orientiert
    // Koordinaten manuell aus offiziellen Streckenbildern abgeleitet
    private static let trackPaths: [String: [CGPoint]] = [

        // Abu Dhabi – Yas Marina: charakteristische Doppelschikane + Hotelsektion
        "yas_marina": [
            CGPoint(x:0.52,y:0.08), CGPoint(x:0.72,y:0.06), CGPoint(x:0.88,y:0.10),
            CGPoint(x:0.93,y:0.22), CGPoint(x:0.90,y:0.36), CGPoint(x:0.78,y:0.40),
            CGPoint(x:0.72,y:0.48), CGPoint(x:0.80,y:0.56), CGPoint(x:0.82,y:0.68),
            CGPoint(x:0.72,y:0.78), CGPoint(x:0.58,y:0.88), CGPoint(x:0.42,y:0.90),
            CGPoint(x:0.26,y:0.84), CGPoint(x:0.14,y:0.72), CGPoint(x:0.10,y:0.58),
            CGPoint(x:0.14,y:0.44), CGPoint(x:0.26,y:0.36), CGPoint(x:0.22,y:0.24),
            CGPoint(x:0.32,y:0.14)
        ],

        // Monaco – enges Stadtkurs: Casino, Tunnel, Rascasse
        "monaco": [
            CGPoint(x:0.44,y:0.06), CGPoint(x:0.72,y:0.04), CGPoint(x:0.88,y:0.14),
            CGPoint(x:0.92,y:0.26), CGPoint(x:0.84,y:0.34), CGPoint(x:0.70,y:0.38),
            CGPoint(x:0.62,y:0.46), CGPoint(x:0.70,y:0.56), CGPoint(x:0.74,y:0.68),
            CGPoint(x:0.64,y:0.80), CGPoint(x:0.48,y:0.88), CGPoint(x:0.32,y:0.86),
            CGPoint(x:0.18,y:0.74), CGPoint(x:0.08,y:0.60), CGPoint(x:0.10,y:0.44),
            CGPoint(x:0.20,y:0.32), CGPoint(x:0.16,y:0.18)
        ],

        // Silverstone – Highspeed-Layout: Maggotts/Becketts, Club-Kurve
        "silverstone": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.70,y:0.04), CGPoint(x:0.84,y:0.12),
            CGPoint(x:0.90,y:0.26), CGPoint(x:0.84,y:0.40), CGPoint(x:0.72,y:0.46),
            CGPoint(x:0.78,y:0.54), CGPoint(x:0.84,y:0.64), CGPoint(x:0.76,y:0.76),
            CGPoint(x:0.60,y:0.88), CGPoint(x:0.42,y:0.90), CGPoint(x:0.26,y:0.82),
            CGPoint(x:0.14,y:0.68), CGPoint(x:0.10,y:0.52), CGPoint(x:0.18,y:0.38),
            CGPoint(x:0.30,y:0.28), CGPoint(x:0.26,y:0.16)
        ],

        // Monza – Oval mit Schikanen: lange Geraden, Lesmo
        "monza": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.74,y:0.06), CGPoint(x:0.90,y:0.16),
            CGPoint(x:0.92,y:0.32), CGPoint(x:0.80,y:0.42), CGPoint(x:0.68,y:0.46),
            CGPoint(x:0.76,y:0.54), CGPoint(x:0.84,y:0.64), CGPoint(x:0.80,y:0.78),
            CGPoint(x:0.64,y:0.90), CGPoint(x:0.44,y:0.92), CGPoint(x:0.26,y:0.84),
            CGPoint(x:0.16,y:0.72), CGPoint(x:0.14,y:0.56), CGPoint(x:0.22,y:0.44),
            CGPoint(x:0.14,y:0.34), CGPoint(x:0.14,y:0.18), CGPoint(x:0.28,y:0.08)
        ],

        // Spa-Francorchamps: Eau Rouge/Raidillon, Pouhon, Bus Stop
        "spa": [
            CGPoint(x:0.44,y:0.08), CGPoint(x:0.70,y:0.06), CGPoint(x:0.88,y:0.14),
            CGPoint(x:0.94,y:0.28), CGPoint(x:0.88,y:0.42), CGPoint(x:0.72,y:0.46),
            CGPoint(x:0.60,y:0.38), CGPoint(x:0.48,y:0.44), CGPoint(x:0.36,y:0.56),
            CGPoint(x:0.26,y:0.68), CGPoint(x:0.14,y:0.76), CGPoint(x:0.10,y:0.62),
            CGPoint(x:0.14,y:0.46), CGPoint(x:0.24,y:0.32), CGPoint(x:0.28,y:0.18)
        ],

        // Suzuka – 8er-Strecke: Esses, Spoon, 130R
        "suzuka": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.72,y:0.08), CGPoint(x:0.86,y:0.18),
            CGPoint(x:0.90,y:0.34), CGPoint(x:0.80,y:0.46), CGPoint(x:0.64,y:0.44),
            CGPoint(x:0.56,y:0.52),
            // 8er-Kreuzung – innere Schleife
            CGPoint(x:0.64,y:0.58), CGPoint(x:0.74,y:0.68), CGPoint(x:0.78,y:0.80),
            CGPoint(x:0.68,y:0.90), CGPoint(x:0.52,y:0.94), CGPoint(x:0.36,y:0.90),
            CGPoint(x:0.26,y:0.78), CGPoint(x:0.28,y:0.64),
            // Zurueck durch Kreuzung
            CGPoint(x:0.44,y:0.56), CGPoint(x:0.36,y:0.44), CGPoint(x:0.24,y:0.36),
            CGPoint(x:0.16,y:0.24), CGPoint(x:0.26,y:0.12)
        ],

        // Baku – Langer Kurs: Altstadt-Sektion, Hafengerade
        "baku": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.80,y:0.06), CGPoint(x:0.92,y:0.16),
            CGPoint(x:0.92,y:0.30), CGPoint(x:0.80,y:0.38), CGPoint(x:0.64,y:0.36),
            CGPoint(x:0.52,y:0.42), CGPoint(x:0.44,y:0.52), CGPoint(x:0.36,y:0.60),
            CGPoint(x:0.28,y:0.68), CGPoint(x:0.18,y:0.76), CGPoint(x:0.10,y:0.84),
            CGPoint(x:0.08,y:0.70), CGPoint(x:0.10,y:0.56), CGPoint(x:0.18,y:0.42),
            CGPoint(x:0.28,y:0.28), CGPoint(x:0.30,y:0.14)
        ],

        // Singapur – Marina Bay: langer Stadtkurs, 23 Kurven
        "marina_bay": [
            CGPoint(x:0.52,y:0.08), CGPoint(x:0.78,y:0.06), CGPoint(x:0.92,y:0.18),
            CGPoint(x:0.90,y:0.32), CGPoint(x:0.76,y:0.38), CGPoint(x:0.84,y:0.50),
            CGPoint(x:0.84,y:0.64), CGPoint(x:0.72,y:0.74), CGPoint(x:0.56,y:0.80),
            CGPoint(x:0.44,y:0.88), CGPoint(x:0.28,y:0.86), CGPoint(x:0.14,y:0.76),
            CGPoint(x:0.08,y:0.62), CGPoint(x:0.14,y:0.48), CGPoint(x:0.26,y:0.40),
            CGPoint(x:0.20,y:0.28), CGPoint(x:0.32,y:0.16)
        ],

        // Bahrain – Sakhir: klassischer Mix aus Highspeed + Schikanen
        "bahrain": [
            CGPoint(x:0.50,y:0.08), CGPoint(x:0.74,y:0.06), CGPoint(x:0.90,y:0.18),
            CGPoint(x:0.92,y:0.34), CGPoint(x:0.80,y:0.46), CGPoint(x:0.64,y:0.50),
            CGPoint(x:0.56,y:0.60), CGPoint(x:0.64,y:0.72), CGPoint(x:0.72,y:0.84),
            CGPoint(x:0.56,y:0.92), CGPoint(x:0.38,y:0.90), CGPoint(x:0.24,y:0.80),
            CGPoint(x:0.14,y:0.66), CGPoint(x:0.14,y:0.50), CGPoint(x:0.24,y:0.38),
            CGPoint(x:0.18,y:0.26), CGPoint(x:0.30,y:0.14)
        ],

        // Saudi-Arabien – Jeddah: Highspeed-Stadtkurs, kaum Auslaufzonen
        "jeddah": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.78,y:0.04), CGPoint(x:0.92,y:0.14),
            CGPoint(x:0.94,y:0.28), CGPoint(x:0.86,y:0.40), CGPoint(x:0.74,y:0.44),
            CGPoint(x:0.80,y:0.54), CGPoint(x:0.88,y:0.64), CGPoint(x:0.80,y:0.76),
            CGPoint(x:0.64,y:0.84), CGPoint(x:0.48,y:0.90), CGPoint(x:0.30,y:0.86),
            CGPoint(x:0.16,y:0.74), CGPoint(x:0.10,y:0.58), CGPoint(x:0.14,y:0.42),
            CGPoint(x:0.22,y:0.28), CGPoint(x:0.26,y:0.14)
        ],

        // Australien – Albert Park: Parkstrecke Melbourne
        "albert_park": [
            CGPoint(x:0.52,y:0.08), CGPoint(x:0.74,y:0.06), CGPoint(x:0.88,y:0.16),
            CGPoint(x:0.90,y:0.30), CGPoint(x:0.80,y:0.42), CGPoint(x:0.84,y:0.56),
            CGPoint(x:0.78,y:0.70), CGPoint(x:0.62,y:0.86), CGPoint(x:0.44,y:0.90),
            CGPoint(x:0.26,y:0.82), CGPoint(x:0.12,y:0.68), CGPoint(x:0.10,y:0.52),
            CGPoint(x:0.18,y:0.38), CGPoint(x:0.14,y:0.24), CGPoint(x:0.30,y:0.12)
        ],

        // Japan – Suzuka (s.o. identisch, anderer Key fuer Fallback)
        "suzuka_circuit": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.72,y:0.08), CGPoint(x:0.86,y:0.18)
        ],

        // China – Shanghai: lange Zielgerade, Haarnadelkurve
        "shanghai": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.72,y:0.04), CGPoint(x:0.88,y:0.14),
            CGPoint(x:0.92,y:0.28), CGPoint(x:0.86,y:0.42), CGPoint(x:0.70,y:0.46),
            CGPoint(x:0.56,y:0.42), CGPoint(x:0.44,y:0.50), CGPoint(x:0.52,y:0.62),
            CGPoint(x:0.64,y:0.74), CGPoint(x:0.70,y:0.86), CGPoint(x:0.54,y:0.92),
            CGPoint(x:0.36,y:0.90), CGPoint(x:0.20,y:0.80), CGPoint(x:0.12,y:0.64),
            CGPoint(x:0.14,y:0.48), CGPoint(x:0.24,y:0.34), CGPoint(x:0.26,y:0.18)
        ],

        // Miami – Hard Rock Stadium
        "miami": [
            CGPoint(x:0.52,y:0.08), CGPoint(x:0.80,y:0.06), CGPoint(x:0.92,y:0.18),
            CGPoint(x:0.90,y:0.32), CGPoint(x:0.76,y:0.40), CGPoint(x:0.80,y:0.52),
            CGPoint(x:0.86,y:0.64), CGPoint(x:0.74,y:0.78), CGPoint(x:0.56,y:0.86),
            CGPoint(x:0.36,y:0.88), CGPoint(x:0.18,y:0.78), CGPoint(x:0.10,y:0.62),
            CGPoint(x:0.14,y:0.46), CGPoint(x:0.26,y:0.36), CGPoint(x:0.22,y:0.22)
        ],

        // Imola – Autodromo Enzo e Dino Ferrari
        "imola": [
            CGPoint(x:0.52,y:0.08), CGPoint(x:0.76,y:0.06), CGPoint(x:0.90,y:0.18),
            CGPoint(x:0.88,y:0.34), CGPoint(x:0.72,y:0.44), CGPoint(x:0.60,y:0.52),
            CGPoint(x:0.52,y:0.64), CGPoint(x:0.42,y:0.76), CGPoint(x:0.30,y:0.86),
            CGPoint(x:0.16,y:0.80), CGPoint(x:0.10,y:0.64), CGPoint(x:0.14,y:0.48),
            CGPoint(x:0.26,y:0.36), CGPoint(x:0.28,y:0.22)
        ],

        // Spanien – Catalunya: Variante Lunga + Schikane
        "catalunya": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.74,y:0.04), CGPoint(x:0.90,y:0.14),
            CGPoint(x:0.92,y:0.28), CGPoint(x:0.80,y:0.40), CGPoint(x:0.70,y:0.48),
            CGPoint(x:0.78,y:0.60), CGPoint(x:0.80,y:0.74), CGPoint(x:0.64,y:0.86),
            CGPoint(x:0.44,y:0.90), CGPoint(x:0.24,y:0.82), CGPoint(x:0.12,y:0.66),
            CGPoint(x:0.10,y:0.50), CGPoint(x:0.18,y:0.36), CGPoint(x:0.26,y:0.22)
        ],

        // Österreich – Red Bull Ring: kurz, bergig, 3 DRS-Zonen
        "red_bull_ring": [
            CGPoint(x:0.50,y:0.08), CGPoint(x:0.72,y:0.06), CGPoint(x:0.86,y:0.18),
            CGPoint(x:0.88,y:0.34), CGPoint(x:0.74,y:0.44), CGPoint(x:0.60,y:0.52),
            CGPoint(x:0.52,y:0.64), CGPoint(x:0.44,y:0.76), CGPoint(x:0.32,y:0.86),
            CGPoint(x:0.18,y:0.80), CGPoint(x:0.12,y:0.62), CGPoint(x:0.18,y:0.44),
            CGPoint(x:0.30,y:0.30), CGPoint(x:0.28,y:0.16)
        ],

        // Ungarn – Hungaroring: kurvenreicher "Monaco ohne Mauern"
        "hungaroring": [
            CGPoint(x:0.52,y:0.08), CGPoint(x:0.72,y:0.06), CGPoint(x:0.88,y:0.16),
            CGPoint(x:0.92,y:0.32), CGPoint(x:0.80,y:0.46), CGPoint(x:0.62,y:0.52),
            CGPoint(x:0.56,y:0.64), CGPoint(x:0.64,y:0.76), CGPoint(x:0.56,y:0.88),
            CGPoint(x:0.38,y:0.90), CGPoint(x:0.22,y:0.80), CGPoint(x:0.14,y:0.64),
            CGPoint(x:0.14,y:0.48), CGPoint(x:0.24,y:0.34), CGPoint(x:0.28,y:0.20)
        ],

        // Niederlande – Zandvoort: Bankingkurven, eng
        "zandvoort": [
            CGPoint(x:0.50,y:0.08), CGPoint(x:0.70,y:0.06), CGPoint(x:0.84,y:0.16),
            CGPoint(x:0.88,y:0.30), CGPoint(x:0.80,y:0.44), CGPoint(x:0.70,y:0.56),
            CGPoint(x:0.74,y:0.68), CGPoint(x:0.64,y:0.82), CGPoint(x:0.48,y:0.90),
            CGPoint(x:0.30,y:0.86), CGPoint(x:0.16,y:0.72), CGPoint(x:0.12,y:0.56),
            CGPoint(x:0.18,y:0.40), CGPoint(x:0.28,y:0.26)
        ],

        // Belgien – Spa (Alias)
        "spa_francorchamps": [
            CGPoint(x:0.44,y:0.08), CGPoint(x:0.70,y:0.06), CGPoint(x:0.88,y:0.14),
            CGPoint(x:0.94,y:0.28), CGPoint(x:0.88,y:0.42), CGPoint(x:0.72,y:0.46),
            CGPoint(x:0.60,y:0.38), CGPoint(x:0.48,y:0.44), CGPoint(x:0.36,y:0.56),
            CGPoint(x:0.26,y:0.68), CGPoint(x:0.14,y:0.76), CGPoint(x:0.10,y:0.62),
            CGPoint(x:0.14,y:0.46), CGPoint(x:0.24,y:0.32), CGPoint(x:0.28,y:0.18)
        ],

        // Mexiko – Autodromo Hermanos Rodriguez
        "rodriguez": [
            CGPoint(x:0.52,y:0.08), CGPoint(x:0.76,y:0.06), CGPoint(x:0.90,y:0.18),
            CGPoint(x:0.90,y:0.34), CGPoint(x:0.74,y:0.42), CGPoint(x:0.60,y:0.50),
            CGPoint(x:0.52,y:0.62), CGPoint(x:0.44,y:0.74), CGPoint(x:0.56,y:0.84),
            CGPoint(x:0.72,y:0.90), CGPoint(x:0.58,y:0.94), CGPoint(x:0.38,y:0.88),
            CGPoint(x:0.22,y:0.76), CGPoint(x:0.12,y:0.60), CGPoint(x:0.14,y:0.42),
            CGPoint(x:0.26,y:0.28), CGPoint(x:0.26,y:0.14)
        ],

        // Brasilien – Interlagos
        "interlagos": [
            CGPoint(x:0.50,y:0.08), CGPoint(x:0.72,y:0.06), CGPoint(x:0.86,y:0.18),
            CGPoint(x:0.84,y:0.32), CGPoint(x:0.70,y:0.42), CGPoint(x:0.58,y:0.50),
            CGPoint(x:0.50,y:0.62), CGPoint(x:0.42,y:0.74), CGPoint(x:0.52,y:0.86),
            CGPoint(x:0.68,y:0.92), CGPoint(x:0.52,y:0.96), CGPoint(x:0.34,y:0.88),
            CGPoint(x:0.18,y:0.76), CGPoint(x:0.10,y:0.58), CGPoint(x:0.14,y:0.40),
            CGPoint(x:0.26,y:0.28), CGPoint(x:0.26,y:0.16)
        ],

        // Las Vegas – Strip Circuit
        "las_vegas": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.80,y:0.06), CGPoint(x:0.90,y:0.18),
            CGPoint(x:0.88,y:0.36), CGPoint(x:0.74,y:0.44), CGPoint(x:0.78,y:0.56),
            CGPoint(x:0.84,y:0.68), CGPoint(x:0.72,y:0.80), CGPoint(x:0.52,y:0.86),
            CGPoint(x:0.30,y:0.82), CGPoint(x:0.14,y:0.70), CGPoint(x:0.10,y:0.52),
            CGPoint(x:0.14,y:0.36), CGPoint(x:0.26,y:0.24), CGPoint(x:0.22,y:0.12)
        ],

        // Qatar – Losail
        "losail": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.74,y:0.04), CGPoint(x:0.90,y:0.14),
            CGPoint(x:0.92,y:0.30), CGPoint(x:0.78,y:0.42), CGPoint(x:0.62,y:0.46),
            CGPoint(x:0.72,y:0.58), CGPoint(x:0.80,y:0.70), CGPoint(x:0.70,y:0.84),
            CGPoint(x:0.52,y:0.92), CGPoint(x:0.32,y:0.88), CGPoint(x:0.16,y:0.76),
            CGPoint(x:0.10,y:0.58), CGPoint(x:0.16,y:0.40), CGPoint(x:0.26,y:0.26)
        ],

        // USA – COTA Austin
        "americas": [
            CGPoint(x:0.50,y:0.06), CGPoint(x:0.78,y:0.04), CGPoint(x:0.92,y:0.16),
            CGPoint(x:0.90,y:0.30), CGPoint(x:0.74,y:0.38), CGPoint(x:0.56,y:0.36),
            CGPoint(x:0.44,y:0.46), CGPoint(x:0.36,y:0.58), CGPoint(x:0.44,y:0.70),
            CGPoint(x:0.56,y:0.78), CGPoint(x:0.66,y:0.88), CGPoint(x:0.52,y:0.94),
            CGPoint(x:0.34,y:0.90), CGPoint(x:0.18,y:0.78), CGPoint(x:0.10,y:0.62),
            CGPoint(x:0.14,y:0.44), CGPoint(x:0.26,y:0.28), CGPoint(x:0.26,y:0.14)
        ],

        // Kanada – Circuit Gilles Villeneuve
        "villeneuve": [
            CGPoint(x:0.52,y:0.08), CGPoint(x:0.78,y:0.06), CGPoint(x:0.90,y:0.18),
            CGPoint(x:0.86,y:0.32), CGPoint(x:0.70,y:0.40), CGPoint(x:0.78,y:0.52),
            CGPoint(x:0.84,y:0.64), CGPoint(x:0.74,y:0.78), CGPoint(x:0.56,y:0.88),
            CGPoint(x:0.36,y:0.90), CGPoint(x:0.18,y:0.80), CGPoint(x:0.10,y:0.64),
            CGPoint(x:0.12,y:0.46), CGPoint(x:0.24,y:0.32), CGPoint(x:0.26,y:0.18)
        ]
    ]

    // Fallback: D-Form (kein runder Oval, eher wie ein typischer Kurs)
    private static let fallbackPath: [CGPoint] = {
        // Gestreckte Tropfenform
        let pts: [(Double,Double)] = [
            (0.50,0.06),(0.72,0.08),(0.86,0.16),(0.90,0.30),(0.86,0.46),
            (0.74,0.56),(0.80,0.68),(0.78,0.82),(0.60,0.92),(0.40,0.92),
            (0.22,0.82),(0.14,0.68),(0.10,0.52),(0.14,0.36),(0.24,0.22),(0.30,0.10)
        ]
        return pts.map { CGPoint(x: $0.0, y: $0.1) }
    }()

    private var points: [CGPoint] {
        Self.trackPaths[circuitId] ?? Self.fallbackPath
    }

    // Position eines Fahrers (0…1) auf dem Pfad interpoliert
    private func positionOnTrack(_ progress: Double) -> CGPoint {
        guard points.count >= 2 else { return CGPoint(x: 0.5, y: 0.5) }
        let total = Double(points.count)
        let raw = progress * total
        let idx = Int(raw) % points.count
        let next = (idx + 1) % points.count
        let t = raw - Double(Int(raw))
        let p0 = points[idx], p1 = points[next]
        return CGPoint(x: p0.x + (p1.x - p0.x) * t, y: p0.y + (p1.y - p0.y) * t)
    }

    private func teamColor(_ hex: String) -> Color {
        let h = hex.trimmingCharacters(in: .alphanumerics.inverted)
        guard h.count == 6,
              let r = UInt64(h.prefix(2), radix: 16),
              let g = UInt64(h.dropFirst(2).prefix(2), radix: 16),
              let b = UInt64(h.dropFirst(4), radix: 16) else { return .gray }
        return Color(red: Double(r)/255, green: Double(g)/255, blue: Double(b)/255)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Strecken-Pfad (Hintergrund dunkel)
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: CGPoint(x: first.x * w, y: first.y * h))
                    for pt in points.dropFirst() {
                        path.addLine(to: CGPoint(x: pt.x * w, y: pt.y * h))
                    }
                    path.closeSubpath()
                }
                .stroke(Color.white.opacity(0.12), lineWidth: 10)

                // Strecke selbst (roter Rand)
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: CGPoint(x: first.x * w, y: first.y * h))
                    for pt in points.dropFirst() {
                        path.addLine(to: CGPoint(x: pt.x * w, y: pt.y * h))
                    }
                    path.closeSubpath()
                }
                .stroke(f1Red.opacity(0.6), lineWidth: 4)

                // Start-/Ziel-Linie
                if let start = points.first {
                    Rectangle()
                        .fill(Color.white.opacity(0.7))
                        .frame(width: 2, height: 14)
                        .position(x: start.x * w, y: start.y * h)
                }

                // Fahrer-Dots (wenn live)
                if !livePositions.isEmpty {
                    let total = Double(livePositions.count)
                    ForEach(Array(livePositions.prefix(20).enumerated()), id: \.offset) { idx, driver in
                        let progress = Double(idx) / total
                        let pt = positionOnTrack(progress)
                        ZStack {
                            Circle()
                                .fill(teamColor(driver.teamColor))
                                .frame(width: driver.position <= 3 ? 10 : 7,
                                       height: driver.position <= 3 ? 10 : 7)
                                .shadow(color: teamColor(driver.teamColor).opacity(0.8),
                                        radius: driver.position <= 3 ? 4 : 2)
                            if driver.position <= 3 {
                                Text(driver.driverAbbr)
                                    .font(.system(size: 5, weight: .black))
                                    .foregroundStyle(.white)
                                    .offset(y: 9)
                            }
                        }
                        .position(x: pt.x * w, y: pt.y * h)
                    }
                }
            }
        }
        .aspectRatio(1.6, contentMode: .fit)
        .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - F1 Live Positions Card

struct F1LivePositionsCard: View {
    let positions: [OpenF1LivePosition]
    let style: K2Style
    let isLoading: Bool
    let onRefresh: () -> Void
    @State private var appear = false

    private let f1Red = Color(red: 0.9, green: 0.1, blue: 0.1)

    private func teamColor(_ hex: String) -> Color {
        let h = hex.trimmingCharacters(in: .alphanumerics.inverted)
        guard h.count == 6,
              let r = UInt64(h.prefix(2), radix: 16),
              let g = UInt64(h.dropFirst(2).prefix(2), radix: 16),
              let b = UInt64(h.dropFirst(4), radix: 16) else {
            return .gray
        }
        return Color(red: Double(r)/255, green: Double(g)/255, blue: Double(b)/255)
    }

    private func tyreColor(_ compound: String) -> Color {
        switch compound.uppercased() {
        case "SOFT":   return Color(red: 0.9, green: 0.1, blue: 0.1)
        case "MEDIUM": return Color(red: 0.95, green: 0.75, blue: 0.1)
        case "HARD":   return .white
        case "INTER":  return Color(red: 0.2, green: 0.75, blue: 0.3)
        case "WET":    return Color(red: 0.2, green: 0.4, blue: 0.9)
        default:       return .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(f1Red)
                        .frame(width: 8, height: 8)
                        .opacity(appear ? 1.0 : 0.3)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: appear)
                    Text("LIVE")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(f1Red)
                    Text("Rennpositionen")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                Button(action: onRefresh) {
                    Image(systemName: isLoading ? "arrow.triangle.2.circlepath" : "arrow.clockwise")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                        .rotationEffect(.degrees(isLoading ? 360 : 0))
                        .animation(isLoading ? .linear(duration: 1.0).repeatForever(autoreverses: false) : .default, value: isLoading)
                }
            }

            // Top 10 Positionen
            VStack(spacing: 4) {
                ForEach(positions.prefix(10)) { p in
                    HStack(spacing: 10) {
                        // Position
                        Text("\(p.position)")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundStyle(p.position <= 3 ? .yellow : .white.opacity(0.5))
                            .frame(width: 20, alignment: .trailing)

                        // Team-Farbstreifen
                        RoundedRectangle(cornerRadius: 2)
                            .fill(teamColor(p.teamColor))
                            .frame(width: 3, height: 18)

                        // Fahrer-Kürzel
                        Text(p.driverAbbr)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .frame(width: 36, alignment: .leading)

                        Spacer()

                        // Reifen
                        if !p.tyre.isEmpty {
                            Text(String(p.tyre.prefix(1)))
                                .font(.system(size: 9, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .frame(width: 16, height: 16)
                                .background(tyreColor(p.tyre), in: Circle())
                        }

                        // Gap
                        if !p.gap.isEmpty {
                            Text(p.gap)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.55))
                                .frame(width: 55, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(p.position <= 3 ? .white.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.08, blue: 0.12), Color(red: 0.05, green: 0.05, blue: 0.08)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(f1Red.opacity(0.4), lineWidth: 1)
        )
        .onAppear { appear = true }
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

// MARK: - FCN Konfetti Particle

struct FCNKonfettiParticle: View {
    let color: Color
    @State private var opacity: Double = 1.0
    @State private var offsetY: CGFloat = 0
    @State private var offsetX: CGFloat = 0
    @State private var rotation: Double = 0

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
            .opacity(opacity)
            .offset(x: offsetX, y: offsetY)
            .rotationEffect(.degrees(rotation))
            .onAppear {
                let randX = CGFloat.random(in: -60...60)
                let randY = CGFloat.random(in: -80...20)
                withAnimation(.easeOut(duration: 1.4)) {
                    offsetX = randX
                    offsetY = randY
                    rotation = Double.random(in: 0...360)
                    opacity = 0
                }
            }
    }
}

// MARK: - FCN Panel

struct FCNPanel: View {
    @ObservedObject var vm: KZentraleVM
    let style: K2Style
    let reduceMotion: Bool
    @State private var showResults = false
    @State private var showTable  = true   // Tabelle standardmaessig offen!
    @State private var ringPulse  = false
    @State private var showKonfetti = false
    @State private var konfettiId   = UUID()

    private let fcnRed   = Color(red: 0.85, green: 0.05, blue: 0.05)
    private let fcnBlack = Color(red: 0.06, green: 0.06, blue: 0.06)
    private let fcnGold  = Color(red: 0.95, green: 0.75, blue: 0.1)

    private var lastMatchIsWin: Bool {
        guard let last = vm.lastFCNMatch, last.isFinished else { return false }
        let isFCNHome = last.homeTeam.contains("Nürnberg") || last.homeTeam.contains("FCN")
        let fcnGoals  = isFCNHome ? last.homeGoals : last.awayGoals
        let oppGoals  = isFCNHome ? last.awayGoals : last.homeGoals
        return fcnGoals > oppGoals
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Panel Hintergrund – dramatischer FCN-Gradient
            RoundedRectangle(cornerRadius: 22)
                .fill(
                    LinearGradient(
                        colors: [
                            fcnBlack,
                            fcnBlack.opacity(0.95),
                            fcnRed.opacity(0.18)
                        ],
                        startPoint: .top, endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: 22)
                .stroke(
                    LinearGradient(
                        colors: [fcnRed.opacity(0.5), fcnRed.opacity(0.1)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
                )

            // Racing-Streifen oben
            VStack(spacing: 3) {
                Rectangle()
                    .fill(fcnRed.opacity(0.6))
                    .frame(height: 3)
                Rectangle()
                    .fill(fcnBlack.opacity(0.0))
                    .frame(height: 2)
                Rectangle()
                    .fill(fcnRed.opacity(0.25))
                    .frame(height: 1.5)
            }
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .frame(maxHeight: .infinity, alignment: .top)

            VStack(spacing: 14) {
                // Header
                HStack(alignment: .center) {
                    // FCN Badge
                    ZStack {
                        Circle()
                            .fill(fcnRed)
                            .frame(width: 42, height: 42)
                            .shadow(color: fcnRed.opacity(0.5), radius: 8)
                        Circle()
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                            .frame(width: 42, height: 42)
                            .scaleEffect(ringPulse ? 1.3 : 1.0)
                            .opacity(ringPulse ? 0.0 : 0.6)
                            .animation(reduceMotion ? nil : .easeInOut(duration: 1.6).repeatForever(autoreverses: false), value: ringPulse)
                            .onAppear { ringPulse = true }
                        Text("FCN")
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("1. FC Nürnberg")
                            .font(.system(size: 17, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        if let pos = vm.fcnPosition {
                            HStack(spacing: 4) {
                                Text("Platz \(pos)")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(fcnRed)
                                Text("· 2. Bundesliga")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.45))
                            }
                        }
                    }

                    Spacer()

                    if vm.isLoadingFCN {
                        ProgressView().tint(fcnRed).scaleEffect(0.9)
                    } else {
                        Button {
                            Task { await vm.loadFCN() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.5))
                                .padding(8)
                                .background(.white.opacity(0.08), in: Circle())
                        }
                    }
                }

                // Konfetti-Overlay bei Sieg
                if showKonfetti && !reduceMotion {
                    ZStack {
                        ForEach(0..<18, id: \.self) { i in
                            FCNKonfettiParticle(color: [fcnRed, .white, fcnGold][i % 3])
                        }
                    }
                    .id(konfettiId)
                    .frame(height: 1)
                }

                // Live-Spiel Widget (wenn FCN gerade spielt)
                if let live = vm.fcnLiveMatch, live.isLive {
                    FCNLiveMatchCard(match: live, style: style)
                }

                // Naechstes oder letztes Spiel Hero
                if let next = vm.nextFCNMatch {
                    FCNHeroCard(match: next, isFCNHome: next.homeTeam.contains("Nürnberg"), style: style, reduceMotion: reduceMotion, isUpcoming: true)
                } else if let last = vm.lastFCNMatch {
                    FCNHeroCard(match: last, isFCNHome: last.homeTeam.contains("Nürnberg"), style: style, reduceMotion: reduceMotion, isUpcoming: false)
                        .onAppear {
                            if lastMatchIsWin && !reduceMotion {
                                konfettiId = UUID()
                                showKonfetti = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                                    showKonfetti = false
                                }
                            }
                        }
                } else if let event = vm.nextFCNEvent {
                    FCNCalEventCard(event: event, style: style, reduceMotion: reduceMotion)
                } else if !vm.isLoadingFCN {
                    HStack {
                        Image(systemName: "calendar.badge.exclamationmark")
                            .foregroundStyle(.white.opacity(0.4))
                        Text("Kein FCN-Termin gefunden")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.4))
                    }
                    .padding(.vertical, 8)
                }

                // Letzte Spiele
                let finishedMatches = vm.fcnMatches.filter { $0.isFinished }
                if !finishedMatches.isEmpty {
                    FCNResultsCard(matches: finishedMatches, style: style, expanded: $showResults)
                }

                // Tabelle – IMMER sichtbar (Loading / Leer / Daten)
                FCNTableCard(table: vm.fcnTable, style: style, expanded: $showTable, isLoading: vm.isLoadingFCN) {
                    Task { await vm.loadFCN() }
                }

                // Chronik
                FCNChronikCard(style: style)
            }
            .padding(16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }
}

// MARK: - FCN Live Match Card

struct FCNLiveMatchCard: View {
    let match: FCNLiveMatch
    let style: K2Style
    @State private var pulse = false
    @State private var glow = false

    private let fcnRed  = Color(red: 0.85, green: 0.05, blue: 0.05)
    private let fcnGold = Color(red: 1.0, green: 0.82, blue: 0.1)

    private func isFCN(_ name: String) -> Bool {
        name.contains("Nürnberg") || name.contains("Nuernberg") || name.contains("FCN") || name.contains("1. FC N")
    }

    var body: some View {
        VStack(spacing: 10) {
            // LIVE-Badge + Minute
            HStack {
                HStack(spacing: 5) {
                    Circle()
                        .fill(fcnRed)
                        .frame(width: 8, height: 8)
                        .scaleEffect(pulse ? 1.5 : 1.0)
                        .opacity(pulse ? 0.3 : 1.0)
                        .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: pulse)
                        .onAppear { pulse = true }
                    Text("LIVE")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(fcnRed)
                }
                Spacer()
                Text("\(match.matchMinute)'")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.7))
                Text("· Spieltag \(match.matchDay)")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
            }

            // Score-Zeile
            HStack(alignment: .center, spacing: 0) {
                // Heimteam
                VStack(spacing: 3) {
                    Text(isFCN(match.homeTeam) ? "FCN" : match.homeTeam)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(isFCN(match.homeTeam) ? fcnGold : .white)
                        .lineLimit(1)
                    if isFCN(match.homeTeam) {
                        Text("⚽").font(.system(size: 11))
                    }
                }
                .frame(maxWidth: .infinity)

                // Score
                HStack(spacing: 6) {
                    Text("\(match.homeGoals)")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundStyle(match.homeGoals > match.awayGoals ? fcnGold : .white)
                    Text(":")
                        .font(.system(size: 28, weight: .black, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                    Text("\(match.awayGoals)")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundStyle(match.awayGoals > match.homeGoals ? fcnGold : .white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))

                // Auswärtsteam
                VStack(spacing: 3) {
                    Text(isFCN(match.awayTeam) ? "FCN" : match.awayTeam)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(isFCN(match.awayTeam) ? fcnGold : .white)
                        .lineLimit(1)
                    if isFCN(match.awayTeam) {
                        Text("⚽").font(.system(size: 11))
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [fcnRed.opacity(0.5), Color(red: 0.1, green: 0.0, blue: 0.0)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(LinearGradient(colors: [fcnRed.opacity(glow ? 0.9 : 0.5), fcnGold.opacity(0.3)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
        )
        .shadow(color: fcnRed.opacity(glow ? 0.4 : 0.15), radius: glow ? 12 : 6, y: 4)
        .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: glow)
        .onAppear { glow = true }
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
            // Hintergrund
            RoundedRectangle(cornerRadius: 18)
                .fill(LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.06, blue: 0.06),
                        fcnRed.opacity(match.isFinished && fcnGoals > oppGoals ? 0.5 : 0.75)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))

            // Glow-Border
            if !reduceMotion {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(
                        LinearGradient(
                            colors: [fcnRed.opacity(glow ? 0.7 : 0.25), fcnRed.opacity(0.05)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )
                    .animation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true), value: glow)
                    .onAppear { glow = true }
            }

            // Sieg-Glow
            if match.isFinished && fcnGoals > oppGoals {
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color(red: 0.1, green: 0.75, blue: 0.3).opacity(0.08))
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(isFCNHome ? .white.opacity(0.3) : fcnRed.opacity(0.8))
                            .frame(width: 6, height: 6)
                        Text(isFCNHome ? "HEIMSPIEL" : "AUSWÄRTSSPIEL")
                            .font(.system(size: 9, weight: .black))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.white.opacity(0.1), in: Capsule())

                    Spacer()

                    if isUpcoming {
                        Text(countdownText(match.date))
                            .font(.system(size: 12, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    } else if match.isFinished {
                        Text(resultLabel)
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(resultColor)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(resultColor.opacity(0.2), in: Capsule())
                    }
                }

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("FCN")
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                        Text("vs \(opponent)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                    Spacer()
                    if match.isFinished {
                        Text("\(fcnGoals) : \(oppGoals)")
                            .font(.system(size: 32, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .shadow(color: resultColor.opacity(0.5), radius: 8)
                    } else {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(formatDate(match.date))
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.9))
                            Text("Spieltag \(match.matchDay)")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                    }
                }
            }
            .padding(14)
        }
        .frame(height: 110)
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
    let isLoading: Bool
    let onRetry: () -> Void

    private let fcnRed  = Color(red: 0.85, green: 0.05, blue: 0.05)
    private let fcnGreen = Color(red: 0.1, green: 0.75, blue: 0.3)

    var body: some View {
        VStack(spacing: 0) {
            // Header-Button
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) { expanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(fcnRed.opacity(0.15))
                            .frame(width: 28, height: 28)
                        Image(systemName: "list.number")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(fcnRed)
                    }
                    Text("2. Bundesliga Tabelle")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    if isLoading {
                        ProgressView()
                            .tint(fcnRed)
                            .scaleEffect(0.75)
                    }

                    Spacer()

                    if !isLoading && table.isEmpty {
                        Button(action: onRetry) {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 11))
                                Text("Retry")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(fcnRed)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(fcnRed.opacity(0.15), in: Capsule())
                        }
                    }

                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.08), lineWidth: 0.5))
            }
            .buttonStyle(KR1PressStyle())

            if expanded {
                VStack(spacing: 0) {
                    if isLoading {
                        // Loading Skeleton
                        VStack(spacing: 8) {
                            ForEach(0..<6, id: \.self) { _ in
                                HStack {
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(.white.opacity(0.1))
                                        .frame(width: 20, height: 10)
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(.white.opacity(0.1))
                                        .frame(width: CGFloat.random(in: 60...100), height: 10)
                                    Spacer()
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(.white.opacity(0.1))
                                        .frame(width: 30, height: 10)
                                }
                                .padding(.horizontal, 12)
                            }
                        }
                        .padding(.vertical, 12)
                    } else if table.isEmpty {
                        // Leerer State
                        VStack(spacing: 8) {
                            Image(systemName: "wifi.slash")
                                .font(.system(size: 24))
                                .foregroundStyle(.white.opacity(0.3))
                            Text("Tabelle nicht verfügbar")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.4))
                            Text("Tippe Retry um es erneut zu versuchen")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.25))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                    } else {
                        // Tabellenkopf
                        HStack {
                            Text("#").frame(width: 22, alignment: .center)
                            Text("Team")
                            Spacer()
                            Text("Sp").frame(width: 22, alignment: .center)
                            Text("S").frame(width: 18, alignment: .center)
                            Text("U").frame(width: 18, alignment: .center)
                            Text("N").frame(width: 18, alignment: .center)
                            Text("Pkt").frame(width: 30, alignment: .center)
                        }
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(.white.opacity(0.35))
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .padding(.bottom, 5)

                        Divider()
                            .background(.white.opacity(0.1))
                            .padding(.horizontal, 12)

                        ForEach(table.prefix(18)) { entry in
                            HStack(spacing: 4) {
                                // Position mit Farbe
                                Text("\(entry.position)")
                                    .font(.system(size: 11, weight: .black))
                                    .foregroundStyle(tablePositionColor(entry.position))
                                    .frame(width: 22, alignment: .center)

                                // Aufstiegs-Indikator
                                if entry.position <= 2 {
                                    Rectangle()
                                        .fill(fcnGreen)
                                        .frame(width: 2.5, height: 16)
                                        .cornerRadius(1)
                                } else if entry.position == 3 {
                                    Rectangle()
                                        .fill(Color.blue)
                                        .frame(width: 2.5, height: 16)
                                        .cornerRadius(1)
                                } else if entry.position == 16 {
                                    Rectangle()
                                        .fill(Color.orange)
                                        .frame(width: 2.5, height: 16)
                                        .cornerRadius(1)
                                } else if entry.position >= 17 {
                                    Rectangle()
                                        .fill(fcnRed)
                                        .frame(width: 2.5, height: 16)
                                        .cornerRadius(1)
                                } else {
                                    Rectangle()
                                        .fill(Color.clear)
                                        .frame(width: 2.5, height: 16)
                                }

                                Text(entry.shortName.isEmpty ? String(entry.teamName.prefix(13)) : entry.shortName)
                                    .font(.system(size: 12, weight: entry.isFCN ? .black : .regular, design: entry.isFCN ? .rounded : .default))
                                    .foregroundStyle(entry.isFCN ? fcnRed : .white.opacity(0.85))
                                    .lineLimit(1)

                                Spacer()
                                Text("\(entry.played)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).frame(width: 22, alignment: .center)
                                Text("\(entry.won)").font(.system(size: 11)).foregroundStyle(fcnGreen).frame(width: 18, alignment: .center)
                                Text("\(entry.draw)").font(.system(size: 11)).foregroundStyle(.orange.opacity(0.8)).frame(width: 18, alignment: .center)
                                Text("\(entry.lost)").font(.system(size: 11)).foregroundStyle(fcnRed.opacity(0.9)).frame(width: 18, alignment: .center)
                                Text("\(entry.points)")
                                    .font(.system(size: 12, weight: entry.isFCN ? .black : .semibold, design: .rounded))
                                    .foregroundStyle(entry.isFCN ? fcnRed : .white)
                                    .frame(width: 30, alignment: .center)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(
                                entry.isFCN
                                    ? LinearGradient(colors: [fcnRed.opacity(0.18), fcnRed.opacity(0.06)], startPoint: .leading, endPoint: .trailing)
                                    : LinearGradient(colors: [.clear], startPoint: .leading, endPoint: .trailing)
                            )
                            .overlay(
                                entry.isFCN
                                    ? RoundedRectangle(cornerRadius: 0).stroke(fcnRed.opacity(0.2), lineWidth: 0)
                                    : nil
                            )

                            if entry.position < min(table.count, 18) {
                                Divider()
                                    .background(.white.opacity(0.08))
                                    .padding(.horizontal, 12)
                            }
                        }
                    }
                }
                .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.08), lineWidth: 0.5))
                .padding(.top, 6)
                .transition(.asymmetric(
                    insertion: .move(edge: .top).combined(with: .opacity),
                    removal:   .move(edge: .top).combined(with: .opacity)
                ))
            }
        }
    }

    func tablePositionColor(_ pos: Int) -> Color {
        switch pos {
        case 1...2:  return Color(red: 0.1, green: 0.75, blue: 0.3)
        case 3:      return Color(red: 0.2, green: 0.5,  blue: 0.95)
        case 16:     return Color.orange
        case 17...18: return fcnRed
        default:     return .white.opacity(0.5)
        }
    }
}

// MARK: - FCN Chronik Card

struct FCNChronikCard: View {
    let style: K2Style
    @State private var expanded = false

    private let fcnRed = Color(red: 0.85, green: 0.05, blue: 0.05)
    private let milestones = [
        ("1900", "Gründung 1. FC Nürnberg"),
        ("1920", "Erster Deutscher Meister"),
        ("1927", "Meister – Goldenes Jahrzehnt"),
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
                        .foregroundStyle(.white)
                    Spacer()
                    Text(expanded ? "Ausblenden" : "Anzeigen")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.4))
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.4))
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(KR1PressStyle())

            if expanded {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(milestones, id: \.0) { year, text in
                        HStack(alignment: .top, spacing: 12) {
                            Text(year)
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundStyle(fcnRed)
                                .frame(width: 40, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Rectangle()
                                    .fill(fcnRed.opacity(0.3))
                                    .frame(width: 1, height: 12)
                                    .padding(.leading, 4)
                            }
                            Text(text)
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                }
                .padding(12)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }
}

// MARK: - Links Panel

struct LinksPanel: View {
    let style: K2Style
    @State private var appeared = false

    private let links: [(String, String, String, Color)] = [
        ("Spotify",       "music.note",          "spotify://",       Color(red: 0.1, green: 0.7, blue: 0.3)),
        ("WhatsApp",      "message.fill",         "whatsapp://",      Color(red: 0.1, green: 0.75, blue: 0.35)),
        ("YouTube",       "play.rectangle.fill",  "youtube://",       Color(red: 0.9, green: 0.1, blue: 0.1)),
        ("Maps",          "map.fill",              "maps://",          Color(red: 0.0, green: 0.48, blue: 1.0)),
        ("KOMPASS Suche", "magnifyingglass",       "kompass://search", .purple),
        ("Mein Jetzt",    "house.fill",            "kompass://now",    .orange)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(style.accent)
                Text("Schnellzugriff")
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(style.ink)
            }

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                spacing: 12
            ) {
                ForEach(Array(links.enumerated()), id: \.1.0) { idx, link in
                    LinkTile(name: link.0, symbol: link.1, urlStr: link.2, color: link.3, style: style)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 20)
                        .animation(
                            .spring(response: 0.4, dampingFraction: 0.72)
                                .delay(Double(idx) * 0.06),
                            value: appeared
                        )
                }
            }
        }
        .padding(16)
        .background(style.surface, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(style.border.opacity(0.3), lineWidth: 0.5))
        .onAppear { appeared = true }
        .onDisappear { appeared = false }
    }
}

struct LinkTile: View {
    let name: String
    let symbol: String
    let urlStr: String
    let color: Color
    let style: K2Style
    @State private var glowing = false
    @State private var tapped = false

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.spring(response: 0.2)) { tapped = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                withAnimation(.spring(response: 0.3)) { tapped = false }
            }
            if let url = URL(string: urlStr) {
                UIApplication.shared.open(url)
            }
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(color.opacity(0.18))
                        .frame(width: 54, height: 54)
                    Circle()
                        .fill(color.opacity(glowing ? 0.12 : 0.0))
                        .frame(width: 66, height: 66)
                        .blur(radius: 8)
                    Image(systemName: symbol)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(color)
                        .scaleEffect(tapped ? 0.85 : 1.0)
                }
                Text(name)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(style.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(style.background.opacity(0.7))
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(color.opacity(tapped ? 0.5 : 0.15), lineWidth: 1)
                    if tapped {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(color.opacity(0.08))
                    }
                }
            )
        }
        .buttonStyle(KR1PressStyle())
        .onAppear {
            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true).delay(Double.random(in: 0...2))) {
                glowing = true
            }
        }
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
