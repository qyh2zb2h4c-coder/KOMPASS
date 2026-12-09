import SwiftUI

// 2.0: Die Zentrale ist eine eigene Welt. Beim Wechsel gehen fuenf Startampeln an und
// aus, dann fegt ein roter Streifen ueber den Bildschirm. F1 im Rennstil, FCN im
// Club-Stil, beides ohne offizielle Logos. Daten kommen wie bisher aus KZentraleVM.

private let f1Red = nColor(0xE10600)
private let carbon = nColor(0x0B0B0E)
private let panel = nColor(0x16161B)
private let panelLine = nColor(0x24242B)
private let grey = nColor(0xA8A8B4)
private let clubRed = nColor(0x9B1B30)
private let clubDark = nColor(0x2A070D)
private let clubPink = nColor(0xF2B8C2)

// MARK: - Startampel (Zentrale und Morgen)

struct NStartLights: View {
    var title: String = "ZENTRALE"
    var subtitle: String = "Lichter aus. Freizeit an."
    var wipe: Bool = true
    var stay: Bool = false
    let finished: () -> Void
    @State private var lit = 0
    @State private var out = false
    @State private var sweep: CGFloat = -1.4
    @State private var showTitle = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                carbon
                HStack(spacing: 12) {
                    ForEach(0..<5, id: \.self) { i in
                        Circle()
                            .fill(!out && i < lit ? nColor(0xFF1E1E) : nColor(0x2A0A0A))
                            .overlay(Circle().strokeBorder(Color.black, lineWidth: 3))
                            .shadow(color: !out && i < lit ? nColor(0xFF1E1E).opacity(0.8) : .clear, radius: 12)
                            .frame(width: 46, height: 46)
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 16)
                .background(panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(panelLine))
                .offset(y: -40)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay {
                if wipe {
                    LinearGradient(colors: [f1Red, nColor(0x9E0400)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: geo.size.width * 1.6, height: geo.size.height * 1.4)
                        .rotationEffect(.degrees(-18))
                        .offset(x: sweep * geo.size.width)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                VStack(spacing: 8) {
                    Text(title).font(.system(size: 54, weight: .black).width(.expanded)).italic()
                        .lineLimit(1).minimumScaleFactor(0.4)
                    Text(subtitle).font(.system(size: 15, weight: .bold)).foregroundStyle(nColor(0xFFD5D2))
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .frame(width: geo.size.width)
                .opacity(showTitle ? 1 : 0)
                .offset(y: showTitle ? 40 : 56)
            }
            .clipped()
        }
        .ignoresSafeArea()
        .accessibilityElement()
        .accessibilityLabel(title)
        .task { await run() }
        .onTapGesture { finished() }
    }

    private func run() async {
        for i in 1...5 {
            try? await Task.sleep(for: .milliseconds(i == 1 ? 120 : 260))
            lit = i
            NSound.shared.play(.light)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        try? await Task.sleep(for: .milliseconds(420))
        out = true
        NSound.shared.play(.go)
        NHaptic.heavy()
        if wipe {
            withAnimation(.timingCurve(0.7, 0, 0.2, 1, duration: 0.5)) { sweep = 0 }
            try? await Task.sleep(for: .milliseconds(300))
        }
        withAnimation(.easeOut(duration: 0.35)) { showTitle = true }
        try? await Task.sleep(for: .milliseconds(650))
        if !stay { finished() }
    }
}

// MARK: - Zentrale

struct NZentraleHub: View {
    @StateObject private var vm = KZentraleVM()
    @Environment(\.scenePhase) private var scenePhase
    let back: () -> Void
    var startPage: String? = nil
    @State private var reaction = false
    @State private var links = false
    @State private var showF1 = false
    @State private var showFCN = false
    @State private var goal: NGoalRef?
    @StateObject private var clock = NZenClock()
    @EnvironmentObject private var state: AppState
    @State private var titleTaps = 0
    @State private var confetti = 0
    @State private var egg: String?
    private let darkStyle = K2Style(dark: true, theme: "Mitternacht")

    /// Tore des FCN im laufenden Spiel, sonst nil.
    private var fcnGoals: Int? {
        guard let live = vm.fcnLiveMatch, live.isLive else { return nil }
        return NClub.isFCN(live.homeTeam) ? live.homeGoals : live.awayGoals
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Text("ZENTRALE").font(.system(size: 26, weight: .black).width(.expanded)).italic().foregroundStyle(.white)
                        .onTapGesture { easterTap() }
                    Spacer()
                    HStack(spacing: 7) {
                        Circle().fill(nColor(0xFF8000)).frame(width: 8, height: 8).shadow(color: nColor(0xFF8000), radius: 5)
                        Text(clock.label).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                    }
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(Color.white.opacity(0.07), in: Capsule())
                    .overlay(Capsule().strokeBorder(panelLine))
                }
                Text(egg ?? NZenSpruch.today).font(.system(size: 14)).foregroundStyle(nColor(0x9A9AA6))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentTransition(.opacity)
                Button(action: back) {
                    HStack {
                        Text("Zurück zum Anker").font(.system(size: 16, weight: .bold))
                        Spacer()
                        Image(systemName: "arrow.right").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 40, height: 40).background(nColor(0x16181D), in: Circle())
                    }
                    .foregroundStyle(nColor(0x16181D))
                    .padding(.leading, 18).padding(.trailing, 6).frame(height: 52)
                    .background(Color.white, in: Capsule())
                }
                .buttonStyle(NPressStyle())
                Button { showF1 = true } label: { f1Card }.buttonStyle(.plain)
                Button { showFCN = true } label: { fcnCard }.buttonStyle(.plain)
                HStack(spacing: 10) {
                    Button { reaction = true } label: { tile("Reaktionstest", "Startampel schlagen") }
                    Button { links = true } label: { tile("Schnellzugriff", "Deine Links") }
                }
                .buttonStyle(.plain)
                NZentraleExtras(startPage: startPage).id("zenExtras")
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .onAppear { if startPage == "z-unten" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { proxy.scrollTo("zenExtras", anchor: .top) } } }
        }
        .background(carbon.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task {
            await vm.load()
            NZentraleCache.store(fcn: vm.nextFCNMatch, f1: vm.f1CircuitInfo)
            if !Task.isCancelled { vm.startLivePolling() }
        }
        .onChange(of: fcnGoals) { old, new in
            // 2.4: Torjubel nur bei einem neuen FCN-Tor waehrend des Spiels
            guard let old, let new, new > old, let live = vm.fcnLiveMatch else { return }
            goal = NGoalRef(score: "\(NClub.short(live.homeTeam)) \(live.homeGoals):\(live.awayGoals) \(NClub.short(live.awayTeam))")
        }
        .fullScreenCover(item: $goal) { ref in
            NGoalCelebration(score: ref.score) { goal = nil }
        }
        .overlay { NConfetti(trigger: confetti).ignoresSafeArea() }
        .onAppear { clock.begin() }
        .onDisappear { vm.stopLivePolling(); clock.stop() }
        .onReceive(NotificationCenter.default.publisher(for: .nShake)) { _ in
            confetti += 1; NHaptic.success()
            withAnimation { egg = ["Geschüttelt, nicht gerührt.", "Konfetti-Alarm!", "Und nochmal!"].randomElement() }
        }
        .sheet(isPresented: $clock.guardShown) {
            NZenGuardSheet(timeUp: true, back: { clock.guardShown = false; back() }, more: { clock.extend() })
                .environmentObject(state)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { vm.startLivePolling() } else if phase == .background { vm.stopLivePolling() }
        }
        .navigationDestination(isPresented: $showF1) { NF1Screen(vm: vm) }
        .navigationDestination(isPresented: $showFCN) { NFCNScreen(vm: vm) }
        .onAppear {
            if startPage == "f1" { showF1 = true }
            if startPage == "fcn" { showFCN = true }
            if startPage == "tor" { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { goal = NGoalRef(score: "FCN 2:1 Fürth") } }
        }
        .fullScreenCover(isPresented: $reaction) { KReaktionsTestScreen() }
        .sheet(isPresented: $links) {
            NavigationStack {
                ScrollView { LinksPanel(style: darkStyle).padding(16) }
                    .background(carbon.ignoresSafeArea())
                    .navigationTitle("Schnellzugriff")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { links = false } } }
            }
            .preferredColorScheme(.dark)
        }
    }

    private func easterTap() {
        titleTaps += 1
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if titleTaps % 7 == 0 {
            confetti += 1
            NZenSieg.play()
            withAnimation { egg = ["Du hast das Geheimnis gefunden. Es ist: Konfetti.", "7 Mal getippt. Respekt, Ausdauer!", "Boxenfunk: Alles im grünen Bereich."].randomElement() }
        }
    }

    private var f1Card: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [nColor(0x1A1A1F), nColor(0x0E0E11)], startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { i in
                    Rectangle().fill(f1Red.opacity(0.9 - Double(i) * 0.25)).frame(width: 8).rotationEffect(.degrees(20)).scaleEffect(y: 1.4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .padding(.trailing, 18)
            VStack(alignment: .leading, spacing: 6) {
                Text("FORMEL 1").font(.system(size: 13, weight: .bold)).tracking(1).foregroundStyle(nColor(0xFF4D45))
                Text((vm.f1CircuitInfo?.name ?? "Nächstes Rennen").uppercased())
                    .font(.system(size: 30, weight: .black).width(.condensed)).italic().foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.6)
                Text(nextF1Line).font(.system(size: 15, weight: .bold)).foregroundStyle(nColor(0xC8C8D2))
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Circle().fill(f1Red).frame(width: 9, height: 9)
                    Text("Live-Timing und Strecke").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                }
            }
            .padding(20)
        }
        .frame(height: 206)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(nColor(0x2A2A31)))
    }

    private var nextF1Line: String {
        if let event = vm.nextF1Event { return event.type.label.capitalized + " " + event.countdownText }
        if let start = vm.f1CircuitInfo?.raceStart { return "Rennen " + NFormat.relativeDay(start) + ", " + NFormat.time(start) }
        return vm.isLoadingF1 ? "Lädt …" : "Termine folgen"
    }

    private var fcnCard: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [clubRed, nColor(0x5A0E1B), nColor(0x1A0508)], startPoint: .topLeading, endPoint: .bottomTrailing)
            NClubStripes().frame(height: 6).frame(maxHeight: .infinity, alignment: .top)
            if let match = vm.nextFCNMatch, !(vm.fcnLiveMatch?.isLive ?? false) {
                // 2.4: Die beiden Trikots schweben rechts in der Karte
                NJerseyDuel(home: match.homeTeam, away: match.awayTeam, kickoff: nil, compact: true)
                    .frame(width: 170)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(.trailing, 10)
                    .opacity(0.95)
                    .allowsHitTesting(false)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("DER CLUB").font(.system(size: 14, weight: .bold).width(.condensed)).tracking(2).foregroundStyle(nColor(0xF2D9DD))
                Text(fcnHeadline).font(.system(size: 34, weight: .heavy).width(.compressed)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.6)
                Text(fcnDateLine).font(.system(size: 16, weight: .semibold).width(.condensed)).foregroundStyle(nColor(0xF2D9DD))
                Spacer(minLength: 0)
                Text(vm.fcnPosition.map { "Tabelle: Platz \($0)" } ?? "Tabelle")
                    .font(.system(size: 17, weight: .bold).width(.condensed)).foregroundStyle(.white)
            }
            .padding(20)
            .padding(.trailing, vm.nextFCNMatch != nil && !(vm.fcnLiveMatch?.isLive ?? false) ? 130 : 0)
        }
        .frame(height: 206)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(nColor(0x7A1424)))
    }

    private var fcnHeadline: String {
        if let live = vm.fcnLiveMatch, live.isLive { return "\(NClub.short(live.homeTeam)) \(live.homeGoals):\(live.awayGoals) \(NClub.short(live.awayTeam))" }
        if let match = vm.nextFCNMatch { return "\(NClub.short(match.homeTeam)) – \(NClub.short(match.awayTeam))" }
        if let event = vm.nextFCNEvent { return event.title }
        return vm.isLoadingFCN ? "Lädt …" : "1. FC Nürnberg"
    }
    private var fcnDateLine: String {
        if let live = vm.fcnLiveMatch, live.isLive { return "LIVE, \(live.matchMinute). Minute" }
        if let match = vm.nextFCNMatch { return NFormat.relativeDay(match.date) + ", " + NFormat.time(match.date) + ", \(match.matchDay). Spieltag" }
        if let event = vm.nextFCNEvent { return event.countdownText }
        return "2. Bundesliga"
    }

    private func tile(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
            Text(subtitle).font(.system(size: 12)).foregroundStyle(nColor(0x9A9AA6))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(panelLine))
    }
}

enum NClub {
    static func isFCN(_ name: String) -> Bool { name.contains("Nürnberg") || name.contains("Nuernberg") || name == "FCN" || name.contains("1. FC N") }
    static func short(_ name: String) -> String {
        if isFCN(name) { return "FCN" }
        let cleaned = name.replacingOccurrences(of: "1. FC ", with: "").replacingOccurrences(of: "SV ", with: "")
            .replacingOccurrences(of: "FC ", with: "").replacingOccurrences(of: "SC ", with: "")
        return cleaned.count > 14 ? String(cleaned.prefix(13)) + "." : cleaned
    }
}

struct NClubStripes: View {
    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(0..<Int(geo.size.width / 20) + 1, id: \.self) { i in
                    Rectangle().fill(i % 2 == 0 ? Color.black : nColor(0xB01E36)).frame(width: 20)
                }
            }
        }
        .clipped()
    }
}

// MARK: - Formel 1

struct NF1Screen: View {
    @ObservedObject var vm: KZentraleVM
    @Environment(\.dismiss) private var dismiss
    @State private var live = false
    @State private var reaction = false
    @State private var standings = false
    private let darkStyle = K2Style(dark: true, theme: "Mitternacht")

    private var weekend: [KZentraleEvent] {
        guard let start = vm.f1CircuitInfo?.raceStart ?? vm.nextF1Event?.date else { return [] }
        return vm.calendarEvents.filter {
            [KZentraleEventType.f1Race, .f1Quali, .f1Sprint, .f1Practice].contains($0.type) && abs($0.date.timeIntervalSince(start)) < 4 * 86_400
        }.sorted { $0.date < $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 40, height: 40).background(panel, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(panelLine))
                    }
                    .accessibilityLabel("Zurück zur Zentrale")
                    Spacer()
                    Text("RENNWOCHENENDE").font(.system(size: 13, weight: .bold)).tracking(1).foregroundStyle(nColor(0xFF4D45))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text((vm.f1CircuitInfo?.name ?? "Formel 1").uppercased())
                        .font(.system(size: 36, weight: .black).width(.condensed)).italic().foregroundStyle(.white)
                        .lineLimit(2).minimumScaleFactor(0.6)
                    if let info = vm.f1CircuitInfo {
                        Text("\(info.locality), \(info.country) · \(info.laps) Runden · \(info.length)")
                            .font(.system(size: 14, weight: .bold)).foregroundStyle(grey)
                    }
                }
                if !weekend.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(weekend) { event in
                                let next = event.id == weekend.first(where: { $0.isUpcoming || $0.isLive })?.id
                                VStack(spacing: 2) {
                                    Text(event.type.label.capitalized).font(.system(size: 13, weight: .bold))
                                    Text(event.isPast ? "fertig" : (event.isLive ? "LIVE" : NFormat.relativeDay(event.date) + " " + NFormat.time(event.date)))
                                        .font(.system(size: 11)).foregroundStyle(next ? nColor(0xFFE1DF) : nColor(0x8A8A96))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(next ? f1Red : panel, in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                }
                if let info = vm.f1CircuitInfo {
                    F1TrackMapView(circuitId: info.circuitId, livePositions: vm.f1LivePositions)
                        .frame(height: 170)
                        .padding(10)
                        .background(nColor(0x121216), in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(panelLine))
                }
                Button { live = true } label: {
                    HStack(spacing: 8) {
                        Circle().fill(.white).frame(width: 9, height: 9)
                        Text("LIVE-TIMING").font(.system(size: 18, weight: .black).width(.expanded)).italic()
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 52)
                    .background(f1Red, in: RoundedRectangle(cornerRadius: 14))
                }
                if let race = vm.f1LastRace {
                    Text("LETZTES RENNEN · \(race.race.uppercased())").font(.system(size: 13, weight: .bold)).tracking(1).foregroundStyle(grey).padding(.top, 4)
                    VStack(spacing: 0) {
                        ForEach(race.results.prefix(3)) { result in
                            HStack {
                                Text("\(result.position)").font(.system(size: 18, weight: .black)).italic()
                                    .foregroundStyle(result.position == 1 ? nColor(0xFF4D45) : .white).frame(width: 30, alignment: .leading)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(result.driverName).font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                                    Text(result.team).font(.system(size: 12)).foregroundStyle(grey)
                                }
                                Spacer()
                                Text(result.time).font(.system(size: 14, weight: .bold)).foregroundStyle(grey)
                            }
                            .padding(.vertical, 10)
                            Divider().overlay(nColor(0x222228))
                        }
                    }
                }
                if !vm.f1Standings.isEmpty {
                    F1StandingsCard(standings: vm.f1Standings, style: darkStyle, expanded: $standings)
                }
                HStack(spacing: 10) {
                    Button { vm.showPredictionSheet = true } label: { tile("Tippspiel") }
                    Button { reaction = true } label: { tile("Startampel-Test") }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .background(carbon.ignoresSafeArea())
        .overlay(alignment: .top) { f1Red.frame(height: 4).ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .task { if vm.f1CircuitInfo == nil || vm.f1LastRace == nil { await vm.loadF1() } }
        .onAppear { vm.startLivePolling() }
        .overlay { NConfetti(trigger: confetti).ignoresSafeArea() }
        .onAppear { clock.begin() }
        .onDisappear { vm.stopLivePolling(); clock.stop() }
        .onReceive(NotificationCenter.default.publisher(for: .nShake)) { _ in
            confetti += 1; NHaptic.success()
            withAnimation { egg = ["Geschüttelt, nicht gerührt.", "Konfetti-Alarm!", "Und nochmal!"].randomElement() }
        }
        .sheet(isPresented: $clock.guardShown) {
            NZenGuardSheet(timeUp: true, back: { clock.guardShown = false; back() }, more: { clock.extend() })
                .environmentObject(state)
        }
        .fullScreenCover(isPresented: $live) { KF1LiveScreen() }
        .fullScreenCover(isPresented: $reaction) { KReaktionsTestScreen() }
        .sheet(isPresented: $vm.showPredictionSheet) { F1PredictionSheet(vm: vm, style: darkStyle) }
        .refreshable { await vm.loadF1() }
    }

    private func tile(_ title: String) -> some View {
        Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            .background(panel, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(panelLine))
    }
}

// MARK: - FCN

struct NFCNScreen: View {
    @ObservedObject var vm: KZentraleVM
    @Environment(\.dismiss) private var dismiss
    @State private var table = false
    @State private var chronik = false
    private let darkStyle = K2Style(dark: true, theme: "Mitternacht")

    private var fcnEntry: FCNTableEntry? { vm.fcnTable.first(where: \.isFCN) }
    private var finished: [FCNMatchResult] { vm.fcnMatches.filter(\.isFinished).sorted { $0.date > $1.date } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 40, height: 40).background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .accessibilityLabel("Zurück zur Zentrale")
                    Spacer()
                    Text("DER CLUB").font(.system(size: 16, weight: .bold).width(.condensed)).tracking(3).foregroundStyle(nColor(0xF2D9DD))
                }
                if let live = vm.fcnLiveMatch, live.isLive {
                    Text("LIVE · \(live.matchMinute)'").font(.system(size: 15, weight: .bold).width(.condensed)).tracking(2).foregroundStyle(clubPink)
                    Text("\(NClub.short(live.homeTeam)) \(live.homeGoals):\(live.awayGoals) \(NClub.short(live.awayTeam))")
                        .font(.system(size: 48, weight: .heavy).width(.compressed)).foregroundStyle(.white)
                } else {
                    Text("NÄCHSTES SPIEL").font(.system(size: 15, weight: .bold).width(.condensed)).tracking(2).foregroundStyle(clubPink)
                    if let match = vm.nextFCNMatch {
                        // 2.4: Trikot-Duell mit Countdown bis Anpfiff
                        NJerseyDuel(home: match.homeTeam, away: match.awayTeam, kickoff: match.date)
                            .padding(.vertical, 6)
                    } else {
                        Text(nextTitle).font(.system(size: 48, weight: .heavy).width(.compressed)).foregroundStyle(.white)
                            .lineLimit(3).minimumScaleFactor(0.5)
                    }
                    Text(nextLine).font(.system(size: 20, weight: .semibold).width(.condensed)).foregroundStyle(nColor(0xF2D9DD))
                }
                HStack(spacing: 8) {
                    stat("PLATZ", fcnEntry.map { "\($0.position)" } ?? "–")
                    stat("PUNKTE", fcnEntry.map { "\($0.points)" } ?? "–")
                    stat("TORE", fcnEntry.map { "\($0.goalsFor):\($0.goalsAgainst)" } ?? "–")
                }
                if !finished.isEmpty {
                    Text("LETZTE SPIELE").font(.system(size: 15, weight: .bold).width(.condensed)).tracking(2).foregroundStyle(clubPink).padding(.top, 4)
                    VStack(spacing: 0) {
                        ForEach(finished.prefix(5)) { match in
                            let home = NClub.isFCN(match.homeTeam)
                            let own = home ? match.homeGoals : match.awayGoals, other = home ? match.awayGoals : match.homeGoals
                            HStack {
                                Text("\(NClub.short(match.homeTeam)) – \(NClub.short(match.awayTeam))")
                                    .font(.system(size: 18, weight: .semibold).width(.condensed)).foregroundStyle(.white)
                                Spacer()
                                Text("\(match.homeGoals):\(match.awayGoals)").font(.system(size: 20, weight: .heavy).width(.condensed)).foregroundStyle(.white)
                                Text(own > other ? "S" : (own == other ? "U" : "N"))
                                    .font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(own > other ? nColor(0x2E7D32) : (own == other ? nColor(0x6B6B6B) : nColor(0x8E1B1B)), in: RoundedRectangle(cornerRadius: 6))
                            }
                            .padding(.vertical, 10)
                            Divider().overlay(Color.white.opacity(0.1))
                        }
                    }
                }
                HStack(spacing: 10) {
                    Button { table = true } label: { tile("Tabelle") }
                    Button { chronik = true } label: { tile("Chronik") }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .background(LinearGradient(colors: [nColor(0x6E1222), clubDark, nColor(0x0F0406)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .overlay(alignment: .top) { NClubStripes().frame(height: 8).ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .task { if vm.fcnTable.isEmpty || vm.fcnMatches.isEmpty { await vm.loadFCN() } }
        .sheet(isPresented: $table) {
            NavigationStack {
                ScrollView {
                    FCNTableCard(table: vm.fcnTable, style: darkStyle, expanded: .constant(true), isLoading: vm.isLoadingFCN) {
                        Task { await vm.loadFCN() }
                    }
                    .padding(16)
                }
                .background(carbon.ignoresSafeArea())
                .navigationTitle("Tabelle")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { table = false } } }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $chronik) {
            NavigationStack {
                ScrollView { FCNChronikCard(style: darkStyle).padding(16) }
                    .background(carbon.ignoresSafeArea())
                    .navigationTitle("Chronik")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { chronik = false } } }
            }
            .preferredColorScheme(.dark)
        }
        .refreshable { await vm.loadFCN() }
    }

    private var nextTitle: String {
        if let match = vm.nextFCNMatch { return "\(NClub.short(match.homeTeam)) – \(NClub.short(match.awayTeam))" }
        return vm.nextFCNEvent?.title ?? "Spielplan folgt"
    }
    private var nextLine: String {
        if let match = vm.nextFCNMatch { return NFormat.relativeDay(match.date) + ", " + NFormat.time(match.date) + ", \(match.matchDay). Spieltag" }
        return vm.nextFCNEvent?.countdownText ?? ""
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.system(size: 13, weight: .bold).width(.condensed)).tracking(1).foregroundStyle(clubPink)
            Text(value).font(.system(size: 30, weight: .heavy).width(.condensed)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity).padding(12)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
    }

    private func tile(_ title: String) -> some View {
        Text(title).font(.system(size: 19, weight: .bold).width(.condensed)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
    }
}
