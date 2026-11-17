import Foundation

// Kein zweiter AppState und keine Aenderung am bisherigen Speicherformat:
// Die UI setzt diese schwache Referenz, damit Kalender-Speicherungen
// eine aktualisierte, rein lesbare Widget-Vorschau erzeugen koennen.
@MainActor enum KWidgetRuntimeState {
    static weak var current: AppState?
}
