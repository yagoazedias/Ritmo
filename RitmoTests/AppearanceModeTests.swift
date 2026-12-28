import UIKit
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

    @Test func mapsToUserInterfaceStyle() {
        #expect(AppearanceMode.system.userInterfaceStyle == .unspecified)
        #expect(AppearanceMode.light.userInterfaceStyle == .light)
        #expect(AppearanceMode.dark.userInterfaceStyle == .dark)
    }

    @Test func titlesInPortuguese() {
        #expect(AppearanceMode.allCases.map(\.title) == ["Sistema", "Claro", "Escuro"])
    }
}
