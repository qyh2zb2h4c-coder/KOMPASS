import SwiftUI

// 2.0: Ein Eingang fuer alles. Tippen oder sprechen, KOMPASS schlaegt vor, was es ist.
// Ohne Auswahl wird es ein Gedanke im Eingang. Sortieren kommt spaeter.

struct NFesthaltenSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.nPalette) private var p
    @StateObject private var speech = K1SpeechCapture()
    var startWithVoice = false
    var preset: NCaptureGuess.Kind? = nil
    let saved: (String, UUID?) -> Void
    @State private var text = ""
    @State private var chosen: NCaptureGuess.Kind?
    @FocusState private var focused: Bool

    private var guess: NCaptureGuess { NCaptureParser.guess(text) }
    @State private var aiSort = false
    private var longText: Bool { text.split(separator: " ").count >= 5 }
    /// Mehrere Punkte erkannt (Saetze, Zeilen, "und dann", Aufzaehlung)
    private var manyThoughts: Bool { !empty && TWThoughtParser.parse(text).count >= 2 }
    private var kind: NCaptureGuess.Kind { chosen ?? preset ?? guess.kind }
    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Festhalten").font(.system(size: 24, weight: .bold)).foregroundStyle(p.ink)
                Text("Schreib oder sprich, gern mehrere Gedanken auf einmal.").font(.system(size: 14)).foregroundStyle(p.sub)
            }
            HStack(spacing: 10) {
                TextField("Morgen 15 Uhr Zahnarzt", text: $text, axis: .vertical)
                    .font(.system(size: 18, weight: .semibold))
                    .lineLimit(1...4)
                    .focused($focused)
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .background(p.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.heroTop, lineWidth: 1.5))
                    .foregroundStyle(p.ink)
                    .submitLabel(.done)
                Button { toggleVoice() } label: {
                    Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(speech.isRecording ? p.accentInk : p.ink)
                        .frame(width: 56, height: 56)
                        .background(speech.isRecording ? p.accent2 : p.chip, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .accessibilityLabel(speech.isRecording ? "Aufnahme beenden" : "Sprechen")
            }
            if let error = speech.errorMessage {
                Text(error).font(.footnote).foregroundStyle(p.warm)
            }
            if !empty {
                recognized
            }
            Text("Doch etwas anderes?").font(.system(size: 13)).foregroundStyle(p.sub)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(NCaptureGuess.Kind.allCases) { option in
                        Button { chosen = option; NHaptic.tap() } label: {
                            Label(option.rawValue, systemImage: option.symbol)
                                .font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 13).padding(.vertical, 9)
                                .foregroundStyle(kind == option ? p.selectedInk : p.chipInk)
                                .background(kind == option ? p.selected : p.chip, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(kind == option ? .isSelected : [])
                    }
                }
            }
            if longText || manyThoughts {
                // 4.2: Mehrere Gedanken auf einmal: KI auf dem iPhone, sonst feste Regeln aus Tagwerk
                Button { speech.stop(); aiSort = true } label: {
                    Label(NAI.ready ? "Mehrere Gedanken? Mit KI einzeln sortieren" : "Mehrere Gedanken? Einzeln sortieren", systemImage: "sparkles")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(p.chip, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .foregroundStyle(p.ink)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 10) {
                Button("Abbrechen") { speech.stop(); dismiss() }.buttonStyle(NQuietButtonStyle(height: 54)).frame(width: 130)
                Button("Speichern") { save() }.buttonStyle(NPrimaryButtonStyle()).disabled(empty).opacity(empty ? 0.5 : 1)
            }
            if kind == .aufgabe && !empty {
                Button { save(withSteps: true) } label: {
                    Label("Mit Schritten anlegen", systemImage: "list.number")
                }
                .buttonStyle(NQuietButtonStyle(height: 48))
            }
            Text("Ohne Auswahl landet es als Gedanke im Eingang.")
                .font(.system(size: 12)).foregroundStyle(p.faint)
                .frame(maxWidth: .infinity)
        }
        .padding(20)
        .background(NBackground())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onChange(of: speech.transcript) { _, value in if !value.isEmpty { text = value } }
        .onAppear {
            if startWithVoice { toggleVoice() } else { focused = true }
        }
        .onDisappear { speech.stop() }
        .sheet(isPresented: $aiSort) {
            NAISortSheet(text: text) { n in
                if n > 0 { saved("\(n) Punkte festgehalten", nil); dismiss() }
            }
            .nSkin()
        }
    }

    private var recognized: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Erkannt als \(kind.rawValue)").font(.system(size: 12, weight: .semibold)).foregroundStyle(p.heroTop)
            Text(summary).font(.system(size: 17, weight: .bold)).foregroundStyle(p.ink)
            if let hint { Text(hint).font(.system(size: 13)).foregroundStyle(p.sub) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.heroTop.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(p.heroTop.opacity(0.4)))
    }

    private var summary: String {
        switch kind {
        case .termin:
            let date = guess.date ?? Date().addingTimeInterval(3600)
            return (guess.kind == .termin ? guess.title : text) + ", " + NFormat.relativeDay(date) + " " + NFormat.time(date)
        case .aufgabe:
            let title = guess.kind == .aufgabe ? guess.title : text
            return guess.date.map { title + ", ab " + NFormat.relativeDay($0) } ?? title
        case .timer:
            let device = guess.device ?? "Waschmaschine"
            return "\(device) starten, \(KTimerStore.defaultMinutes(device)) Min."
        default:
            return text
        }
    }

    private var hint: String? {
        switch kind {
        case .termin: return guess.hasTime ? "Erinnerung 1 Stunde vorher" : "Keine Uhrzeit erkannt: in einer Stunde"
        case .arzt: return "Landet auf dem Arztzettel für den nächsten Termin"
        case .gedanke: return "Landet im Eingang unter Kopf"
        default: return nil
        }
    }

    private func toggleVoice() {
        if speech.isRecording { speech.finish() }
        else { Task { await speech.start() } }
    }

    private func save(withSteps: Bool = false) {
        speech.stop()
        let (message, taskID) = NCaptureParser.save(guess, kind: kind, raw: text, state: state)
        NSound.shared.play(.save)
        NHaptic.success()
        saved(message, withSteps ? taskID : nil)
        dismiss()
    }
}
