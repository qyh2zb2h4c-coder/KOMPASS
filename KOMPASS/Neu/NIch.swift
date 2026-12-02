import SwiftUI

// 2.0: "Ich" – Gesundheit, Zuhause und alle Schalter der App an einem Ort.

struct NIchScreen: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(NPrefs.motion) private var motion = "lebendig"
    @AppStorage(NPrefs.sounds) private var sounds = true
    @AppStorage(NPrefs.parallax) private var parallax = true
    @AppStorage(NPrefs.appearance) private var appearance = "tageszeit"
    @AppStorage(NPrefs.morningLights) private var morningLights = true
    @AppStorage(NPrefs.zentraleIntro) private var zentraleIntro = true
    @AppStorage(NPrefs.hyperfocus) private var hyperfocus = true
    @AppStorage(NPrefs.transitions) private var transitions = true
    @AppStorage(NPrefs.notifyCap) private var cap = 6
    @AppStorage(NPrefs.quietFrom) private var quietFrom = 22
    @AppStorage(NPrefs.quietTo) private var quietTo = 7
    @AppStorage(NPrefs.medHours) private var medHours = 0
    @AppStorage(NPrefs.rewards) private var rewards = true
    @AppStorage(NPrefs.haptics) private var haptics = true
    @State private var showTimers = false

    var body: some View {
        NavigationStack {
            List {
                Section("Gesundheit") {
                    NavigationLink { MedicationView() } label: { row("Medikation", "Einnahme, Vorrat, Uhrzeiten", "pills") }
                    Stepper(value: $medHours, in: 0...16) {
                        row("Wirkkurve", medHours == 0 ? "Aus" : "Wirkdauer \(medHours) Std.", "waveform.path.ecg")
                    }
                    NavigationLink { WellbeingView() } label: { row("Wohlbefinden", "Journal und Gefühle", "heart.text.square") }
                }
                Section {
                    Button { showTimers = true } label: { row("Haushaltstimer", "Laufzeiten der Geräte", "washer") }
                        .foregroundStyle(.primary)
                    NavigationLink { NNfcInfo() } label: { row("NFC-Sticker", "Timer mit einem Tippen starten", "wave.3.right") }
                } header: { Text("Zuhause") }
                Section {
                    Picker(selection: $motion) {
                        Text("Lebendig").tag("lebendig")
                        Text("Sanft").tag("sanft")
                        Text("Aus").tag("aus")
                    } label: { row("Bewegung", "Strecke, Schimmer, Glühen", "sparkles") }
                    Toggle(isOn: $sounds) { row("8-Bit-Töne", "Respektiert den Stummschalter", "speaker.wave.2") }
                        .onChange(of: sounds) { _, on in if on { NSound.shared.play(.tick) } }
                    Toggle(isOn: $parallax) { row("Neigen", "Strecke bewegt sich mit dem iPhone", "gyroscope") }
                    Toggle(isOn: $haptics) { row("Vibration", "Kurzes Feedback beim Abhaken", "iphone.radiowaves.left.and.right") }
                    Toggle(isOn: $rewards) { row("Zieleinfahrt", "Nach jeder erledigten Aufgabe", "flag.checkered") }
                    Toggle(isOn: $morningLights) { row("Startampel am Morgen", "Einmal am Tag beim ersten Öffnen", "light.beacon.max") }
                    Toggle(isOn: $zentraleIntro) { row("Übergang zur Zentrale", "Lichter aus, Freizeit an", "flag.2.crossed") }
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
                Section("Daten") {
                    NavigationLink { BackupView() } label: { row("Sicherung", "A2 exportieren und einlesen", "externaldrive") }
                    NavigationLink { PreferencesView() } label: { row("Weitere Einstellungen", "Erinnerungen, Widgets, Datenschutz", "gearshape") }
                }
                Section {
                    Text("KOMPASS \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Ich")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .sheet(isPresented: $showTimers) { KHouseholdTimerView() }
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
                Label("Aktion „Haushaltstimer starten“ von KOMPASS wählen", systemImage: "3.circle")
                Label("Gerät auswählen und „Sofort ausführen“ einschalten", systemImage: "4.circle")
            }
            Section {
                Text("Nach dem Scan öffnet KOMPASS ein kurzes Fenster mit der Laufzeit. Ein Schritt mit „Stickerscan“ im Text hakt sich in der 8-Bit-Szene dann selbst ab.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("NFC-Sticker")
    }
}
