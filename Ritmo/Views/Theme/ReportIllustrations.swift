import SwiftUI

// MARK: - Mascote do esforço

/// Bolinha índigo de faixa na cabeça que reage ao esforço de 1 a 10, de forma cômica:
/// dorme no muito leve, sorri no leve, se concentra no moderado, sua no difícil,
/// põe a língua de fora no muito difícil e derrete soltando fumaça no máximo.
/// Desenhada em um espaço de 160 × 140 pontos.
struct EffortMascot: View {
    let effort: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Mood: Equatable {
        case sleepy, happy, focused, strained, gasping, melting

        init(effort: Int) {
            switch effort {
            case ...2: self = .sleepy
            case 3...4: self = .happy
            case 5...6: self = .focused
            case 7...8: self = .strained
            case 9: self = .gasping
            default: self = .melting
            }
        }
    }

    private var mood: Mood { Mood(effort: effort) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, _ in
                MascotDrawing(mood: mood, effort: effort, time: time).draw(in: &context)
            }
        }
        .frame(width: 160, height: 140)
        .scaleEffect(1.3)
        .frame(width: 208, height: 182)
        // Um pulinho a cada mudança de nível.
        .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : effort) { view, scale in
            view.scaleEffect(x: 2 - scale, y: scale, anchor: .bottom)
        } keyframes: { _ in
            CubicKeyframe(0.86, duration: 0.08)
            SpringKeyframe(1.08, duration: 0.18, spring: .snappy)
            SpringKeyframe(1.0, duration: 0.4, spring: .bouncy)
        }
        .accessibilityHidden(true)
    }
}

/// Cores do mascote, iguais no claro e no escuro: o rosto precisa de contraste com o corpo índigo,
/// não com o fundo da tela.
private enum MascotColor {
    static let face = Color(red: 0x14 / 255, green: 0x16 / 255, blue: 0x1F / 255)
    static let band = Color(red: 0xC0 / 255, green: 0xCB / 255, blue: 0xFF / 255)
    static let sweat = Color(red: 0x9F / 255, green: 0xD8 / 255, blue: 0xFF / 255)
    static let cheek = Color(red: 0xFF / 255, green: 0x7D / 255, blue: 0x9C / 255)
    static let tongue = Color(red: 0xFF / 255, green: 0x5C / 255, blue: 0x86 / 255)
    static let flush = Color(red: 0xE0 / 255, green: 0x3A / 255, blue: 0x5E / 255)
}

private struct MascotDrawing {
    let mood: EffortMascot.Mood
    let effort: Int
    let time: Double

    private let center = CGPoint(x: 80, y: 72)
    private let radius: CGFloat = 42

    /// Velocidade da corrida: parado dormindo, cada vez mais rápido com o esforço.
    private var gait: Double { mood == .sleepy ? 0 : sin(time * (4 + Double(effort) * 1.3)) }
    /// O corpo quica no ritmo dos passos.
    private var bob: CGFloat { mood == .sleepy ? CGFloat(sin(time * 1.6)) * 1.5 : CGFloat(abs(gait)) * -4 }
    private var melt: CGFloat { mood == .melting ? 0.84 + CGFloat(sin(time * 2)) * 0.02 : 1 }

    func draw(in context: inout GraphicsContext) {
        drawShadow(&context)
        if mood == .melting { drawPuddle(&context) }
        drawLegs(&context)

        var body = context
        body.translateBy(x: 0, y: bob)
        // Derretendo: o corpo afunda e alarga.
        body.translateBy(x: center.x, y: center.y + radius)
        body.scaleBy(x: 2 - melt, y: melt)
        body.translateBy(x: -center.x, y: -(center.y + radius))
        drawBody(&body)
        drawHeadband(&body)
        drawFace(&body)

        drawExtras(&context)
    }

    // Sombra e poça.

    private func drawShadow(_ context: inout GraphicsContext) {
        let width: CGFloat = 70 - CGFloat(abs(gait)) * 8
        context.fill(
            Ellipse().path(in: CGRect(x: center.x - width / 2, y: 128, width: width, height: 9)),
            with: .color(Palette.shadow.opacity(0.35))
        )
    }

    private func drawPuddle(_ context: inout GraphicsContext) {
        let wobble = CGFloat(sin(time * 2.4)) * 3
        context.fill(
            Ellipse().path(in: CGRect(x: center.x - 52 - wobble, y: 116, width: 104 + wobble * 2, height: 18)),
            with: .color(Palette.intervalRun.opacity(0.55))
        )
    }

    // Corpo.

    private func drawLegs(_ context: inout GraphicsContext) {
        guard mood != .melting else { return }
        let hip = CGPoint(x: center.x, y: center.y + radius - 6)
        for (index, side) in [CGFloat(-1), 1].enumerated() {
            let swing = mood == .sleepy ? 0 : CGFloat(gait) * (index == 0 ? 1 : -1) * 14
            var path = Path()
            path.move(to: CGPoint(x: hip.x + side * 14, y: hip.y))
            path.addLine(to: CGPoint(x: hip.x + side * 14 + swing, y: 124))
            context.stroke(path, with: .color(Palette.sun), style: StrokeStyle(lineWidth: 9, lineCap: .round))
            // Tênis.
            let foot = CGRect(x: hip.x + side * 14 + swing - 8, y: 119, width: 18, height: 9)
            context.fill(Capsule().path(in: foot), with: .color(MascotColor.face))
        }
    }

    private func drawBody(_ context: inout GraphicsContext) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let circle = Circle().path(in: rect)
        context.fill(circle, with: .linearGradient(
            Gradient(colors: [Palette.sunLight, Palette.sun]),
            startPoint: CGPoint(x: rect.minX, y: rect.minY),
            endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
        ))
        // Fica vermelho no muito difícil e no máximo.
        let flush: Double = switch mood {
        case .gasping: 0.35
        case .melting: 0.45
        default: 0
        }
        if flush > 0 {
            context.fill(circle, with: .color(MascotColor.flush.opacity(flush)))
        }
        // Brilho de "massinha".
        context.fill(
            Ellipse().path(in: CGRect(x: rect.minX + 14, y: rect.minY + 12, width: 26, height: 14)),
            with: .color(.white.opacity(0.28))
        )
    }

    private func drawHeadband(_ context: inout GraphicsContext) {
        let y = center.y - radius + 16
        var band = Path()
        band.addRoundedRect(in: CGRect(x: center.x - radius + 4, y: y, width: radius * 2 - 8, height: 9), cornerSize: CGSize(width: 4, height: 4))
        context.fill(band, with: .color(MascotColor.band))
        // Pontas do nó, que balançam com a corrida.
        let flap = mood == .sleepy ? 0 : CGFloat(sin(time * 9)) * 5
        for (offset, length) in [(CGFloat(-2), CGFloat(20)), (CGFloat(4), CGFloat(16))] {
            var tail = Path()
            tail.move(to: CGPoint(x: center.x + radius - 6, y: y + 4))
            tail.addLine(to: CGPoint(x: center.x + radius - 6 + length, y: y + offset + flap))
            context.stroke(tail, with: .color(MascotColor.band), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
    }

    // Rosto.

    private func drawFace(_ context: inout GraphicsContext) {
        let eyeY = center.y - 2
        let eyes = [CGPoint(x: center.x - 14, y: eyeY), CGPoint(x: center.x + 14, y: eyeY)]
        let ink = GraphicsContext.Shading.color(MascotColor.face)
        let line = StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)

        // Bochechas: rosadas no leve (sorrindo) e coradas a partir do difícil.
        if [.strained, .gasping, .melting].contains(mood) || mood == .happy {
            for eye in eyes {
                context.fill(
                    Ellipse().path(in: CGRect(x: eye.x - 9, y: eye.y + 9, width: 12, height: 7)),
                    with: .color(MascotColor.cheek.opacity(mood == .happy ? 0.45 : 0.75))
                )
            }
        }

        for (index, eye) in eyes.enumerated() {
            var path = Path()
            switch mood {
            case .sleepy:
                path.addArc(center: CGPoint(x: eye.x, y: eye.y - 2), radius: 5, startAngle: .degrees(20), endAngle: .degrees(160), clockwise: false)
                context.stroke(path, with: ink, style: line)
            case .happy:
                path.addArc(center: CGPoint(x: eye.x, y: eye.y + 2), radius: 5, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
                context.stroke(path, with: ink, style: line)
            case .focused:
                context.fill(Circle().path(in: CGRect(x: eye.x - 4, y: eye.y - 4, width: 8, height: 8)), with: ink)
                // Sobrancelhas franzidas.
                let side: CGFloat = index == 0 ? 1 : -1
                path.move(to: CGPoint(x: eye.x - 6 * side, y: eye.y - 11))
                path.addLine(to: CGPoint(x: eye.x + 5 * side, y: eye.y - 8))
                context.stroke(path, with: ink, style: line)
            case .strained:
                // Olhos apertados: > <
                let side: CGFloat = index == 0 ? 1 : -1
                path.move(to: CGPoint(x: eye.x - 5 * side, y: eye.y - 5))
                path.addLine(to: CGPoint(x: eye.x + 4 * side, y: eye.y))
                path.addLine(to: CGPoint(x: eye.x - 5 * side, y: eye.y + 5))
                context.stroke(path, with: ink, style: line)
            case .gasping:
                // Olhos girando.
                let angle = time * 6 + Double(index) * .pi
                context.stroke(Circle().path(in: CGRect(x: eye.x - 6, y: eye.y - 6, width: 12, height: 12)), with: ink, lineWidth: 2.5)
                let pupil = CGPoint(x: eye.x + CGFloat(cos(angle)) * 2.5, y: eye.y + CGFloat(sin(angle)) * 2.5)
                context.fill(Circle().path(in: CGRect(x: pupil.x - 2.5, y: pupil.y - 2.5, width: 5, height: 5)), with: ink)
            case .melting:
                // X X
                path.move(to: CGPoint(x: eye.x - 5, y: eye.y - 5)); path.addLine(to: CGPoint(x: eye.x + 5, y: eye.y + 5))
                path.move(to: CGPoint(x: eye.x + 5, y: eye.y - 5)); path.addLine(to: CGPoint(x: eye.x - 5, y: eye.y + 5))
                context.stroke(path, with: ink, style: line)
            }
        }

        let mouthY = center.y + 16
        var mouth = Path()
        switch mood {
        case .sleepy:
            context.stroke(Circle().path(in: CGRect(x: center.x - 3, y: mouthY - 3, width: 6, height: 6)), with: ink, lineWidth: 2.5)
        case .happy:
            mouth.addArc(center: CGPoint(x: center.x, y: mouthY - 4), radius: 9, startAngle: .degrees(25), endAngle: .degrees(155), clockwise: false)
            context.stroke(mouth, with: ink, style: line)
        case .focused:
            mouth.move(to: CGPoint(x: center.x - 7, y: mouthY))
            mouth.addQuadCurve(to: CGPoint(x: center.x + 7, y: mouthY - 1), control: CGPoint(x: center.x, y: mouthY + 3))
            context.stroke(mouth, with: ink, style: line)
        case .strained:
            // Dentes cerrados.
            let teeth = CGRect(x: center.x - 11, y: mouthY - 5, width: 22, height: 10)
            context.fill(RoundedRectangle(cornerRadius: 4).path(in: teeth), with: .color(.white))
            context.stroke(RoundedRectangle(cornerRadius: 4).path(in: teeth), with: ink, lineWidth: 2.5)
            mouth.move(to: CGPoint(x: teeth.minX, y: teeth.midY)); mouth.addLine(to: CGPoint(x: teeth.maxX, y: teeth.midY))
            for x in stride(from: teeth.minX + 5.5, to: teeth.maxX, by: 5.5) {
                mouth.move(to: CGPoint(x: x, y: teeth.minY)); mouth.addLine(to: CGPoint(x: x, y: teeth.maxY))
            }
            context.stroke(mouth, with: ink, lineWidth: 1.5)
        case .gasping:
            // Boca aberta com a língua de fora, balançando.
            let open = CGRect(x: center.x - 9, y: mouthY - 6, width: 18, height: 14)
            context.fill(Ellipse().path(in: open), with: ink)
            let wag = CGFloat(sin(time * 10)) * 2
            context.fill(
                Capsule().path(in: CGRect(x: center.x - 5 + wag, y: mouthY + 1, width: 10, height: 14)),
                with: .color(MascotColor.tongue)
            )
        case .melting:
            mouth.move(to: CGPoint(x: center.x - 10, y: mouthY))
            for step in 1...4 {
                let x = center.x - 10 + CGFloat(step) * 5
                mouth.addLine(to: CGPoint(x: x, y: mouthY + (step.isMultiple(of: 2) ? 0 : 3)))
            }
            context.stroke(mouth, with: ink, style: line)
        }
    }

    // Efeitos em volta.

    private func drawExtras(_ context: inout GraphicsContext) {
        switch mood {
        case .sleepy:
            for index in 0..<3 {
                let phase = (time * 0.5 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                let point = CGPoint(x: 118 + CGFloat(phase) * 14, y: 46 - CGFloat(phase) * 34)
                let text = Text("z").font(.system(size: 11 + CGFloat(phase) * 8, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.accentText.opacity(1 - phase))
                context.draw(text, at: point)
            }
        case .happy:
            break
        case .focused:
            drawSweat(&context, count: 1)
        case .strained:
            drawSweat(&context, count: 2)
        case .gasping:
            drawSweat(&context, count: 4)
        case .melting:
            drawSweat(&context, count: 3)
            drawSteam(&context)
        }
    }

    private func drawSweat(_ context: inout GraphicsContext, count: Int) {
        let anchors = [CGPoint(x: 126, y: 50), CGPoint(x: 34, y: 54), CGPoint(x: 132, y: 72), CGPoint(x: 28, y: 76)]
        for index in 0..<count {
            let phase = (time * 1.4 + Double(index) * 0.37).truncatingRemainder(dividingBy: 1)
            let side: CGFloat = anchors[index].x > center.x ? 1 : -1
            let point = CGPoint(x: anchors[index].x + side * CGFloat(phase) * 10, y: anchors[index].y + CGFloat(phase * phase) * 34)
            var drop = Path()
            drop.move(to: CGPoint(x: point.x, y: point.y - 7))
            drop.addQuadCurve(to: CGPoint(x: point.x, y: point.y + 4), control: CGPoint(x: point.x + 7, y: point.y + 4))
            drop.addQuadCurve(to: CGPoint(x: point.x, y: point.y - 7), control: CGPoint(x: point.x - 7, y: point.y + 4))
            context.fill(drop, with: .color(MascotColor.sweat.opacity(1 - phase * 0.7)))
        }
    }

    private func drawSteam(_ context: inout GraphicsContext) {
        for index in 0..<3 {
            let phase = (time * 0.7 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            let x = center.x - 22 + CGFloat(index) * 22 + CGFloat(sin(time * 3 + Double(index))) * 4
            let y = 30 - CGFloat(phase) * 28
            let size = 10 + CGFloat(phase) * 12
            context.fill(
                Circle().path(in: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size)),
                with: .color(Palette.mutedInk.opacity(0.45 * (1 - phase)))
            )
        }
    }
}

// MARK: - Ilustração de dor

/// Tornozelo ou joelho de "massinha". Selecionado, a articulação fica vermelha e pulsando,
/// racha, ganha um curativo e estrelinhas de "ai!" giram em volta. A intensidade acompanha a dor.
/// Desenhado em um espaço de 120 × 96 pontos.
struct InjuryIllustration: View {
    enum Joint { case ankle, knee }

    let joint: Joint
    /// Dor de 0 a 10, ou `nil` sem dor.
    let pain: Int?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hurt: Double = 0

    /// Dor 0 é "sem dor": a ilustração só se machuca a partir de 1.
    private var isHurt: Bool { (pain ?? 0) > 0 }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || !isHurt)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            InjuryCanvas(joint: joint, hurt: hurt, intensity: Double(pain ?? 0) / 10, time: time)
        }
        .frame(width: 120, height: 96)
        // Ao marcar a dor, a perna treme.
        .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? false : isHurt) { view, shake in
            view.offset(x: shake)
        } keyframes: { _ in
            CubicKeyframe(-5, duration: 0.05)
            CubicKeyframe(5, duration: 0.08)
            CubicKeyframe(-4, duration: 0.08)
            CubicKeyframe(3, duration: 0.08)
            SpringKeyframe(0, duration: 0.25)
        }
        .onAppear { hurt = isHurt ? 1 : 0 }
        .onChange(of: isHurt) { _, hurting in
            withAnimation(reduceMotion ? .none : .spring(duration: 0.55, bounce: 0.45)) { hurt = hurting ? 1 : 0 }
        }
        .accessibilityHidden(true)
    }
}

private struct InjuryCanvas: View, @MainActor Animatable {
    let joint: InjuryIllustration.Joint
    var hurt: Double
    let intensity: Double
    let time: Double

    var animatableData: Double {
        get { hurt }
        set { hurt = newValue }
    }

    var body: some View {
        Canvas { context, _ in
            let jointPoint = joint == .knee ? CGPoint(x: 62, y: 34) : CGPoint(x: 50, y: 62)
            drawGlow(&context, at: jointPoint)
            drawLimb(&context)
            drawCrack(&context, at: jointPoint)
            drawBandage(&context, at: jointPoint)
            drawStars(&context, around: jointPoint)
        }
    }

    private var limbColor: Color { Palette.intervalRun }

    private func drawLimb(_ context: inout GraphicsContext) {
        let skin = GraphicsContext.Shading.color(limbColor)
        switch joint {
        case .knee:
            // Perna dobrada de perfil, como sentado: coxa na horizontal, canela descendo, pé e patela.
            var thigh = Path()
            thigh.move(to: CGPoint(x: 12, y: 36)); thigh.addLine(to: CGPoint(x: 62, y: 34))
            context.stroke(thigh, with: skin, style: StrokeStyle(lineWidth: 24, lineCap: .round))
            var shin = Path()
            shin.move(to: CGPoint(x: 62, y: 34)); shin.addLine(to: CGPoint(x: 70, y: 78))
            context.stroke(shin, with: skin, style: StrokeStyle(lineWidth: 18, lineCap: .round))
            var foot = Path()
            foot.addRoundedRect(in: CGRect(x: 62, y: 76, width: 38, height: 15), cornerSize: CGSize(width: 7.5, height: 7.5))
            context.fill(foot, with: skin)
            context.fill(Circle().path(in: CGRect(x: 52, y: 22, width: 22, height: 22)), with: .color(Palette.sunLight))
            context.fill(Ellipse().path(in: CGRect(x: 57, y: 26, width: 8, height: 5)), with: .color(.white.opacity(0.35)))
        case .ankle:
            // Canela, tornozelo e pé de perfil.
            var shin = Path()
            shin.move(to: CGPoint(x: 48, y: 4)); shin.addLine(to: CGPoint(x: 50, y: 62))
            context.stroke(shin, with: skin, style: StrokeStyle(lineWidth: 20, lineCap: .round))
            var foot = Path()
            foot.move(to: CGPoint(x: 38, y: 64))
            foot.addQuadCurve(to: CGPoint(x: 100, y: 78), control: CGPoint(x: 70, y: 60))
            foot.addQuadCurve(to: CGPoint(x: 98, y: 90), control: CGPoint(x: 108, y: 86))
            foot.addLine(to: CGPoint(x: 42, y: 90))
            foot.addQuadCurve(to: CGPoint(x: 38, y: 64), control: CGPoint(x: 30, y: 80))
            context.fill(foot, with: skin)
            context.fill(Circle().path(in: CGRect(x: 43, y: 55, width: 15, height: 15)), with: .color(Palette.sunLight))
        }
    }

    private func drawGlow(_ context: inout GraphicsContext, at point: CGPoint) {
        guard hurt > 0.01 else { return }
        let pulse = 0.5 + 0.5 * sin(time * (4 + intensity * 6))
        let radius = CGFloat(18 + 12 * intensity + 6 * pulse) * CGFloat(hurt)
        context.fill(
            Circle().path(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
            with: .radialGradient(
                Gradient(colors: [Palette.missedText.opacity(0.55 + 0.3 * intensity), Palette.missedText.opacity(0)]),
                center: point, startRadius: 0, endRadius: radius
            )
        )
    }

    private func drawCrack(_ context: inout GraphicsContext, at point: CGPoint) {
        guard hurt > 0.01 else { return }
        var crack = Path()
        crack.move(to: CGPoint(x: point.x - 9, y: point.y - 9))
        crack.addLine(to: CGPoint(x: point.x - 2, y: point.y - 3))
        crack.addLine(to: CGPoint(x: point.x - 6, y: point.y + 2))
        crack.addLine(to: CGPoint(x: point.x + 3, y: point.y + 9))
        context.stroke(
            crack.trimmedPath(from: 0, to: min(1, hurt)),
            with: .color(Palette.missedText),
            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
        )
    }

    private func drawBandage(_ context: inout GraphicsContext, at point: CGPoint) {
        guard hurt > 0.3 else { return }
        let scale = CGFloat(min(1, (hurt - 0.3) / 0.7))
        var bandage = context
        bandage.translateBy(x: point.x + 8, y: point.y + 4)
        bandage.rotate(by: .degrees(-30))
        bandage.scaleBy(x: scale, y: scale)
        let strip = CGRect(x: -17, y: -6, width: 34, height: 12)
        bandage.fill(RoundedRectangle(cornerRadius: 6).path(in: strip), with: .color(Color(red: 1, green: 0.86, blue: 0.72)))
        bandage.fill(RoundedRectangle(cornerRadius: 2).path(in: CGRect(x: -6, y: -5, width: 12, height: 10)), with: .color(Color(red: 0.96, green: 0.74, blue: 0.6)))
        for x in [CGFloat(-12), -9, 9, 12] {
            bandage.fill(Circle().path(in: CGRect(x: x - 0.8, y: -0.8, width: 1.6, height: 1.6)), with: .color(Color(red: 0.8, green: 0.6, blue: 0.48)))
        }
    }

    private func drawStars(_ context: inout GraphicsContext, around point: CGPoint) {
        guard hurt > 0.6 else { return }
        let count = 2 + Int((intensity * 3).rounded())
        let speed = 1.5 + intensity * 2.5
        for index in 0..<count {
            let angle = time * speed + Double(index) / Double(count) * 2 * .pi
            let star = CGPoint(x: point.x + CGFloat(cos(angle)) * 30, y: point.y - 22 + CGFloat(sin(angle)) * 9)
            let text = Text("✦").font(.system(size: 11, weight: .black))
                .foregroundStyle(index.isMultiple(of: 2) ? Palette.missedText : Palette.accentText)
            var starContext = context
            starContext.opacity = min(1, (hurt - 0.6) / 0.4)
            starContext.draw(text, at: star)
        }
    }
}

#Preview("Mascote do esforço") {
    ScrollView {
        LazyVGrid(columns: [GridItem(), GridItem()]) {
            ForEach(1...10, id: \.self) { effort in
                VStack {
                    EffortMascot(effort: effort)
                    Text("\(effort) · \(EffortScale.label(effort))").font(.caption)
                }
            }
        }
    }
    .background(RitmoBackground())
}

#Preview("Dor") {
    VStack(spacing: 20) {
        HStack { InjuryIllustration(joint: .ankle, pain: nil); InjuryIllustration(joint: .knee, pain: nil) }
        HStack { InjuryIllustration(joint: .ankle, pain: 3); InjuryIllustration(joint: .knee, pain: 8) }
    }
    .padding()
    .background(RitmoBackground())
}
