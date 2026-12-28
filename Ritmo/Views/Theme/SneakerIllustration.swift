import SwiftUI

/// Tênis amarelo "de massinha" que flutua devagar. A cada mudança de `hopTrigger`
/// ele dá um pulinho e solta brilhos. Desenhado em um espaço de 240 × 180 pontos.
struct SneakerIllustration: View {
    var width: CGFloat = 240
    var hopTrigger = 0
    var showsSparkles = true
    var animated = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var floating = false

    private var isAnimated: Bool { animated && !reduceMotion }
    private var scale: CGFloat { width / 240 }

    var body: some View {
        ZStack {
            SneakerShadow()
                .scaleEffect(floating ? 0.82 : 1)
                .opacity(floating ? 0.6 : 1)

            KeyframeAnimator(initialValue: HopValues(), trigger: isAnimated ? hopTrigger : 0) { values in
                SneakerShoe()
                    .scaleEffect(x: values.scaleX, y: values.scaleY, anchor: UnitPoint(x: 0.5, y: 0.83))
                    .rotationEffect(.degrees(values.rotation + (floating ? 1 : -4)), anchor: UnitPoint(x: 0.5, y: 0.72))
                    .offset(y: values.lift + (floating ? -8 : 0))
            } keyframes: { _ in
                KeyframeTrack(\.lift) {
                    CubicKeyframe(0, duration: 0.08)
                    SpringKeyframe(-30, duration: 0.3, spring: .snappy)
                    SpringKeyframe(0, duration: 0.5, spring: .bouncy)
                }
                KeyframeTrack(\.rotation) {
                    CubicKeyframe(0, duration: 0.08)
                    CubicKeyframe(-12, duration: 0.3)
                    SpringKeyframe(0, duration: 0.5, spring: .bouncy)
                }
                KeyframeTrack(\.scaleX) {
                    CubicKeyframe(1.08, duration: 0.08)
                    CubicKeyframe(0.96, duration: 0.3)
                    CubicKeyframe(1.04, duration: 0.2)
                    SpringKeyframe(1, duration: 0.3)
                }
                KeyframeTrack(\.scaleY) {
                    CubicKeyframe(0.9, duration: 0.08)
                    CubicKeyframe(1.05, duration: 0.3)
                    CubicKeyframe(0.96, duration: 0.2)
                    SpringKeyframe(1, duration: 0.3)
                }
            }

            if showsSparkles {
                SneakerSparkles(animated: isAnimated)
                SparkBurst(trigger: hopTrigger, animated: isAnimated)
            }
        }
        .frame(width: 240, height: 180)
        .scaleEffect(scale)
        .frame(width: width, height: 180 * scale)
        .onAppear {
            guard isAnimated else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                floating = true
            }
        }
        .accessibilityHidden(true)
    }
}

private struct HopValues {
    var lift: CGFloat = 0
    var rotation: Double = 0
    var scaleX: CGFloat = 1
    var scaleY: CGFloat = 1
}

// MARK: - Partes

private struct SneakerShadow: View {
    var body: some View {
        Ellipse()
            .fill(Color(hex: 0x1B2470, alpha: 0.22))
            .frame(width: 168, height: 18)
            .blur(radius: 6)
            .position(x: 122, y: 166)
    }
}

private struct SneakerShoe: View {
    var body: some View {
        Canvas { context, _ in
            // Linhas de velocidade
            for (rect, alpha) in [
                (CGRect(x: 4, y: 96, width: 22, height: 7), 0.9),
                (CGRect(x: -8, y: 112, width: 30, height: 7), 0.7),
                (CGRect(x: 8, y: 128, width: 16, height: 7), 0.55),
            ] {
                context.fill(Path(roundedRect: rect, cornerRadius: 3.5), with: .color(.white.opacity(alpha)))
            }

            // Língua
            var tongue = Path()
            tongue.move(to: CGPoint(x: 100, y: 60))
            tongue.addQuadCurve(to: CGPoint(x: 130, y: 50), control: CGPoint(x: 112, y: 38))
            tongue.addLine(to: CGPoint(x: 134, y: 64))
            tongue.closeSubpath()
            context.fill(tongue, with: .color(Color(hex: 0x3B4CCA)))

            // Cabedal
            var upper = Path()
            upper.move(to: CGPoint(x: 40, y: 120))
            upper.addCurve(to: CGPoint(x: 74, y: 62), control1: CGPoint(x: 36, y: 94), control2: CGPoint(x: 48, y: 70))
            upper.addLine(to: CGPoint(x: 110, y: 55))
            upper.addCurve(to: CGPoint(x: 135, y: 66), control1: CGPoint(x: 121, y: 53), control2: CGPoint(x: 129, y: 58))
            upper.addLine(to: CGPoint(x: 152, y: 88))
            upper.addCurve(to: CGPoint(x: 211, y: 112), control1: CGPoint(x: 172, y: 92), control2: CGPoint(x: 202, y: 98))
            upper.addCurve(to: CGPoint(x: 205, y: 123), control1: CGPoint(x: 215, y: 119), control2: CGPoint(x: 212, y: 123))
            upper.closeSubpath()
            context.fill(upper, with: .radialGradient(
                Gradient(stops: [
                    .init(color: Color(hex: 0xC9D2FF), location: 0),
                    .init(color: Color(hex: 0x6B7BFF), location: 0.55),
                    .init(color: Color(hex: 0x3442B8), location: 1),
                ]),
                center: CGPoint(x: 104, y: 74), startRadius: 0, endRadius: 143
            ))

            // Abertura do calcanhar
            context.drawLayer { layer in
                layer.translateBy(x: 94, y: 60)
                layer.rotate(by: .degrees(-6))
                layer.fill(Path(ellipseIn: CGRect(x: -20, y: -6.5, width: 40, height: 13)), with: .color(Color(hex: 0x141A4D)))
            }

            // Reforço do calcanhar
            context.fill(
                Path(roundedRect: CGRect(x: 36, y: 76, width: 13, height: 34), cornerRadius: 6.5),
                with: .linearGradient(Gradient(colors: [Color(hex: 0xD6DEFF), Color(hex: 0x8E9CFF)]),
                                      startPoint: CGPoint(x: 38, y: 78), endPoint: CGPoint(x: 49, y: 110))
            )

            // Cadarços
            var laces = Path()
            for (start, end) in [((115.0, 73.0), (129.0, 66.0)), ((124, 81), (139, 74)), ((133, 89), (148, 82))] {
                laces.move(to: CGPoint(x: start.0, y: start.1))
                laces.addLine(to: CGPoint(x: end.0, y: end.1))
            }
            context.stroke(laces, with: .color(.white), style: StrokeStyle(lineWidth: 6, lineCap: .round))

            // Faixa lateral
            var stripe = Path()
            stripe.move(to: CGPoint(x: 70, y: 108))
            stripe.addQuadCurve(to: CGPoint(x: 170, y: 108), control: CGPoint(x: 120, y: 96))
            context.stroke(stripe, with: .color(Color(hex: 0x17150F)), style: StrokeStyle(lineWidth: 7, lineCap: .round))

            // Brilhos de massinha
            for (center, size, angle, alpha) in [
                (CGPoint(x: 66, y: 80), CGSize(width: 14, height: 30), 20.0, 0.28),
                (CGPoint(x: 180, y: 102), CGSize(width: 34, height: 10), 12.0, 0.4),
            ] {
                context.drawLayer { layer in
                    layer.translateBy(x: center.x, y: center.y)
                    layer.rotate(by: .degrees(angle))
                    layer.fill(
                        Path(ellipseIn: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)),
                        with: .color(.white.opacity(alpha))
                    )
                }
            }

            // Solado
            var sole = Path()
            sole.move(to: CGPoint(x: 28, y: 120))
            sole.addCurve(to: CGPoint(x: 41, y: 112), control1: CGPoint(x: 28, y: 113), control2: CGPoint(x: 34, y: 110))
            sole.addLine(to: CGPoint(x: 205, y: 117))
            sole.addCurve(to: CGPoint(x: 217, y: 133), control1: CGPoint(x: 215, y: 118), control2: CGPoint(x: 219, y: 125))
            sole.addCurve(to: CGPoint(x: 196, y: 147), control1: CGPoint(x: 215, y: 142), control2: CGPoint(x: 206, y: 147))
            sole.addLine(to: CGPoint(x: 45, y: 147))
            sole.addCurve(to: CGPoint(x: 28, y: 129), control1: CGPoint(x: 34, y: 147), control2: CGPoint(x: 28, y: 139))
            sole.closeSubpath()
            context.fill(sole, with: .linearGradient(
                Gradient(colors: [.white, Color(hex: 0xE6EAF5)]),
                startPoint: CGPoint(x: 0, y: 112), endPoint: CGPoint(x: 0, y: 147)
            ))

            var tread = Path()
            tread.move(to: CGPoint(x: 32, y: 138))
            tread.addLine(to: CGPoint(x: 216, y: 138))
            tread.addCurve(to: CGPoint(x: 196, y: 148), control1: CGPoint(x: 214, y: 144), control2: CGPoint(x: 206, y: 148))
            tread.addLine(to: CGPoint(x: 45, y: 148))
            tread.addCurve(to: CGPoint(x: 32, y: 138), control1: CGPoint(x: 38, y: 148), control2: CGPoint(x: 34, y: 144))
            tread.closeSubpath()
            context.fill(tread, with: .color(Color(hex: 0xB3BEDF)))

            context.fill(Path(ellipseIn: CGRect(x: 60, y: 118.6, width: 120, height: 4.8)), with: .color(.white.opacity(0.9)))
        }
        .frame(width: 240, height: 180)
    }
}

/// Estrela de quatro pontas com lados curvos.
struct SparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let inset = rect.width * 0.075
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: c.y), control: CGPoint(x: c.x + inset, y: c.y - inset))
        path.addQuadCurve(to: CGPoint(x: c.x, y: rect.maxY), control: CGPoint(x: c.x + inset, y: c.y + inset))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: c.y), control: CGPoint(x: c.x - inset, y: c.y + inset))
        path.addQuadCurve(to: CGPoint(x: c.x, y: rect.minY), control: CGPoint(x: c.x - inset, y: c.y - inset))
        path.closeSubpath()
        return path
    }
}

/// Brilhos que piscam ao redor do tênis.
private struct SneakerSparkles: View {
    let animated: Bool
    @State private var dim = false

    private struct Item: Identifiable {
        let id: Int
        let center: CGPoint
        let size: CGFloat
        let color: Color
        let isStar: Bool
        let delay: Double
    }

    private let items: [Item] = [
        Item(id: 0, center: CGPoint(x: 200, y: 47), size: 34, color: Palette.sun, isStar: true, delay: 0),
        Item(id: 1, center: CGPoint(x: 42, y: 36), size: 20, color: Palette.sun, isStar: true, delay: 0.6),
        Item(id: 2, center: CGPoint(x: 222, y: 78), size: 8, color: Color(hex: 0x8E9CFF), isStar: false, delay: 1.1),
        Item(id: 3, center: CGPoint(x: 168, y: 22), size: 6, color: Color(hex: 0x8E9CFF), isStar: false, delay: 0.3),
        Item(id: 4, center: CGPoint(x: 20, y: 70), size: 7, color: Color(hex: 0xFF8FB1), isStar: false, delay: 1.6),
    ]

    var body: some View {
        ZStack {
            ForEach(items) { item in
                Group {
                    if item.isStar {
                        SparkleShape().fill(item.color)
                    } else {
                        Circle().fill(item.color)
                    }
                }
                .frame(width: item.size, height: item.size)
                .scaleEffect(dim ? 0.55 : 1)
                .opacity(dim ? 0.55 : 1)
                .animation(
                    animated ? .easeInOut(duration: 1.2).repeatForever(autoreverses: true).delay(item.delay) : nil,
                    value: dim
                )
                .position(item.center)
            }
        }
        .frame(width: 240, height: 180)
        .onAppear { if animated { dim = true } }
    }
}

/// Estrelas que se espalham a partir do tênis quando um treino é concluído.
private struct SparkBurst: View {
    let trigger: Int
    let animated: Bool

    private static let colors: [Color] = [Palette.sun, Color(hex: 0x8E9CFF), Color(hex: 0xFF8FB1), Palette.sun, Palette.done]

    var body: some View {
        KeyframeAnimator(initialValue: 0.0, trigger: animated ? trigger : 0) { progress in
            ZStack {
                ForEach(0..<12, id: \.self) { index in
                    Spark(index: index, progress: progress, color: Self.colors[index % Self.colors.count])
                }
            }
            .position(x: 124, y: 96)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(0.01, duration: 0.01)
                CubicKeyframe(1, duration: 1.1)
            }
        }
        .frame(width: 240, height: 180)
        .allowsHitTesting(false)
    }
}

/// Um brilho da explosão. As contas ficam em propriedades tipadas para não
/// sobrecarregar o type-checker com uma única expressão gigante.
private struct Spark: View {
    let index: Int
    let progress: Double
    let color: Color

    private var angle: Double { (-170 + Double(index) * 30) * .pi / 180 }
    private var distance: Double { 90 + Double(index % 3) * 26 }
    private var size: CGFloat { index.isMultiple(of: 2) ? 26 : 18 }

    private var opacity: Double {
        if progress <= 0 || progress >= 1 { return 0 }
        if progress < 0.6 { return 1 }
        return (1 - progress) / 0.4
    }

    var body: some View {
        let travel: Double = distance * progress
        SparkleShape()
            .fill(color)
            .frame(width: size, height: size)
            .scaleEffect(0.2 + 0.8 * progress)
            .rotationEffect(.degrees(90 * progress))
            .offset(x: cos(angle) * travel, y: sin(angle) * travel)
            .opacity(opacity)
    }
}

#Preview("Tênis") {
    @Previewable @State var hops = 0
    VStack(spacing: 32) {
        SneakerIllustration(width: 280, hopTrigger: hops)
        Button("Pular") { hops += 1 }
            .buttonStyle(SunButtonStyle())
            .padding(.horizontal, 40)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(RitmoBackground())
}
