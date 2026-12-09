import SwiftUI

// 2.2: Haushaltstimer neu. Laufende Timer gross oben, darunter drei Geraete als Kacheln,
// Laufzeit mit einem Tipp. Gleicher Speicher (KTimerStore) wie NFC und Live-Aktivitaet.

struct NHaushaltView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @State private var selected = "Waschmaschine"
    @State private var minutes = 90
    @State private var revision = 0
    @State private var notice = ""
    @State private var starting = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    let _ = revision
                    let active = KTimerStore.records().filter { $0.id.hasPrefix("appliance.") && $0.endsAt > Date() }
                        .sorted { $0.endsAt < $1.endsAt }
                    if active.isEmpty {
                        Text("Gerade läuft nichts.").font(.system(size: 15)).foregroundStyle(p.sub)
                            .padding(.horizontal, 4)
                    } else {
                        ForEach(active) { record in running(record) }
                    }
                    NSectionLabel(text: "Timer starten")
                    HStack(spacing: 10) {
                        ForEach(KTimerStore.appliances, id: \.self) { device in tile(device) }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Laufzeit").font(.system(size: 15, weight: .bold)).foregroundStyle(p.ink)
                            Spacer()
                            Text(label(minutes)).font(.system(size: 26, weight: .heavy)).monospacedDigit()
                                .foregroundStyle(p.ink).contentTransition(.numericText())
                        }
                        HStack(spacing: 8) {
                            ForEach(presets, id: \.self) { value in
                                Button { withAnimation { minutes = value } } label: {
                                    NChip(text: label(value), selected: minutes == value).frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Stepper("Feiner einstellen", value: $minutes, in: 1...1440, step: 5)
                            .font(.system(size: 14)).foregroundStyle(p.sub)
                        Button(starting ? "Startet …" : "\(selected) starten") { start() }
                            .buttonStyle(NPrimaryButtonStyle(height: 54))
                            .disabled(starting)
                        if !notice.isEmpty {
                            Text(notice).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.sub)
                        }
                    }
                    .nCard()
                    Text("Die Laufzeit wird pro Gerät gemerkt und auch vom NFC-Sticker genutzt. Der Sticker kennt nicht die echte Restzeit der Maschine.")
                        .font(.system(size: 12)).foregroundStyle(p.sub).padding(.horizontal, 4)
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .navigationTitle("Haushaltstimer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .onAppear { minutes = KTimerStore.defaultMinutes(selected) }
            .onReceive(NotificationCenter.default.publisher(for: KTimerStore.didChange)) { _ in revision += 1 }
        }
    }

    private var presets: [Int] {
        let base = KTimerStore.defaultMinutes(selected)
        return Array(Set([base, 30, 60, 90, 120])).sorted().prefix(4).map { $0 }
    }

    private func label(_ m: Int) -> String {
        m < 60 ? "\(m) Min." : (m % 60 == 0 ? "\(m / 60) Std." : "\(m / 60):\(String(format: "%02d", m % 60)) Std.")
    }

    private func tile(_ device: String) -> some View {
        let on = selected == device
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                selected = device
                minutes = KTimerStore.defaultMinutes(device)
                notice = ""
            }
            NHaptic.tap()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: AW.symbol(device: device)).font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(on ? p.selectedInk : p.ink).frame(width: 44, height: 44)
                Text(device).font(.system(size: 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(on ? p.selectedInk : p.ink)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(on ? p.selected : p.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(on ? Color.clear : p.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func running(_ record: KTimerRecord) -> some View {
        let total = Double(max(1, record.minutes * 60))
        return HStack(spacing: 14) {
            Image(systemName: AW.symbol(device: record.title)).font(.system(size: 22, weight: .semibold))
                .foregroundStyle(p.ink).frame(width: 52, height: 52).background(p.bg, in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                Text(record.title).font(.system(size: 15, weight: .bold)).foregroundStyle(p.ink)
                Text(timerInterval: Date()...record.endsAt, countsDown: true)
                    .font(.system(size: 30, weight: .heavy)).monospacedDigit().foregroundStyle(p.accent2)
                ProgressView(timerInterval: record.endsAt.addingTimeInterval(-total)...record.endsAt, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(p.accent2)
                Text("Fertig um \(NFormat.time(record.endsAt)) Uhr").font(.system(size: 12)).foregroundStyle(p.sub)
            }
            Spacer(minLength: 0)
            Button {
                KTimerStore.stop(id: record.id)
                revision += 1
                NHaptic.tap()
            } label: {
                Image(systemName: "stop.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(p.ink)
                    .frame(width: 40, height: 40).background(p.chip, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(record.title) stoppen")
        }
        .nCard()
    }

    private func start() {
        starting = true
        KTimerStore.setDefault(minutes, for: selected)
        Task {
            let granted = await KTimerStore.start(id: "appliance." + selected, title: selected, minutes: minutes)
            revision += 1
            starting = false
            notice = granted ? "\(selected) läuft. Ich sag Bescheid, wenn die Zeit um ist." : "Läuft. Erlaube Mitteilungen, damit ich Bescheid sagen kann."
            NHaptic.success()
        }
    }
}
