import SwiftUI
import UIKit

/// Preferência de aparência do app: seguir o sistema ou forçar claro/escuro.
enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    /// Chave usada no `@AppStorage`.
    static let storageKey = "appearanceMode"

    /// Valor usado quando nada foi salvo.
    static let defaultValue: AppearanceMode = .system

    var id: String { rawValue }

    /// Estilo aplicado às janelas; `.unspecified` segue o iOS.
    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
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

extension View {
    /// Aplica a aparência escolhida à janela do app, incluindo sheets já abertas.
    ///
    /// Usa `overrideUserInterfaceStyle` da janela em vez de `.preferredColorScheme`,
    /// que não volta a seguir o sistema de forma confiável quando recebe `nil` em
    /// tempo de execução (sheets abertas ficam presas no modo anterior).
    func appearanceMode(_ mode: AppearanceMode) -> some View {
        background {
            WindowAppearance(style: mode.userInterfaceStyle)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// View invisível que repassa o estilo para a janela em que está instalada.
private struct WindowAppearance: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> StyleView {
        StyleView()
    }

    func updateUIView(_ view: StyleView, context: Context) {
        view.style = style
    }

    final class StyleView: UIView {
        var style: UIUserInterfaceStyle = .unspecified {
            didSet { applyStyle() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            applyStyle()
        }

        private func applyStyle() {
            window?.overrideUserInterfaceStyle = style
        }
    }
}
