import SwiftUI

// 2.3: Wochenrueckblick. Zeigt nur, was geschafft wurde. Kein Vergleich, keine Ziele.

struct NReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nMotion) private var motion
    let weekDate: Date
    @State private var start = Date()
    @State private var grown = false

    private var sum: NWeekLog.Summary { NWeekLog.summary(for: weekDate) }

    var body: some View {
        let s = sum
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Deine Woche").font(.system(size: 32, weight: .heavy, design: .rounded))
                Text(range(s)).font(.system(size: 15, design: .rounded)).foregroundStyle(nColor(0xC9D4FF))
                TimelineView(.animation(minimumInterval: motion.any ? 1 / 30 : 1)) { context in
                    if let image = scene(context.date.timeIntervalSince(start)) {
                        Image(decorative: image, scale: 1).resizable().interpolation(.none)
                            .aspectRatio(2, contentMode: .fit)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityHidden(true)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    stat("\(s.levels)", s.levels == 1 ? "Level geschafft" : "Level geschafft")
                    stat("\(s.bosses)", s.bosses == 1 ? "Boss besiegt" : "Bosse besiegt")
                    stat(hours(s.minutes), "drangeblieben")
                    stat("\(s.gems)", "Erfahrung (EP)")
                }
                bars(s.perDay)
                if let best = s.best, let m = best.minutes, let e = best.estimate, e > m {
                    note("Bester Moment: \(best.title) in \(m) statt geplanten \(e) Minuten.")
                } else if let day = bestDay(s.perDay) {
                    note("Dein stärkster Tag war \(day).")
                }
                NWeekStoryCard(weekDate: weekDate).environment(\.nPalette, .night)
                Button("In die neue Woche") { dismiss() }
                    .buttonStyle(NPrimaryButtonStyle(height: 56))
                    .padding(.top, 6)
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.white)
        .background(RadialGradient(colors: [nColor(0x4A2290), nColor(0x121B55), nColor(0x070D24)], center: .top, startRadius: 0, endRadius: 700).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear {
            start = Date()
            NSound.shared.play(.lap)
            withAnimation(motion.any ? .spring(response: 0.9, dampingFraction: 0.75).delay(0.3) : nil) { grown = true }
        }
    }

    private func range(_ s: NWeekLog.Summary) -> String {
        let f = Date.FormatStyle().day().month(.wide).locale(Locale(identifier: "de_DE"))
        return "\(s.start.formatted(f)) bis \(s.end.addingTimeInterval(-3600).formatted(f))"
    }

    private func hours(_ minutes: Int) -> String { minutes < 60 ? "\(minutes) Min." : "\(minutes / 60):\(String(format: "%02d", minutes % 60)) Std." }

    private func bestDay(_ days: [Int]) -> String? {
        guard let m = days.max(), m > 0, let i = days.firstIndex(of: m) else { return nil }
        return ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"][i]
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 28, weight: .black, design: .monospaced)).foregroundStyle(nColor(0xFFD25E))
                .minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(nColor(0xDCE4FF))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.14)))
    }

    private func bars(_ days: [Int]) -> some View {
        let top = max(1, days.max() ?? 1)
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(0..<7, id: \.self) { i in
                VStack(spacing: 4) {
                    Spacer(minLength: 0)
                    if days[i] > 0 { Text("\(days[i])").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(nColor(0xFFD25E)) }
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(colors: [nColor(0xFFB067), nColor(0xFF6A1F)], startPoint: .top, endPoint: .bottom))
                        .frame(height: grown ? max(4, CGFloat(days[i]) / CGFloat(top) * 80) : 4)
                    Text(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"][i]).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(nColor(0xA9B6E6))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 120)
        .padding(12)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Aufgaben pro Tag: " + zip(["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"], days).map { "\($0) \($1)" }.joined(separator: ", "))
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(nColor(0xDCE4FF))
            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// Siegertreppchen mit jubelnder Figur, Pokal und Konfetti.
    private func scene(_ t: Double) -> CGImage? {
        var b = KPixelBuffer(w: 128, h: 64)
        let tick = Int(t * 60)
        KJumpDraw.bands(&b, 0x2A1466, 0x7A3FC8, 0, 64)
        let colors: [UInt32] = [0xFFD25E, 0xFF8A2B, 0x47E0FF, 0xFFFFFF, 0xFF6BB5]
        for i in 0..<30 {
            let x = KJumpDraw.wrap(Double(i * 29) + t * 18, 128), y = KJumpDraw.wrap(t * 48 + Double(i * 17), 70) - 4
            b.dot(x, y, colors[i % colors.count])
        }
        b.fill(44, 46, 40, 18, 0xFFD25E); b.fill(46, 48, 36, 16, 0xE0A21C)
        b.fill(16, 52, 28, 12, 0xC8C2B0); b.fill(84, 55, 28, 9, 0xB06A2E)
        KJumpFont.draw("1", &b, x: 62, y: 52, color: 0x7A4416, shadow: nil)
        KJumpSprites.draw(KJumpSprites.cheer, &b, 59, Double(33 - ((tick / 8) % 2 == 1 ? 2 : 0)))
        b.fill(24, 38, 12, 8, 0xFFD25E); b.fill(22, 38, 2, 4, 0xFFD25E); b.fill(36, 38, 2, 4, 0xFFD25E)
        b.fill(28, 46, 4, 3, 0xE0A21C); b.fill(25, 49, 10, 3, 0xE0A21C); b.fill(26, 39, 3, 3, 0xFFF3C4)
        return b.image()
    }
}
