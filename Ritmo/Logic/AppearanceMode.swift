import SwiftUI

/// Preferência de aparência do app: seguir o sistema ou forçar claro/escuro.
enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    /// Chave usada no `@AppStorage`.
    static let storageKey = "appearanceMode"

    /// Valor usado quando nada foi salvo (ou o valor salvo é desconhecido).
    static let defaultValue: AppearanceMode = .system

    var id: String { rawValue }

    /// Converte o valor salvo, caindo no padrão quando ele não é reconhecido.
    init(storedValue: String?) {
        self = storedValue.flatMap(AppearanceMode.init(rawValue:)) ?? .defaultValue
    }

    /// Esquema de cores a aplicar na raiz; `nil` segue o iOS.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var title: String {
        switch self {
        case .system: "Sistema"
        case .light: "Claro"
        case .dark: "Escuro"
        }
    }

    var systemImage: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }
}
