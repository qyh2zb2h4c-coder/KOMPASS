import SwiftUI

// 2.0: Gemeinsame Rennstrecken-Grafik fuer App und Widgets. Der Grundriss ist der
// Red Bull Ring (Spielberg), normiert auf 0...1 aus den Streckendaten der Zentrale.
enum KTrack {
    static let aspect: CGFloat = 1.585
    static let raw: [(CGFloat, CGFloat)] = [(0.667, 0.896), (0.598, 0.925), (0.427, 0.999), (0.394, 0.948), (0.352, 0.859), (0.307, 0.756), (0.271, 0.666), (0.239, 0.577), (0.186, 0.393), (0.171, 0.344), (0.149, 0.287), (0.114, 0.220), (0.056, 0.128), (0.003, 0.044), (0.006, 0.015), (0.064, 0.003), (0.107, 0.000), (0.152, 0.001), (0.195, 0.007), (0.245, 0.020), (0.397, 0.066), (0.466, 0.081), (0.615, 0.091), (0.635, 0.111), (0.637, 0.141), (0.618, 0.189), (0.607, 0.212), (0.585, 0.242), (0.561, 0.263), (0.532, 0.278), (0.501, 0.286), (0.468, 0.283), (0.340, 0.250), (0.309, 0.261), (0.286, 0.293), (0.276, 0.337), (0.277, 0.382), (0.343, 0.570), (0.370, 0.604), (0.407, 0.609), (0.438, 0.581), (0.450, 0.557), (0.462, 0.534), (0.488, 0.498), (0.529, 0.468), (0.554, 0.459), (0.752, 0.453), (0.904, 0.447), (0.936, 0.456), (0.959, 0.492), (0.967, 0.519), (0.998, 0.685), (0.998, 0.711), (0.983, 0.735), (0.946, 0.767), (0.922, 0.783), (0.894, 0.798), (0.667, 0.896)]

    static func points(in rect: CGRect) -> [CGPoint] {
        raw.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) }
    }

    static func path(in rect: CGRect) -> Path {
        var path = Path()
        let pts = points(in: rect)
        guard let first = pts.first else { return path }
        path.move(to: first)
        for p in pts.dropFirst() { path.addLine(to: p) }
        path.closeSubpath()
        return path
    }

    /// Punkt und Fahrtrichtung (Bogenmass) bei einem Anteil der Runde.
    static func position(_ fraction: Double, in rect: CGRect) -> (CGPoint, Double) {
        let pts = points(in: rect)
        guard pts.count > 1 else { return (CGPoint(x: rect.midX, y: rect.midY), 0) }
        var lengths: [CGFloat] = [0]
        for i in 0..<pts.count {
            let a = pts[i], b = pts[(i + 1) % pts.count]
            lengths.append(lengths[lengths.count - 1] + hypot(b.x - a.x, b.y - a.y))
        }
        let total = lengths[lengths.count - 1]
        var f = fraction.truncatingRemainder(dividingBy: 1)
        if f < 0 { f += 1 }
        let target = CGFloat(f) * total
        for i in 0..<pts.count where lengths[i + 1] >= target {
            let a = pts[i], b = pts[(i + 1) % pts.count]
            let seg = max(0.0001, lengths[i + 1] - lengths[i])
            let u = (target - lengths[i]) / seg
            return (CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u), Double(atan2(b.y - a.y, b.x - a.x)))
        }
        return (pts[0], 0)
    }

    /// Groesstes Rechteck im Seitenverhaeltnis der Strecke, mittig in einer Flaeche.
    static func fit(_ size: CGSize, padding: CGFloat) -> CGRect {
        let w = max(1, size.width - 2 * padding), h = max(1, size.height - 2 * padding)
        let width = min(w, h * aspect), height = width / aspect
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }
}

/// Erfundener Pixel-Rennwagen in KOMPASS-Farben, Seitenansicht. Keine echte Lackierung.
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
struct KTrackDrawing: View {
    let done: Int
    let total: Int
    var carFraction: Double? = nil
    var lineScale: CGFloat = 1

    var body: some View {
        Canvas { context, size in
            let rect = KTrack.fit(size, padding: 8 * lineScale)
            let path = KTrack.path(in: rect)
            let style = { (w: CGFloat) in StrokeStyle(lineWidth: w * lineScale, lineCap: .round, lineJoin: .round) }
            context.stroke(path, with: .color(.white), style: style(9))
            context.stroke(path, with: .color(Color(red: 0.88, green: 0.02, blue: 0)),
                           style: StrokeStyle(lineWidth: 9 * lineScale, lineCap: .butt, lineJoin: .round, dash: [3 * lineScale, 3 * lineScale]))
            context.stroke(path, with: .color(Color(red: 0.17, green: 0.17, blue: 0.21)), style: style(6))
            let count = max(1, min(total, 12))
            for i in 0..<count where total > 0 {
                let (p, _) = KTrack.position(Double(i) / Double(count) + 0.07, in: rect)
                let color: Color = i < done ? Color(red: 1, green: 0.54, blue: 0.17)
                    : (i == done ? Color(red: 1, green: 0.82, blue: 0.37) : Color(red: 0.23, green: 0.29, blue: 0.53))
                let d = 6 * lineScale
                context.fill(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(color))
            }
            let fraction = carFraction ?? (total > 0 ? min(0.999, Double(done) / Double(total)) : 0)
            let (p, angle) = KTrack.position(fraction + 0.07, in: rect)
            var car = context
            car.translateBy(x: p.x, y: p.y)
            car.rotate(by: .radians(angle))
            let s = 2.2 * lineScale
            car.fill(Path(CGRect(x: -4 * s, y: -1.2 * s, width: 8 * s, height: 2.4 * s)), with: .color(Color(red: 0.15, green: 0.28, blue: 1)))
            car.fill(Path(CGRect(x: 3.5 * s, y: -2 * s, width: 1.2 * s, height: 4 * s)), with: .color(Color(red: 1, green: 0.54, blue: 0.17)))
            car.fill(Path(CGRect(x: -4.6 * s, y: -2 * s, width: 1.2 * s, height: 4 * s)), with: .color(Color(red: 1, green: 0.54, blue: 0.17)))
        }
        .accessibilityHidden(true)
    }
}

/// Pixel-Rennfahrer (Helm blau, Anzug orange) mit zwei Lauf-Bildern.
struct KRunnerSprite: View {
    var frame: Int = 0
    var body: some View {
        Canvas { context, size in
            let u = min(size.width / 8, size.height / 10)
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) {
                context.fill(Path(CGRect(x: x * u, y: y * u, width: w * u, height: h * u)), with: .color(c))
            }
            let blue = Color(red: 0.15, green: 0.28, blue: 1), orange = Color(red: 1, green: 0.54, blue: 0.17)
            let navy = Color(red: 0.15, green: 0.22, blue: 0.66), ink = Color(red: 0.02, green: 0.02, blue: 0.1)
            r(2, 0, 4, 3, blue); r(3, 1, 3, 1, Color(red: 0.78, green: 0.87, blue: 1))
            r(2, 3, 4, 4, orange); r(1, 4, 1, 2, orange); r(6, 3, 1, 2, orange)
            if frame % 2 == 0 {
                r(2, 7, 2, 3, navy); r(5, 7, 2, 2, navy); r(1, 9, 2, 1, ink); r(6, 8, 2, 1, ink)
            } else {
                r(3, 7, 2, 3, navy); r(3, 9, 3, 1, ink)
            }
        }
        .aspectRatio(0.8, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Startfolge in der Live-Aktivitaet: Fahrer rennt zum Wagen, steigt ein, Wagen faehrt los.
struct KRunStrip: View {
    let phase: Int
    var height: CGFloat = 34
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let carX: CGFloat = phase >= 4 ? w - height * 2.9 : w * 0.55
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08)).frame(height: 4).offset(y: height * 0.32)
                if phase >= 4 {
                    Capsule().fill(LinearGradient(colors: [Color(red: 1, green: 0.54, blue: 0.17).opacity(0), Color(red: 1, green: 0.54, blue: 0.17)],
                                                  startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, carX), height: 4).offset(y: height * 0.32)
                }
                KCarSprite().frame(width: height * 2.75).offset(x: carX)
                if phase < 3 {
                    let runX: CGFloat = [0.02, 0.24, 0.46][max(0, min(2, phase))] * w
                    KRunnerSprite(frame: phase).frame(height: height).offset(x: runX)
                }
            }
            .frame(height: height)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
