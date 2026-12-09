import SwiftUI
import UIKit

// Drei statt sieben Designwelten. Alte IDs werden bei der Anzeige in
// KDesignWorld.resolve auf GLUT gemappt; es gibt keine destruktive Migration.
struct KOMPASSTheme: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let accent: Color
    let secondary: Color
    let symbol: String

    static let all: [KOMPASSTheme] = KDesignWorld.allCases.map { world in
        KOMPASSTheme(id: world.id, title: world.title, subtitle: world.subtitle,
                     accent: KDesignPalette.adaptive(world.id, .primary),
                     secondary: KDesignPalette.adaptive(world.id, .secondary), symbol: world.symbol)
    }

    static func named(_ name: String) -> KOMPASSTheme {
        all.first(where: { $0.id == KDesignWorld.resolve(name).id }) ?? all[0]
    }
}
