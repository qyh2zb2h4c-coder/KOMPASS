// KZentrale.swift – KOMPASS B219 / 1.9.29
// Meine Zentrale: F1 + FCN + Schnellzugriff
// Jolpica F1 API (api.jolpi.ca/ergast/f1) - Ergast-Nachfolger
// OpenLigaDB (api.openligadb.de) fuer FCN / 2. Bundesliga
// EventKit fuer abonnierte Kalender
// Keine Authentifizierung erforderlich – komplett frei nutzbar

import SwiftUI
import EventKit
import Foundation
import WebKit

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
    let season: String   // Saison + Runde identifizieren das Rennen (Tipp-Wertung)
    let round: String
    let raceStart: Date?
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
        let season = race["season"] as? String ?? ""
        let round = race["round"] as? String ?? ""
        let dateStr = race["date"] as? String ?? ""
        let timeStr = race["time"] as? String ?? "00:00:00Z"
        let raceStart = ISO8601DateFormatter().date(from: "\(dateStr)T\(timeStr)")
        return F1CircuitInfo(circuitId: circuitId, name: name, locality: locality, country: country, laps: laps, length: length, layoutEmoji: emoji, season: season, round: round, raceStart: raceStart)
    }

    // Sieger eines bestimmten Rennens; nil solange noch kein Ergebnis vorliegt
    static func fetchWinner(season: String, round: String) async -> String? {
        guard let url = URL(string: "\(base)/\(season)/\(round)/results.json") else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let mrData = json["MRData"] as? [String: Any],
              let raceTable = mrData["RaceTable"] as? [String: Any],
              let races = raceTable["Races"] as? [[String: Any]],
              let results = races.first?["Results"] as? [[String: Any]],
              let first = results.first(where: { $0["position"] as? String == "1" }),
              let driver = first["Driver"] as? [String: Any] else { return nil }
        let name = "\(driver["givenName"] as? String ?? "") \(driver["familyName"] as? String ?? "")"
            .trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    private static func countryEmoji(_ country: String) -> String {
        let map: [String: String] = [
            "Australia": "🇦🇺", "Bahrain": "🇧🇭", "Saudi Arabia": "🇸🇦", "Japan": "🇯🇵",
            "China": "🇨🇳", "USA": "🇺🇸", "United States": "🇺🇸", "Italy": "🇮🇹",
            "Monaco": "🇲🇨", "Canada": "🇨🇦", "Spain": "🇪🇸", "Austria": "🇦🇹",
            "UK": "🇬🇧", "United Kingdom": "🇬🇧", "Hungary": "🇭🇺", "Belgium": "🇧🇪",
            "Netherlands": "🇳🇱", "Azerbaijan": "🇦🇿", "Singapore": "🇸🇬", "Mexico": "🇲🇽",
            "Brazil": "🇧🇷", "Las Vegas": "🇺🇸", "Qatar": "🇶🇦", "UAE": "🇦🇪",
            "United Arab Emirates": "🇦🇪", "Malaysia": "🇲🇾"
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
            "interlagos": (71, "4.309 km"), "vegas": (50, "6.201 km"),
            "las_vegas": (50, "6.201 km"), "madring": (57, "5.416 km"),
            "sepang": (56, "5.543 km"),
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
    static let fcnTeamId = 79 // 1. FC Nuernberg (55 waere Hannover 96)

    // Alle Fallback-Saisons in Reihenfolge probieren
    // Reihenfolge: aktuelle Saison zuerst, dann Vorjahr, dann Folgejahr
    // Wichtig: OpenLigaDB nennt Saison 2025/26 → "2025"
    // Bei month >= 8 laueft Saison "year", sonst Saison "year-1"
    // Aber auch "year-1" muss immer versucht werden (sicherer Fallback)
    static var seasonCandidates: [String] {
        let y = Int(season) ?? 2025
        return ["\(y)", "\(y-1)", "\(y+1)", "\(y-2)"]
    }

    /// Macht alle Schluessel klein, damit alte und neue Schreibweise der API passen.
    static func lowercasedKeys(_ value: Any) -> Any {
        if let dict = value as? [String: Any] {
            var out: [String: Any] = [:]
            for (key, item) in dict { out[key.lowercased()] = lowercasedKeys(item) }
            return out
        }
        if let list = value as? [Any] { return list.map { lowercasedKeys($0) } }
        return value
    }

    static func fetchLastMatches(teamId: Int = fcnTeamId) async -> [FCNMatchResult] {
        for s in seasonCandidates {
            let result = await fetchMatchesForSeason(s, teamId: teamId)
            if !result.isEmpty { return result }
        }
        return []
    }

    private static func fetchMatchesForSeason(_ s: String, teamId: Int) async -> [FCNMatchResult] {
        guard let url = URL(string: "\(base)/getmatchdata/\(league)/\(s)") else { return [] }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return [] }
        guard let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }

        // 2.1: OpenLigaDB liefert die Felder inzwischen kleingeschrieben (team1, matchResults ...).
        let matches = raw.compactMap { lowercasedKeys($0) as? [String: Any] }
        var results: [FCNMatchResult] = []
        for m in matches {
            let team1 = m["team1"] as? [String: Any] ?? [:]
            let team2 = m["team2"] as? [String: Any] ?? [:]
            let t1Id = team1["teamid"] as? Int ?? 0
            let t2Id = team2["teamid"] as? Int ?? 0
            guard t1Id == teamId || t2Id == teamId else { continue }

            let t1Name = team1["teamname"] as? String ?? ""
            let t2Name = team2["teamname"] as? String ?? ""
            let matchResults = m["matchresults"] as? [[String: Any]] ?? []
            let finalResult = matchResults.first(where: { ($0["resulttypeid"] as? Int ?? 0) == 2 })
                ?? matchResults.last

            let homeGoals = finalResult?["pointsteam1"] as? Int ?? 0
            let awayGoals = finalResult?["pointsteam2"] as? Int ?? 0
            let matchDay = m["group"] as? [String: Any]
            let dayNum = matchDay?["grouporderid"] as? Int ?? 0
            let isFinished = m["matchisfinished"] as? Bool ?? false

            let dateStr = m["matchdatetimeutc"] as? String ?? ""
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
    static func fetchLiveMatch(teamId: Int = fcnTeamId) async -> FCNLiveMatch? {
        // Hole aktuellen Spieltag
        guard let url = URL(string: "\(base)/getmatchdata/\(league)") else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        guard let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }

        let matches = raw.compactMap { lowercasedKeys($0) as? [String: Any] }
        let now = Date()
        for m in matches {
            let team1 = m["team1"] as? [String: Any] ?? [:]
            let team2 = m["team2"] as? [String: Any] ?? [:]
            let t1Id = team1["teamid"] as? Int ?? 0
            let t2Id = team2["teamid"] as? Int ?? 0
            guard t1Id == teamId || t2Id == teamId else { continue }

            let isFinished = m["matchisfinished"] as? Bool ?? false
            if isFinished { continue }

            let dateStr = m["matchdatetimeutc"] as? String ?? ""
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            let kickoff = formatter.date(from: dateStr) ?? Date.distantFuture

            // Spiel laueft wenn Anpfiff max. 2h zurueck
            let timeSinceKickoff = now.timeIntervalSince(kickoff)
            guard timeSinceKickoff >= 0 && timeSinceKickoff < 7200 else { continue }

            let t1Name = team1["teamname"] as? String ?? ""
            let t2Name = team2["teamname"] as? String ?? ""
            let matchResults = m["matchresults"] as? [[String: Any]] ?? []
            // ResultTypeID=1 = Halbzeit, =2 = Endergebnis, keins = live laufend
            let liveResult = matchResults.max(by: { ($0["resulttypeid"] as? Int ?? 0) < ($1["resulttypeid"] as? Int ?? 0) })
            let homeGoals = liveResult?["pointsteam1"] as? Int ?? 0
            let awayGoals = liveResult?["pointsteam2"] as? Int ?? 0
            let matchMinute = Int(timeSinceKickoff / 60)
            let matchDay = (m["group"] as? [String: Any])?["grouporderid"] as? Int ?? 0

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
            // "Training" allein reicht bewusst nicht: eigene Trainingstermine sind keine F1-Termine
            let f1Calendar = ["Formel 1", "Formula 1", "F1"].contains { calTitle.contains($0) }
            let f1Title = ["Formel 1", "Formula 1", "Grand Prix", "Qualifying"].contains { title.contains($0) }
            let isF1 = f1Calendar || f1Title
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

    private let store = EKEventStore()
    private let streakKey = "kompass.zentrale.predStreak.v1"
    private let predKey = "kompass.zentrale.lastPred.v1"
    private let predRaceKey = "kompass.zentrale.predRace.v1"       // "Saison/Runde", solange offen
    private let predOutcomeKey = "kompass.zentrale.predOutcome.v1" // Ergebnis des gewerteten Tipps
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
        await checkPrediction()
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
        let defaults = UserDefaults.standard
        defaults.set(name, forKey: predKey)
        defaults.removeObject(forKey: predOutcomeKey)
        // Gewertet wird nur, wenn das Rennen bekannt ist und noch nicht begonnen hat
        if let next = f1CircuitInfo, !next.season.isEmpty, !next.round.isEmpty,
           let start = next.raceStart, start > Date() {
            defaults.set("\(next.season)/\(next.round)", forKey: predRaceKey)
        } else {
            defaults.removeObject(forKey: predRaceKey)
        }
        objectWillChange.send()
    }

    var predictionStatus: String {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: predRaceKey) != nil { return "Wertung nach dem Rennen" }
        switch defaults.string(forKey: predOutcomeKey) {
        case "correct": return "Richtig getippt"
        case "wrong": return "Leider daneben"
        default: return "Wird nicht gewertet"
        }
    }

    // Wertet einen offenen Tipp genau einmal gegen das getippte Rennen
    func checkPrediction() async {
        let defaults = UserDefaults.standard
        guard !predictedWinner.isEmpty, let target = defaults.string(forKey: predRaceKey) else { return }
        let parts = target.split(separator: "/").map(String.init)
        guard parts.count == 2,
              let winner = await ErgastAPI.fetchWinner(season: parts[0], round: parts[1]) else { return }
        // Nach dem Netzabruf erneut pruefen: Tipp koennte schon gewertet oder geaendert sein
        guard defaults.string(forKey: predRaceKey) == target else { return }
        defaults.removeObject(forKey: predRaceKey)
        predictionCorrect = winner.contains(predictedWinner.split(separator: " ").last ?? "")
        predictionStreak = predictionCorrect ? predictionStreak + 1 : 0
        defaults.set(predictionStreak, forKey: streakKey)
        defaults.set(predictionCorrect ? "correct" : "wrong", forKey: predOutcomeKey)
        objectWillChange.send()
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
    @Environment(\.scenePhase) private var scenePhase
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
        .task {
            await vm.load()
            if !Task.isCancelled { vm.startLivePolling() }
        }
        .onDisappear { vm.stopLivePolling() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { vm.startLivePolling() }
            else if phase == .background { vm.stopLivePolling() }
        }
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
    @State private var showLiveTiming = false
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

            // Live Timing (externe Seite in der App)
            Button {
                showLiveTiming = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                    Text("Live Timing")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Spacer()
                    Text("f1livedata.com")
                        .font(.caption2)
                        .opacity(0.75)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                }
                .foregroundStyle(.white)
                .padding(12)
                .background(f1Red, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(KR1PressStyle())
            .fullScreenCover(isPresented: $showLiveTiming) {
                KF1LiveScreen()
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
            StartAmpel(style: style)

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

// MARK: - F1 Live Timing (Webansicht)

@MainActor
final class KF1LiveWeb: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    private static let host = "f1livedata.com"
    private static let home = URL(string: "https://f1livedata.com/")!

    @Published var isLoading = true
    @Published var errorText: String?
    let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())

    override init() {
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        loadHome()
    }

    private func loadHome() {
        errorText = nil
        isLoading = true
        webView.load(URLRequest(url: Self.home))
    }

    func reload() {
        if errorText != nil || webView.url == nil {
            loadHome()
        } else {
            isLoading = true
            webView.reload()
        }
    }

    private func isOwnPage(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == Self.host || host.hasSuffix("." + Self.host)
    }

    // Angetippte Links zu anderen Seiten oeffnen in Safari
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url, !isOwnPage(url) {
            _ = await UIApplication.shared.open(url)
            return .cancel
        }
        return .allow
    }

    // Links, die ein neues Fenster verlangen
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        if isOwnPage(url) {
            webView.load(navigationAction.request)
        } else if navigationAction.navigationType == .linkActivated {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
        return nil
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
        errorText = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        show(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        show(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loadHome()
    }

    private func show(_ error: Error) {
        isLoading = false
        // Abgebrochene Ladevorgaenge (z.B. neuer Link waehrend des Ladens) sind kein Fehler
        if (error as NSError).code == NSURLErrorCancelled { return }
        errorText = error.localizedDescription
    }
}

struct KF1LiveWebContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct KF1LiveScreen: View {
    @StateObject private var web = KF1LiveWeb()
    @Environment(\.dismiss) private var dismiss
    @State private var idleTimerWasDisabled = false

    var body: some View {
        NavigationStack {
            ZStack {
                KF1LiveWebContainer(webView: web.webView)
                    .ignoresSafeArea(edges: .bottom)

                if let message = web.errorText {
                    VStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.largeTitle)
                        Text("Seite konnte nicht geladen werden")
                            .font(.headline)
                        Text(message)
                            .font(.caption)
                            .multilineTextAlignment(.center)
                        Button("Erneut versuchen") { web.reload() }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemBackground))
                }
            }
            .navigationTitle("Live Timing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if web.isLoading {
                        ProgressView()
                    } else {
                        Button { web.reload() } label: { Image(systemName: "arrow.clockwise") }
                            .accessibilityLabel("Neu laden")
                    }
                }
            }
        }
        // Bildschirm bleibt waehrend des Live Timings an
        .onAppear {
            idleTimerWasDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = idleTimerWasDisabled
        }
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

// MARK: - F1 Streckendaten

// Echte GPS-Koordinaten (Laengengrad,Breitengrad) aus github.com/bacinger/f1-circuits
//
// Copyright (c) 2019-2025 Tomislav Bacinger
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

enum KF1TrackData {
    private static let aliases: [String: String] = ["las_vegas": "vegas"]

    // Liefert die Strecke in einer verzerrungsfreien Ebene, Ursprung oben links.
    // Leeres Ergebnis = kein Profil vorhanden.
    static func outline(for circuitId: String) -> [CGPoint] {
        guard let text = raw[aliases[circuitId] ?? circuitId] else { return [] }
        let coords: [(Double, Double)] = text.split(separator: " ").compactMap { pair in
            let v = pair.split(separator: ",")
            guard v.count == 2, let lon = Double(v[0]), let lat = Double(v[1]) else { return nil }
            return (lon, lat)
        }
        guard let minLon = coords.map({ $0.0 }).min(),
              let minLat = coords.map({ $0.1 }).min(),
              let maxLat = coords.map({ $0.1 }).max() else { return [] }
        // Laengengrade werden zu den Polen hin enger: mit cos(Breite) ausgleichen
        let k = cos((minLat + maxLat) / 2 * .pi / 180)
        return coords.map { CGPoint(x: ($0.0 - minLon) * k, y: maxLat - $0.1) }
    }

    // Skaliert die Strecke mit festem Seitenverhaeltnis mittig in die Flaeche
    static func fit(_ points: [CGPoint], in size: CGSize, padding: CGFloat) -> [CGPoint] {
        guard let maxX = points.map(\.x).max(), let maxY = points.map(\.y).max(),
              maxX > 0, maxY > 0 else { return [] }
        let scale = max(0, min((size.width - 2 * padding) / maxX, (size.height - 2 * padding) / maxY))
        let dx = (size.width - maxX * scale) / 2
        let dy = (size.height - maxY * scale) / 2
        return points.map { CGPoint(x: dx + $0.x * scale, y: dy + $0.y * scale) }
    }

    private static let raw: [String: String] = [
        "bahrain": "50.510539,26.031766 50.510633,26.034797 50.510722,26.036782 50.510764,26.036871 50.510852,26.036885 50.510947,26.036862 50.511018,26.036815 50.511474,26.036400 50.511598,26.036358 50.511734,26.036367 50.512527,26.036598 50.512717,26.036617 50.512889,26.036607 50.518091,26.035702 50.518269,26.035655 50.518364,26.035566 50.518387,26.035452 50.518369,26.035344 50.518310,26.035222 50.518198,26.035099 50.518068,26.035000 50.517890,26.034877 50.517263,26.034458 50.516759,26.033987 50.516635,26.033878 50.516535,26.033723 50.516310,26.033265 50.516233,26.033166 50.516114,26.033096 50.515996,26.033039 50.515807,26.033020 50.515238,26.033105 50.515084,26.033100 50.514925,26.033072 50.514794,26.033011 50.514635,26.032879 50.513480,26.031564 50.513368,26.031474 50.513208,26.031451 50.513108,26.031521 50.513072,26.031663 50.513078,26.031879 50.513356,26.033369 50.513516,26.034302 50.513540,26.034486 50.513510,26.034656 50.513469,26.034783 50.513386,26.034910 50.512912,26.035278 50.512847,26.035306 50.512776,26.035288 50.512735,26.035222 50.512563,26.034071 50.512516,26.033303 50.512433,26.031922 50.512374,26.030479 50.512314,26.029164 50.512338,26.028948 50.512433,26.028820 50.512581,26.028750 50.512788,26.028712 50.513001,26.028726 50.513267,26.028773 50.513540,26.028891 50.513770,26.029037 50.513995,26.029244 50.514132,26.029447 50.514386,26.030041 50.514528,26.030291 50.514664,26.030437 50.514842,26.030569 50.515055,26.030687 50.515351,26.030753 50.515676,26.030758 50.515907,26.030710 50.516215,26.030578 50.517026,26.030216 50.517192,26.030107 50.517334,26.029980 50.517405,26.029862 50.517493,26.029730 50.517493,26.029612 50.517422,26.029490 50.517280,26.029367 50.517085,26.029235 50.510941,26.026143 50.510829,26.026091 50.510651,26.026086 50.510574,26.026152 50.510302,26.026671 50.510278,26.026878 50.510284,26.027269 50.510361,26.029414 50.510539,26.031766",
        "jeddah": "39.105076,21.631053 39.103715,21.634751 39.103637,21.634814 39.103570,21.634822 39.103259,21.634728 39.103175,21.634747 39.103100,21.634782 39.103042,21.634855 39.103010,21.634957 39.103065,21.635243 39.103294,21.635908 39.103318,21.636005 39.103323,21.636197 39.103233,21.636723 39.102928,21.638383 39.102902,21.638720 39.102838,21.638831 39.102522,21.638947 39.102373,21.639034 39.102256,21.639128 39.102097,21.639363 39.102012,21.639598 39.101998,21.639884 39.102041,21.640106 39.102108,21.640235 39.102326,21.640543 39.102405,21.640711 39.102442,21.640886 39.102419,21.641153 39.102306,21.641604 39.102169,21.641804 39.102082,21.641872 39.101873,21.642007 39.101768,21.642080 39.101690,21.642161 39.101632,21.642366 39.101649,21.643233 39.101681,21.643422 39.101882,21.643662 39.102041,21.643765 39.102416,21.643889 39.102524,21.643943 39.102654,21.644137 39.102724,21.644521 39.102788,21.644826 39.102933,21.645261 39.103041,21.645531 39.103119,21.645979 39.103145,21.646282 39.103131,21.646623 39.103082,21.647968 39.102972,21.649706 39.102929,21.649818 39.102821,21.649959 39.102683,21.650047 39.102471,21.650116 39.102258,21.650085 39.102117,21.650017 39.101973,21.649926 39.101854,21.649717 39.101795,21.649430 39.101809,21.649172 39.101864,21.648964 39.102183,21.648445 39.102354,21.648200 39.102496,21.647843 39.102551,21.647618 39.102591,21.647303 39.102580,21.647059 39.102548,21.646775 39.102442,21.646477 39.102319,21.646224 39.102151,21.645921 39.102014,21.645630 39.101954,21.645311 39.101958,21.645093 39.101958,21.644925 39.101893,21.644798 39.101795,21.644689 39.101641,21.644608 39.101309,21.644517 39.101075,21.644333 39.100966,21.644167 39.100926,21.644026 39.100872,21.643745 39.100858,21.643424 39.100858,21.643206 39.100880,21.642962 39.100922,21.642702 39.101038,21.642377 39.101338,21.641778 39.101541,21.641319 39.101647,21.640929 39.101693,21.640581 39.101678,21.640246 39.101657,21.640041 39.101661,21.639601 39.101688,21.639476 39.101719,21.639274 39.101847,21.638912 39.101962,21.638683 39.102118,21.638438 39.102372,21.638062 39.102543,21.637777 39.102672,21.637474 39.102807,21.637017 39.102850,21.636679 39.102871,21.636299 39.102860,21.635951 39.102817,21.635634 39.102737,21.635211 39.102688,21.635064 39.102643,21.634930 39.102653,21.634809 39.102690,21.634686 39.102789,21.634551 39.102896,21.634462 39.103149,21.634270 39.103274,21.634127 39.103390,21.633930 39.103559,21.633206 39.103561,21.633019 39.103485,21.632803 39.103321,21.632517 39.102780,21.631534 39.102649,21.631231 39.102544,21.630880 39.102505,21.630632 39.102489,21.630408 39.102536,21.629895 39.102677,21.629385 39.102769,21.629074 39.102862,21.628775 39.102983,21.628404 39.103169,21.628010 39.103442,21.627544 39.103635,21.627289 39.103877,21.626995 39.104216,21.626632 39.104655,21.626269 39.105067,21.626011 39.105929,21.625451 39.106167,21.625359 39.106325,21.625400 39.106464,21.625482 39.106552,21.625624 39.106544,21.625774 39.106318,21.626711 39.105885,21.628647 39.105660,21.629389 39.105451,21.630002 39.105076,21.631053",
        "albert_park": "144.968644,-37.849757 144.967627,-37.848964 144.966121,-37.847751 144.966034,-37.847681 144.965997,-37.847585 144.966003,-37.847543 144.966028,-37.847504 144.966079,-37.847406 144.966164,-37.847287 144.966217,-37.847135 144.966247,-37.846948 144.966253,-37.846811 144.966200,-37.846544 144.966134,-37.846408 144.966031,-37.846266 144.965910,-37.846152 144.965642,-37.845941 144.965324,-37.845711 144.964876,-37.845369 144.964330,-37.844909 144.964111,-37.844724 144.963529,-37.844147 144.963240,-37.843842 144.962941,-37.843471 144.962366,-37.842676 144.962224,-37.842453 144.962138,-37.842286 144.962149,-37.842193 144.962198,-37.842127 144.962319,-37.842079 144.962725,-37.842023 144.963493,-37.841899 144.963582,-37.841871 144.963638,-37.841842 144.963676,-37.841800 144.963732,-37.841669 144.963743,-37.841531 144.963691,-37.840347 144.963673,-37.839913 144.963686,-37.839876 144.963849,-37.839726 144.963998,-37.839637 144.965140,-37.838986 144.965393,-37.838871 144.966572,-37.838491 144.967017,-37.838364 144.967420,-37.838172 144.967726,-37.838025 144.967863,-37.838006 144.967972,-37.838005 144.968073,-37.838052 144.968206,-37.838176 144.968367,-37.838288 144.968587,-37.838411 144.968867,-37.838494 144.969230,-37.838529 144.969558,-37.838541 144.969836,-37.838574 144.970146,-37.838659 144.970420,-37.838762 144.970722,-37.838939 144.970926,-37.839083 144.971129,-37.839292 144.971319,-37.839552 144.971426,-37.839817 144.971493,-37.840022 144.971527,-37.840194 144.971803,-37.841385 144.971805,-37.841534 144.971775,-37.841713 144.971701,-37.841896 144.971614,-37.842052 144.971459,-37.842226 144.971316,-37.842364 144.971159,-37.842532 144.971080,-37.842654 144.971011,-37.842792 144.970959,-37.842949 144.970646,-37.844260 144.970622,-37.844420 144.970609,-37.844610 144.970609,-37.844784 144.970628,-37.845100 144.970674,-37.845345 144.970759,-37.845626 144.970864,-37.845898 144.971000,-37.846132 144.971142,-37.846349 144.971378,-37.846641 144.971536,-37.846825 144.971852,-37.847090 144.972897,-37.847824 144.973062,-37.847925 144.973217,-37.847992 144.973331,-37.848035 144.973552,-37.848088 144.973764,-37.848102 144.974022,-37.848094 144.974255,-37.848093 144.974481,-37.848086 144.974673,-37.848091 144.974837,-37.848123 144.975001,-37.848186 144.975113,-37.848236 144.975312,-37.848376 144.976467,-37.849153 144.976897,-37.849437 144.977107,-37.849636 144.977263,-37.849779 144.977433,-37.849992 144.977605,-37.850308 144.977777,-37.850704 144.978233,-37.851950 144.978506,-37.852742 144.978558,-37.852962 144.978587,-37.853073 144.978590,-37.853141 144.978518,-37.853171 144.978304,-37.853236 144.977276,-37.853564 144.976217,-37.853897 144.976135,-37.853915 144.976003,-37.853926 144.975842,-37.853917 144.975676,-37.853863 144.975508,-37.853774 144.975409,-37.853702 144.975314,-37.853585 144.974686,-37.852670 144.974306,-37.852184 144.974255,-37.852119 144.974202,-37.852081 144.974149,-37.852065 144.974058,-37.852062 144.973994,-37.852091 144.973312,-37.852701 144.973217,-37.852776 144.973115,-37.852823 144.972987,-37.852863 144.972873,-37.852884 144.972771,-37.852883 144.972649,-37.852864 144.972480,-37.852817 144.972355,-37.852747 144.972306,-37.852709 144.968644,-37.849757",
        "suzuka": "136.540283,34.843344 136.541609,34.842034 136.543160,34.840474 136.543302,34.840309 136.543381,34.840137 136.543422,34.839982 136.543419,34.839830 136.543396,34.839713 136.543215,34.839254 136.543129,34.839134 136.543004,34.839043 136.542899,34.838994 136.542710,34.838956 136.542538,34.838961 136.542349,34.839013 136.542173,34.839127 136.541994,34.839349 136.541079,34.840502 136.540906,34.840623 136.540757,34.840662 136.540532,34.840694 136.540059,34.840697 136.539821,34.840753 136.539653,34.840850 136.539526,34.840977 136.539466,34.841101 136.539253,34.841765 136.539164,34.841935 136.539022,34.842081 136.538857,34.842180 136.538649,34.842260 136.538436,34.842293 136.537886,34.842300 136.537632,34.842340 136.537458,34.842408 136.537278,34.842522 136.537146,34.842681 136.537065,34.842843 136.537028,34.842996 136.537030,34.843142 136.537064,34.843266 136.537334,34.843872 136.537375,34.843995 136.537382,34.844157 136.537353,34.844264 136.537282,34.844419 136.537176,34.844551 136.536973,34.844669 136.536726,34.844779 136.536433,34.844900 136.536175,34.844985 136.535983,34.845029 136.535713,34.845066 136.535407,34.845070 136.535166,34.845062 136.534965,34.845018 136.534802,34.844961 136.534548,34.844872 136.534281,34.844749 136.533974,34.844543 136.533734,34.844334 136.532725,34.843330 136.532673,34.843272 136.532512,34.843241 136.531038,34.843132 136.530943,34.843142 136.530842,34.843198 136.530801,34.843293 136.530783,34.843373 136.530559,34.844129 136.530260,34.845549 136.530203,34.845810 136.530189,34.845942 136.530205,34.846078 136.530237,34.846219 136.530305,34.846365 136.530382,34.846510 136.530620,34.846958 136.530645,34.847027 136.530627,34.847090 136.530582,34.847148 136.530505,34.847191 136.530416,34.847214 136.530330,34.847209 136.530232,34.847155 136.530151,34.847059 136.529804,34.846567 136.529522,34.846196 136.529338,34.845976 136.529186,34.845831 136.529055,34.845739 136.528830,34.845593 136.528593,34.845489 136.528345,34.845428 136.527913,34.845376 136.527504,34.845362 136.527196,34.845381 136.526829,34.845447 136.526427,34.845540 136.525977,34.845678 136.525693,34.845786 136.525444,34.845909 136.525214,34.846050 136.524971,34.846229 136.524720,34.846457 136.524554,34.846656 136.524405,34.846874 136.524037,34.847678 136.523840,34.848030 136.523740,34.848171 136.523604,34.848275 136.523426,34.848341 136.523213,34.848374 136.522958,34.848369 136.522722,34.848341 136.522491,34.848299 136.522266,34.848223 136.522082,34.848108 136.521971,34.847962 136.521928,34.847819 136.521941,34.847639 136.521991,34.847505 136.522064,34.847370 136.522189,34.847257 136.522436,34.847067 136.522745,34.846856 136.523047,34.846639 136.523430,34.846401 136.523868,34.846156 136.524316,34.845926 136.524817,34.845730 136.525265,34.845542 136.525725,34.845398 136.526472,34.845186 136.527294,34.844923 136.528289,34.844637 136.529276,34.844381 136.529959,34.844187 136.530842,34.843910 136.531044,34.843868 136.531245,34.843863 136.531458,34.843896 136.531665,34.843943 136.532038,34.844061 136.532381,34.844202 136.532669,34.844348 136.532967,34.844538 136.533524,34.844966 136.534287,34.845550 136.534499,34.845694 136.534650,34.845781 136.534788,34.845856 136.534886,34.845904 136.534939,34.845908 136.535009,34.845884 136.535181,34.845758 136.535305,34.845673 136.535406,34.845649 136.535501,34.845664 136.535613,34.845725 136.535797,34.845862 136.536004,34.845984 136.536235,34.846064 136.536517,34.846084 136.536780,34.846072 136.537058,34.846025 136.537336,34.845936 136.537572,34.845843 136.537868,34.845678 136.538134,34.845475 136.538407,34.845225 136.540283,34.843344",
        "shanghai": "121.218380,31.336835 121.217409,31.336627 121.217232,31.336613 121.217019,31.336613 121.216829,31.336665 121.216699,31.336712 121.216527,31.336806 121.216403,31.336901 121.216308,31.337009 121.216237,31.337136 121.216178,31.337264 121.216172,31.337400 121.216178,31.337556 121.216202,31.337674 121.216243,31.337787 121.216320,31.337886 121.216427,31.337971 121.216664,31.338060 121.216883,31.338060 121.217054,31.338004 121.217125,31.337938 121.217173,31.337867 121.217178,31.337768 121.217143,31.337627 121.217072,31.337415 121.217054,31.337325 121.217096,31.337235 121.217196,31.337141 121.217368,31.337085 121.217557,31.337118 121.217658,31.337174 121.217723,31.337268 121.217782,31.337363 121.217841,31.337490 121.217877,31.337631 121.217889,31.337792 121.217859,31.337928 121.217764,31.338079 121.217699,31.338173 121.217504,31.338376 121.216983,31.338852 121.216581,31.339300 121.216249,31.339606 121.215835,31.340007 121.215705,31.340196 121.215645,31.340332 121.215219,31.341402 121.215083,31.341723 121.214965,31.342039 121.214959,31.342119 121.215012,31.342185 121.215119,31.342223 121.215302,31.342194 121.215492,31.342086 121.215651,31.341973 121.215811,31.341827 121.216036,31.341629 121.216231,31.341384 121.216575,31.340870 121.217036,31.340177 121.217184,31.339984 121.217332,31.339833 121.217498,31.339696 121.217693,31.339606 121.217901,31.339540 121.218114,31.339503 121.218362,31.339503 121.218581,31.339540 121.218794,31.339606 121.219007,31.339720 121.219209,31.339861 121.219368,31.340021 121.219540,31.340337 121.219806,31.340818 121.219919,31.340964 121.220037,31.341063 121.220185,31.341138 121.220404,31.341219 121.220611,31.341233 121.220789,31.341219 121.220949,31.341167 121.221091,31.341087 121.221191,31.341016 121.221280,31.340931 121.221718,31.340205 121.221825,31.340106 121.221955,31.340073 121.222079,31.340092 121.222192,31.340130 121.222630,31.340625 121.222689,31.340724 121.222689,31.340813 121.222653,31.340903 121.221582,31.342458 121.220913,31.343382 121.220179,31.344419 121.220079,31.344447 121.219978,31.344424 121.219883,31.344353 121.219771,31.344245 121.219664,31.344132 121.219564,31.344075 121.219439,31.344042 121.219309,31.344061 121.219179,31.344160 121.219025,31.344306 121.218948,31.344424 121.218901,31.344532 121.218877,31.344693 121.218889,31.344839 121.218919,31.344980 121.218972,31.345112 121.219114,31.345272 121.219250,31.345362 121.219439,31.345433 121.219641,31.345470 121.219801,31.345484 121.219996,31.345475 121.220250,31.345423 121.220416,31.345362 121.220588,31.345282 121.220824,31.345093 121.221032,31.344843 121.223281,31.341902 121.224684,31.340092 121.225412,31.339149 121.226051,31.338296 121.226897,31.337217 121.227803,31.336085 121.227856,31.335986 121.227850,31.335892 121.227773,31.335826 121.227649,31.335835 121.227394,31.335939 121.227246,31.336029 121.227081,31.336132 121.225347,31.338155 121.225270,31.338192 121.225128,31.338202 121.222955,31.337763 121.218380,31.336835",
        "miami": "-80.237371,25.959092 -80.235319,25.957940 -80.235284,25.957855 -80.235299,25.957776 -80.235360,25.957671 -80.235797,25.957379 -80.235933,25.957247 -80.235978,25.957009 -80.235933,25.956757 -80.235976,25.956446 -80.236081,25.956247 -80.236477,25.955962 -80.236928,25.955822 -80.237221,25.955763 -80.237653,25.955754 -80.237992,25.955809 -80.238389,25.955969 -80.240403,25.957055 -80.240692,25.957212 -80.240840,25.957235 -80.241010,25.957247 -80.241180,25.957227 -80.241396,25.957166 -80.241578,25.957074 -80.241764,25.956939 -80.241958,25.956823 -80.242212,25.956785 -80.242441,25.956804 -80.242687,25.956911 -80.242918,25.957097 -80.243128,25.957284 -80.243364,25.957389 -80.243607,25.957433 -80.243900,25.957387 -80.244169,25.957311 -80.244395,25.957215 -80.244562,25.957076 -80.244721,25.956852 -80.244783,25.956614 -80.244776,25.956415 -80.244727,25.956281 -80.244646,25.956189 -80.244481,25.956108 -80.244282,25.956108 -80.244036,25.956157 -80.243761,25.956156 -80.243194,25.956048 -80.242156,25.955859 -80.241083,25.955887 -80.239445,25.955948 -80.238992,25.955819 -80.238432,25.955639 -80.237981,25.955496 -80.237375,25.955323 -80.236745,25.955228 -80.236112,25.955221 -80.235447,25.955319 -80.234840,25.955511 -80.233453,25.955966 -80.232648,25.956242 -80.232260,25.956397 -80.231268,25.956871 -80.230734,25.957178 -80.230627,25.957308 -80.230662,25.957416 -80.230759,25.957500 -80.231004,25.957633 -80.231175,25.957748 -80.231268,25.957916 -80.231288,25.958091 -80.231233,25.958304 -80.231101,25.958423 -80.230946,25.958479 -80.230487,25.958454 -80.230258,25.958482 -80.230157,25.958541 -80.230003,25.958676 -80.229764,25.959060 -80.229780,25.959144 -80.229896,25.959186 -80.230001,25.959256 -80.230005,25.959399 -80.229815,25.959950 -80.229830,25.960044 -80.229916,25.960107 -80.230394,25.960146 -80.237297,25.960366 -80.242801,25.960590 -80.242962,25.960552 -80.242996,25.960438 -80.242941,25.960296 -80.242750,25.960144 -80.242453,25.959941 -80.242134,25.959787 -80.241874,25.959728 -80.241645,25.959745 -80.241365,25.959836 -80.240712,25.960112 -80.240346,25.960200 -80.239896,25.960235 -80.239452,25.960179 -80.239033,25.960022 -80.237371,25.959092",
        "imola": "11.716701,44.344056 11.716291,44.344060 11.713733,44.344453 11.712820,44.344522 11.712288,44.344526 11.709619,44.344355 11.708308,44.344133 11.708145,44.344056 11.708067,44.343987 11.708044,44.343923 11.707948,44.343624 11.707877,44.343529 11.707714,44.343448 11.706508,44.343009 11.706328,44.342865 11.704382,44.339415 11.704359,44.339323 11.704362,44.339211 11.704568,44.338675 11.704568,44.338590 11.704501,44.338486 11.704426,44.338415 11.702122,44.337005 11.702056,44.336924 11.702032,44.336828 11.702061,44.336725 11.702146,44.336602 11.702256,44.336535 11.702381,44.336508 11.702573,44.336510 11.706288,44.336855 11.706711,44.336876 11.707336,44.336851 11.707789,44.336804 11.708406,44.336720 11.709039,44.336637 11.709367,44.336591 11.709574,44.336621 11.709731,44.336677 11.709934,44.336818 11.710138,44.337082 11.710451,44.337641 11.710524,44.337886 11.710547,44.338164 11.710486,44.338447 11.710033,44.339981 11.710039,44.340077 11.710103,44.340187 11.710367,44.340484 11.710712,44.340868 11.710813,44.340905 11.710947,44.340915 11.711040,44.340886 11.711551,44.340739 11.711708,44.340724 11.717065,44.340749 11.717134,44.340728 11.717201,44.340614 11.717251,44.340514 11.717309,44.340489 11.717422,44.340487 11.719561,44.341117 11.719831,44.341225 11.720722,44.341665 11.721232,44.341997 11.721726,44.342352 11.722932,44.343198 11.723176,44.343322 11.723441,44.343415 11.725019,44.343916 11.725138,44.343999 11.725155,44.344130 11.725123,44.344234 11.724647,44.344954 11.724536,44.345022 11.724414,44.345049 11.724243,44.345054 11.724106,44.345029 11.721985,44.344453 11.721232,44.344245 11.720822,44.344139 11.720465,44.344081 11.720224,44.344050 11.716701,44.344056",
        "monaco": "7.427191,43.739404 7.427171,43.739494 7.427199,43.739575 7.427271,43.739686 7.427339,43.739764 7.427551,43.739958 7.428628,43.741015 7.428703,43.741091 7.428814,43.741114 7.428949,43.741086 7.429043,43.741030 7.429111,43.740942 7.429125,43.740843 7.429128,43.740761 7.429139,43.740694 7.429195,43.740614 7.429260,43.740553 7.429381,43.740430 7.429463,43.740321 7.429495,43.740255 7.429536,43.740216 7.429601,43.740203 7.429676,43.740219 7.429732,43.740261 7.429749,43.740321 7.429712,43.740372 7.429617,43.740422 7.429336,43.740680 7.429296,43.740742 7.429295,43.740802 7.429317,43.740848 7.429347,43.740891 7.429479,43.740940 7.429683,43.740978 7.429794,43.741008 7.429908,43.741041 7.430066,43.741081 7.430238,43.741090 7.430329,43.741057 7.430363,43.740955 7.430331,43.740359 7.430204,43.739746 7.430072,43.739356 7.429925,43.739078 7.429673,43.738760 7.429383,43.738491 7.428963,43.738160 7.428362,43.737894 7.428004,43.737767 7.427314,43.737534 7.426850,43.737418 7.426165,43.737301 7.425724,43.737251 7.425490,43.737219 7.425450,43.737170 7.425447,43.737127 7.425433,43.737077 7.425403,43.737028 7.425304,43.737003 7.425164,43.736986 7.425009,43.737050 7.424924,43.737054 7.423690,43.736937 7.423077,43.736873 7.422513,43.736809 7.422357,43.736792 7.422253,43.736779 7.422178,43.736723 7.422060,43.736555 7.421960,43.736392 7.421880,43.736229 7.421845,43.736113 7.421808,43.735911 7.421805,43.735565 7.421810,43.735479 7.421845,43.735420 7.421915,43.735363 7.422070,43.735281 7.422174,43.735212 7.422219,43.735138 7.422237,43.735031 7.422413,43.734295 7.422458,43.734166 7.422472,43.734125 7.422468,43.734070 7.422423,43.734026 7.422324,43.733976 7.422225,43.733941 7.422202,43.733891 7.422221,43.733786 7.422334,43.733547 7.422437,43.733367 7.422542,43.733225 7.422722,43.733039 7.422948,43.732874 7.423114,43.732805 7.423300,43.732742 7.423393,43.732712 7.423440,43.732674 7.423494,43.732557 7.423468,43.732495 7.423384,43.732459 7.423011,43.732388 7.422803,43.732364 7.422666,43.732362 7.422544,43.732375 7.422467,43.732417 7.422420,43.732452 7.422418,43.732534 7.422400,43.732600 7.422364,43.732681 7.422154,43.732868 7.422000,43.733047 7.421880,43.733181 7.421753,43.733435 7.421472,43.734142 7.421395,43.734370 7.421341,43.734614 7.421271,43.734970 7.421216,43.735433 7.421216,43.735735 7.421234,43.735966 7.421269,43.736206 7.421331,43.736373 7.421401,43.736523 7.421435,43.736615 7.421452,43.736696 7.421444,43.736819 7.421441,43.736895 7.421475,43.736940 7.421562,43.736970 7.421774,43.737007 7.421963,43.737013 7.422222,43.737036 7.422583,43.737069 7.422903,43.737110 7.423717,43.737283 7.424172,43.737373 7.424589,43.737422 7.424875,43.737439 7.425098,43.737497 7.425743,43.737718 7.426026,43.737802 7.426439,43.737869 7.426784,43.737904 7.427113,43.737944 7.427298,43.737991 7.427523,43.738093 7.427718,43.738240 7.427828,43.738364 7.427877,43.738494 7.427869,43.738630 7.427837,43.738758 7.427767,43.738899 7.427674,43.739033 7.427528,43.739115 7.427388,43.739210 7.427320,43.739253 7.427257,43.739299 7.427191,43.739404",
        "villeneuve": "-73.523246,45.501816 -73.522944,45.500831 -73.522719,45.500105 -73.522594,45.499568 -73.522577,45.499125 -73.522772,45.497937 -73.522736,45.497795 -73.522600,45.497706 -73.522097,45.497550 -73.521997,45.497498 -73.521949,45.497395 -73.521967,45.497291 -73.522038,45.497187 -73.522174,45.497107 -73.522346,45.497060 -73.522571,45.497060 -73.522819,45.497098 -73.523411,45.497215 -73.523814,45.497310 -73.524198,45.497456 -73.524565,45.497626 -73.525412,45.498135 -73.525915,45.498465 -73.526010,45.498568 -73.526033,45.498653 -73.526027,45.498738 -73.525939,45.498927 -73.525909,45.499044 -73.525927,45.499139 -73.525986,45.499219 -73.526951,45.500044 -73.527122,45.500147 -73.527448,45.500308 -73.527643,45.500421 -73.527856,45.500619 -73.527975,45.500831 -73.528058,45.501048 -73.528087,45.501222 -73.528081,45.502509 -73.528081,45.502617 -73.528146,45.502702 -73.528265,45.502768 -73.528472,45.502801 -73.528750,45.502754 -73.528910,45.502740 -73.529105,45.502778 -73.529271,45.502853 -73.529389,45.502933 -73.529496,45.503032 -73.529561,45.503122 -73.529650,45.503301 -73.529727,45.503522 -73.529815,45.503796 -73.529827,45.504027 -73.529940,45.505012 -73.529928,45.505545 -73.529910,45.505974 -73.529857,45.506445 -73.529786,45.506817 -73.529715,45.507110 -73.529218,45.508514 -73.529135,45.508642 -73.529016,45.508693 -73.528892,45.508712 -73.528709,45.508722 -73.528567,45.508755 -73.528430,45.508811 -73.528282,45.508920 -73.528170,45.509047 -73.528069,45.509221 -73.527578,45.510621 -73.527383,45.511380 -73.527318,45.511913 -73.527288,45.512460 -73.527294,45.512639 -73.527324,45.512827 -73.527685,45.514072 -73.527697,45.514147 -73.527685,45.514213 -73.527602,45.514279 -73.527442,45.514298 -73.527341,45.514274 -73.527270,45.514218 -73.527247,45.514171 -73.527205,45.513893 -73.527146,45.513468 -73.527122,45.513327 -73.527045,45.513171 -73.526785,45.512799 -73.526554,45.512469 -73.525388,45.510357 -73.525252,45.510084 -73.523524,45.504286 -73.523453,45.504046 -73.523470,45.503966 -73.523547,45.503904 -73.523684,45.503867 -73.523772,45.503805 -73.523808,45.503735 -73.523802,45.503645 -73.523488,45.502641 -73.523246,45.501816",
        "catalunya": "2.261221,41.570034 2.259727,41.568259 2.258901,41.567264 2.258042,41.566249 2.257143,41.565168 2.256836,41.564803 2.256738,41.564721 2.256650,41.564663 2.256574,41.564637 2.256438,41.564624 2.256314,41.564630 2.256222,41.564648 2.256133,41.564684 2.255823,41.564832 2.255725,41.564865 2.255549,41.564894 2.255407,41.564894 2.255204,41.564861 2.255089,41.564807 2.254229,41.564326 2.254109,41.564281 2.253985,41.564247 2.253819,41.564205 2.253662,41.564187 2.253525,41.564187 2.253376,41.564193 2.253210,41.564209 2.253049,41.564248 2.252855,41.564320 2.252755,41.564375 2.252663,41.564435 2.252580,41.564491 2.252360,41.564707 2.252252,41.564874 2.252174,41.565060 2.252154,41.565191 2.252134,41.565347 2.252139,41.565512 2.252172,41.565687 2.252265,41.565965 2.252367,41.566189 2.252477,41.566365 2.252595,41.566504 2.254089,41.568282 2.254179,41.568345 2.254304,41.568400 2.254537,41.568443 2.254685,41.568430 2.254805,41.568403 2.254943,41.568345 2.255099,41.568251 2.255199,41.568166 2.255319,41.567986 2.255362,41.567850 2.255374,41.567639 2.255364,41.567513 2.255322,41.567371 2.255241,41.567232 2.255091,41.567017 2.254006,41.565748 2.253976,41.565662 2.253974,41.565587 2.254001,41.565497 2.254051,41.565435 2.254106,41.565383 2.254192,41.565338 2.254299,41.565310 2.254383,41.565299 2.254520,41.565319 2.254583,41.565338 2.256214,41.565890 2.256440,41.565995 2.256665,41.566124 2.256891,41.566284 2.257051,41.566429 2.257700,41.567191 2.257770,41.567305 2.257800,41.567384 2.257773,41.567509 2.257690,41.567621 2.257562,41.567710 2.257266,41.567841 2.257105,41.567939 2.257016,41.568014 2.256928,41.568110 2.256879,41.568175 2.256471,41.568903 2.256008,41.569723 2.255971,41.569864 2.255971,41.570008 2.255990,41.570119 2.256020,41.570226 2.256111,41.570350 2.256181,41.570434 2.256331,41.570557 2.256480,41.570644 2.261670,41.572636 2.261852,41.572713 2.261947,41.572789 2.261993,41.572862 2.262005,41.572950 2.261968,41.573048 2.261907,41.573126 2.261819,41.573190 2.261691,41.573263 2.261484,41.573331 2.261356,41.573354 2.261179,41.573372 2.261027,41.573377 2.260874,41.573370 2.260707,41.573338 2.260475,41.573254 2.260316,41.573185 2.260094,41.573039 2.259874,41.572921 2.259722,41.572870 2.259487,41.572857 2.259347,41.572880 2.259180,41.572944 2.259046,41.573028 2.258963,41.573126 2.258896,41.573236 2.258875,41.573357 2.258869,41.573414 2.258915,41.573574 2.258997,41.573688 2.259125,41.573781 2.260362,41.574543 2.260484,41.574620 2.260638,41.574688 2.260778,41.574725 2.260973,41.574748 2.261165,41.574752 2.261341,41.574725 2.261485,41.574679 2.261777,41.574540 2.262103,41.574383 2.262385,41.574237 2.262567,41.574158 2.263182,41.573866 2.263330,41.573788 2.263424,41.573714 2.263509,41.573628 2.263578,41.573529 2.263635,41.573397 2.263667,41.573274 2.263669,41.573097 2.263635,41.572938 2.263464,41.572685 2.261221,41.570034",
        "madring": "-3.616887,40.465178 -3.619097,40.464882 -3.619229,40.464821 -3.619250,40.464438 -3.619316,40.464377 -3.619673,40.464327 -3.620088,40.464278 -3.620452,40.464294 -3.620904,40.464438 -3.621225,40.464671 -3.622922,40.466741 -3.623840,40.467827 -3.624116,40.468257 -3.624284,40.468550 -3.624364,40.468728 -3.624554,40.469276 -3.624641,40.469864 -3.624612,40.470307 -3.624532,40.470784 -3.624313,40.471233 -3.624095,40.471510 -3.624007,40.471604 -3.624007,40.471681 -3.624131,40.471737 -3.624233,40.471814 -3.624218,40.471909 -3.624131,40.472003 -3.624080,40.472114 -3.624109,40.472335 -3.624262,40.472740 -3.624393,40.473017 -3.624583,40.473244 -3.624743,40.473410 -3.624830,40.473604 -3.625056,40.474303 -3.625180,40.474563 -3.625333,40.474690 -3.625340,40.474779 -3.625209,40.474857 -3.624976,40.474992 -3.624852,40.475148 -3.624852,40.475303 -3.624932,40.475491 -3.625297,40.476001 -3.625326,40.476142 -3.625340,40.477106 -3.625304,40.477483 -3.625158,40.477641 -3.624838,40.477829 -3.624481,40.478051 -3.624342,40.478262 -3.624350,40.478517 -3.624393,40.478669 -3.624830,40.479472 -3.624874,40.479738 -3.624845,40.480010 -3.624692,40.480254 -3.624459,40.480464 -3.624109,40.480597 -3.623730,40.480641 -3.623322,40.480625 -3.622922,40.480470 -3.622536,40.480209 -3.622303,40.479910 -3.622237,40.479561 -3.622266,40.479245 -3.622426,40.478913 -3.622667,40.478594 -3.622791,40.478439 -3.623993,40.477298 -3.624590,40.476599 -3.624641,40.476477 -3.624597,40.476306 -3.624342,40.476123 -3.623483,40.475666 -3.623133,40.475433 -3.622980,40.475239 -3.622907,40.475040 -3.622907,40.474050 -3.622864,40.473856 -3.622725,40.473629 -3.622521,40.473394 -3.622303,40.473211 -3.622004,40.473072 -3.621654,40.472984 -3.620044,40.472984 -3.619768,40.473078 -3.619484,40.473200 -3.619345,40.473228 -3.619221,40.473144 -3.618784,40.472646 -3.618238,40.471917 -3.618129,40.471734 -3.617990,40.471579 -3.617735,40.471457 -3.617488,40.471424 -3.616541,40.471518 -3.616089,40.471512 -3.615630,40.471391 -3.615324,40.471161 -3.615178,40.470950 -3.614654,40.468719 -3.614603,40.468445 -3.614537,40.468312 -3.614348,40.468295 -3.614071,40.468451 -3.613904,40.468484 -3.612782,40.468589 -3.612680,40.468506 -3.612461,40.467946 -3.612228,40.467212 -3.612010,40.466237 -3.611988,40.465982 -3.612170,40.465821 -3.612454,40.465771 -3.616887,40.465178",
        "red_bull_ring": "14.765119,47.220023 14.763977,47.219817 14.761148,47.219294 14.760953,47.219284 14.760823,47.219364 14.760604,47.219652 14.759911,47.220288 14.759159,47.221014 14.758568,47.221655 14.758029,47.222287 14.757147,47.223593 14.756904,47.223941 14.756531,47.224351 14.755957,47.224828 14.755004,47.225478 14.754122,47.226077 14.754069,47.226157 14.754075,47.226242 14.754176,47.226284 14.754407,47.226312 14.755129,47.226369 14.755851,47.226388 14.756597,47.226383 14.757307,47.226336 14.758130,47.226246 14.760645,47.225916 14.761793,47.225813 14.764273,47.225742 14.764475,47.225695 14.764599,47.225601 14.764646,47.225497 14.764634,47.225388 14.764569,47.225285 14.764321,47.225044 14.764125,47.224884 14.763764,47.224667 14.763368,47.224521 14.762888,47.224413 14.762367,47.224356 14.761823,47.224380 14.759710,47.224611 14.759426,47.224587 14.759195,47.224531 14.758994,47.224436 14.758816,47.224309 14.758704,47.224158 14.758644,47.223993 14.758633,47.223842 14.758668,47.223677 14.758733,47.223555 14.759757,47.222339 14.759929,47.222211 14.760201,47.222094 14.760515,47.222046 14.760817,47.222065 14.761136,47.222155 14.761332,47.222263 14.761533,47.222433 14.761722,47.222598 14.761924,47.222739 14.762166,47.222852 14.762450,47.222966 14.762847,47.223065 14.763261,47.223126 14.766540,47.223173 14.769062,47.223215 14.769328,47.223211 14.769588,47.223149 14.769802,47.223041 14.769973,47.222895 14.770103,47.222702 14.770618,47.221523 14.770648,47.221415 14.770618,47.221335 14.770559,47.221273 14.770358,47.221165 14.770092,47.221057 14.769748,47.220939 14.769358,47.220826 14.768896,47.220722 14.765119,47.220023",
        "silverstone": "-1.015349,52.078790 -1.012620,52.078936 -1.012135,52.078918 -1.011762,52.078842 -1.011519,52.078743 -1.011229,52.078536 -1.011046,52.078300 -1.010898,52.078003 -1.010690,52.077499 -1.010477,52.077004 -1.010353,52.076457 -1.010300,52.076113 -1.010229,52.075279 -1.010199,52.074567 -1.010152,52.074289 -1.009980,52.074029 -1.009655,52.073666 -1.009518,52.073459 -1.009524,52.073303 -1.009584,52.073120 -1.010045,52.072370 -1.010075,52.072068 -1.010004,52.071852 -1.009838,52.071668 -1.009382,52.071277 -1.009276,52.071097 -1.009264,52.070885 -1.009341,52.070692 -1.009619,52.070480 -1.009974,52.070324 -1.010460,52.070150 -1.010838,52.070013 -1.011105,52.069853 -1.011412,52.069537 -1.012016,52.068840 -1.015337,52.065083 -1.016426,52.064041 -1.016734,52.063786 -1.016982,52.063650 -1.017272,52.063560 -1.017574,52.063513 -1.017852,52.063527 -1.018160,52.063570 -1.018420,52.063640 -1.018651,52.063753 -1.018847,52.063933 -1.018906,52.064003 -1.019202,52.064399 -1.019533,52.064753 -1.019888,52.065045 -1.020131,52.065224 -1.020403,52.065408 -1.020883,52.065710 -1.021954,52.066497 -1.022061,52.066539 -1.022209,52.066549 -1.022356,52.066506 -1.022806,52.066256 -1.022960,52.066223 -1.023114,52.066233 -1.023244,52.066266 -1.023428,52.066374 -1.023623,52.066497 -1.023866,52.066695 -1.024043,52.066907 -1.024168,52.067124 -1.024274,52.067369 -1.024286,52.067468 -1.024256,52.067567 -1.024168,52.067661 -1.023955,52.067869 -1.020687,52.070489 -1.019953,52.071069 -1.019800,52.071178 -1.019533,52.071286 -1.019214,52.071333 -1.018953,52.071338 -1.018592,52.071319 -1.017586,52.071225 -1.017254,52.071201 -1.016911,52.071192 -1.016520,52.071225 -1.016165,52.071281 -1.015846,52.071390 -1.013762,52.072408 -1.013626,52.072464 -1.013460,52.072516 -1.013289,52.072526 -1.013159,52.072497 -1.013040,52.072431 -1.012969,52.072356 -1.012614,52.071592 -1.012507,52.071484 -1.012360,52.071418 -1.012188,52.071413 -1.011998,52.071465 -1.011880,52.071559 -1.011803,52.071658 -1.011655,52.071908 -1.011537,52.072120 -1.011448,52.072328 -1.011401,52.072530 -1.011371,52.072743 -1.011395,52.072964 -1.011466,52.073063 -1.011649,52.073190 -1.018403,52.076980 -1.018586,52.077051 -1.018841,52.077131 -1.019154,52.077159 -1.019480,52.077136 -1.019811,52.077037 -1.019930,52.076947 -1.020013,52.076815 -1.020149,52.076127 -1.020226,52.075986 -1.020391,52.075872 -1.020640,52.075797 -1.020912,52.075773 -1.021214,52.075821 -1.021427,52.075910 -1.021557,52.076014 -1.021658,52.076136 -1.021676,52.076268 -1.021634,52.076410 -1.021469,52.076641 -1.020599,52.077701 -1.020320,52.077904 -1.020048,52.078074 -1.019657,52.078281 -1.019338,52.078418 -1.018935,52.078522 -1.018586,52.078592 -1.017846,52.078649 -1.015349,52.078790",
        "hungaroring": "19.245888,47.580260 19.243226,47.581696 19.242439,47.582111 19.242368,47.582191 19.242326,47.582271 19.242338,47.582361 19.242391,47.582431 19.242468,47.582478 19.242569,47.582511 19.242717,47.582526 19.242936,47.582526 19.243546,47.582516 19.243954,47.582469 19.244327,47.582394 19.244718,47.582290 19.245014,47.582177 19.245238,47.582073 19.247411,47.580913 19.247570,47.580857 19.247724,47.580833 19.247878,47.580833 19.248003,47.580862 19.248139,47.580895 19.248245,47.580951 19.248334,47.581017 19.248393,47.581078 19.248446,47.581163 19.248464,47.581281 19.248458,47.581347 19.248411,47.581437 19.248370,47.581526 19.247748,47.582238 19.247683,47.582370 19.247671,47.582474 19.247707,47.582563 19.247754,47.582676 19.247813,47.582780 19.248500,47.583704 19.249719,47.585368 19.249938,47.585632 19.250193,47.585863 19.250512,47.586113 19.250577,47.586183 19.250625,47.586254 19.250636,47.586334 19.250601,47.586424 19.250045,47.587838 19.250033,47.587946 19.250050,47.588050 19.250092,47.588154 19.250157,47.588253 19.250275,47.588333 19.250417,47.588404 19.250565,47.588455 19.250713,47.588474 19.250897,47.588470 19.251074,47.588441 19.251288,47.588380 19.251530,47.588276 19.251702,47.588196 19.251903,47.588097 19.252116,47.587984 19.252383,47.587796 19.253519,47.586966 19.253572,47.586886 19.253590,47.586824 19.253584,47.586758 19.253525,47.586702 19.253430,47.586641 19.253353,47.586589 19.253324,47.586542 19.253330,47.586457 19.253359,47.586363 19.253773,47.585311 19.253862,47.585170 19.253927,47.585113 19.253992,47.585062 19.254081,47.585014 19.254188,47.584991 19.254389,47.584963 19.255247,47.584878 19.255425,47.584831 19.255537,47.584779 19.255632,47.584727 19.255715,47.584637 19.255744,47.584557 19.255780,47.584463 19.255780,47.584359 19.255750,47.584246 19.255537,47.583233 19.255531,47.583053 19.255549,47.582940 19.255596,47.582823 19.255662,47.582709 19.256502,47.581804 19.256585,47.581668 19.256603,47.581573 19.256609,47.581484 19.256591,47.581390 19.256561,47.581295 19.256502,47.581210 19.256407,47.581126 19.254963,47.580032 19.253679,47.579028 19.253241,47.578698 19.253134,47.578656 19.253034,47.578646 19.252939,47.578656 19.252856,47.578689 19.252773,47.578740 19.251897,47.579410 19.251755,47.579504 19.251086,47.579872 19.250968,47.579914 19.250850,47.579947 19.250707,47.579961 19.250583,47.579952 19.250417,47.579900 19.250317,47.579825 19.250246,47.579744 19.250204,47.579674 19.250193,47.579579 19.250210,47.579485 19.250269,47.579396 19.250346,47.579325 19.251666,47.578608 19.251909,47.578458 19.251980,47.578377 19.252033,47.578264 19.252057,47.578132 19.252039,47.578010 19.251980,47.577906 19.251909,47.577807 19.251797,47.577722 19.251613,47.577642 19.251424,47.577590 19.251217,47.577571 19.250998,47.577590 19.250802,47.577642 19.250619,47.577727 19.245888,47.580260",
        "spa": "5.965020,50.444251 5.963419,50.446033 5.963402,50.446113 5.963473,50.446184 5.963621,50.446217 5.963786,50.446188 5.964313,50.446019 5.965592,50.445628 5.966207,50.445387 5.966847,50.445085 5.967421,50.444779 5.967876,50.444463 5.970321,50.442606 5.970493,50.442502 5.970788,50.442385 5.971315,50.442168 5.971546,50.442022 5.971741,50.441824 5.971866,50.441644 5.971949,50.441442 5.972020,50.441069 5.972061,50.440937 5.972132,50.440815 5.972268,50.440655 5.973476,50.439424 5.974245,50.438642 5.974458,50.438350 5.974594,50.438133 5.974754,50.437784 5.975719,50.435639 5.977199,50.432382 5.977542,50.431599 5.977560,50.431472 5.977524,50.431331 5.977406,50.431218 5.977234,50.431123 5.977015,50.431048 5.976885,50.430968 5.976796,50.430874 5.976725,50.430732 5.976737,50.430591 5.977033,50.429747 5.977027,50.429601 5.976980,50.429469 5.976820,50.429323 5.976630,50.429224 5.973257,50.427739 5.973044,50.427682 5.972831,50.427678 5.972606,50.427720 5.972422,50.427805 5.972292,50.427927 5.972239,50.428050 5.972227,50.428182 5.972292,50.428305 5.972410,50.428432 5.972582,50.428521 5.974056,50.429101 5.974216,50.429205 5.974304,50.429309 5.974340,50.429431 5.974322,50.429582 5.973712,50.430723 5.973523,50.431189 5.973091,50.432627 5.972878,50.433452 5.972831,50.433593 5.972724,50.433744 5.972582,50.433867 5.972369,50.433999 5.972132,50.434098 5.971872,50.434164 5.971599,50.434192 5.970717,50.434230 5.970380,50.434206 5.970072,50.434150 5.969759,50.434065 5.969504,50.433956 5.969208,50.433782 5.969019,50.433608 5.968812,50.433358 5.967977,50.432028 5.967231,50.430845 5.967071,50.430661 5.966882,50.430534 5.966622,50.430440 5.966361,50.430393 5.966119,50.430388 5.965876,50.430421 5.965669,50.430482 5.965325,50.430624 5.965100,50.430685 5.964828,50.430713 5.964556,50.430694 5.964307,50.430643 5.964094,50.430548 5.963958,50.430440 5.963792,50.430294 5.962425,50.428927 5.962289,50.428847 5.962123,50.428790 5.961922,50.428762 5.961697,50.428771 5.961502,50.428828 5.960578,50.429257 5.960034,50.429511 5.959898,50.429624 5.959756,50.429761 5.959673,50.429893 5.959614,50.430049 5.959602,50.430209 5.959643,50.430402 5.959738,50.430567 5.959862,50.430779 5.960046,50.431100 5.960365,50.431463 5.960715,50.431779 5.961247,50.432160 5.962135,50.432712 5.962656,50.432971 5.963100,50.433136 5.965385,50.433895 5.965716,50.434027 5.966030,50.434183 5.966320,50.434357 5.966568,50.434546 5.966799,50.434744 5.967107,50.435106 5.967356,50.435455 5.967924,50.436261 5.968024,50.436436 5.968084,50.436624 5.968095,50.436860 5.968036,50.437072 5.967699,50.437624 5.967332,50.438232 5.966888,50.438991 5.966775,50.439273 5.966669,50.439608 5.966604,50.439919 5.966562,50.440183 5.966432,50.441404 5.966456,50.441484 5.966533,50.441541 5.966651,50.441560 5.966852,50.441541 5.967060,50.441541 5.967202,50.441560 5.967296,50.441626 5.967320,50.441701 5.967261,50.441800 5.966533,50.442559 5.965020,50.444251",
        "zandvoort": "4.540491,52.388408 4.542096,52.390776 4.542706,52.391645 4.542844,52.391741 4.543031,52.391795 4.543235,52.391811 4.543424,52.391787 4.543602,52.391713 4.543726,52.391620 4.543792,52.391504 4.543797,52.391375 4.543620,52.391124 4.543111,52.390368 4.542947,52.390016 4.542881,52.389649 4.542916,52.389305 4.542863,52.389165 4.542738,52.389071 4.542488,52.388947 4.542219,52.388882 4.541476,52.388705 4.541285,52.388617 4.541233,52.388487 4.541226,52.388370 4.541303,52.388251 4.541447,52.388166 4.541627,52.388121 4.541903,52.388125 4.543264,52.388390 4.543896,52.388462 4.544441,52.388473 4.544923,52.388451 4.545379,52.388404 4.545704,52.388343 4.546236,52.388274 4.546727,52.388248 4.547075,52.388292 4.547494,52.388359 4.547998,52.388514 4.548590,52.388750 4.548991,52.388866 4.549348,52.388929 4.549819,52.388961 4.550190,52.388956 4.551737,52.388898 4.552094,52.388848 4.552425,52.388747 4.552660,52.388624 4.552811,52.388493 4.552958,52.388343 4.553036,52.388170 4.553061,52.387987 4.553033,52.387808 4.552947,52.387626 4.552761,52.387428 4.552050,52.386836 4.551788,52.386573 4.551194,52.385790 4.550909,52.385729 4.550557,52.385704 4.550220,52.385714 4.549823,52.385755 4.549411,52.385841 4.548970,52.385970 4.548533,52.386160 4.548263,52.386343 4.548214,52.386455 4.548257,52.386573 4.548425,52.386721 4.548665,52.386815 4.549018,52.386894 4.549621,52.386952 4.550202,52.387041 4.550732,52.387165 4.551025,52.387291 4.551136,52.387442 4.551151,52.387607 4.551056,52.387771 4.550811,52.387920 4.550591,52.387967 4.549448,52.388052 4.548297,52.388050 4.547074,52.387960 4.546040,52.387801 4.545400,52.387678 4.544694,52.387518 4.544019,52.387343 4.543469,52.387144 4.543267,52.387091 4.543123,52.387108 4.542988,52.387222 4.542844,52.387388 4.542646,52.387463 4.542392,52.387469 4.542144,52.387398 4.542012,52.387289 4.541951,52.387172 4.542012,52.386934 4.542566,52.384960 4.542578,52.384828 4.542517,52.384693 4.542419,52.384579 4.542324,52.384506 4.542089,52.384409 4.541838,52.384374 4.540774,52.384363 4.540557,52.384370 4.540241,52.384400 4.539914,52.384465 4.539645,52.384540 4.539287,52.384712 4.539054,52.384902 4.538895,52.385065 4.538779,52.385285 4.538742,52.385478 4.538775,52.385793 4.538873,52.386017 4.540408,52.388290 4.540491,52.388408",
        "monza": "9.281223,45.618975 9.281692,45.622832 9.281905,45.624449 9.281928,45.624515 9.281994,45.624553 9.282076,45.624562 9.282177,45.624553 9.282272,45.624548 9.282360,45.624553 9.282420,45.624586 9.282467,45.624633 9.282479,45.624675 9.282479,45.624722 9.282147,45.625604 9.282100,45.625844 9.282082,45.626061 9.282106,45.626297 9.282230,45.627447 9.282278,45.627635 9.282337,45.627810 9.282426,45.627998 9.282544,45.628201 9.282680,45.628399 9.282881,45.628621 9.283088,45.628804 9.283367,45.629012 9.283669,45.629196 9.284006,45.629365 9.284367,45.629511 9.284775,45.629653 9.285184,45.629752 9.285634,45.629841 9.286143,45.629903 9.286664,45.629936 9.288694,45.630058 9.291180,45.630162 9.291328,45.630171 9.291405,45.630200 9.291470,45.630247 9.291552,45.630450 9.291588,45.630506 9.291647,45.630544 9.291748,45.630567 9.292085,45.630610 9.292452,45.630666 9.292973,45.630784 9.295299,45.631331 9.295500,45.631364 9.295690,45.631364 9.295873,45.631340 9.296003,45.631303 9.296128,45.631251 9.296246,45.631194 9.296394,45.631081 9.296477,45.630992 9.296536,45.630883 9.296566,45.630761 9.296666,45.629988 9.296856,45.628668 9.296850,45.628550 9.296820,45.628474 9.296773,45.628408 9.296696,45.628361 9.296554,45.628295 9.295033,45.627720 9.293796,45.627235 9.293026,45.626938 9.292653,45.626787 9.292233,45.626580 9.291931,45.626419 9.291671,45.626259 9.290321,45.625448 9.289363,45.624840 9.287338,45.623596 9.286119,45.622846 9.285953,45.622728 9.285888,45.622653 9.285876,45.622578 9.285876,45.622488 9.285918,45.622290 9.285930,45.622182 9.285930,45.622026 9.285912,45.621941 9.285864,45.621833 9.285793,45.621706 9.285675,45.621578 9.285515,45.621446 9.285332,45.621338 9.285184,45.621258 9.285107,45.621196 9.285048,45.621112 9.284994,45.620956 9.284870,45.620244 9.284740,45.619485 9.283734,45.612679 9.283692,45.612434 9.283651,45.612320 9.283568,45.612203 9.283455,45.612108 9.283325,45.612023 9.283142,45.611939 9.282941,45.611887 9.282710,45.611858 9.282514,45.611868 9.282331,45.611896 9.282118,45.611953 9.281911,45.612019 9.281757,45.612094 9.281573,45.612193 9.281366,45.612349 9.281224,45.612490 9.281100,45.612641 9.280993,45.612820 9.280893,45.613018 9.280816,45.613221 9.280780,45.613395 9.280739,45.613659 9.280733,45.613923 9.280727,45.614173 9.280709,45.614668 9.280697,45.615102 9.280709,45.615573 9.280786,45.616190 9.281076,45.618142 9.281223,45.618975",
        "baku": "49.853247,40.372688 49.855023,40.373268 49.855117,40.373325 49.855177,40.373409 49.855189,40.373490 49.855159,40.373607 49.854693,40.374371 49.854188,40.375220 49.853685,40.376092 49.853602,40.376134 49.853496,40.376148 49.851797,40.375630 49.849719,40.375017 49.846884,40.374046 49.844440,40.373193 49.844230,40.373102 49.844188,40.372906 49.845096,40.371215 49.845087,40.371103 49.844467,40.370887 49.843241,40.370488 49.842408,40.370106 49.841935,40.369878 49.841731,40.369687 49.841736,40.369485 49.841859,40.369244 49.841817,40.369132 49.841660,40.369013 49.840066,40.368088 49.838947,40.367432 49.838477,40.367168 49.838321,40.367075 49.838174,40.367071 49.838053,40.367183 49.837442,40.368517 49.837345,40.368726 49.837243,40.368755 49.837091,40.368716 49.836893,40.368800 49.836732,40.368858 49.836434,40.368845 49.836255,40.368863 49.836168,40.368917 49.836123,40.369052 49.836011,40.369317 49.835893,40.369447 49.835721,40.369434 49.835016,40.369241 49.834382,40.369045 49.832977,40.368541 49.831946,40.368068 49.831690,40.367920 49.831539,40.367693 49.831265,40.366983 49.830942,40.366120 49.830927,40.365957 49.831065,40.364172 49.831051,40.364003 49.831108,40.363913 49.833478,40.362964 49.833894,40.362815 49.834357,40.362639 49.834674,40.362541 49.834840,40.362570 49.834993,40.362747 49.835303,40.363179 49.835635,40.363656 49.835947,40.364110 49.836032,40.364197 49.837749,40.365388 49.837995,40.365562 49.838142,40.365825 49.838331,40.366720 49.838393,40.366915 49.838530,40.367067 49.838823,40.367233 49.841165,40.368612 49.841595,40.368850 49.841856,40.368962 49.842622,40.369232 49.844282,40.369770 49.845881,40.370304 49.847461,40.370818 49.848684,40.371218 49.851442,40.372113 49.853247,40.372688",
        "sepang": "101.735641,2.760529 101.732942,2.760307 101.732818,2.760317 101.732706,2.760373 101.732629,2.760454 101.732587,2.760564 101.732582,2.760688 101.732627,2.760818 101.732732,2.760916 101.732874,2.760961 101.733040,2.760928 101.733348,2.760818 101.733451,2.760835 101.733538,2.760921 101.733566,2.761026 101.733538,2.761164 101.733446,2.761304 101.733236,2.761561 101.733147,2.761718 101.733089,2.761904 101.733061,2.762091 101.733061,2.762303 101.733112,2.762825 101.733194,2.763070 101.733323,2.763320 101.733453,2.763481 101.733653,2.763662 101.733863,2.763800 101.734083,2.763881 101.735319,2.764284 101.736244,2.764648 101.736863,2.764916 101.737262,2.765097 101.737400,2.765153 101.737503,2.765149 101.737592,2.765093 101.737624,2.764981 101.737796,2.764022 101.737901,2.763528 101.738049,2.762929 101.738157,2.762698 101.738278,2.762533 101.738486,2.762367 101.738692,2.762257 101.738897,2.762206 101.739098,2.762197 101.739327,2.762232 101.739561,2.762323 101.739727,2.762442 101.740051,2.762789 101.740210,2.762885 101.740460,2.762971 101.740673,2.762978 101.740883,2.762950 101.741053,2.762880 101.741205,2.762759 101.743020,2.760691 101.743030,2.760590 101.742988,2.760475 101.742679,2.759782 101.742586,2.759717 101.742476,2.759691 101.740819,2.759595 101.739263,2.759413 101.738410,2.759273 101.738329,2.759207 101.738303,2.759098 101.738375,2.758976 101.738983,2.758640 101.739116,2.758506 101.739209,2.758308 101.739256,2.758102 101.739249,2.757808 101.739209,2.757561 101.739154,2.757320 101.739009,2.757012 101.738792,2.756697 101.738673,2.756622 101.738559,2.756603 101.738430,2.756627 101.738327,2.756694 101.736426,2.758259 101.736293,2.758308 101.736122,2.758318 101.735935,2.758271 101.735242,2.757916 101.735057,2.757858 101.734837,2.757828 101.734644,2.757830 101.734284,2.757895 101.734039,2.757996 101.733880,2.758122 101.733667,2.758402 101.733592,2.758612 101.733581,2.758740 101.733670,2.758884 101.733861,2.758963 101.741400,2.760348 101.741508,2.760443 101.741587,2.760625 101.741547,2.760777 101.741410,2.760919 101.741185,2.760954 101.735641,2.760529",
        "marina_bay": "103.864144,1.291728 103.864400,1.289773 103.864425,1.289520 103.864400,1.289395 103.864331,1.289286 103.864014,1.288802 103.863957,1.288723 103.863897,1.288694 103.863821,1.288685 103.863647,1.288694 103.862844,1.288738 103.861606,1.288870 103.861449,1.288911 103.861350,1.288971 103.861272,1.289056 103.861207,1.289226 103.861198,1.289394 103.861203,1.289494 103.861171,1.289546 103.860998,1.289558 103.860819,1.289562 103.859906,1.289614 103.857335,1.289751 103.857024,1.289788 103.856806,1.289847 103.856582,1.289958 103.855670,1.290759 103.855280,1.291092 103.855215,1.291144 103.855122,1.291159 103.855006,1.291138 103.854919,1.291080 103.854862,1.291024 103.854697,1.290522 103.854610,1.290146 103.854392,1.289008 103.853943,1.286718 103.853918,1.286670 103.853885,1.286628 103.853823,1.286583 103.853749,1.286566 103.853658,1.286568 103.853616,1.286585 103.853511,1.286718 103.853406,1.286867 103.853328,1.287036 103.853244,1.287119 103.852848,1.287436 103.852651,1.287618 103.852528,1.287737 103.852452,1.287844 103.852375,1.288105 103.852386,1.288227 103.852408,1.288320 103.852462,1.288428 103.852434,1.288496 103.852334,1.288530 103.852150,1.288593 103.851992,1.288694 103.851798,1.288830 103.851648,1.288962 103.851594,1.289073 103.851569,1.289229 103.851563,1.289366 103.851715,1.289625 103.852328,1.290722 103.853117,1.292139 103.853257,1.292395 103.853388,1.292516 103.853442,1.292560 103.853622,1.292596 103.853781,1.292498 103.853982,1.292358 103.854809,1.291491 103.854883,1.291453 103.854944,1.291468 103.855001,1.291576 103.855327,1.292214 103.855763,1.292952 103.855843,1.293071 103.855920,1.293099 103.856059,1.293037 103.856139,1.292990 103.858459,1.291648 103.858838,1.291503 103.859101,1.291454 103.862373,1.291261 103.862500,1.291286 103.862665,1.291363 103.862801,1.291459 103.862888,1.291618 103.862910,1.291769 103.862885,1.292128 103.862791,1.292616 103.862507,1.293404 103.862430,1.293572 103.862378,1.293711 103.862350,1.293881 103.862350,1.294099 103.862398,1.294584 103.862481,1.294775 103.862595,1.294890 103.862691,1.294899 103.862778,1.294876 103.862874,1.294765 103.862926,1.294697 103.862976,1.294628 103.863066,1.294552 103.863273,1.294450 103.863447,1.294402 103.863665,1.294423 103.863777,1.294378 103.863834,1.294298 103.863867,1.294170 103.863955,1.293094 103.864144,1.291728",
        "americas": "-97.639651,30.131760 -97.637935,30.130577 -97.637461,30.130290 -97.637094,30.130101 -97.636958,30.130045 -97.636905,30.130031 -97.636846,30.130040 -97.636793,30.130068 -97.636757,30.130115 -97.636739,30.130158 -97.636745,30.130210 -97.637118,30.131138 -97.637284,30.131567 -97.637313,30.131699 -97.637319,30.131812 -97.637313,30.131944 -97.637284,30.132067 -97.637231,30.132222 -97.637148,30.132354 -97.637059,30.132472 -97.636935,30.132595 -97.636799,30.132680 -97.636615,30.132779 -97.635615,30.133316 -97.635206,30.133538 -97.635118,30.133613 -97.635041,30.133703 -97.634976,30.133778 -97.634922,30.133882 -97.634881,30.133971 -97.634774,30.134230 -97.634703,30.134315 -97.634614,30.134414 -97.634496,30.134480 -97.634401,30.134523 -97.634165,30.134603 -97.633981,30.134683 -97.633875,30.134754 -97.633809,30.134824 -97.633750,30.134919 -97.633727,30.135032 -97.633691,30.135225 -97.633673,30.135348 -97.633638,30.135484 -97.633590,30.135583 -97.633531,30.135678 -97.633454,30.135772 -97.633371,30.135857 -97.633247,30.135951 -97.633105,30.136041 -97.632951,30.136116 -97.632786,30.136177 -97.632643,30.136206 -97.632525,30.136210 -97.632430,30.136206 -97.632276,30.136168 -97.631294,30.135777 -97.631199,30.135744 -97.631099,30.135744 -97.631022,30.135772 -97.630826,30.135876 -97.630596,30.136036 -97.630430,30.136182 -97.630264,30.136375 -97.630140,30.136502 -97.630027,30.136578 -97.629903,30.136625 -97.629808,30.136644 -97.629672,30.136644 -97.629518,30.136606 -97.629400,30.136550 -97.629305,30.136469 -97.629252,30.136413 -97.629199,30.136342 -97.629151,30.136262 -97.629080,30.136196 -97.628997,30.136168 -97.628915,30.136168 -97.627145,30.136507 -97.627032,30.136540 -97.626961,30.136573 -97.626908,30.136616 -97.625872,30.137704 -97.624961,30.138657 -97.624612,30.139043 -97.624469,30.139269 -97.624458,30.139326 -97.624475,30.139378 -97.624517,30.139406 -97.624570,30.139439 -97.624629,30.139453 -97.624694,30.139449 -97.624783,30.139430 -97.626677,30.138906 -97.627997,30.138586 -97.629453,30.138280 -97.631193,30.137978 -97.632282,30.137822 -97.633289,30.137695 -97.636254,30.137412 -97.636585,30.137360 -97.636627,30.137337 -97.636645,30.137290 -97.636639,30.137252 -97.636597,30.137200 -97.636402,30.137012 -97.635727,30.136210 -97.635431,30.135795 -97.635413,30.135734 -97.635431,30.135645 -97.635473,30.135583 -97.635550,30.135536 -97.635615,30.135522 -97.635739,30.135508 -97.636289,30.135546 -97.636343,30.135569 -97.636390,30.135607 -97.636437,30.135654 -97.636479,30.135720 -97.636591,30.135984 -97.636639,30.136088 -97.636716,30.136182 -97.637077,30.136502 -97.637130,30.136540 -97.637195,30.136564 -97.637260,30.136573 -97.637615,30.136601 -97.637686,30.136597 -97.637728,30.136573 -97.637769,30.136531 -97.637787,30.136474 -97.637763,30.136408 -97.637077,30.135385 -97.636799,30.134933 -97.636775,30.134810 -97.636781,30.134688 -97.636804,30.134589 -97.636834,30.134490 -97.636911,30.134306 -97.637018,30.134103 -97.637089,30.134023 -97.637207,30.133948 -97.637343,30.133891 -97.637905,30.133670 -97.638018,30.133646 -97.638130,30.133641 -97.638337,30.133655 -97.638533,30.133679 -97.638722,30.133731 -97.638929,30.133802 -97.639113,30.133896 -97.639237,30.133976 -97.639320,30.134098 -97.639965,30.134881 -97.640468,30.135428 -97.640533,30.135484 -97.640610,30.135513 -97.640711,30.135531 -97.640800,30.135527 -97.640924,30.135498 -97.641072,30.135456 -97.641196,30.135414 -97.643274,30.134626 -97.643392,30.134556 -97.643439,30.134490 -97.643463,30.134419 -97.643439,30.134367 -97.643392,30.134320 -97.643333,30.134273 -97.642244,30.133514 -97.639651,30.131760",
        "rodriguez": "-99.094338,19.406226 -99.090925,19.405779 -99.089818,19.405642 -99.088652,19.405543 -99.088090,19.405477 -99.086640,19.405284 -99.084113,19.404930 -99.083592,19.404831 -99.083503,19.404798 -99.083456,19.404760 -99.083432,19.404699 -99.083426,19.404643 -99.083521,19.404053 -99.083509,19.404001 -99.083479,19.403954 -99.083213,19.403818 -99.083136,19.403780 -99.083095,19.403719 -99.083095,19.403662 -99.083148,19.403294 -99.083231,19.402964 -99.083361,19.402644 -99.083509,19.402356 -99.084669,19.400499 -99.086060,19.398439 -99.086149,19.398298 -99.086161,19.398213 -99.086143,19.398142 -99.086101,19.398090 -99.085687,19.397850 -99.085646,19.397812 -99.085640,19.397751 -99.085669,19.397699 -99.085740,19.397638 -99.086516,19.397086 -99.086593,19.397053 -99.086658,19.397044 -99.086717,19.397063 -99.086859,19.397148 -99.086883,19.397204 -99.086883,19.397317 -99.086528,19.399929 -99.086533,19.400009 -99.086569,19.400084 -99.086622,19.400146 -99.086705,19.400202 -99.087119,19.400443 -99.087267,19.400570 -99.087356,19.400655 -99.087445,19.400815 -99.087540,19.401051 -99.087634,19.401192 -99.087741,19.401291 -99.087859,19.401362 -99.088019,19.401428 -99.089298,19.401612 -99.089440,19.401654 -99.089528,19.401725 -99.089570,19.401772 -99.089605,19.401838 -99.089771,19.402323 -99.089824,19.402418 -99.089907,19.402507 -99.090114,19.402625 -99.091061,19.403106 -99.091334,19.403214 -99.091730,19.403304 -99.094903,19.403738 -99.094968,19.403761 -99.095003,19.403799 -99.095033,19.403860 -99.095039,19.403940 -99.095092,19.404709 -99.095157,19.405241 -99.095181,19.405302 -99.095228,19.405345 -99.095293,19.405373 -99.095376,19.405364 -99.095465,19.405288 -99.095578,19.405128 -99.095643,19.405081 -99.095720,19.405053 -99.095808,19.405057 -99.095909,19.405100 -99.096027,19.405152 -99.096140,19.405185 -99.096678,19.405241 -99.096767,19.405269 -99.096809,19.405302 -99.096844,19.405364 -99.096850,19.405425 -99.096815,19.405571 -99.096738,19.405764 -99.096637,19.405925 -99.096489,19.406118 -99.096317,19.406250 -99.096098,19.406354 -99.095897,19.406405 -99.095702,19.406410 -99.095418,19.406377 -99.094338,19.406226",
        "interlagos": "-46.699905,-23.703744 -46.699329,-23.705785 -46.699268,-23.706000 -46.699207,-23.706124 -46.699069,-23.706312 -46.698998,-23.706365 -46.698896,-23.706403 -46.698795,-23.706404 -46.698684,-23.706383 -46.698626,-23.706355 -46.698446,-23.706203 -46.698271,-23.706025 -46.698202,-23.705978 -46.698112,-23.705949 -46.698021,-23.705944 -46.697889,-23.705983 -46.697609,-23.706140 -46.697387,-23.706224 -46.697222,-23.706263 -46.697071,-23.706281 -46.696933,-23.706288 -46.696730,-23.706266 -46.696575,-23.706235 -46.696384,-23.706172 -46.696205,-23.706077 -46.696028,-23.705950 -46.695885,-23.705812 -46.695772,-23.705665 -46.695688,-23.705527 -46.695618,-23.705372 -46.695344,-23.704543 -46.695228,-23.704127 -46.695030,-23.703421 -46.694788,-23.702519 -46.694363,-23.701041 -46.694210,-23.700508 -46.694102,-23.700134 -46.694052,-23.699960 -46.694033,-23.699850 -46.694045,-23.699747 -46.694073,-23.699677 -46.694134,-23.699594 -46.694244,-23.699524 -46.694372,-23.699475 -46.694557,-23.699440 -46.695110,-23.699340 -46.695326,-23.699318 -46.695460,-23.699327 -46.695624,-23.699348 -46.695779,-23.699390 -46.695916,-23.699464 -46.696046,-23.699534 -46.696176,-23.699632 -46.696301,-23.699759 -46.696472,-23.699958 -46.697034,-23.700653 -46.697364,-23.701081 -46.697645,-23.701447 -46.697953,-23.701817 -46.698115,-23.702023 -46.698240,-23.702178 -46.698327,-23.702266 -46.698424,-23.702321 -46.698562,-23.702366 -46.698714,-23.702384 -46.698942,-23.702379 -46.699094,-23.702356 -46.699215,-23.702321 -46.699323,-23.702276 -46.699508,-23.702184 -46.699600,-23.702109 -46.699661,-23.702035 -46.699720,-23.701928 -46.699765,-23.701783 -46.699821,-23.701569 -46.699867,-23.701373 -46.699929,-23.701013 -46.699941,-23.700864 -46.699938,-23.700713 -46.699899,-23.700598 -46.699836,-23.700540 -46.699792,-23.700519 -46.699737,-23.700502 -46.699662,-23.700494 -46.699583,-23.700512 -46.699500,-23.700542 -46.699276,-23.700698 -46.699186,-23.700747 -46.699116,-23.700774 -46.699041,-23.700788 -46.698972,-23.700793 -46.698896,-23.700784 -46.698792,-23.700749 -46.698669,-23.700656 -46.698600,-23.700562 -46.698563,-23.700459 -46.698557,-23.700371 -46.698572,-23.700269 -46.698614,-23.700189 -46.698710,-23.700060 -46.698797,-23.699980 -46.699104,-23.699705 -46.699262,-23.699539 -46.699371,-23.699391 -46.699450,-23.699193 -46.699511,-23.698947 -46.699539,-23.698798 -46.699554,-23.698664 -46.699544,-23.698554 -46.699497,-23.698479 -46.699458,-23.698434 -46.699395,-23.698415 -46.699343,-23.698403 -46.699276,-23.698413 -46.699198,-23.698442 -46.698823,-23.698833 -46.698499,-23.699161 -46.698443,-23.699203 -46.698322,-23.699280 -46.698211,-23.699325 -46.698119,-23.699350 -46.698006,-23.699367 -46.697901,-23.699378 -46.697780,-23.699379 -46.697590,-23.699354 -46.697445,-23.699311 -46.697291,-23.699230 -46.697135,-23.699114 -46.697048,-23.699009 -46.696955,-23.698891 -46.696706,-23.698532 -46.696431,-23.698110 -46.696120,-23.697649 -46.696100,-23.697595 -46.696095,-23.697531 -46.696114,-23.697468 -46.696150,-23.697400 -46.696219,-23.697341 -46.696382,-23.697263 -46.696619,-23.697184 -46.697100,-23.697018 -46.697194,-23.696995 -46.697314,-23.696978 -46.697556,-23.697002 -46.697768,-23.697035 -46.698232,-23.697126 -46.698386,-23.697174 -46.698692,-23.697291 -46.698843,-23.697352 -46.699203,-23.697530 -46.699346,-23.697619 -46.699468,-23.697719 -46.699592,-23.697824 -46.699693,-23.697933 -46.699783,-23.698061 -46.699865,-23.698224 -46.699931,-23.698398 -46.700035,-23.698753 -46.700148,-23.699200 -46.700223,-23.699621 -46.700352,-23.700070 -46.700435,-23.700408 -46.700507,-23.700642 -46.700531,-23.700812 -46.700536,-23.701043 -46.700522,-23.701317 -46.700489,-23.701522 -46.700433,-23.701761 -46.700336,-23.702105 -46.700053,-23.703195 -46.699905,-23.703744",
        "vegas": "-115.161202,36.109904 -115.160589,36.110461 -115.160459,36.110578 -115.160366,36.110705 -115.160335,36.110856 -115.160414,36.110992 -115.160543,36.111079 -115.160775,36.111150 -115.160996,36.111179 -115.161209,36.111169 -115.161408,36.111121 -115.161844,36.110909 -115.162247,36.110586 -115.162402,36.110503 -115.162741,36.110442 -115.162924,36.110445 -115.163255,36.110535 -115.163438,36.110617 -115.163608,36.110734 -115.163890,36.111042 -115.164004,36.111303 -115.164082,36.119035 -115.164023,36.119152 -115.163908,36.119211 -115.161934,36.119181 -115.161342,36.119184 -115.161033,36.119242 -115.160908,36.119329 -115.160559,36.119604 -115.160402,36.119783 -115.160282,36.119976 -115.160195,36.120145 -115.160143,36.120365 -115.160107,36.120627 -115.160117,36.120781 -115.160225,36.120836 -115.160511,36.120862 -115.160611,36.120913 -115.160697,36.121020 -115.160731,36.121187 -115.160715,36.121309 -115.160438,36.121696 -115.160390,36.121799 -115.160274,36.121977 -115.160316,36.122164 -115.160541,36.122284 -115.160959,36.122322 -115.164089,36.122386 -115.165245,36.122522 -115.165627,36.122671 -115.166049,36.123022 -115.166411,36.123607 -115.166965,36.124659 -115.167321,36.124962 -115.167690,36.125167 -115.168065,36.125279 -115.168652,36.125432 -115.169318,36.125540 -115.169409,36.125522 -115.169496,36.125468 -115.169564,36.125284 -115.169633,36.125158 -115.170324,36.124067 -115.170754,36.123418 -115.170978,36.123089 -115.171208,36.122772 -115.171605,36.122215 -115.172013,36.121466 -115.172229,36.120900 -115.172466,36.120249 -115.172625,36.119783 -115.172744,36.119319 -115.172839,36.118849 -115.172940,36.118160 -115.172965,36.117758 -115.172991,36.117279 -115.172980,36.115982 -115.172974,36.115241 -115.172971,36.114679 -115.173104,36.111742 -115.173144,36.110235 -115.173145,36.109483 -115.173181,36.108577 -115.173118,36.108504 -115.173032,36.108480 -115.172826,36.108483 -115.172674,36.108436 -115.172332,36.108159 -115.172033,36.108021 -115.171635,36.107958 -115.169902,36.107928 -115.167635,36.107950 -115.165770,36.107941 -115.164859,36.107951 -115.164113,36.108035 -115.163333,36.108155 -115.163130,36.108230 -115.162966,36.108313 -115.162835,36.108413 -115.161202,36.109904",
        "losail": "51.449681,25.489077 51.448139,25.491625 51.447534,25.492614 51.447494,25.492799 51.447520,25.492991 51.447597,25.493140 51.447718,25.493249 51.447904,25.493348 51.448117,25.493378 51.448318,25.493345 51.449857,25.492502 51.450004,25.492465 51.450198,25.492459 51.450421,25.492518 51.450601,25.492670 51.450704,25.492836 51.450729,25.493004 51.450694,25.494215 51.450716,25.494380 51.450771,25.494522 51.450845,25.494658 51.450951,25.494770 51.453146,25.496966 51.453267,25.497055 51.453454,25.497102 51.453634,25.497115 51.453817,25.497072 51.453960,25.496996 51.454612,25.496434 51.454685,25.496315 51.454718,25.496152 51.454711,25.496010 51.454667,25.495871 51.454572,25.495746 51.453146,25.494332 51.453084,25.494229 51.453080,25.494117 51.453113,25.494018 51.453183,25.493945 51.453286,25.493886 51.453428,25.493869 51.453527,25.493895 51.453656,25.493948 51.456147,25.494848 51.456310,25.494864 51.456511,25.494838 51.456680,25.494769 51.456812,25.494649 51.456893,25.494497 51.456925,25.494347 51.456922,25.494215 51.456874,25.494089 51.456772,25.493943 51.456687,25.493871 51.456493,25.493728 51.456277,25.493504 51.456097,25.493279 51.455947,25.493039 51.455826,25.492758 51.455757,25.492566 51.455683,25.492229 51.455621,25.492085 51.455515,25.491963 51.455401,25.491886 51.455248,25.491824 51.453832,25.491513 51.453708,25.491447 51.453613,25.491371 51.453558,25.491245 51.453536,25.491123 51.453561,25.490939 51.453715,25.490757 51.453979,25.490516 51.454386,25.490236 51.454811,25.490018 51.455243,25.489879 51.455675,25.489796 51.456097,25.489763 51.456558,25.489803 51.458674,25.490015 51.458868,25.489978 51.459092,25.489882 51.459264,25.489763 51.459425,25.489565 51.459916,25.488741 51.459956,25.488599 51.459956,25.488470 51.459934,25.488335 51.459832,25.488163 51.459070,25.487053 51.458974,25.486970 51.458832,25.486911 51.458685,25.486871 51.458487,25.486878 51.456054,25.487321 51.455881,25.487321 51.455709,25.487275 51.455563,25.487185 51.455460,25.487070 51.453766,25.484096 51.453630,25.483954 51.453476,25.483868 51.453253,25.483835 51.453084,25.483852 51.452919,25.483915 51.452751,25.484047 51.449681,25.489077",
        "yas_marina": "54.605463,24.469970 54.607830,24.470262 54.607955,24.470300 54.608049,24.470389 54.608114,24.470512 54.608126,24.470634 54.608091,24.470762 54.607712,24.472228 54.607647,24.472388 54.607558,24.472506 54.607410,24.472619 54.607286,24.472675 54.606615,24.472865 54.606392,24.472968 54.606226,24.473071 54.606076,24.473200 54.605963,24.473321 54.605879,24.473422 54.605777,24.473644 54.605740,24.473813 54.605737,24.473997 54.605778,24.474215 54.605854,24.474444 54.606021,24.475027 54.606080,24.475459 54.606086,24.475766 54.606056,24.476032 54.605871,24.477400 54.605748,24.478262 54.605724,24.478362 54.605701,24.478443 54.605630,24.478526 54.605509,24.478617 54.605436,24.478640 54.605352,24.478648 54.605272,24.478636 54.605186,24.478605 54.605122,24.478546 54.605083,24.478491 54.605034,24.478399 54.604887,24.478001 54.604747,24.477425 54.603563,24.474212 54.603101,24.472968 54.602845,24.472274 54.602653,24.471736 54.602453,24.471068 54.602030,24.469838 54.601627,24.468730 54.601580,24.468622 54.601568,24.468541 54.601580,24.468494 54.601625,24.468447 54.601727,24.468444 54.602104,24.468485 54.602187,24.468485 54.602254,24.468412 54.602468,24.467672 54.602512,24.467533 54.602647,24.467226 54.602770,24.467006 54.603035,24.466655 54.603337,24.466335 54.603717,24.466038 54.605328,24.464881 54.605695,24.464610 54.605984,24.464422 54.606370,24.464195 54.606701,24.464021 54.607236,24.463786 54.607725,24.463586 54.608452,24.463273 54.608763,24.463159 54.608938,24.463158 54.609123,24.463192 54.609292,24.463281 54.609382,24.463360 54.609442,24.463438 54.609502,24.463553 54.609536,24.463665 54.609556,24.463769 54.609540,24.463941 54.609502,24.464066 54.609448,24.464187 54.609369,24.464295 54.609257,24.464393 54.609118,24.464478 54.608971,24.464537 54.608757,24.464565 54.607061,24.464689 54.606852,24.464714 54.606762,24.464732 54.606667,24.464763 54.605756,24.465281 54.605664,24.465344 54.605602,24.465416 54.605536,24.465570 54.605324,24.466473 54.605338,24.466544 54.605387,24.466592 54.605461,24.466611 54.606217,24.466714 54.606306,24.466748 54.606363,24.466775 54.606423,24.466831 54.606483,24.466934 54.606497,24.467061 54.606499,24.467686 54.606444,24.467793 54.606376,24.467857 54.606273,24.467893 54.606132,24.467921 54.606009,24.467936 54.605845,24.467941 54.605683,24.467930 54.604105,24.467709 54.603969,24.467700 54.603796,24.467706 54.603627,24.467733 54.603511,24.467768 54.603434,24.467832 54.603354,24.467910 54.602921,24.468626 54.602697,24.468955 54.602650,24.469052 54.602617,24.469181 54.602606,24.469291 54.602604,24.469423 54.602628,24.469513 54.602686,24.469578 54.602758,24.469611 54.602923,24.469638 54.605463,24.469970"
    ]
}

// MARK: - F1 Track Map

struct F1TrackMapView: View {
    let circuitId: String          // z.B. "yas_marina", "monaco"
    let livePositions: [OpenF1LivePosition]  // Dots drauf zeichnen (leer = nur Strecke)
    let f1Red = Color(red: 0.9, green: 0.1, blue: 0.1)

    // Position eines Fahrers (0…1) auf dem Pfad interpoliert (nach Streckenlaenge)
    private func positionOnTrack(_ progress: Double, points: [CGPoint]) -> CGPoint {
        guard points.count >= 2 else { return points.first ?? .zero }
        let lengths = zip(points, points.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }
        var rest = CGFloat(progress) * lengths.reduce(0, +)
        for (i, length) in lengths.enumerated() {
            if rest <= length, length > 0 {
                let t = rest / length
                let p0 = points[i], p1 = points[i + 1]
                return CGPoint(x: p0.x + (p1.x - p0.x) * t, y: p0.y + (p1.y - p0.y) * t)
            }
            rest -= length
        }
        return points[points.count - 1]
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
        let outline = KF1TrackData.outline(for: circuitId)

        VStack(spacing: 4) {
            GeometryReader { geo in
                let points = KF1TrackData.fit(outline, in: geo.size, padding: 14)
                let track = Path { path in
                    guard let first = points.first else { return }
                    path.move(to: first)
                    for pt in points.dropFirst() { path.addLine(to: pt) }
                    path.closeSubpath()
                }

                ZStack {
                    if points.isEmpty {
                        Text("Kein Streckenprofil verfügbar")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.5))
                            .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    } else {
                        // Strecken-Pfad (Hintergrund dunkel)
                        track.stroke(Color.white.opacity(0.12),
                                     style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                        // Strecke selbst (roter Rand)
                        track.stroke(f1Red.opacity(0.8),
                                     style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))

                        // Fahrer-Dots (wenn live)
                        let total = Double(livePositions.count)
                        ForEach(Array(livePositions.prefix(20).enumerated()), id: \.offset) { idx, driver in
                            let pt = positionOnTrack(Double(idx) / total, points: points)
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
                            .position(x: pt.x, y: pt.y)
                        }
                    }
                }
            }
            .aspectRatio(1.6, contentMode: .fit)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityLabel("Streckenprofil")

            if !outline.isEmpty {
                Text("Streckendaten © Tomislav Bacinger (MIT)")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.35))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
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

// MARK: - Startampel / Reaktionstest

@MainActor
final class KReaktionsTest: ObservableObject {
    enum Phase: Equatable {
        case bereit
        case lichter        // Lichter gehen an, noch nicht druecken
        case los            // alle Lichter aus: jetzt druecken
        case ergebnis(Int)  // Reaktionszeit in ms
        case fehlstart
    }

    // Schneller als 100 ms gilt als geraten
    private static let minimumMs = 100
    private static let bestKey = "kompass.zentrale.reaction.best.v1"
    private static let recentKey = "kompass.zentrale.reaction.recent.v1"

    @Published private(set) var phase: Phase = .bereit
    @Published private(set) var lit = 0
    @Published private(set) var best = 0       // 0 = noch keine Zeit
    @Published private(set) var recent: [Int] = []

    private var sequence: Task<Void, Never>?
    private var goTime: TimeInterval = 0
    private var finishedAt: TimeInterval = 0

    init() { loadScores() }

    func loadScores() {
        best = UserDefaults.standard.integer(forKey: Self.bestKey)
        recent = UserDefaults.standard.array(forKey: Self.recentKey) as? [Int] ?? []
    }

    func press(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        switch phase {
        case .lichter:
            falseStart(now)
        case .los:
            let ms = Int(((now - goTime) * 1000).rounded())
            if ms < Self.minimumMs {
                falseStart(now)
            } else {
                finishedAt = now
                phase = .ergebnis(ms)
                save(ms)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        case .bereit, .ergebnis, .fehlstart:
            // Kurze Sperre, damit ein Doppeltipp nicht sofort neu startet
            if now - finishedAt > 0.6 { start() }
        }
    }

    // Abbruch, z.B. wenn die App in den Hintergrund geht
    func cancel() {
        sequence?.cancel()
        sequence = nil
        if phase == .lichter || phase == .los {
            lit = 0
            phase = .bereit
        }
    }

    private func start() {
        sequence?.cancel()
        lit = 0
        phase = .lichter
        sequence = Task { [weak self] in
            for i in 1...5 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                self?.lit = i
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            }
            let pause = Double.random(in: 0.2...3.0)
            try? await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000))
            if Task.isCancelled { return }
            self?.lightsOut()
        }
    }

    private func lightsOut() {
        lit = 0
        goTime = ProcessInfo.processInfo.systemUptime
        phase = .los
    }

    private func falseStart(_ now: TimeInterval) {
        sequence?.cancel()
        sequence = nil
        finishedAt = now
        phase = .fehlstart
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    private func save(_ ms: Int) {
        if best == 0 || ms < best { best = ms }
        recent = Array(([ms] + recent).prefix(5))
        UserDefaults.standard.set(best, forKey: Self.bestKey)
        UserDefaults.standard.set(recent, forKey: Self.recentKey)
    }
}

// Reagiert schon beim Aufsetzen des Fingers (nicht erst beim Loslassen)
struct KTouchDownButton: UIViewRepresentable {
    let label: String
    let action: () -> Void

    final class Coordinator {
        var action: () -> Void = {}
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .custom)
        let coordinator = context.coordinator
        button.addAction(UIAction { _ in coordinator.action() }, for: .touchDown)
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.action = action
        button.accessibilityLabel = label
    }
}

struct KStartLights: View {
    let lit: Int
    let size: CGFloat
    private let f1Red = Color(red: 0.9, green: 0.1, blue: 0.1)

    var body: some View {
        HStack(spacing: size * 0.35) {
            ForEach(1...5, id: \.self) { i in
                Circle()
                    .fill(lit >= i ? f1Red : Color.gray.opacity(0.25))
                    .frame(width: size, height: size)
                    .overlay(Circle().stroke(f1Red.opacity(0.4), lineWidth: 1))
                    .shadow(color: lit >= i ? f1Red.opacity(0.6) : .clear, radius: 6)
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color.black.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct StartAmpel: View {
    let style: K2Style
    @State private var showGame = false
    @AppStorage("kompass.zentrale.reaction.best.v1") private var best = 0

    private let f1Red = Color(red: 0.9, green: 0.1, blue: 0.1)

    var body: some View {
        Button {
            showGame = true
        } label: {
            VStack(spacing: 6) {
                KStartLights(lit: 5, size: 26)
                Text("Reaktionstest starten")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(f1Red)
                if best > 0 {
                    Text("Bestzeit: \(best) ms")
                        .font(.caption)
                        .foregroundStyle(style.secondaryInk)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(KR1PressStyle())
        .fullScreenCover(isPresented: $showGame) {
            KReaktionsTestScreen()
        }
    }
}

struct KReaktionsTestScreen: View {
    @StateObject private var game = KReaktionsTest()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    private let f1Red = Color(red: 0.9, green: 0.1, blue: 0.1)

    private var running: Bool { game.phase == .lichter || game.phase == .los }

    private var headline: String {
        switch game.phase {
        case .bereit: return "Bereit?"
        case .lichter, .los: return "Warte, bis alle Lichter aus sind"
        case .ergebnis(let ms): return "\(ms) ms"
        case .fehlstart: return "Fehlstart!"
        }
    }

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Button("Schließen") { dismiss() }
                    .foregroundStyle(.white)
                Spacer()
            }

            Spacer(minLength: 0)

            KStartLights(lit: game.lit, size: 44)
                .accessibilityLabel("\(game.lit) von 5 Lichtern an")

            Text(headline)
                .font(.system(size: running || game.phase == .bereit ? 18 : 48, weight: .black, design: .rounded))
                .foregroundStyle(game.phase == .fehlstart ? f1Red : .white)
                .multilineTextAlignment(.center)
                .frame(minHeight: 64)

            VStack(spacing: 6) {
                Text(game.best > 0 ? "Bestzeit: \(game.best) ms" : "Noch keine Bestzeit")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                if !game.recent.isEmpty {
                    Text("Letzte Versuche: " + game.recent.map { "\($0)" }.joined(separator: " · "))
                        .font(.caption)
                        .multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(.white.opacity(0.7))

            Spacer(minLength: 0)

            Text(running ? "LOS" : "START")
                .font(.system(size: 44, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 200)
                .background(f1Red, in: RoundedRectangle(cornerRadius: 32))
                .accessibilityHidden(true)
                .overlay(KTouchDownButton(label: running ? "Los" : "Start") { game.press() })
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .onDisappear { game.cancel() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { game.cancel() }
        }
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
                        Text("\(vm.predictedWinner) · \(vm.predictionStatus)")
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
