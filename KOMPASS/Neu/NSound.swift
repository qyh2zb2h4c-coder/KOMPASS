import AudioToolbox
import Foundation

// 4.2: Nur noch iPhone-Systemtöne. Die eigenen Klänge und Soundpakete sind raus (Andy, 20.12.).
// Systemtöne über AudioServicesPlaySystemSound folgen immer dem Stummschalter: ist das iPhone
// stumm, ist Anchor stumm, und umgekehrt. Sie greifen nicht in die Audio-Einstellung ein,
// unterbrechen also keine Musik und keinen Podcast. Abschaltbar unter Ich › Bewegung und Töne.
@MainActor final class NSound {
    static let shared = NSound()

    enum Cue: String { case tick, lap, light, go, done, save, calm, wait }

    /// Alte Einstellung, bleibt nur lesbar. Es gibt nur noch Systemtöne.
    static let packKey = "kompass.n.soundPack.v1"
    static var pack: String { "system" }

    var enabled: Bool { NPrefs.bool(NPrefs.sounds, default: true) }

    private var last: Date = .distantPast

    func play(_ cue: Cue) {
        guard enabled else { return }
        // Nicht stapeln: zwei Töne in derselben Zehntelsekunde klingen wie ein Fehler.
        let now = Date()
        guard now.timeIntervalSince(last) > 0.08 else { return }
        last = now
        AudioServicesPlaySystemSound(NSound.id(cue))
    }

    /// Feste iOS-Systemtöne. Kurz und leise für Kleines, deutlicher für Abschlüsse und Wartezeiten.
    static func id(_ cue: Cue) -> SystemSoundID {
        switch cue {
        case .tick: return 1104    // Tastatur-Tock
        case .light: return 1057   // Tink
        case .save: return 1004    // Nachricht gesendet
        case .go: return 1113      // Aufnahme-Start
        case .done: return 1021    // Bloom
        case .lap: return 1025     // Fanfare
        case .calm: return 1114    // Aufnahme-Ende
        case .wait: return 1007    // Dreiklang, Wartezeit vorbei
        }
    }
}
