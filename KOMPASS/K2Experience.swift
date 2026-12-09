import SwiftUI
import UIKit

// KLAR × NAH – R1–R3-Korrektur: sichtbarer Fokus-Kartenübergang und variable Erfolgsmomente.
// Kein neues Aufgaben-, Kalender-, Medikamenten- oder Backup-Datenmodell.
// Neue lokale Darstellungseinstellungen liegen bewusst in eigenen UserDefaults-Keys.
struct K2Style {
    let dark: Bool
    let background: Color
    let surface: Color
    let secondarySurface: Color
    let ink: Color
    let secondaryInk: Color
    let accent: Color
    let secondaryAccent: Color
    let softAccent: Color
    let border: Color
    let actionInk: Color

    init(dark: Bool, theme: String) {
        self.dark = dark
        let palette = KDesignPalette(theme: theme, dark: dark)
        background = palette.background
        surface = palette.surface
        secondarySurface = palette.raised
        ink = palette.text
        secondaryInk = palette.secondaryText
        accent = palette.primary
        secondaryAccent = palette.secondary
        softAccent = palette.primarySoft
        border = palette.line.opacity(dark ? 0.47 : 0.65)
        actionInk = palette.actionText
    }
}

// R-02: Kompakter Einstieg in der tatsächlichen K2-Hauptoberfläche.
