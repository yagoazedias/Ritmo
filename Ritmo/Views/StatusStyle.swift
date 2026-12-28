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
        HStack(spacing: 12) {
            NumberBadge(number: number, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(step.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if let detail = step.detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Palette.mutedInk)
                }
            }
            Spacer(minLength: 8)
            Text(step.minutes)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.secondaryInk)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(Palette.tint, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Selo arredondado com número, em amarelo.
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
