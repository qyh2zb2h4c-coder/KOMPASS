import SwiftUI

// 2.0: Gemeinsame Rennstrecken-Grafik fuer App und Widgets. Der Grundriss ist der
// Red Bull Ring (Spielberg), normiert auf 0...1 aus den Streckendaten der Zentrale.
struct KCarSprite: View {
    var body: some View {
        Canvas { context, size in
            let u = min(size.width / 22, size.height / 8)
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) {
                context.fill(Path(CGRect(x: x * u, y: y * u, width: w * u, height: h * u)), with: .color(c))
            }
            let blue = Color(red: 0.15, green: 0.28, blue: 1), orange = Color(red: 1, green: 0.54, blue: 0.17)
            let ink = Color(red: 0.02, green: 0.02, blue: 0.1)
            r(0, 1, 3, 4, orange); r(0, 0, 3, 1, ink)
            r(2, 3, 17, 3, blue); r(8, 1, 5, 2, blue); r(9, 1, 2, 1, ink); r(10, 0, 3, 1, Color(red: 1, green: 0.82, blue: 0.37))
            r(18, 4, 4, 2, orange)
            r(2, 5, 5, 3, ink); r(3, 6, 3, 1, Color(red: 0.43, green: 0.47, blue: 0.72))
            r(14, 5, 5, 3, ink); r(15, 6, 3, 1, Color(red: 0.43, green: 0.47, blue: 0.72))
        }
        .aspectRatio(22.0 / 8.0, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Strecke mit Runden: erledigte Punkte orange, der naechste gelb, der Rest dunkel.
