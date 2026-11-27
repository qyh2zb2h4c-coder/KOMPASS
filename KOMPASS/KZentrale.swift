import SwiftUI

// MARK: – Meine Zentrale
// Ein eigenständiger Screen mit drei Bereichen:
//   • Formel 1  – Rennwochenend-Atmosphäre, Countdown, Startampel
//   • 1. FC Nürnberg – Rot-Schwarz-Puls, Spieltag-Countdown
//   • Schnellzugriffe – persönliche App-Links
// Alle Termine kommen aus den vom Nutzer abonnierten Apple-Kalendern (EventKit).
// Diese Datei enthält nur SwiftUI-Views und eigene Modelle; das Hauptdatenmodell
// (AppState, TaskItem usw.) wird nicht verändert.

// MARK: – Haupt-View

struct KZentraleScreen: View {
    let style: K2Style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(KR1Motion.key) private var motion = "lebendig"
    @StateObject private var vm = KZentraleVM()
    @State private var selectedSection: KZentraleSection = .f1

    private var anim: Animation? {
        reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.82)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                // Header
                ZentraleHeader(style: style, vm: vm)

                // Sektor-Picker
                SectionPicker(selected: $selectedSection, style: style, anim: anim)
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 6)

                // Inhalt
                Group {
                    switch selectedSection {
                    case .f1:
                        F1Panel(style: style, vm: vm, reduceMotion: reduceMotion, motion: motion)
                    case .fcn:
                        FCNPanel(style: style, vm: vm, reduceMotion: reduceMotion, motion: motion)
                    case .links:
                        LinksPanel(style: style)
                    }
                }
                .padding(.horizontal, 18)
                .transition(reduceMotion ? .opacity :
                    .asymmetric(insertion: .opacity.combined(with: .offset(x: 20)),
                                removal:   .opacity.combined(with: .offset(x: -20))))
                .id(selectedSection)
                .animation(anim, value: selectedSection)

                Spacer(minLength: 30)
            }
        }
        .background(style.background.ignoresSafeArea())
        .onAppear { vm.load() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            vm.load()
        }
    }
}

// MARK: – Section Enum

enum KZentraleSection: String, CaseIterable {
    case f1 = "Formel 1"
    case fcn = "FCN"
    case links = "Schnellzugriff"

    var emoji: String {
        switch self {
        case .f1: return "🏎"
        case .fcn: return "⚽"
        case .links: return "⚡"
        }
    }
}

// MARK: – Header

private struct ZentraleHeader: View {
    let style: K2Style
    @ObservedObject var vm: KZentraleVM
    @State private var glow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottom) {
            // Hintergrund-Gradient
            LinearGradient(
                colors: [style.softAccent.opacity(0.6), style.background],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 130)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Meine Zentrale")
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundStyle(style.ink)
                        Text("Sport & Schnellzugriffe")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(style.secondaryInk)
                    }
                    Spacer()
                    // Streak-Badge
                    StreakBadge(streak: vm.streak, style: style)
                }
                .padding(.horizontal, 18)
                .padding(.top, 54)
                .padding(.bottom, 16)
            }
        }
    }
}

// MARK: – Section Picker

private struct SectionPicker: View {
    @Binding var selected: KZentraleSection
    let style: K2Style
    let anim: Animation?
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 6) {
            ForEach(KZentraleSection.allCases, id: \.rawValue) { sec in
                Button {
                    withAnimation(anim) { selected = sec }
                } label: {
                    HStack(spacing: 5) {
                        Text(sec.emoji).font(.system(size: 14))
                        Text(sec.rawValue)
                            .font(.system(size: 12, weight: .bold))
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background {
                        if selected == sec {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(style.accent)
                                .matchedGeometryEffect(id: "pill", in: ns)
                        } else {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(style.surface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(style.border)
                                )
                        }
                    }
                    .foregroundStyle(selected == sec ? style.actionInk : style.secondaryInk)
                }
                .buttonStyle(KR1PressStyle())
            }
        }
    }
}

// MARK: – Streak Badge

private struct StreakBadge: View {
    let streak: Int
    let style: K2Style
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(style.accent.opacity(0.18))
                    .frame(width: 48, height: 48)
                    .scaleEffect(pulse ? 1.18 : 1.0)
                    .opacity(pulse ? 0 : 0.6)
                Circle()
                    .fill(style.softAccent)
                    .frame(width: 48, height: 48)
                VStack(spacing: 0) {
                    Text("🔥").font(.system(size: 18))
                    Text("\(streak)").font(.system(size: 11, weight: .black)).foregroundStyle(style.accent)
                }
            }
            Text("Streak").font(.system(size: 9, weight: .bold)).foregroundStyle(style.secondaryInk)
        }
        .onAppear {
            guard !reduceMotion, streak > 0 else { return }
            withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }
}

// MARK: – F1 Panel

private struct F1Panel: View {
    let style: K2Style
    @ObservedObject var vm: KZentraleVM
    let reduceMotion: Bool
    let motion: String

    var body: some View {
        VStack(spacing: 14) {
            // Nächstes Event – große Hero-Karte
            if let next = vm.f1Events.first {
                F1HeroCard(event: next, style: style,
                           reduceMotion: reduceMotion, motion: motion)
            }

            // Restliche Events
            ForEach(vm.f1Events.dropFirst()) { ev in
                F1EventRow(event: ev, style: style)
            }

            if vm.f1Events.isEmpty {
                ZentraleEmptyState(
                    icon: "🏎",
                    title: "Kein F1-Kalender gefunden",
                    subtitle: "Abonniere 'einzelne Sessions – Formel 1' in der Kalender-App.",
                    style: style
                )
            }

            // Vorhersage-Karte (Gamification)
            F1PredictionCard(style: style, vm: vm)
        }
    }
}

// MARK: – F1 Hero Card

private struct F1HeroCard: View {
    let event: KZentraleEvent
    let style: K2Style
    let reduceMotion: Bool
    let motion: String

    @State private var ampelStep = 0        // 0=aus 1–5=rot 6=grün
    @State private var ampelRunning = false
    @State private var flagWave: CGFloat = 0
    @State private var appeared = false

    private var isRace: Bool { event.type == .race }
    private var isLive: Bool { event.countdown <= 0 && event.countdown > -7200 }
    private var countdownText: String {
        if isLive { return "LIVE 🔴" }
        let s = abs(event.countdown)
        if s < 3600 { return "in \(s / 60) min" }
        if s < 86400 { return "in \(s / 3600) Std" }
        return "in \(s / 86400) Tagen"
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Hintergrund
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            isRace ? Color(red: 0.6, green: 0.05, blue: 0.05) : Color(red: 0.08, green: 0.08, blue: 0.18),
                            style.surface
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(
                            isRace ? Color.red.opacity(0.35) : style.border
                        )
                )

            // Flagge animiert
            Text(event.countryFlag)
                .font(.system(size: 72))
                .opacity(0.12)
                .rotationEffect(.degrees(Double(flagWave)))
                .offset(x: 200, y: -20)

            VStack(alignment: .leading, spacing: 10) {
                // Typ-Tag
                HStack(spacing: 6) {
                    Text(event.typeEmoji)
                    Text(event.typeLabel.uppercased())
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(isRace ? .red : style.accent)
                    Spacer()
                    if isLive {
                        LiveDot()
                    } else {
                        Text(countdownText)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(style.accent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(style.softAccent, in: Capsule())
                    }
                }

                // Titel
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.raceName)
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text(event.circuit)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                }

                // Startzeit
                HStack(spacing: 8) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(style.accent)
                    Text(event.localTimeString)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                }

                // Ampel (nur beim Rennen)
                if isRace {
                    StartAmpel(step: ampelStep)
                        .onTapGesture { runAmpel() }
                }
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity)
        .scaleEffect(appeared ? 1 : 0.95)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { appeared = true }
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) {
                    flagWave = 4
                }
            }
        }
    }

    private func runAmpel() {
        guard !ampelRunning else { return }
        ampelRunning = true
        ampelStep = 0
        for i in 1...6 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.55) {
                withAnimation(.easeInOut(duration: 0.2)) { ampelStep = i }
                if i == 6 {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                        withAnimation(.easeOut(duration: 0.4)) { ampelStep = 0 }
                        ampelRunning = false
                    }
                } else {
                    UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                }
            }
        }
    }
}

// MARK: – Start-Ampel

private struct StartAmpel: View {
    let step: Int   // 0=aus, 1–5=rote Lichter nacheinander, 6=alle aus (Grün simuliert)

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(step == 0 ? "Tippe für Startampel 🏁" : (step == 6 ? "GO GO GO! 🟢" : "Lichter an…"))
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.6))
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { idx in
                    Circle()
                        .fill(lightColor(idx))
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1))
                        .scaleEffect((step >= idx && step < 6) ? 1.15 : 1.0)
                        .shadow(color: (step >= idx && step < 6) ? .red.opacity(0.9) : .clear,
                                radius: 6)
                        .animation(.easeInOut(duration: 0.15), value: step)
                }
            }
        }
        .padding(.top, 4)
    }

    private func lightColor(_ idx: Int) -> Color {
        if step == 6 { return Color(white: 0.15) }
        return step >= idx ? .red : Color(white: 0.15)
    }
}

// MARK: – Live Dot

private struct LiveDot: View {
    @State private var pulse = false
    var body: some View {
        HStack(spacing: 5) {
            ZStack {
                Circle().fill(Color.red.opacity(0.3)).frame(width: 14, height: 14)
                    .scaleEffect(pulse ? 1.6 : 1).opacity(pulse ? 0 : 0.8)
                Circle().fill(Color.red).frame(width: 8, height: 8)
            }
            Text("LIVE").font(.system(size: 11, weight: .black)).foregroundStyle(.red)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.1).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

// MARK: – F1 Event Row

private struct F1EventRow: View {
    let event: KZentraleEvent
    let style: K2Style
    @State private var appeared = false

    var body: some View {
        HStack(spacing: 12) {
            Text(event.countryFlag)
                .font(.system(size: 28))
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.raceName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(style.ink)
                Text(event.typeLabel + " · " + event.localTimeString)
                    .font(.system(size: 11))
                    .foregroundStyle(style.secondaryInk)
            }
            Spacer()
            Text(event.shortCountdown)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(style.accent)
        }
        .padding(13)
        .background(style.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(style.border))
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.84).delay(0.08)) {
                appeared = true
            }
        }
    }
}

// MARK: – F1 Prediction Card (Gamification)

private struct F1PredictionCard: View {
    let style: K2Style
    @ObservedObject var vm: KZentraleVM
    @State private var showPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Vorhersage", systemImage: "trophy.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(style.accent)
                Spacer()
                Text("\(vm.correctPredictions)/\(vm.totalPredictions) richtig")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(style.secondaryInk)
            }

            if let prediction = vm.currentPrediction {
                HStack(spacing: 8) {
                    Text("Dein Tipp: ")
                        .font(.system(size: 12))
                        .foregroundStyle(style.secondaryInk)
                    Text(prediction)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(style.ink)
                    Spacer()
                    Button("Ändern") { showPicker = true }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(style.accent)
                }
            } else {
                Button {
                    showPicker = true
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill").foregroundStyle(style.accent)
                        Text("Wer gewinnt das nächste Rennen?")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(style.ink)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(style.secondaryInk)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(15)
        .background(style.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(style.border))
        .sheet(isPresented: $showPicker) {
            F1PredictionSheet(vm: vm, style: style)
                .presentationDetents([.medium])
        }
    }
}

// MARK: – F1 Prediction Sheet

private struct F1PredictionSheet: View {
    @ObservedObject var vm: KZentraleVM
    let style: K2Style
    @Environment(\.dismiss) private var dismiss
    private let drivers = ["Max Verstappen","Lando Norris","Charles Leclerc","Carlos Sainz",
                            "Lewis Hamilton","Fernando Alonso","George Russell","Oscar Piastri"]

    var body: some View {
        NavigationStack {
            List(drivers, id: \.self) { driver in
                Button {
                    vm.setPrediction(driver)
                    UISelectionFeedbackGenerator().selectionChanged()
                    dismiss()
                } label: {
                    HStack {
                        Text(driver).foregroundStyle(.primary)
                        Spacer()
                        if vm.currentPrediction == driver {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(style.accent)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .navigationTitle("Wer gewinnt?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button("Abbrechen") { dismiss() }
            }}
        }
    }
}

// MARK: – FCN Panel

private struct FCNPanel: View {
    let style: K2Style
    @ObservedObject var vm: KZentraleVM
    let reduceMotion: Bool
    let motion: String

    var body: some View {
        VStack(spacing: 14) {
            // Hero
            if let next = vm.fcnEvents.first {
                FCNHeroCard(event: next, style: style, reduceMotion: reduceMotion)
            }
            // Rest
            ForEach(vm.fcnEvents.dropFirst()) { ev in
                FCNEventRow(event: ev, style: style)
            }
            if vm.fcnEvents.isEmpty {
                ZentraleEmptyState(
                    icon: "⚽",
                    title: "Kein FCN-Kalender gefunden",
                    subtitle: "Abonniere '1. FC Nürnberg' in der Kalender-App.",
                    style: style
                )
            }
            // Saison-Chronik
            FCNChronikCard(style: style, vm: vm)
        }
    }
}

// MARK: – FCN Hero Card

private struct FCNHeroCard: View {
    let event: KZentraleEvent
    let style: K2Style
    let reduceMotion: Bool
    @State private var pulse = false
    @State private var appeared = false

    // FCN Farben
    private let fcnRed = Color(red: 0.80, green: 0.08, blue: 0.12)
    private let fcnBlack = Color(red: 0.08, green: 0.08, blue: 0.10)

    private var isHome: Bool { event.isHome }
    private var countdownText: String {
        let s = abs(event.countdown)
        if event.countdown <= 0 { return "JETZT ⚽" }
        if s < 3600 { return "in \(s / 60) min" }
        if s < 86400 { return "in \(s / 3600) Std" }
        return "in \(s / 86400) Tagen"
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Rot-Schwarz Diagonal-Hintergrund
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [fcnRed, fcnBlack],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(fcnRed.opacity(0.5))
                )

            // Pulsierender Ring im Hintergrund
            Circle()
                .strokeBorder(fcnRed.opacity(0.3), lineWidth: 2)
                .frame(width: 180, height: 180)
                .scaleEffect(pulse ? 1.3 : 1.0)
                .opacity(pulse ? 0 : 0.5)
                .offset(x: 160, y: -60)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(isHome ? "🏟 HEIMSPIEL" : "✈️ AUSWÄRTS")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Text(countdownText)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(fcnRed.opacity(0.5), in: Capsule())
                }

                // FCN Logo-Text
                HStack(spacing: 8) {
                    Text("FCN")
                        .font(.system(size: 32, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text("vs")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                    Text(event.opponent)
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(event.competition)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                    HStack(spacing: 6) {
                        Image(systemName: "clock.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.6))
                        Text(event.localTimeString)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity)
        .scaleEffect(appeared ? 1 : 0.95)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { appeared = true }
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

// MARK: – FCN Event Row

private struct FCNEventRow: View {
    let event: KZentraleEvent
    let style: K2Style
    @State private var appeared = false
    private let fcnRed = Color(red: 0.80, green: 0.08, blue: 0.12)

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(fcnRed)
                .frame(width: 4, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("FCN vs \(event.opponent)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(style.ink)
                Text(event.competition + " · " + event.localTimeString)
                    .font(.system(size: 11))
                    .foregroundStyle(style.secondaryInk)
            }
            Spacer()
            Text(event.shortCountdown)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(fcnRed)
        }
        .padding(13)
        .background(style.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(style.border))
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.84).delay(0.1)) { appeared = true }
        }
    }
}

// MARK: – FCN Chronik (Mini-Gamification)

private struct FCNChronikCard: View {
    let style: K2Style
    @ObservedObject var vm: KZentraleVM
    private let fcnRed = Color(red: 0.80, green: 0.08, blue: 0.12)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Deine Saison-Chronik", systemImage: "chart.line.uptrend.xyaxis")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(fcnRed)

            HStack(spacing: 0) {
                ForEach(vm.fcnResults, id: \.self) { r in
                    Text(r)
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(resultColor(r).opacity(0.2))
                        .foregroundStyle(resultColor(r))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(spacing: 16) {
                StatChip(label: "Siege", value: "\(vm.fcnResults.filter{$0=="S"}.count)", color: .green)
                StatChip(label: "Unentschieden", value: "\(vm.fcnResults.filter{$0=="U"}.count)", color: .orange)
                StatChip(label: "Niederlage", value: "\(vm.fcnResults.filter{$0=="N"}.count)", color: fcnRed)
            }
        }
        .padding(15)
        .background(style.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(style.border))
    }

    private func resultColor(_ r: String) -> Color {
        switch r {
        case "S": return .green
        case "U": return .orange
        default: return Color(red: 0.80, green: 0.08, blue: 0.12)
        }
    }
}

private struct StatChip: View {
    let label: String
    let value: String
    let color: Color
    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 18, weight: .black)).foregroundStyle(color)
            Text(label).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: – Links Panel

private struct LinksPanel: View {
    let style: K2Style
    @State private var appeared = false

    private let apps: [(emoji: String, name: String, sub: String, url: String)] = [
        ("🎵", "Spotify",    "Musik für den Fokus",   "spotify://"),
        ("💬", "WhatsApp",   "Nachrichten",           "whatsapp://"),
        ("🗺", "Maps",       "Navigation",            "maps://"),
        ("📸", "Kamera",     "Schnell fotografieren", "camera://"),
        ("🌐", "Safari",     "Browser",               "safari://"),
        ("🏋🏻", "Fitness",   "Training & Ringe",      "x-apple-health://"),
    ]

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(apps.enumerated()), id: \.offset) { idx, app in
                AppLinkRow(app: app, style: style, delay: Double(idx) * 0.06)
            }
            Text("Mehr Apps · In Kürze konfigurierbar")
                .font(.system(size: 11))
                .foregroundStyle(style.secondaryInk)
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
        }
    }
}

private struct AppLinkRow: View {
    let app: (emoji: String, name: String, sub: String, url: String)
    let style: K2Style
    let delay: Double
    @State private var appeared = false

    var body: some View {
        Button {
            if let url = URL(string: app.url) {
                UIApplication.shared.open(url)
            }
        } label: {
            HStack(spacing: 13) {
                Text(app.emoji)
                    .font(.system(size: 22))
                    .frame(width: 44, height: 44)
                    .background(style.softAccent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(style.ink)
                    Text(app.sub)
                        .font(.system(size: 11))
                        .foregroundStyle(style.secondaryInk)
                }
                Spacer()
                Image(systemName: "arrow.up.right.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(style.accent.opacity(0.4))
            }
            .padding(13)
            .background(style.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(style.border))
        }
        .buttonStyle(KR1PressStyle())
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 14)
        .onAppear {
            withAnimation(.spring(response: 0.46, dampingFraction: 0.82).delay(delay)) {
                appeared = true
            }
        }
    }
}

// MARK: – Empty State

private struct ZentraleEmptyState: View {
    let icon: String
    let title: String
    let subtitle: String
    let style: K2Style

    var body: some View {
        VStack(spacing: 10) {
            Text(icon).font(.system(size: 40))
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(style.ink)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(style.secondaryInk)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(style.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(style.border))
    }
}

// MARK: – View Model

final class KZentraleVM: ObservableObject {
    @Published var f1Events: [KZentraleEvent] = []
    @Published var fcnEvents: [KZentraleEvent] = []
    @Published var streak: Int = 0
    @Published var correctPredictions: Int = 0
    @Published var totalPredictions: Int = 0
    @Published var currentPrediction: String? = nil
    @Published var fcnResults: [String] = []

    private let predKey = "kompass.zentrale.f1prediction.v1"
    private let streakKey = "kompass.zentrale.streak.v1"
    private let correctKey = "kompass.zentrale.correct.v1"
    private let totalKey = "kompass.zentrale.total.v1"
    private let fcnResultsKey = "kompass.zentrale.fcnresults.v1"

    func load() {
        currentPrediction = UserDefaults.standard.string(forKey: predKey)
        streak = UserDefaults.standard.integer(forKey: streakKey)
        correctPredictions = UserDefaults.standard.integer(forKey: correctKey)
        totalPredictions = UserDefaults.standard.integer(forKey: totalKey)
        fcnResults = (UserDefaults.standard.string(forKey: fcnResultsKey) ?? "S,S,U,N,S,S,U,S,N,S")
            .components(separatedBy: ",").filter { !$0.isEmpty }

        Task { @MainActor in
            self.f1Events = await KZentraleCalendarReader.fetchF1Events()
            self.fcnEvents = await KZentraleCalendarReader.fetchFCNEvents()
        }
    }

    func setPrediction(_ driver: String) {
        currentPrediction = driver
        UserDefaults.standard.set(driver, forKey: predKey)
    }
}

// MARK: – Kalender-Reader (EventKit)

import EventKit

enum KZentraleCalendarReader {

    static func fetchF1Events() async -> [KZentraleEvent] {
        let store = EKEventStore()
        guard await requestAccess(store: store) else { return KZentraleEvent.f1Fallback }
        let cals = store.calendars(for: .event).filter {
            $0.title.localizedCaseInsensitiveContains("formel 1") ||
            $0.title.localizedCaseInsensitiveContains("formula 1") ||
            $0.title.localizedCaseInsensitiveContains("sessions")
        }
        guard !cals.isEmpty else { return KZentraleEvent.f1Fallback }
        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: 60, to: now)!
        let pred = store.predicateForEvents(withStart: now, end: end, calendars: cals)
        let raw = store.events(matching: pred).sorted { $0.startDate < $1.startDate }
        return raw.prefix(6).map { KZentraleEvent(from: $0, sport: .f1) }
    }

    static func fetchFCNEvents() async -> [KZentraleEvent] {
        let store = EKEventStore()
        guard await requestAccess(store: store) else { return KZentraleEvent.fcnFallback }
        let cals = store.calendars(for: .event).filter {
            $0.title.localizedCaseInsensitiveContains("nürnberg") ||
            $0.title.localizedCaseInsensitiveContains("fcn") ||
            $0.title.localizedCaseInsensitiveContains("1. fc")
        }
        guard !cals.isEmpty else { return KZentraleEvent.fcnFallback }
        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: 60, to: now)!
        let pred = store.predicateForEvents(withStart: now, end: end, calendars: cals)
        let raw = store.events(matching: pred).sorted { $0.startDate < $1.startDate }
        return raw.prefix(5).map { KZentraleEvent(from: $0, sport: .fcn) }
    }

    private static func requestAccess(store: EKEventStore) async -> Bool {
        if #available(iOS 17, *) {
            return (try? await store.requestFullAccessToEvents()) ?? false
        } else {
            return await withCheckedContinuation { cont in
                store.requestAccess(to: .event) { ok, _ in cont.resume(returning: ok) }
            }
        }
    }
}

// MARK: – Event-Modell

enum KZentraleSport { case f1, fcn }
enum KZentraleEventType { case practice, qualifying, sprint, race, match }

struct KZentraleEvent: Identifiable {
    let id: UUID
    let title: String
    let startDate: Date
    let sport: KZentraleSport
    let type: KZentraleEventType

    // F1-spezifisch
    var raceName: String = ""
    var circuit: String = ""
    var countryFlag: String = "🏁"

    // FCN-spezifisch
    var opponent: String = ""
    var competition: String = ""
    var isHome: Bool = true

    // Computed
    var countdown: TimeInterval { startDate.timeIntervalSinceNow }

    var localTimeString: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "E d. MMM · HH:mm 'Uhr'"
        return f.string(from: startDate)
    }

    var shortCountdown: String {
        let s = Int(abs(countdown))
        if countdown <= 0 { return "jetzt" }
        if s < 3600 { return "in \(s/60)m" }
        if s < 86400 { return "in \(s/3600)h" }
        return "in \(s/86400)d"
    }

    var typeLabel: String {
        switch type {
        case .practice: return "Training"
        case .qualifying: return "Qualifying"
        case .sprint: return "Sprint"
        case .race: return "Rennen"
        case .match: return "Spiel"
        }
    }

    var typeEmoji: String {
        switch type {
        case .practice: return "🔧"
        case .qualifying: return "⏱"
        case .sprint: return "⚡"
        case .race: return "🏎"
        case .match: return "⚽"
        }
    }

    // EKEvent-Initialiser
    init(from ev: EKEvent, sport: KZentraleSport) {
        id = UUID()
        title = ev.title ?? ""
        startDate = ev.startDate
        self.sport = sport

        if sport == .f1 {
            let t = (ev.title ?? "").lowercased()
            if t.contains("rennen") || t.contains("race") || t.contains("grand prix") || t.contains("gp") {
                type = .race
            } else if t.contains("sprint") { type = .sprint }
            else if t.contains("qualifying") || t.contains("qualif") { type = .qualifying }
            else { type = .practice }
            raceName = ev.title ?? "Grand Prix"
            circuit = ev.location ?? ""
            countryFlag = Self.flagFromTitle(ev.title ?? "")
        } else {
            type = .match
            let t = ev.title ?? ""
            opponent = Self.opponentFromTitle(t)
            competition = ev.calendar?.title ?? "2. Bundesliga"
            isHome = t.localizedCaseInsensitiveContains("fcn") &&
                     !t.localizedCaseInsensitiveContains("@") &&
                     !t.localizedCaseInsensitiveContains("bei ")
        }
    }

    // Manueller Init für Fallback
    init(id: UUID = UUID(), title: String, startDate: Date, sport: KZentraleSport,
         type: KZentraleEventType, raceName: String = "", circuit: String = "",
         countryFlag: String = "🏁", opponent: String = "", competition: String = "", isHome: Bool = true) {
        self.id = id; self.title = title; self.startDate = startDate
        self.sport = sport; self.type = type; self.raceName = raceName
        self.circuit = circuit; self.countryFlag = countryFlag
        self.opponent = opponent; self.competition = competition; self.isHome = isHome
    }

    private static func flagFromTitle(_ t: String) -> String {
        let map: [(k: String, v: String)] = [
            ("abu dhabi","🇦🇪"),("australia","🇦🇺"),("austria","🇦🇹"),("azerbaijan","🇦🇿"),
            ("bahrain","🇧🇭"),("belgium","🇧🇪"),("brazil","🇧🇷"),("canada","🇨🇦"),
            ("china","🇨🇳"),("dutch","🇳🇱"),("emilia","🇮🇹"),("great britain","🇬🇧"),
            ("hungary","🇭🇺"),("italy","🇮🇹"),("japan","🇯🇵"),("las vegas","🇺🇸"),
            ("mexico","🇲🇽"),("miami","🇺🇸"),("monaco","🇲🇨"),("qatar","🇶🇦"),
            ("saudi","🇸🇦"),("singapore","🇸🇬"),("spain","🇪🇸"),("united states","🇺🇸"),
        ]
        let lower = t.lowercased()
        return map.first(where: { lower.contains($0.k) })?.v ?? "🏁"
    }

    private static func opponentFromTitle(_ t: String) -> String {
        let cleaned = t
            .replacingOccurrences(of: "1. FC Nürnberg", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "FCN", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: " vs ", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: " - ", with: "")
            .replacingOccurrences(of: "bei ", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Gegner" : cleaned
    }

    // Fallback-Daten wenn kein Kalender verfügbar
    static var f1Fallback: [KZentraleEvent] {
        let base = Date()
        return [
            KZentraleEvent(title: "Abu Dhabi Grand Prix",
                           startDate: Calendar.current.date(byAdding: .day, value: 2, to: base)!,
                           sport: .f1, type: .race,
                           raceName: "Abu Dhabi Grand Prix", circuit: "Yas Marina Circuit",
                           countryFlag: "🇦🇪"),
            KZentraleEvent(title: "Abu Dhabi Qualifying",
                           startDate: Calendar.current.date(byAdding: .day, value: 1, to: base)!,
                           sport: .f1, type: .qualifying,
                           raceName: "Abu Dhabi GP – Qualifying", circuit: "Yas Marina Circuit",
                           countryFlag: "🇦🇪"),
        ]
    }

    static var fcnFallback: [KZentraleEvent] {
        let base = Date()
        return [
            KZentraleEvent(title: "FCN vs Hannover 96",
                           startDate: Calendar.current.date(byAdding: .day, value: 3, to: base)!,
                           sport: .fcn, type: .match,
                           opponent: "Hannover 96", competition: "2. Bundesliga", isHome: true),
            KZentraleEvent(title: "FCN vs Fortuna Düsseldorf",
                           startDate: Calendar.current.date(byAdding: .day, value: 10, to: base)!,
                           sport: .fcn, type: .match,
                           opponent: "Fortuna Düsseldorf", competition: "2. Bundesliga", isHome: false),
        ]
    }
}
