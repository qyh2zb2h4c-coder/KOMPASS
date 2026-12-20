import SwiftUI

// 2.0: "Ich" – Gesundheit, Zuhause und alle Schalter der App an einem Ort.

struct NIchScreen: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(NPrefs.motion) private var motion = "lebendig"
    @AppStorage(NPrefs.sounds) private var sounds = true
    @AppStorage(NSound.packKey) private var soundPack = NSound.pack
    @AppStorage(NPrefs.parallax) private var parallax = true
    @AppStorage(NPrefs.appearance) private var appearance = "tageszeit"
    @AppStorage(NPrefs.splash) private var splash = true
    @AppStorage(NPrefs.zentraleIntro) private var zentraleIntro = true
    @AppStorage(NPrefs.hyperfocus) private var hyperfocus = true
    @AppStorage(NPrefs.transitions) private var transitions = true
    @AppStorage(NPrefs.notifyCap) private var cap = 6
    @AppStorage(NPrefs.quietFrom) private var quietFrom = 22
    @AppStorage(NPrefs.quietTo) private var quietTo = 7
    @AppStorage(NPrefs.medHours) private var medHours = 0
    @AppStorage(NPrefs.rewards) private var rewards = true
    @AppStorage(NPrefs.haptics) private var haptics = true
    @AppStorage(NPrefs.gamification) private var gamify = true
    @AppStorage(NPrefs.splashMode) private var splashMode = "immer"
    @AppStorage(NDrift.key) private var driftMinutes = 5
    @State private var showTimers = false
    @State private var showVault = false
    @State private var showReview = false

    var body: some View {
        NavigationStack {
            List {
                if NVariante.freunde {
                    Section("Anchor") {
                        Button { UserDefaults.standard.set(false, forKey: NVariante.onboardedKey) } label: {
                            row("Einführung ansehen", "So funktioniert Anchor, in einer Minute", "sparkles.rectangle.stack")
                        }
                        .foregroundStyle(.primary)
                    }
                } else {
                    Section {
                        Toggle(isOn: $gamify) { row("Zentrale und Spiel-Elemente", "Zentrale, 8-Bit-Szenen, Stufen und Jubel", "gamecontroller") }
                    } header: { Text("Anchor") } footer: {
                        Text("Aus: nur die ruhige Anchor-App zum Sortieren und Erledigen. Deine Stufe und alle Daten bleiben erhalten.")
                    }
                }
                Section("Fortschritt") {
                    if gamify && !NVariante.freunde {
                        Button { showVault = true } label: { row("Deine Stufe", "Erfahrung, neue Welten und Moves", "sparkles") }
                            .foregroundStyle(.primary)
                    }
                    Button { showReview = true } label: { row("Wochenrückblick", "Was diese Woche geschafft ist", "chart.bar") }
                        .foregroundStyle(.primary)
                }
                if !NVariante.freunde {
                    Section {
                        NavigationLink { TWAnkerArbeitView().nSkin() } label: { row("Anker und Arbeit", "Feste Punkte, Schichten, Nebenjob", "clock.badge.checkmark") }
                        NavigationLink { TWUmzugView().nSkin() } label: { row("Umzug aus Tagwerk", TWStore.shared.importedAt == nil ? "Einrichtung aus Tagwerk übernehmen" : "Erledigt. Nochmal einlesen geht jederzeit", "arrow.down.doc") }
                    } header: { Text("Tag und Planung") }
                }
                Section("KI") {
                    NavigationLink { NLocalAIView().nSkin() } label: { row("KI auf dem iPhone", NLocalAI.shared.isDownloaded ? "Geladen, privat auf dem Gerät" : (NAppleAI.available ? "Apple-KI aktiv. Eigenes Modell für bessere Antworten laden" : "Einmal herunterladen, dann privat"), "cpu") }
                    NavigationLink { NVoicePickerView().nSkin() } label: { row("Vorlesestimme", "Für Gespräch und Haushalt-Tipps", "speaker.wave.2") }
                }
                Section("Gesundheit") {
                    NavigationLink { NMedikationView().nSkin() } label: { row("Medikation", "Einnahme, Vorrat, Uhrzeiten", "pills") }
                    NavigationLink { NJournalView().nSkin() } label: { row("Journal", "Tagebuch, Selbstwert und Gefühle", "heart.text.square") }
                }
                Section {
                    Button { showTimers = true } label: { row("Haushaltstimer", "Laufzeiten der Geräte", "washer") }
                        .foregroundStyle(.primary)
                    NavigationLink { NNfcInfo().nSkin() } label: { row("NFC-Sticker", "Timer mit einem Tippen starten", "wave.3.right") }
                } header: { Text("Zuhause") }
                Section {
                    Picker(selection: $motion) {
                        Text("Lebendig").tag("lebendig")
                        Text("Sanft").tag("sanft")
                        Text("Aus").tag("aus")
                    } label: { row("Bewegung", "Spielwelt, Schimmer, Glühen", "sparkles") }
                    Toggle(isOn: $sounds) { row("Töne", "Respektiert den Stummschalter", "speaker.wave.2") }
                        .onChange(of: sounds) { _, on in if on { NSound.shared.play(.done) } }
                    if sounds {
                        Picker(selection: $soundPack) {
                            ForEach(NSound.packs, id: \.id) { item in Text(item.name).tag(item.id) }
                        } label: { row("Soundpaket", "Tief und weich, Klavier, Synth, 8-Bit oder nur Vibration", "music.note") }
                        .onChange(of: soundPack) { _, value in
                            if value == "vibration" { NHaptic.success() } else { NSound.shared.play(.done) }
                        }
                    }
                    Toggle(isOn: $parallax) { row("Neigen", "Spielwelt bewegt sich mit dem iPhone", "gyroscope") }
                    Toggle(isOn: $haptics) { row("Vibration", "Kurzes Feedback beim Abhaken", "iphone.radiowaves.left.and.right") }
                    if gamify && !NVariante.freunde {
                        Toggle(isOn: $rewards) { row("Level geschafft", "Kurzer Jubel nach jeder erledigten Aufgabe", "flag.checkered") }
                    }
                    Toggle(isOn: $splash) { row("Splash beim Start", "Gewitter, Anker, Sonne. Antippen überspringt", "light.beacon.max") }
                    Picker(selection: $driftMinutes) {
                        Text("Aus").tag(0)
                        Text("Nach 3 Min.").tag(3)
                        Text("Nach 5 Min.").tag(5)
                        Text("Nach 10 Min.").tag(10)
                    } label: { row("Drift-Check im Fokus", "Fragt sanft nach, wenn das Handy still liegt oder du woanders bist", "figure.walk.motion") }
                    if splash {
                        Picker(selection: $splashMode) {
                            Text("Immer in voller Länge").tag("immer")
                            Text("Voll nur beim ersten Öffnen am Tag").tag("ersterTag")
                        } label: { row("Länge", "Danach eine schnelle Kurzfassung", "timer") }
                    }
                    if gamify && !NVariante.freunde {
                        Toggle(isOn: $zentraleIntro) { row("Einstieg in die Zentrale", "Rennwagen und Ball krachen ineinander", "flag.2.crossed") }
                    }
                } header: { Text("Bewegung und Töne") } footer: {
                    Text("„Bewegung reduzieren“ in den iPhone-Einstellungen stoppt alle Animationen automatisch.")
                }
                Section {
                    Picker(selection: $appearance) {
                        Text("Nach Tageszeit").tag("tageszeit")
                        Text("Immer hell").tag("hell")
                        Text("Immer dunkel").tag("dunkel")
                        Text("Wie das iPhone").tag("system")
                    } label: { row("Darstellung", "Tagsüber hell, abends dunkel", "circle.lefthalf.filled") }
                } header: { Text("Aussehen") }
                Section {
                    Stepper(value: $cap, in: 2...12) { row("Höchstens \(cap) neue Hinweise am Tag", "Gilt für Übergänge und Pausen", "bell.badge") }
                    Stepper(value: $quietFrom, in: 18...23) { row("Ruhe ab \(quietFrom) Uhr", "Keine neuen Hinweise", "moon") }
                    Stepper(value: $quietTo, in: 5...10) { row("Ruhe bis \(quietTo) Uhr", "", "sunrise") }
                    Toggle(isOn: $transitions) { row("Hinweis vor Terminen", "10 Minuten vorher, sanft", "figure.walk.motion") }
                    Toggle(isOn: $hyperfocus) { row("Pause-Frage im Fokus", "Nach 90 Minuten", "cup.and.saucer") }
                } header: { Text("Mitteilungen") } footer: {
                    Text("Deine eigenen Erinnerungen (Medikation, Aufgaben, Termine) laufen wie eingestellt weiter.")
                }
                Section("Kalender") {
                    NavigationLink { NCalendarSettings().nSkin() } label: { row("Apple-Kalender", "Live, Kalenderauswahl, Wegzeit", "calendar") }
                }
                Section("Daten") {
                    NavigationLink { NAutoBackupView().nSkin() } label: { row("Automatische Sicherung", NAutoBackup.folderName.map { "Ordner: \($0)" } ?? "Noch keinen sicheren Ordner gewählt", "clock.arrow.circlepath") }
                    NavigationLink { BackupView().nSkin() } label: { row("Sicherung", "A2 exportieren und einlesen", "externaldrive") }
                    NavigationLink { NDatenView().nSkin() } label: { row("Datenschutz und Export", "Alles bleibt auf dem iPhone", "lock.shield") }
                }
                Section {
                    Text("Anchor \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Ich")
            .nSkin()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .sheet(isPresented: $showVault) { NStufeView() }
            .sheet(isPresented: $showReview) { NReviewView(weekDate: Date()) }
            .sheet(isPresented: $showTimers) { NHaushaltView().nSkin() }
        }
    }

    private func row(_ title: String, _ subtitle: String, _ symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(nColor(0xFF6A1F))
        }
    }
}

struct NNfcInfo: View {
    var body: some View {
        List {
            Section {
                Text("Ein NFC-Sticker am Gerät startet den passenden Timer, ohne die App zu suchen.")
            }
            Section("So richtest du einen Sticker ein") {
                Label("Kurzbefehle-App öffnen, Automation, NFC", systemImage: "1.circle")
                Label("Sticker scannen und benennen", systemImage: "2.circle")
                Label("Aktion „Haushaltstimer starten“ von Anchor wählen", systemImage: "3.circle")
                Label("Gerät auswählen und „Sofort ausführen“ einschalten", systemImage: "4.circle")
            }
            Section {
                Text("Nach dem Scan startet der Timer direkt, ohne dass die App aufgeht. Die Zeit läuft in der Dynamic Island und auf dem Sperrbildschirm. Ein Schritt mit „Stickerscan“ im Text hakt sich selbst ab.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("NFC-Sticker")
    }
}

/// 2.2: ersetzt die alten "Weiteren Einstellungen" (dort lagen noch die Designwelten von 1.x).
struct NDatenView: View {
    @EnvironmentObject private var state: AppState
    var body: some View {
        List {
            Section {
                Label("Alles liegt nur auf diesem iPhone. Kein Konto, keine Cloud, kein Tracking.", systemImage: "lock.shield")
                Label("Sicherungen machst du selbst unter „Sicherung“.", systemImage: "externaldrive")
            }
            Section {
                ShareLink(item: journalText) { Label("Journal als Text teilen", systemImage: "square.and.arrow.up") }
                    .disabled(state.journal.isEmpty)
            } header: { Text("Export") } footer: {
                Text("Die Textdatei enthält persönliche Angaben. Bewahre sie geschützt auf.")
            }
            Section {
                Text("Anchor ist ein Alltagsbegleiter, keine Diagnose- oder Therapie-App.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Datenschutz und Export")
    }

    private var journalText: String {
        state.journal.map { entry in
            let mood = entry.mood.map { "Stimmung \($0)/5" } ?? "Ohne Stimmung"
            return "\(entry.date.formatted(date: .numeric, time: .shortened)), \(mood)\n\(entry.title)\n\(entry.body)"
        }.joined(separator: "\n\n---\n\n")
    }
}
