import SwiftUI

// 2.3: Schatzkammer. Diamanten aus erledigten Aufgaben, damit Schal, Kappe und
// Welten freischalten. Nichts verfaellt, keine Serien, keine Strafen.

struct NSchatzView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nMotion) private var motion
    @AppStorage(NLoot.gemsKey) private var gems = 0
    @AppStorage(NLoot.chestsKey) private var chests = 0
    @State private var revision = 0
    @State private var engine = NGameEngine()
    @State private var message: String?
    @State private var chestItem: NLootItem?
    @State private var chestAt: Date?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    let _ = revision
                    HStack(alignment: .firstTextBaseline) {
                        Text("Schatzkammer").font(.system(size: 30, weight: .heavy, design: .rounded))
                        Spacer()
                        Text("◆ \(gems)").font(.system(size: 22, weight: .black, design: .monospaced)).foregroundStyle(nColor(0xFFD25E))
                            .contentTransition(.numericText())
                    }
                    preview
                        .frame(height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    if let message {
                        Text(message).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(nColor(0xFFD25E))
                            .transition(.opacity)
                    }
                    section("Schal", NLoot.scarves, equipped: NLoot.scarf.id)
                    section("Kappe", NLoot.caps, equipped: NLoot.cap.id)
                    section("Welten", NLoot.worlds, equipped: nil)
                    Button(chests > 0 ? "Truhe öffnen (\(chests))" : "Keine Truhe da") { openChest() }
                        .buttonStyle(NPrimaryButtonStyle(height: 54))
                        .disabled(chests == 0)
                        .opacity(chests == 0 ? 0.5 : 1)
                    Text("Diamanten gibt es für jede erledigte Aufgabe, mehr für Aufgaben mit Schritten. Alle drei Aufgaben wartet eine Truhe. Nichts verfällt, auch nicht nach einer Pause.")
                        .font(.system(size: 13, design: .rounded)).foregroundStyle(nColor(0xA9B6E6))
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(.white)
            .background(LinearGradient(colors: [nColor(0x1B1446), nColor(0x0A1030)], startPoint: .top, endPoint: .center).ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .toolbarBackground(nColor(0x1B1446), for: .navigationBar)
            .overlay { if chestAt != nil { chestOverlay } }
        }
        .preferredColorScheme(.dark)
        .tint(nColor(0xFF8A2B))
    }

    private var preview: some View {
        GeometryReader { geo in
            let w = Int((geo.size.width / 3).rounded(.up)), h = 50
            TimelineView(.animation(minimumInterval: motion.any ? 1 / 30 : 1)) { context in
                if let image = frame(context.date, w: w, h: h) {
                    Image(decorative: image, scale: 1).resizable().interpolation(.none)
                }
            }
        }
    }

    private func frame(_ date: Date, w: Int, h: Int) -> CGImage? {
        engine.motion = motion.any ? (motion.full ? .full : .soft) : .off
        engine.layout(w: w, gy: h - 10)
        engine.sync(done: 0, total: 3, boosts: [], bossHP: 1, bossMax: 1)
        engine.advance(to: date)
        return engine.render(h: h, hour: KJumpLight.hour(date), shift: 0)
    }

    private func section(_ title: String, _ items: [NLootItem], equipped: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(nColor(0xA9B6E6))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(items) { item in tile(item, on: item.id == equipped) }
            }
        }
    }

    private func tile(_ item: NLootItem, on: Bool) -> some View {
        let owned = NLoot.owns(item)
        return Button { tap(item) } label: {
            VStack(spacing: 6) {
                if item.kind == .world {
                    Image(systemName: item.id == "world.strand" ? "sun.horizon.fill" : "building.2.fill").font(.title2)
                        .foregroundStyle(item.id == "world.strand" ? nColor(0xFFD25E) : nColor(0xFF3BAA)).frame(height: 22)
                } else {
                    HStack(spacing: 0) {
                        ForEach(Array(item.colors.enumerated()), id: \.offset) { _, c in Rectangle().fill(nColor(c)) }
                    }
                    .frame(width: 36, height: 12).clipShape(RoundedRectangle(cornerRadius: 3))
                    .padding(.vertical, 5)
                }
                Text(item.name).font(.system(size: 13, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.8)
                Text(owned ? (on ? "angelegt" : (item.kind == .world ? "im Spiel" : "besitzt")) : "◆ \(item.price)")
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundStyle(owned ? nColor(0xA9B6E6) : nColor(0xFFD25E))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(nColor(0x111A3D), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? nColor(0xFF8A2B) : nColor(0x26326E), lineWidth: 2))
            .opacity(owned || gems >= item.price ? 1 : 0.55)
        }
        .buttonStyle(.plain)
    }

    private func tap(_ item: NLootItem) {
        if NLoot.owns(item) {
            if item.kind != .world { NLoot.equip(item); NHaptic.tap(); say("\(item.name) angelegt.") }
        } else if NLoot.buy(item) {
            if item.kind != .world { NLoot.equip(item) }
            NSound.shared.play(.done); NHaptic.success()
            say(item.kind == .world ? "\(item.name) kommt jetzt als Level dran." : "\(item.name) freigeschaltet!")
        } else {
            say("Noch \(item.price - gems) Diamanten.")
        }
        withAnimation { revision += 1 }
    }

    private func say(_ text: String) {
        withAnimation { message = text }
        Task { try? await Task.sleep(for: .seconds(2.2)); withAnimation { if message == text { message = nil } } }
    }

    private func openChest() {
        chestItem = NLoot.openChest()
        NSound.shared.play(.lap); NHaptic.heavy()
        withAnimation { chestAt = Date(); revision += 1 }
    }

    private var chestOverlay: some View {
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "shippingbox.fill").font(.system(size: 70)).foregroundStyle(nColor(0xFFD25E))
                    .symbolEffect(.bounce, value: chestAt)
                Text(chestItem.map { "Neu: \($0.kind == .scarf ? "Schal" : "Kappe") \($0.name)" } ?? "30 Diamanten")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                Button(chestItem != nil ? "Anlegen" : "Weiter") {
                    if let chestItem { NLoot.equip(chestItem) }
                    withAnimation { chestAt = nil; revision += 1 }
                }
                .buttonStyle(NPrimaryButtonStyle(height: 54)).frame(maxWidth: 240)
            }
            .foregroundStyle(.white)
        }
        .transition(.opacity)
    }
}
