import Foundation
import Speech
import AVFoundation

// K1: Der erkannte Text bleibt bis zum ausdrücklichen Speichern nur im Eingabeformular.
// Für diese Funktion wird ausschließlich lokale Spracherkennung zugelassen.
@MainActor final class K1SpeechCapture: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var isFinishing = false
    @Published private(set) var transcript = ""
    @Published private(set) var errorMessage: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var tapInstalled = false
    // Invalidiert ausstehende Berechtigungsdialoge und verspätete Speech-Callbacks.
    private var captureID: UUID?
    private var finishTimeoutTask: Task<Void, Never>?

    func start() async {
        guard captureID == nil && !isRecording && !isFinishing else { return }
        stop()
        let currentID = UUID()
        captureID = currentID
        errorMessage = nil
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Die deutsche Spracherkennung ist gerade nicht verfügbar."
            captureID = nil
            return
        }
        let speechAllowed = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        guard captureID == currentID else { return }
        guard speechAllowed else {
            errorMessage = "Bitte Spracherkennung in den iPhone-Einstellungen erlauben."
            captureID = nil
            return
        }
        let micAllowed = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { continuation.resume(returning: $0) }
        }
        guard captureID == currentID else { return }
        guard micAllowed else {
            errorMessage = "Bitte Mikrofonzugriff in den iPhone-Einstellungen erlauben."
            captureID = nil
            return
        }
        // K1: Keine unbemerkte Übertragung von Sprachdaten an einen Server.
        // Wenn die deutsche Erkennung nicht lokal möglich ist, starten wir nicht.
        guard recognizer.supportsOnDeviceRecognition else {
            errorMessage = "Die lokale deutsche Spracherkennung wird auf diesem Gerät nicht unterstützt. Du kannst den Gedanken weiterhin eintippen."
            captureID = nil
            return
        }
        transcript = ""
        let newRequest = SFSpeechAudioBufferRecognitionRequest()
        newRequest.shouldReportPartialResults = true
        // Ausschließlich lokale Spracherkennung, ohne Server-Fallback.
        newRequest.requiresOnDeviceRecognition = true
        request = newRequest
        do {
            try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: .duckOthers)
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            errorMessage = "Mikrofon konnte nicht vorbereitet werden: " + error.localizedDescription
            stop()
            return
        }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            newRequest.append(buffer)
        }
        tapInstalled = true
        recognitionTask = recognizer.recognitionTask(with: newRequest) { [weak self] result, error in
            Task { @MainActor in
                guard let self, self.captureID == currentID else { return }
                if let result { self.transcript = result.bestTranscription.formattedString }
                if let error {
                    self.errorMessage = error.localizedDescription
                    self.stop()
                } else if result?.isFinal == true {
                    self.stop()
                }
            }
        }
        do {
            engine.prepare()
            try engine.start()
            isRecording = true
        } catch {
            errorMessage = "Aufnahme konnte nicht gestartet werden: " + error.localizedDescription
            stop()
        }
    }

    // Endet die Mikrofonaufnahme, lässt aber die Erkennung den letzten
    // Audiopuffer verarbeiten. Ein sofortiges cancel() könnte Wörter abschneiden.
    func finish() {
        guard isRecording else { return }
        isRecording = false
        isFinishing = true
        if engine.isRunning { engine.stop() }
        if tapInstalled { engine.inputNode.removeTap(onBus: 0); tapInstalled = false }
        request?.endAudio()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        // 4.2: Nach dem Diktieren die Audio-Einstellung zurückstellen, damit nichts den Stummschalter übergeht.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        // Manche iOS-Fehlerfälle liefern keinen finalen Callback. Dann darf die
        // Oberfläche nicht dauerhaft im Zustand „Erkennung abschließen“ hängen.
        let finishingID = captureID
        finishTimeoutTask?.cancel()
        finishTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let self,
                  self.captureID == finishingID, self.isFinishing else { return }
            self.errorMessage = "Die Spracherkennung hat nicht rechtzeitig abgeschlossen. Du kannst den bereits erkannten Text übernehmen oder erneut aufnehmen."
            self.stop()
        }
    }

    func reset() {
        stop()
        transcript = ""
        errorMessage = nil
    }

    func stop() {
        finishTimeoutTask?.cancel()
        finishTimeoutTask = nil
        captureID = nil
        if engine.isRunning { engine.stop() }
        if tapInstalled { engine.inputNode.removeTap(onBus: 0); tapInstalled = false }
        request?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        request = nil
        isRecording = false
        isFinishing = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        // 4.2: Nach dem Diktieren die Audio-Einstellung zurückstellen, damit nichts den Stummschalter übergeht.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }
}
