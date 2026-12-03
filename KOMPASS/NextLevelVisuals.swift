import SwiftUI
import UIKit


// Generische, zugängliche Lichtkante für wichtige Aktionen.
struct KLuminousButtonStyle: ButtonStyle {
    let world: KWorld
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .foregroundStyle(KDesignPalette.adaptive(world.theme.id, .actionText))
            .background {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(LinearGradient(colors: [world.accent, world.secondary.opacity(0.94)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                    .shadow(color: world.accent.opacity(configuration.isPressed ? 0.12 : 0.32), radius: configuration.isPressed ? 5 : 17, y: 6)
            }
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}


struct KDetailAtmosphere: View {
    let world: KWorld
    let kicker: String
    let title: String
    let subtitle: String
    let symbol: String
    var body: some View {
        KR1HeroFrame {
            HStack(spacing: 15) {
                VStack(alignment: .leading, spacing: 10) {
                    KR1Brow(text: kicker)
                    Text(title)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(world.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.subheadline).foregroundStyle(world.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: symbol)
                    .font(.system(size: 35, weight: .ultraLight))
                    .foregroundStyle(world.accent)
                    .shadow(color: world.accent.opacity(0.52), radius: 16)
            }
        }
    }
}
