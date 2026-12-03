import SwiftUI
import AVFoundation

// 2.8: Vorlesen mit einer deutschen Stimme des iPhones und die Stimmenauswahl.
// Die Spracherkennung selbst laeuft ueber K1SpeechCapture (nur auf dem Geraet).

enum NVoice {
    static let voiceKey = "kompass.n.voice.v1"
    static let rateKey = "kompass.n.voiceRate.v1"

    /// Alle deutschen Stimmen, die Apple fuer Apps freigibt. Beste Qualitaet zuerst.
    static var voices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("de") }
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
            .sorted { a, b in
                if a.quality.rawValue != b.quality.rawValue { return a.quality.rawValue > b.quality.rawValue }
                if (a.language == "de-DE") != (b.language == "de-DE") { return a.language == "de-DE" }
                return a.name < b.name
            }
    }

    static var current: AVSpeechSynthesisVoice? {
        if let id = UserDefaults.standard.string(forKey: voiceKey), let v = AVSpeechSynthesisVoice(identifier: id) { return v }
        return voices.first ?? AVSpeechSynthesisVoice(language: "de-DE")
    }

    static var rate: Float {
        let r = UserDefaults.standard.double(forKey: rateKey)
        return r == 0 ? AVSpeechUtteranceDefaultSpeechRate : Float(r)
    }

    static func qualityName(_ v: AVSpeechSynthesisVoice) -> String {
        switch v.quality {
        case .premium: return "Premium"
        case .enhanced: return "Erweitert"
        default: return "Standard"
        }
    }

    static func region(_ v: AVSpeechSynthesisVoice) -> String {
        switch v.language {
        case "de-AT": return "Österreich"
        case "de-CH": return "Schweiz"
        default: return "Deutschland"
        }
    }

    /// Macht KI-Text vorlesbar: keine Sternchen, Rauten, Aufzaehlungszeichen.
    static func speakable(_ text: String) -> String {
        var t = text
        for mark in ["**", "__", "#", "`", "*", "•"] { t = t.replacingOccurrences(of: mark, with: "") }
        t = t.replacingOccurrences(of: "z. B.", with: "zum Beispiel").replacingOccurrences(of: "z.B.", with: "zum Beispiel")
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Liest Text vor und meldet, wenn es fertig ist.
@MainActor
final class NSpeaker: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var speaking = false
    private let synth = AVSpeechSynthesizer()
    private var onDone: (() -> Void)?

    override init() {
        super.init()
        synth.delegate = self
        // Das System kuemmert sich um die Audio-Sitzung, damit Aufnahme und Vorlesen sich nicht stoeren.
        synth.usesApplicationAudioSession = false
    }

    func speak(_ text: String, voice: AVSpeechSynthesisVoice? = nil, done: (() -> Void)? = nil) {
        stop()
        let clean = NVoice.speakable(text)
        guard !clean.isEmpty else { done?(); return }
        let u = AVSpeechUtterance(string: clean)
        u.voice = voice ?? NVoice.current
        u.rate = NVoice.rate
        u.postUtteranceDelay = 0.1
        onDone = done
        speaking = true
        synth.speak(u)
    }

    func stop() {
        onDone = nil
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        speaking = false
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in
            self.speaking = false
            let done = self.onDone
            self.onDone = nil
            done?()
        }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        Task { @MainActor in self.speaking = false }
    }
}

/// Auswahl der Vorlesestimme mit Hoerprobe.
struct NVoicePickerView: View {
    @Environment(\.nPalette) private var p
    @StateObject private var speaker = NSpeaker()
    @AppStorage(NVoice.voiceKey) private var chosen = ""
    @AppStorage(NVoice.rateKey) private var rate = Double(AVSpeechUtteranceDefaultSpeechRate)
    @State private var voices: [AVSpeechSynthesisVoice] = []

    private var activeID: String { chosen.isEmpty ? (NVoice.current?.identifier ?? "") : chosen }
    private let sample = "Hallo, ich bin deine Stimme in KOMPASS. Erzähl mir einfach, was dir durch den Kopf geht."

    var body: some View {
        List {
            Section {
                ForEach(voices, id: \.identifier) { v in
                    Button {
                        chosen = v.identifier
                        NHaptic.tap()
                        speaker.speak(sample, voice: v)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: activeID == v.identifier ? "checkmark.circle.fill" : "circle")
                                .font(.title3).foregroundStyle(activeID == v.identifier ? p.accent2 : p.faint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(v.name).font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(p.ink)
                                Text("\(NVoice.qualityName(v)), \(NVoice.region(v))").font(.caption).foregroundStyle(p.sub)
                            }
                            Spacer()
                            Image(systemName: "speaker.wave.2.fill").foregroundStyle(p.sub)
                        }
                    }
                    .listRowBackground(p.card)
                }
                if voices.isEmpty {
                    Text("Keine deutsche Stimme gefunden.").foregroundStyle(p.sub).listRowBackground(p.card)
                }
            } header: {
                Text("Antippen zum Anhören und Auswählen")
            }
            Section("Tempo") {
                VStack(alignment: .leading, spacing: 6) {
                    Slider(value: $rate, in: 0.38...0.6) { editing in
                        if !editing { speaker.speak("So schnell spreche ich jetzt.") }
                    }
                    HStack {
                        Text("Ruhiger"); Spacer(); Text("Schneller")
                    }
                    .font(.caption).foregroundStyle(p.sub)
                }
                .listRowBackground(p.card)
            }
            Section {
                Text("Die Siri-Stimmen gibt Apple nicht für Apps frei. Am natürlichsten klingen die Premium-Stimmen. Du lädst sie unter Einstellungen → Bedienungshilfen → Gesprochene Inhalte → Stimmen → Deutsch. Danach erscheinen sie automatisch hier.")
                    .font(.footnote).foregroundStyle(p.sub)
                    .listRowBackground(p.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(p.bg.ignoresSafeArea())
        .navigationTitle("Vorlesestimme")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { voices = NVoice.voices }
        .onDisappear { speaker.stop() }
    }
}
