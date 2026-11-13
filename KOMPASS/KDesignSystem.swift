import SwiftUI
import UIKit

// KOMPASS Design 2026 – EIN Satz semantischer Farben für drei bewusst gewählte
// Farbwelten. Alte IDs bleiben als verlustfreie Lese-Aliase erhalten.
// Keine neue Datenmigration und keine Änderung an Aufgaben/Journal/Medikation.
enum KDesignWorld: String, CaseIterable, Identifiable {
    case glut = "Glut"
    case sandrose = "Sandrose"
    case graphitRose = "GraphitRose"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .glut: return "GLUT"
        case .sandrose: return "SANDROSE"
        case .graphitRose: return "GRAPHIT ROSÉ"
        }
    }
    var subtitle: String {
        switch self {
        case .glut: return "Schwarz · Orange · Blau"
        case .sandrose: return "Beige · Braun · sanftes Rosa"
        case .graphitRose: return "Schwarz · Grau · Rosé"
        }
    }
    var symbol: String {
        switch self {
        case .glut: return "flame.fill"
        case .sandrose: return "sun.max.fill"
        case .graphitRose: return "moon.stars.fill"
        }
    }
    static func resolve(_ stored: String) -> KDesignWorld {
        if let matched = KDesignWorld(rawValue: stored) { return matched }
        // HISTORISCHE WERTE NICHT LÖSCHEN; alte Backups weiterhin dekodierbar.
        // Frühere 7 Welten und Vorläufer werden nur visuell nach GLUT übersetzt.
        return .glut
    }
}

enum KDesignTone {
    case background, surface, raised, text, secondaryText, primary, secondary,
         tertiary, primarySoft, line, actionText
}

struct KDesignPalette {
    let background: Color
    let surface: Color
    let raised: Color
    let text: Color
    let secondaryText: Color
    let primary: Color
    let secondary: Color
    let tertiary: Color
    let primarySoft: Color
    let line: Color
    let actionText: Color

    private struct Values {
        let background: UInt32
        let surface: UInt32
        let raised: UInt32
        let text: UInt32
        let secondaryText: UInt32
        let primary: UInt32
        let secondary: UInt32
        let tertiary: UInt32
        let primarySoft: UInt32
        let line: UInt32
        let actionText: UInt32

        func hex(_ tone: KDesignTone) -> UInt32 {
            switch tone {
            case .background: return background
            case .surface: return surface
            case .raised: return raised
            case .text: return text
            case .secondaryText: return secondaryText
            case .primary: return primary
            case .secondary: return secondary
            case .tertiary: return tertiary
            case .primarySoft: return primarySoft
            case .line: return line
            case .actionText: return actionText
            }
        }
    }

    private static func values(_ world: KDesignWorld, dark: Bool) -> Values {
        switch (world, dark) {
        case (.glut, true):
            return Values(background: 0x0B0E14, surface: 0x151A22, raised: 0x212936,
                          text: 0xF5F5F3, secondaryText: 0xB8C2CF, primary: 0xFF812F,
                          secondary: 0x53A6FF, tertiary: 0x91C9FF, primarySoft: 0x34241E,
                          line: 0x434C59, actionText: 0x17120E)
        case (.glut, false):
            return Values(background: 0xF5F6F7, surface: 0xFFFFFF, raised: 0xEAF0F5,
                          text: 0x18202A, secondaryText: 0x505C6C, primary: 0xB84B0B,
                          secondary: 0x276FBC, tertiary: 0x145D9F, primarySoft: 0xFFEADB,
                          line: 0xBAC7D3, actionText: 0xFFFFFF)
        case (.sandrose, false):
            return Values(background: 0xF6EEE5, surface: 0xFFF9F2, raised: 0xEDE0D5,
                          text: 0x3C2C2A, secondaryText: 0x6F554E, primary: 0x765347,
                          secondary: 0xA45070, tertiary: 0xBB768B, primarySoft: 0xEFE0D5,
                          line: 0xCDB6AA, actionText: 0xFFFFFF)
        case (.sandrose, true):
            return Values(background: 0x211B1D, surface: 0x31272A, raised: 0x423438,
                          text: 0xF8EBE2, secondaryText: 0xD8BEB1, primary: 0xD9AF9B,
                          secondary: 0xDFA6B7, tertiary: 0xE8B5C4, primarySoft: 0x4A3335,
                          line: 0x765E60, actionText: 0x241A1C)
        case (.graphitRose, true):
            return Values(background: 0x050506, surface: 0x17171B, raised: 0x25252B,
                          text: 0xF4F3F6, secondaryText: 0xBCBAC2, primary: 0xE78BB6,
                          secondary: 0xA9A6B3, tertiary: 0xFFB6D5, primarySoft: 0x3B2533,
                          line: 0x4A4651, actionText: 0x23121C)
        case (.graphitRose, false):
            return Values(background: 0xF3F2F5, surface: 0xFFFFFF, raised: 0xE9E7EC,
                          text: 0x252229, secondaryText: 0x625E69, primary: 0xA53670,
                          secondary: 0x686573, tertiary: 0xC25D92, primarySoft: 0xF8E2EE,
                          line: 0xBAB5BF, actionText: 0xFFFFFF)
        }
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xff) / 255,
                green: CGFloat((hex >> 8) & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255,
                alpha: 1)
    }

    // Eine dynamische Systemfarbe reagiert auf Hell/Dunkel und auf die von der
    // App gesetzte preferredColorScheme, auch in bestehenden Unteransichten.
    static func adaptive(_ theme: String, _ tone: KDesignTone) -> Color {
        let selected = KDesignWorld.resolve(theme)
        return Color(uiColor: UIColor { traits in
            let tokens = Self.values(selected, dark: traits.userInterfaceStyle == .dark)
            return Self.uiColor(tokens.hex(tone))
        })
    }

    init(theme: String, dark: Bool) {
        let v = Self.values(KDesignWorld.resolve(theme), dark: dark)
        background = Color(uiColor: Self.uiColor(v.background))
        surface = Color(uiColor: Self.uiColor(v.surface))
        raised = Color(uiColor: Self.uiColor(v.raised))
        text = Color(uiColor: Self.uiColor(v.text))
        secondaryText = Color(uiColor: Self.uiColor(v.secondaryText))
        primary = Color(uiColor: Self.uiColor(v.primary))
        secondary = Color(uiColor: Self.uiColor(v.secondary))
        tertiary = Color(uiColor: Self.uiColor(v.tertiary))
        primarySoft = Color(uiColor: Self.uiColor(v.primarySoft))
        line = Color(uiColor: Self.uiColor(v.line))
        actionText = Color(uiColor: Self.uiColor(v.actionText))
    }

    // Abgeleiteter Darstellungswert für die älteren R1-Effekte; eigentliche
    // Theme-Wahl bleibt weiterhin allein in AppState.settings.theme gespeichert.
    static let mirrorKey = "kompass.design.world.mirror.v1"
    static var mirroredWorld: String {
        UserDefaults.standard.string(forKey: mirrorKey) ?? KDesignWorld.glut.rawValue
    }
}
