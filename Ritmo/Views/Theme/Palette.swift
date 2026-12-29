import SwiftUI
import UIKit

/// Paleta "Céu": índigo e azul-céu sobre fundos neutros e frios; verde e vermelho só para estados.
/// Os nomes `sun*` vêm da identidade anterior (amarela) e hoje representam a cor da marca (índigo).
enum Palette {
    // Fundo
    static let backgroundTop = Color(light: 0xF8F9FC, dark: 0x0E0F16)
    static let backgroundMiddle = Color(light: 0xF5F6FA, dark: 0x0B0C12)
    static let backgroundBottom = Color(light: 0xE4E9FC, dark: 0x161C3D)

    // Superfícies
    static let surface = Color(light: 0xFFFFFF, dark: 0x171923)
    static let glass = Color(light: 0xFFFFFF, dark: 0x1D2030, lightAlpha: 0.6, darkAlpha: 0.7)
    static let tint = Color(light: 0xF3F4FA, dark: 0x1F2230)
    static let line = Color(light: 0xE3E6F0, dark: 0x262938)
    static let dashedLine = Color(light: 0xB9C6FF, dark: 0x3A4590)
    /// Barra de intervalos: corrida e caminhada com pelo menos 3:1 entre si nos dois modos.
    /// No escuro a corrida fica mais clara que a marca para se destacar do fundo.
    static let intervalRun = Color(light: 0x4B5BE0, dark: 0x8E9CFF)
    static let sky = Color(light: 0xC0CBFF, dark: 0x3A4590)

    // Texto
    static let ink = Color(light: 0x14161F, dark: 0xF2F3F8)
    static let secondaryInk = Color(light: 0x3C4050, dark: 0xC4C7D6)
    static let mutedInk = Color(light: 0x6B6E7A, dark: 0x9095A8)
    static let faintInk = Color(light: 0xA9ADBD, dark: 0x6A6F84)
    /// Texto de destaque legível sobre fundos claros (índigo escuro) e escuros (índigo claro).
    static let accentText = Color(light: 0x3B4CCA, dark: 0xAEB8FF)

    // Marca
    static let sunLight = Color(light: 0x5565EE, dark: 0x5565EE)
    /// Índigo profundo nos dois modos, para o texto branco (`onSun`) manter contraste de pelo menos 4,5:1.
    static let sun = Color(light: 0x4B5BE0, dark: 0x4F5FE6)
    static let onSun = Color(hex: 0xFFFFFF)
    static let plannedRing = Color(light: 0x7C8CF5, dark: 0x8E9CFF)
    /// Indicador do seletor Semana | Mês: tinta no claro, índigo no escuro.
    static let segmentThumb = Color(light: 0x14161F, dark: 0x4F5FE6)
    static let onSegmentThumb = Color(light: 0xFFFFFF, dark: 0xFFFFFF)
    static let shadow = Color(light: 0x2B3599, dark: 0x000000, lightAlpha: 0.25, darkAlpha: 0.6)

    // Estados
    static let done = Color(hex: 0x22B567)
    static let doneSoft = Color(light: 0xE3F7EC, dark: 0x10301F)
    static let doneText = Color(light: 0x1F8A50, dark: 0x4ADE8A)
    static let missedSoft = Color(light: 0xFFE8EC, dark: 0x3A1822)
    static let missedText = Color(light: 0xC2264F, dark: 0xFF7D9C)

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

/// Botão principal: pílula índigo com texto branco.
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
