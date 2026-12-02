import AVFoundation
import Foundation

// 2.0: Eigene 8-Bit-Toene, zur Laufzeit als Rechteckwelle erzeugt. Keine fremden
// Klangdateien. Die Kategorie "ambient" respektiert den Stummschalter des iPhones
// und unterbricht keine Musik. Abschaltbar unter Ich > Bewegung und Toene.
@MainActor final class NSound {
    static let shared = NSound()

    enum Cue { case tick, lap, light, go, done, save }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
    private var attached = false

    var enabled: Bool { NPrefs.bool(NPrefs.sounds, default: true) }

    func play(_ cue: Cue) {
        guard enabled, prepare(), let buffer = buffer(for: notes(cue)) else { return }
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        if !player.isPlaying { player.play() }
    }

    private func notes(_ cue: Cue) -> [(Double, Double)] {
        switch cue {
        case .tick: return [(1046.5, 0.05), (1568, 0.07)]
        case .save: return [(784, 0.05), (1174.7, 0.08)]
        case .light: return [(440, 0.16)]
        case .go: return [(880, 0.32)]
        case .done: return [(659.3, 0.09), (0, 0.03), (659.3, 0.09), (0, 0.03), (987.8, 0.22)]
        case .lap: return [(523.3, 0.08), (659.3, 0.08), (784, 0.08), (1046.5, 0.12), (0, 0.04), (784, 0.07), (1046.5, 0.28)]
        }
    }

    private func prepare() -> Bool {
        guard let format else { return false }
        if attached && engine.isRunning { return true }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            if !attached {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
                engine.mainMixerNode.outputVolume = 0.32
                attached = true
            }
            if !engine.isRunning { try engine.start() }
            return true
        } catch {
            return false
        }
    }

    private func buffer(for notes: [(Double, Double)]) -> AVAudioPCMBuffer? {
        guard let format else { return nil }
        let rate = format.sampleRate
        let total = notes.reduce(0) { $0 + $1.1 }
        let frames = AVAudioFrameCount(total * rate)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        var index = 0
        for (frequency, duration) in notes {
            let count = Int(duration * rate)
            let release = max(1.0, 0.015 * rate)
            for k in 0..<count where index < Int(frames) {
                var value: Float = 0
                if frequency > 0 {
                    let phase = (Double(k) / rate * frequency).truncatingRemainder(dividingBy: 1)
                    value = phase < 0.5 ? 0.2 : -0.2
                    let attack = min(1, Double(k) / (0.004 * rate))
                    let fade = min(1, Double(count - k) / release)
                    value *= Float(attack * fade)
                }
                data[index] = value
                index += 1
            }
        }
        return buffer
    }
}
