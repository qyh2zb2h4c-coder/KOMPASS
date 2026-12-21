import SwiftUI

// KOMPASS 2.0 – neue App-Wurzel. Fuenf Bereiche unten, "Ich" oben rechts, der
// Plus-Knopf zum Festhalten ueberall. Gespeichert wird weiter in den alten Speichern.

enum NTab: String, CaseIterable, Identifiable {
    case jetzt = "Jetzt", machen = "Machen", plan = "Plan", kopf = "Kopf"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .jetzt: return "sun.max"
        case .machen: return "play.fill"
        case .plan: return "calendar"
        case .kopf: return "bubble.left"
        }
    }
}

struct NTaskRef: Identifiable {
    let id: UUID
}

struct NCaptureRequest: Identifiable {
    let id = UUID()
    var voice = false
    var preset: NCaptureGuess.Kind? = nil
}

struct NRoot: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(NPrefs.appearance) private var appearance = "tageszeit"
    @AppStorage(NPrefs.motion) private var motionLevel = "lebendig"
    @AppStorage(NPrefs.design) private var design = "anchor"
    @AppStorage(NPrefs.rewards) private var rewards = true
    @AppStorage(NPrefs.gamification) private var gamifyPref = true
    @AppStorage(NVariante.onboardedKey) private var onboarded = false
    /// Spiel-Elemente an? In der Freunde-Version nie.
    private var gamify: Bool { gamifyPref && !NVariante.freunde }
    @AppStorage("kompass.today.manualFocus.v1") private var widgetManualFocus = false
    @AppStorage("kompass.today.focusIDs.v1") private var widgetFocusIDs = ""

    @State private var tab: NTab = .jetzt
    @State private var planSegment: NPlanSegment = .heute
    @State private var capture: NCaptureRequest?
    @State private var showMe = false
    @State private var journalOpen = false
    @State private var showSearch = false
    @State private var session: NSession?
    @State private var finish: NFinish?
    @State private var pendingFinish: NFinish?
    @State private var splash = NPrefs.bool(NPrefs.splash, default: true)
    @State private var taskPage: NTaskRef?
    @State private var toast: String?
    @State private var scanPopup: KApplianceScan?
    @State private var medicationOpen = false
    @State private var clock = Date()
    @State private var legacyShot: NLegacyShot?
    @State private var handTest = false
    // 2.3
    @State private var doneCounts: [UUID: Int] = [:]
    @State private var timersOpen = false
    @State private var vaultOpen = false
    @State private var review: NReviewRef?
    @State private var sparks: Date?
    @State private var splashFlight: NOrbFlight?
    @State private var comeback: NComeback?
    // 4.2 Fusion: Planung und Aufbruch
    @State private var morningPlan = false
    @State private var eveningPlan = false
    @State private var leaveOpen = false
    @State private var deepLinked = false
    @Namespace private var tabNS
    @Namespace private var zoomNS

    private var shot: String? {
        #if targetEnvironment(simulator)
        return UserDefaults.standard.string(forKey: "NShot")
        #else
        return nil
        #endif
    }
    private var shotDate: Date? {
        #if targetEnvironment(simulator)
        let hour = UserDefaults.standard.integer(forKey: "NTime")
        guard hour > 0 else { return nil }
        return Calendar.current.date(bySettingHour: hour, minute: 10, second: 0, of: Date())
        #else
        return nil
        #endif
    }

    private var palette: NPalette {
        NPalette.resolve(mode: appearance, system: systemScheme, now: shotDate ?? clock, design: design)
    }
    private var motion: NMotion { NMotion(level: motionLevel, reduce: reduceMotion) }

    var body: some View {
        ZStack(alignment: .bottom) {
            NLiveBackground()
            NavigationStack {
                content
                    .toolbar(.hidden, for: .navigationBar)
            }
            .id(tab)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 18)).combined(with: .scale(scale: 0.985)),
                                    removal: .opacity))
            HStack(spacing: 10) {
                tabBar
                plusButton
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 2)
            if let toast {
                Text(toast)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.selectedInk)
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .background(palette.selected, in: Capsule())
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(3)
            }
            if let finish {
                NFinishOverlay(finish: finish) { withAnimation(.easeOut(duration: 0.2)) { self.finish = nil } }
                    .transition(.opacity).zIndex(5)
            }
            if NVariante.freunde && !onboarded && shot == nil {
                NWillkommen { withAnimation(.easeInOut(duration: 0.4)) { onboarded = true } }
                    .environment(\.nPalette, palette)
                    .transition(.opacity)
                    .zIndex(7)
            }
            if splash {
                NAnchorSplash(stay: shot == "splash") { splash = false }
                    .zIndex(8)
            }
            if let flight = splashFlight {
                // 3.3: Die Sonne aus dem Splash fliegt ueber allem in die Tagesleiste.
                ZStack {
                    NOrbFlightView(flight: flight, duration: 0.85) {
                        splashFlight = nil
                        NSound.shared.play(.tick)
                        NotificationCenter.default.post(name: .nSplashLanded, object: nil)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .zIndex(9)
            }
        }
        .sheet(isPresented: $morningPlan) {
            NTWPlanningSheet(kind: .morning).environment(\.nPalette, palette).nSkin()
                .presentationDetents([.large])
        }
        .fullScreenCover(isPresented: $eveningPlan) {
            NTWPlanningSheet(kind: .evening).environment(\.nPalette, palette).environment(\.nMotion, motion).nSkin()
        }
        .sheet(isPresented: $leaveOpen) { NTWLeaveSheet().environment(\.nPalette, palette).nSkin() }
        .sheet(item: $comeback) { item in
            NComebackSheet(days: item.days, boxed: item.boxed) { id in session = .focus(id) }
                .environment(\.nPalette, palette)
                .presentationDetents([.large])
        }
        .onReceive(NotificationCenter.default.publisher(for: .nSplashOrb)) { note in
            guard let from = note.object as? CGPoint, let to = NSplashHandoff.target, tab == .jetzt,
                  !NVariante.freunde || onboarded else { return }
            splashFlight = NOrbFlight(from: from, to: to, size: 24, splash: true)
        }
        .environment(\.nPalette, palette)
        .environment(\.nMotion, motion)
        .preferredColorScheme(appearance == "system" ? nil : (palette.dark ? .dark : .light))
        .tint(palette.accent2)
        .sheet(item: $capture) { request in
            NFesthaltenSheet(startWithVoice: request.voice, preset: request.preset) { message, taskID in
                show(message)
                if let taskID {
                    Task { try? await Task.sleep(for: .milliseconds(600)); taskPage = NTaskRef(id: taskID) }
                }
            }
                .environment(\.nPalette, palette)
                .environment(\.nMotion, motion)
        }
        .sheet(isPresented: $showMe) { NIchScreen().environment(\.nPalette, palette) }
        .sheet(item: $taskPage) { ref in
            NTaskPage(taskID: ref.id) { next in
                Task { try? await Task.sleep(for: .milliseconds(500)); session = next }
            }
            .nZoomTarget("hero", motion.any ? zoomNS : nil)
            .environment(\.nPalette, palette)
            .environment(\.nMotion, motion)
        }
        .sheet(isPresented: $showSearch) { KGlobalSearchView().nSkin().environment(\.nPalette, palette) }
        .sheet(isPresented: $medicationOpen) { NavigationStack { NMedikationView() }.nSkin().environment(\.nPalette, palette) }
        .sheet(isPresented: $timersOpen) { NHaushaltView().nSkin().environment(\.nPalette, palette) }
        .sheet(isPresented: $journalOpen) {
            NavigationStack {
                NJournalView()
                    .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Fertig") { journalOpen = false } } }
            }
            .nSkin()
        }
        .sheet(isPresented: $vaultOpen) { NStufeView().environment(\.nPalette, palette).environment(\.nMotion, motion) }
        .sheet(item: $review) { ref in NReviewView(weekDate: ref.date).environment(\.nPalette, .night).environment(\.nMotion, motion) }
        .onReceive(state.$tasks) { tasks in
            // Alle Schritte erledigt -> Aufgabe erledigt, egal wo der letzte Haken gesetzt wurde.
            let fresh = NTaskRules.justFinished(tasks, before: doneCounts)
            doneCounts = NTaskRules.doneCounts(tasks)
            guard !fresh.isEmpty else { return }
            DispatchQueue.main.async { NTaskRules.closeIfFinished(state, ids: fresh) }
        }
        .onReceive(NotificationCenter.default.publisher(for: KQuickAction.note)) { note in
            if let url = note.object as? URL { _ = KQuickAction.take(); handle(url) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .nOpenVault)) { _ in vaultOpen = true }
        .onReceive(NotificationCenter.default.publisher(for: .nOpenReview)) { _ in review = NReviewRef(date: Date()) }
        .fullScreenCover(item: $legacyShot) { item in NLegacyShotView(name: item.id).environment(\.nPalette, palette) }
        .sheet(isPresented: $handTest) { NDiaryEditor(startHandwriting: true).environment(\.nPalette, palette).nSkin() }
        .fullScreenCover(item: $session) { item in
            NSessionView(session: item).environment(\.nMotion, motion).nZoomTarget("hero", motion.any ? zoomNS : nil)
        }
        .fullScreenCover(item: $scanPopup) { scan in KApplianceScanView(scan: scan) { scanPopup = nil } }
        .onChange(of: session) { _, value in
            if value == nil, let next = pendingFinish {
                pendingFinish = nil
                Task { try? await Task.sleep(for: .milliseconds(450)); withAnimation { finish = next } }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kompassTaskCompleted)) { _ in completed() }
        .onReceive(NotificationCenter.default.publisher(for: .nOpenSession)) { note in
            guard let raw = note.object as? String, raw.hasPrefix("scene."), let id = UUID(uuidString: String(raw.dropFirst(6))) else { return }
            Task { try? await Task.sleep(for: .milliseconds(650)); session = .scene(id) }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { clock = $0 }
        .onOpenURL { handle($0) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { NLocalAI.shared.unload() }
            guard phase == .active else { return }
            for id in KStepIntentHook.drain() { NWidgetSteps.complete(id) }
            if let url = KQuickAction.take() { handle(url) }
            checkReview()
            checkComeback()
            Task { await NNotify.makeRoom() }
            // 4.3: Clocki, Fahrzeiten und Wetter auffrischen
            if shot == nil && !NVariante.freunde {
                TWClockiSync.shared.run()
                Task { await TWUnterwegs.refresh(); await TWWeather.shared.refresh() }
                NTWGeofence.shared.refresh()
            }
            if shot == nil { NAutoBackup.runIfDue(state) }
            if shot == nil { pullIPad() }
            NAppleCalendar.shared.reload()
            publishWidgets()
            KApplianceMirror.publish()
            if let scan = KApplianceScan.takePending() { scanPopup = scan }
        }
        .onChange(of: widgetManualFocus) { _, _ in publishWidgets() }
        .onChange(of: widgetFocusIDs) { _, _ in publishWidgets() }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { checkComeback() }
            KWidgetRuntimeState.current = state
            NAppearance.apply()
            NStufe.migrate()
            NStufe.applyLook()
            NTaskRules.repairOnce(state)
            doneCounts = NTaskRules.doneCounts(state.tasks)
            for id in KStepIntentHook.drain() { NWidgetSteps.complete(id) }
            if let url = KQuickAction.take() { handle(url) }
            if shot == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { checkReview() } }
            publishWidgets()
            applyShot()
        }
        .task {
            for _ in 0..<8 {
                if let scan = KApplianceScan.takePending() { scanPopup = scan; break }
                try? await Task.sleep(for: .milliseconds(500))
            }
            KApplianceMirror.publish()
        }
        .task {
            guard shot == nil else { return }
            await KOMPASSReminders.syncAllAppointments(CalendarStore.shared.entries)
            await KOMPASSReminders.syncAllTasks(state.tasks)
            NAutoBackup.runIfDue(state)
            pullIPad()
            await NAppleCalendar.shared.start()
            await NNotify.syncTransitions(NCalendarMerge.entries)
            NTravel.scheduleAll()
            publishWidgets()
        }
    }

    // MARK: Bereiche

    @ViewBuilder private var content: some View {
        switch tab {
        case .jetzt:
            NNowScreen(open: { session = $0 }, showSearch: { showSearch = true }, showMe: { showMe = true },
                       capture: { capture = NCaptureRequest() }, openTask: { taskPage = NTaskRef(id: $0) }, shotDate: shotDate,
                       openVault: { vaultOpen = true }, zoom: zoomNS)
        case .machen:
            NMachenScreen(open: { session = $0 }, showMe: { showMe = true }, openTask: { taskPage = NTaskRef(id: $0) })
        case .plan:
            NPlanScreen(segment: $planSegment, open: { session = $0 }, showMe: { showMe = true }, openTask: { taskPage = NTaskRef(id: $0) })
        case .kopf:
            NKopfScreen(showMe: { showMe = true }, capture: { capture = NCaptureRequest() })
        }
    }

    private func select(_ item: NTab) {
        guard item != tab else {
            // Nochmal auf den Reiter: alles schliessen, zurueck nach oben.
            if item == .jetzt { NotificationCenter.default.post(name: .nScrollTop, object: nil) }
            return
        }
        NHaptic.tap()
        sparks = Date()
        withAnimation(motion.any ? .spring(response: 0.42, dampingFraction: 0.82) : nil) { tab = item }
    }

    private var tabBar: some View {
        // 3.0 Anchor: dunkle Pille, aktiver Punkt weiss. 4.2: Zentrale ist raus, Machen ist wieder ein Reiter.
        let activeBg: Color = .white
        let activeInk: Color = nColor(0x16181D)
        let idle: Color = Color.white.opacity(0.6)
        return HStack(spacing: 2) {
            ForEach(NTab.allCases) { item in
                Button { select(item) } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.symbol).font(.system(size: 17, weight: .semibold))
                            .symbolEffect(.bounce, value: tab == item)
                        Text(item.rawValue).font(.system(size: 10.5, weight: tab == item ? .bold : .medium))
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .foregroundStyle(tab == item ? activeInk : idle)
                    .background {
                        if tab == item {
                            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(activeBg)
                                .shadow(color: activeBg.opacity(0.15), radius: 10, y: 2)
                                .matchedGeometryEffect(id: "tabPill", in: tabNS)
                                .overlay { NPixelSparks(trigger: sparks).allowsHitTesting(false) }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .padding(6)
        .background(nColor(0x16181D, 0.97), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.white.opacity(0.06)))
        .shadow(color: .black.opacity(palette.dark ? 0.35 : 0.18), radius: 16, y: 6)
    }

    private var plusButton: some View {
        Image(systemName: "plus")
            .font(.system(size: 26, weight: .bold))
            .foregroundStyle(palette.accentInk)
            .frame(width: 60, height: 64)
            .background(LinearGradient(colors: [palette.accent, palette.accent2], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: palette.accent2.opacity(0.45), radius: 12, y: 4)
            .onTapGesture { NHaptic.tap(); capture = NCaptureRequest() }
            .onLongPressGesture(minimumDuration: 0.35) { NHaptic.heavy(); capture = NCaptureRequest(voice: true) }
            .accessibilityElement()
            .accessibilityLabel("Festhalten")
            .accessibilityHint("Lang drücken zum Sprechen")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { capture = NCaptureRequest() }
    }

    // MARK: Abschluss, Morgen, Hinweise

    private func completed() {
        publishWidgets()
        let now = Date()
        guard let task = state.tasks.filter({ ($0.lastCompletedDate.map { now.timeIntervalSince($0) < 5 } ?? false) })
            .max(by: { ($0.lastCompletedDate ?? .distantPast) < ($1.lastCompletedDate ?? .distantPast) }) else { return }
        let minutes = NStats.finish(task.id, at: now)
        let gain = NStufe.reward(taskID: task.id, steps: task.steps.count, now: now)
        // Wieder geoeffnet und erneut abgehakt: kein zweiter Eintrag im Rueckblick.
        if gain.xp > 0 {
            NWeekLog.add(NLogEntry(date: now.timeIntervalSince1970, title: task.title, minutes: minutes, estimate: NStats.estimate(task.id), gems: gain.xp))
        }
        let done = NToday.lapsDone(state.tasks)
        let total = done + NToday.available(state.tasks).count
        if done >= total { NWeekLog.bossDay(now) }
        guard rewards && gamify else { NHaptic.success(); return }
        // 3.0: Auf "Jetzt" fliegt der Lichtpunkt in die Tagesleiste, im Fokus gibt es "Geschafft".
        // Kein zusaetzlicher Jubel-Bildschirm darueber.
        if session == nil && tab == .jetzt { return }
        if case .focus = session { return }
        let result = NFinish(title: task.title, lap: done, total: total,
                             minutes: minutes, estimate: NStats.estimate(task.id), xp: gain.xp, from: gain.from, to: gain.to, unlocks: gain.new)
        if session != nil { pendingFinish = result; return }
        // Auf "Jetzt" erst das Zieltor bzw. den Boss auf der Buehne zeigen, dann den Jubel.
        let delay: Double = tab == .jetzt && motion.any ? (result.lap >= result.total ? 2.4 : 1.7) : 0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { withAnimation { finish = result } }
    }

    private func checkReview() {
        guard shot == nil, review == nil, session == nil, finish == nil, let week = NWeekLog.dueReview() else { return }
        NWeekLog.markShown(week)
        review = NReviewRef(date: week)
    }

    /// 2.9: Neue Tagebuch-Seiten vom iPad abholen.
    private func pullIPad() {
        Task {
            let n = await NIPadImport.run(state)
            if n > 0 { show(n == 1 ? "Tagebuch-Eintrag vom iPad übernommen" : "\(n) Tagebuch-Einträge vom iPad übernommen") }
        }
    }

    private func show(_ message: String) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { toast = message }
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            withAnimation(.easeOut(duration: 0.2)) { if toast == message { toast = nil } }
        }
    }

    private func publishWidgets() {
        KWidgetBridge.publish(tasks: state.tasks, settings: state.settings, appointments: NCalendarMerge.entries)
    }

    /// 4.0: Nach drei oder mehr Tagen Pause freundlich begruessen und Altes in die Spaeter-Kiste legen.
    private func checkComeback() {
        guard shot == nil, !NVariante.freunde || onboarded, comeback == nil else { return }
        // Erst nach dem Splash, damit die Begruessung ihn nicht verdeckt.
        if splash { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { checkComeback() }; return }
        if let result = NLaterBox.comeback(state) {
            comeback = NComeback(days: result.days, boxed: result.boxed)
            publishWidgets()
            return
        }
        checkPlanning()
    }

    /// 4.2: Morgenplanung ist Pflicht: Sie kommt beim Oeffnen, bis sie gemacht ist. "Spaeter" schiebt sie
    /// bis zum naechsten Oeffnen. Ein Start ueber Widget, Siri, NFC oder Mitteilung geht direkt zum Ziel.
    private func checkPlanning() {
        guard shot == nil, !NVariante.freunde, !morningPlan, !eveningPlan, !leaveOpen else { return }
        if deepLinked { deepLinked = false; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard !deepLinked, session == nil, comeback == nil, NTWToday.morningDue() else { deepLinked = false; return }
            morningPlan = true
        }
    }

    private func handle(_ url: URL) {
        guard url.scheme?.lowercased() == KWidgetConstants.scheme else { return }
        splash = false
        deepLinked = true
        switch url.host?.lowercased() {
        case "now": tab = .jetzt
        case "morgenplanung", "planung": tab = .jetzt; eveningPlan = false; morningPlan = true
        case "abendplanung": tab = .jetzt; morningPlan = false; eveningPlan = true
        case "aufbruch": tab = .jetzt; leaveOpen = true
        // 4.4: Bin da aus der Live-Aktivität
        case "binda":
            tab = .jetzt
            if let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value {
                NTWArrival.mark(id)
            }
        case "timers": timersOpen = true
        case "schatz", "stufe": if gamify { vaultOpen = true }
        case "thought": tab = .jetzt; capture = NCaptureRequest(preset: .gedanke)
        case "capture": capture = NCaptureRequest()
        case "calendar": tab = .plan; planSegment = .kalender
        case "zentrale": tab = .jetzt
        case "medication": tab = .jetzt; medicationOpen = true
        case "timer":
            tab = .jetzt
            if let device = url.pathComponents.dropFirst().first, KTimerStore.appliances.contains(device) {
                scanPopup = KApplianceScan(device: device)
            }
        case "journal":
            journalOpen = true
        case "fokus":
            tab = .jetzt
            if let task = NToday.next(state.tasks, energy: NSiriState.energy) { session = .focus(task.id) }
        case "focus":
            tab = .jetzt
            if let raw = url.pathComponents.dropFirst().first, let id = UUID(uuidString: raw),
               state.tasks.contains(where: { $0.id == id && $0.isAvailable }) {
                session = .scene(id)
            }
        default: break
        }
    }

    // MARK: Bildschirmfotos im Simulator (nur Pruefung, nie auf dem iPhone)

    private func applyShot() {
        #if targetEnvironment(simulator)
        guard let shot else { return }
        if shot != "splash" { splash = false }
        NDemoData.seed(state)
        switch shot {
        case "machen": tab = .machen
        case "plan": tab = .plan
        case "woche": tab = .plan; planSegment = .woche
        case "kalender": tab = .plan; planSegment = .kalender
        case "journal-shot": UserDefaults.standard.set(1, forKey: "kompass.n.journalTab.v1"); journalOpen = true
        case "tagebuch-shot": UserDefaults.standard.set(0, forKey: "kompass.n.journalTab.v1"); journalOpen = true
        case "sicherung":
            let msg = NAutoBackup.run(state)
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Sicherungen")
            let files = (try? FileManager.default.contentsOfDirectory(atPath: docs.path)) ?? []
            let sizes = files.map { f in "\(f)=\((try? FileManager.default.attributesOfItem(atPath: docs.appendingPathComponent(f).path)[.size] as? Int) ?? 0)" }
            NSLog("KTEST sicherung \(msg) \(sizes.joined(separator: ", "))")
            showMe = true
        case "kopf": tab = .kopf
        case "hand-test": tab = .kopf; handTest = true
        case "ipad-import":
            NSLog("KTEST tagesindex \(NSWContent.dayIndex()) impuls=\(NSWContent.diaryPrompt())")
            Task {
                let n = await NIPadImport.run(state)
                let e = state.journal.first { NJournalMeta.hasHandwriting($0.id) }
                NSLog("KTEST ipad-import n=\(n) body=\(e?.body.replacingOccurrences(of: "\n", with: " | ") ?? "-") info=\(NIPadImport.lastInfo)")
                UserDefaults.standard.set(0, forKey: "kompass.n.journalTab.v1"); journalOpen = true
            }
        case "zeit":
            let item = KAppointment(title: "Zahnarzt", start: Date().addingTimeInterval(50 * 60))
            NTravel.set(item.id, 20, appointment: item)
            CalendarStore.shared.save(item)
        case "festhalten": capture = NCaptureRequest()
        case "ich": showMe = true
        case "aufgabe": if let task = state.tasks.first(where: { $0.steps.count > 2 }) { taskPage = NTaskRef(id: task.id) }
        case "ziel": finish = NFinish(title: "Wäsche", lap: 4, total: 8, minutes: 14, estimate: 10)
        case "ziel-boss": finish = NFinish(title: "Steuerunterlagen sortieren", lap: 6, total: 6, minutes: 32, estimate: 30)
        case "boss", "feierabend":
            let keep = shot == "boss" ? 1 : 0
            var open = 0
            for i in state.tasks.indices where !state.tasks[i].done && (state.tasks[i].nextDueDate.map { $0 <= Date() } ?? true) {
                if open < keep && state.tasks[i].title.hasPrefix("Bad") { open += 1; continue }
                state.tasks[i].done = true; state.tasks[i].lastCompletedDate = Date()
            }
        case "schatz-shot": NStufe.xp = 190; NStufe.applyLook(); vaultOpen = true
        case "aufstieg": NStufe.xp = 160; finish = NFinish(title: "Wäsche", lap: 3, total: 6, minutes: 12, estimate: 15, xp: 25, from: 3, to: 4, unlocks: NStufe.unlocks.filter { $0.stufe == 4 })
        case "review-shot":
            for (i, t) in state.tasks.prefix(5).enumerated() {
                NWeekLog.add(NLogEntry(date: Date().addingTimeInterval(Double(-i) * 86400 * 0.6).timeIntervalSince1970, title: t.title, minutes: 8 + i * 3, estimate: 15, gems: 9))
            }
            review = NReviewRef(date: Date())
        case "fokus-neu": if let task = state.tasks.first(where: { $0.steps.count > 2 }) { session = .focus(task.id) }
        case "zwei": if let task = NToday.available(state.tasks).first { session = .twoMinutes(task.id) }
        case "szene": if let task = NToday.available(state.tasks).first { session = .scene(task.id) }
        case "auto-reopen":
            if let i = state.tasks.firstIndex(where: { $0.steps.count > 1 && $0.repeatEveryDays == nil && !$0.done }) {
                let id = state.tasks[i].id
                for k in state.tasks[i].steps.indices { state.tasks[i].steps[k].done = true }
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    NSLog("KTEST reopen nach Abhaken done=\(state.tasks.first { $0.id == id }?.done ?? false) xp=\(NStufe.xp)")
                    finish = nil
                    state.completeTask(id: id) // wieder oeffnen
                    try? await Task.sleep(for: .seconds(3))
                    NSLog("KTEST reopen nach Oeffnen done=\(state.tasks.first { $0.id == id }?.done ?? true) finish=\(finish != nil) xp=\(NStufe.xp)")
                }
            }
        case "auto-einzeln", "auto-schritte":
            let want = shot == "auto-einzeln" ? "Steuer" : "Bad"
            if let task = state.tasks.first(where: { $0.title.hasPrefix(want) }) {
                NSLog("KTEST oeffne \(task.title) laps=\(NToday.lapsDone(state.tasks))")
                session = .scene(task.id)
                Task {
                    try? await Task.sleep(for: .seconds(25))
                    let t = state.tasks.first(where: { $0.id == task.id })
                    NSLog("KTEST danach \(task.title) done=\(t?.done ?? false) last=\(String(describing: t?.lastCompletedDate)) laps=\(NToday.lapsDone(state.tasks)) session=\(session == nil ? "zu" : "offen")")
                }
            }
        default:
            if shot.hasPrefix("alt-") { legacyShot = NLegacyShot(id: String(shot.dropFirst(4))) }
        }
        #endif
    }
}

struct NComeback: Identifiable {
    let id = UUID()
    let days: Int
    let boxed: Int
}
