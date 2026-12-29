import SwiftUI

extension DayState {
    var symbol: String? {
        switch self {
        case .completed: "checkmark"
        case .skipped: "xmark"
        case .planned: "figure.run"
        case .pending: "clock"
        case .rest: "moon.zzz"
        case .outsideProgram: nil
        }
    }

    var label: String {
        switch self {
        case .completed: "Concluído"
        case .skipped: "Não realizado"
        case .planned: "Planejado"
        case .pending: "Pendente"
        case .rest: "Descanso"
        case .outsideProgram: "Fora do programa"
        }
    }

    var color: Color {
        switch self {
        case .completed: Palette.doneText
        case .skipped: Palette.missedText
        case .planned, .pending: Palette.accentText
        case .rest, .outsideProgram: Palette.mutedInk
        }
    }
}

extension WeekStatus {
    var label: String {
        switch self {
        case .completed: "Concluída"
        case .inProgress: "Em andamento"
        case .future: "Futura"
        case .incomplete: "Incompleta"
        }
    }

    var symbol: String {
        switch self {
        case .completed: "checkmark"
        case .inProgress: "figure.run"
        case .future: "circle"
        case .incomplete: "exclamationmark"
        }
    }

    var color: Color {
        switch self {
        case .completed: Palette.doneText
        case .inProgress: Palette.accentText
        case .future: Palette.mutedInk
        case .incomplete: Palette.missedText
        }
    }
}

/// Indicador compacto dos treinos de uma semana.
struct SessionDots: View {
    let statuses: [TrainingStatus]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(statuses.enumerated()), id: \.offset) { _, status in
                switch status {
                case .completed: Circle().fill(Palette.done)
                case .skipped: Circle().fill(Palette.missedText.opacity(0.7))
                case .pending: Circle().fill(Palette.line)
                }
            }
            .frame(width: 8, height: 8)
        }
        .accessibilityHidden(true)
    }
}

/// Estrutura prescrita de uma sessão em linhas numeradas, ou o objetivo da fase quando ainda não definida.
struct SessionInstructionsView: View {
    let session: TrainingSession
    let phase: TrainingPhase

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if session.hasPrescription {
                ForEach(Array(session.steps.enumerated()), id: \.offset) { index, step in
                    StepRow(number: index + 1, step: step)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Prescrição a definir")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.ink)
                    Text(phase.description)
                        .font(.subheadline)
                        .foregroundStyle(Palette.mutedInk)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.tint, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StepRow: View {
    let number: Int
    let step: SessionStep

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                NumberBadge(number: number, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(step.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.ink)
                    if let detail = step.detail, step.segments.isEmpty {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(Palette.mutedInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                Text(step.minutes)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.secondaryInk)
            }
            if !step.segments.isEmpty {
                IntervalBar(segments: step.segments)
                IntervalLegend(items: step.legend)
                ForEach(step.paces, id: \.self) { pace in
                    Text(pace)
                        .font(.footnote)
                        .foregroundStyle(Palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(Palette.tint, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// Para intervalos, uma frase simples sem "·" e "×", que o VoiceOver leria literalmente.
    private var accessibilityText: String {
        if !step.segments.isEmpty, let detail = step.detail {
            let paces = step.paces.isEmpty ? "" : ". " + step.paces.joined(separator: ". ")
            return "Intervalos: \(detail)\(paces). Total de \(step.minutes)"
        }
        return [step.title, step.detail, step.minutes].compactMap { $0 }.joined(separator: ", ")
    }
}

extension IntervalStep.Activity {
    /// Corrida na cor da marca; caminhada em azul-céu.
    var barColor: Color {
        switch self {
        case .run: Palette.intervalRun
        case .walk: Palette.sky
        }
    }

    /// Com intensidade: trote e leve em azul-céu (recuperação dentro do bloco), moderado e limiar
    /// na cor da marca, ritmo de prova e tiro em rosa (forte).
    func barColor(_ intensity: Intensity?) -> Color {
        guard self == .run, let intensity else { return barColor }
        if intensity == .jog || intensity == .easy { return Palette.sky }
        return intensity.isHard ? Palette.missedText : Palette.intervalRun
    }
}

/// Barra com um bloco por trecho de corrida ou caminhada, com largura proporcional ao tempo.
struct IntervalBar: View {
    let segments: [IntervalSegment]
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = segments.count > 12 ? 2 : 3
            let total = CGFloat(segments.reduce(0) { $0 + $1.minutes })
            let available = proxy.size.width - spacing * CGFloat(max(segments.count - 1, 0))
            HStack(spacing: spacing) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    Capsule()
                        .fill(segment.activity.barColor(segment.intensity))
                        .frame(width: max(available * CGFloat(segment.minutes) / max(total, 1), 2))
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

private struct IntervalLegend: View {
    let items: [IntervalLegendItem]
    @ScaledMetric(relativeTo: .footnote) private var dot: CGFloat = 8

    var body: some View {
        // Na semana 6 a corrida aparece duas vezes; a legenda mostra cada trecho na ordem.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { entries }
            VStack(alignment: .leading, spacing: 4) { entries }
        }
    }

    private var entries: some View {
        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
            HStack(spacing: 6) {
                Circle()
                    .fill(item.activity.barColor(item.intensity))
                    .frame(width: dot, height: dot)
                Text(item.text)
                    .font(.footnote)
                    .foregroundStyle(Palette.mutedInk)
                    .lineLimit(1)
            }
        }
    }
}

/// Selo arredondado com número, na cor da marca.
struct NumberBadge: View {
    let number: Int
    var size: CGFloat = 34

    var body: some View {
        Text("\(number)")
            .font(size > 40 ? .headline : .subheadline.weight(.bold))
            .foregroundStyle(Palette.onSun)
            .frame(width: size, height: size)
            .background(Palette.sunGradient, in: RoundedRectangle(cornerRadius: size * 0.42, style: .continuous))
    }
}

#Preview("Barra de intervalos") {
    let plan = TrainingPlan.bundled
    ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            ForEach([1, 3, 5, 6, 7], id: \.self) { number in
                if let week = plan.weeks.first(where: { $0.weekNumber == number }),
                   let session = week.sessions.first,
                   let phase = plan.phases.first(where: { $0.weeks.contains(week) }) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Semana \(number)")
                            .font(.headline)
                            .foregroundStyle(Palette.ink)
                        SessionInstructionsView(session: session, phase: phase)
                    }
                }
            }
        }
        .padding(20)
    }
    .background(Palette.surface)
}
