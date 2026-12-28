import SwiftUI
import Testing
@testable import Ritmo

struct AppearanceModeTests {
    @Test func defaultsToSystem() {
        #expect(AppearanceMode.defaultValue == .system)
    }

    @Test(arguments: AppearanceMode.allCases)
    func rawValueRoundTrip(mode: AppearanceMode) {
        #expect(AppearanceMode(rawValue: mode.rawValue) == mode)
    }

    @Test func rawValuesAreStable() {
        // Valores persistidos no UserDefaults: mudar quebra a preferência salva.
        #expect(AppearanceMode.allCases.map(\.rawValue) == ["system", "light", "dark"])
        #expect(AppearanceMode.storageKey == "appearanceMode")
    }

    @Test func mapsToColorScheme() {
        #expect(AppearanceMode.system.colorScheme == nil)
        #expect(AppearanceMode.light.colorScheme == .light)
        #expect(AppearanceMode.dark.colorScheme == .dark)
    }

    @Test func titlesInPortuguese() {
        #expect(AppearanceMode.allCases.map(\.title) == ["Sistema", "Claro", "Escuro"])
    }
}
