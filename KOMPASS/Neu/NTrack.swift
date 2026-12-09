import SwiftUI
import CoreMotion

// 2.0: Die Rennstrecke auf "Jetzt". Grundriss Red Bull Ring, Pixelgrafik in eigener
// Aufloesung (wie die 8-Bit-Szenen). Himmel und Licht folgen der echten Tageszeit,
// beim Neigen bewegen sich Berge und Strecke leicht gegeneinander.

@MainActor final class NParallax: ObservableObject {
    static let shared = NParallax()
    @Published private(set) var offset: CGSize = .zero
    private let manager = CMMotionManager()
    private var users = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let x = max(-1, min(1, motion.gravity.x * 1.6))
            let y = max(-1, min(1, (motion.gravity.y + 0.6) * 1.6))
            self.offset = CGSize(width: x, height: y)
        }
    }
    func stop() {
        users = max(0, users - 1)
        if users == 0 { manager.stopDeviceMotionUpdates(); offset = .zero }
    }
}
