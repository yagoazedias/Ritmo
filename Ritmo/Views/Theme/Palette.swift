import SwiftUI
import UIKit

/// Cores da identidade "Suave": amarelo sobre creme no modo claro, amarelo sobre preto no escuro.
enum Palette {
    // Fundo
    static let backgroundTop = Color(light: 0xFFFDF6, dark: 0x0D0D0D)
    static let backgroundMiddle = Color(light: 0xFFF6D9, dark: 0x000000)
    static let backgroundBottom = Color(light: 0xFFE48F, dark: 0x2A2104)

    // Superfícies
    static let surface = Color(light: 0xFFFFFF, dark: 0x1A1A1A)
    static let glass = Color(light: 0xFFFFFF, dark: 0x26241E, lightAlpha: 0.6, darkAlpha: 0.7)
    static let tint = Color(light: 0xFFF6D6, dark: 0x24211A)
    static let line = Color(light: 0xF0E3B8, dark: 0x34302A)
    static let dashedLine = Color(light: 0xE6C96E, dark: 0x5A4D22)

    // Texto
    static let ink = Color(light: 0x17150F, dark: 0xF5F3EC)
    static let secondaryInk = Color(light: 0x4D4838, dark: 0xC9C5B8)
    static let mutedInk = Color(light: 0x77705C, dark: 0x9A9585)
    static let faintInk = Color(light: 0xB5AE98, dark: 0x757062)
    /// Texto de destaque legível sobre fundos claros (dourado escuro) e escuros (amarelo).
    static let accentText = Color(light: 0x8A6400, dark: 0xFFD24D)

    // Marca
    static let sunLight = Color(hex: 0xFFE066)
    static let sun = Color(hex: 0xFFC21A)
    static let onSun = Color(hex: 0x17150F)
    static let plannedRing = Color(light: 0xF5C842, dark: 0xC99A12)
    /// Indicador do seletor Semana | Mês: tinta no claro, amarelo no escuro.
    static let segmentThumb = Color(light: 0x17150F, dark: 0xFFC21A)
    static let onSegmentThumb = Color(light: 0xFFFFFF, dark: 0x0A0A0A)
    static let shadow = Color(light: 0x966900, dark: 0x000000, lightAlpha: 0.35, darkAlpha: 0.6)

    // Estados
    static let done = Color(hex: 0x2FBF71)
    static let doneSoft = Color(light: 0xE3F7EC, dark: 0x10301F)
    static let doneText = Color(light: 0x1F8A50, dark: 0x4ADE8A)
    static let missedSoft = Color(light: 0xFFE3EA, dark: 0x3A1820)
    static let missedText = Color(light: 0xC2264F, dark: 0xFF7A9A)

    static let sunGradient = LinearGradient(colors: [sunLight, sun], startPoint: .top, endPoint: .bottom)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(uiColor: UIColor(hex: hex, alpha: alpha))
    }

    init(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }
}

private extension UIColor {
    convenience init(hex: UInt32, alpha: Double) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

// MARK: - Fundos e cartões

/// Degradê de fundo das telas.
struct RitmoBackground: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Palette.backgroundTop, location: 0),
                .init(color: Palette.backgroundMiddle, location: 0.55),
                .init(color: Palette.backgroundBottom, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

extension View {
    /// Cartão branco (grafite no escuro), bem arredondado e com sombra macia.
    func cardBackground(cornerRadius: CGFloat = 30) -> some View {
        background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Palette.surface)
                .shadow(color: Palette.shadow.opacity(0.35), radius: 24, y: 14)
        }
    }

    /// Cartão translúcido usado para agrupar controles.
    func glassBackground(cornerRadius: CGFloat = 30) -> some View {
        background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Palette.glass)
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Palette.surface.opacity(0.6), lineWidth: 1)
                }
        }
    }
}

// MARK: - Botões

/// Botão principal: pílula amarela com texto escuro.
struct SunButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(isEnabled ? Palette.onSun : Palette.faintInk)
            .frame(maxWidth: .infinity, minHeight: 56)
            .padding(.horizontal, 18)
            .background {
                Capsule()
                    .fill(isEnabled ? AnyShapeStyle(Palette.sunGradient) : AnyShapeStyle(Palette.tint))
                    .shadow(color: isEnabled ? Palette.sun.opacity(0.55) : .clear, radius: 12, y: 8)
            }
            .contentShape(Capsule())
            .pressable(configuration.isPressed)
    }
}

/// Botão secundário: pílula clara.
struct SoftButtonStyle: ButtonStyle {
    var foreground: Color = Palette.secondaryInk
    var background: Color = Palette.tint
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(foreground)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 56)
            .padding(.horizontal, 18)
            .background(background, in: Capsule())
            .contentShape(Capsule())
            .pressable(configuration.isPressed)
    }
}

/// Botão circular branco, como os de navegação do mês.
struct CircleButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var size: CGFloat = 48

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? Palette.ink : Palette.faintInk)
            .padding(.horizontal, 14)
            .frame(minWidth: size, minHeight: size)
            .background {
                Capsule()
                    .fill(Palette.surface)
                    .shadow(color: Palette.shadow.opacity(0.4), radius: 10, y: 6)
            }
            .contentShape(Capsule())
            .pressable(configuration.isPressed)
    }
}

private struct Pressable: ViewModifier {
    let isPressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? 0.95 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
    }
}

extension View {
    fileprivate func pressable(_ isPressed: Bool) -> some View {
        modifier(Pressable(isPressed: isPressed))
    }
}

/// Mola padrão do app: macia, com pouco excesso.
extension Animation {
    static let ritmoSpring = Animation.spring(response: 0.5, dampingFraction: 0.74)
}
