import Foundation

struct InstructionLine: Hashable {
    let text: String
    let isIndented: Bool
}

enum MinutesText {
    static func text(_ range: ClosedRange<Int>) -> String {
        if range.lowerBound == range.upperBound {
            return range.lowerBound == 1 ? "1 minuto" : "\(range.lowerBound) minutos"
        }
        return "\(range.lowerBound) a \(range.upperBound) minutos"
    }

    /// Forma curta para rótulos: "5 min", "26–27 min".
    static func short(_ range: ClosedRange<Int>) -> String {
        range.lowerBound == range.upperBound
            ? "\(range.lowerBound) min"
            : "\(range.lowerBound)–\(range.upperBound) min"
    }
}

/// Uma etapa do treino como aparece no cartão: aquecimento, parte principal, desaquecimento.
struct SessionStep: Hashable {
    let title: String
    let detail: String?
    let minutes: String
    /// Blocos de corrida e caminhada na ordem em que acontecem, para a barra de intervalos.
    /// Vazio quando a etapa não é um treino intervalado.
    var segments: [IntervalSegment] = []
    /// Legenda da barra: cada atividade do bloco com a sua duração, ex.: "Correr 1 min".
    var legend: [IntervalLegendItem] = []
}

struct IntervalSegment: Hashable {
    let activity: IntervalStep.Activity
    let minutes: Int
}

struct IntervalLegendItem: Hashable {
    let activity: IntervalStep.Activity
    let text: String
}

extension TrainingSession {
    var hasPrescription: Bool {
        !intervals.isEmpty || warmup != nil || cooldown != nil
    }

    var totalMinutes: ClosedRange<Int>? {
        guard hasPrescription else { return nil }
        var lower = (warmup ?? 0) + (cooldown ?? 0)
        var upper = lower
        for block in intervals {
            for step in block.steps {
                lower += block.repetitions * step.minutes
                upper += block.repetitions * (step.maxMinutes ?? step.minutes)
            }
        }
        return lower...upper
    }

    var shortDurationText: String? {
        totalMinutes.map(MinutesText.short)
    }

    /// Etapas em linhas curtas, uma por bloco.
    var steps: [SessionStep] {
        var steps: [SessionStep] = []
        if let warmup {
            steps.append(SessionStep(title: "Aquecimento", detail: nil, minutes: MinutesText.short(warmup...warmup)))
        }
        for block in intervals {
            let parts = block.steps.map { step in
                let duration = MinutesText.short(step.minutes...(step.maxMinutes ?? step.minutes))
                return step.activity == .run ? "\(duration) correndo" : "\(duration) caminhando"
            }
            let lower = block.repetitions * block.steps.reduce(0) { $0 + $1.minutes }
            let upper = block.repetitions * block.steps.reduce(0) { $0 + ($1.maxMinutes ?? $1.minutes) }
            let minutes = MinutesText.short(lower...upper)
            if block.steps.count == 1, block.repetitions == 1, block.steps[0].activity == .run {
                steps.append(SessionStep(title: "Corrida contínua", detail: nil, minutes: minutes))
                continue
            }
            let title = block.repetitions > 1 ? "Intervalos · \(block.repetitions)×" : "Intervalos"
            let segments = (0..<block.repetitions).flatMap { _ in
                block.steps.map { IntervalSegment(activity: $0.activity, minutes: $0.minutes) }
            }
            let legend = block.steps.map { step in
                let duration = MinutesText.short(step.minutes...(step.maxMinutes ?? step.minutes))
                return IntervalLegendItem(
                    activity: step.activity,
                    text: step.activity == .run ? "Correr \(duration)" : "Caminhar \(duration)"
                )
            }
            steps.append(SessionStep(
                title: title,
                detail: parts.joined(separator: " + ") + (block.repetitions > 1 ? ", \(block.repetitions) vezes" : ""),
                minutes: minutes,
                segments: segments,
                legend: legend
            ))
        }
        if let cooldown {
            steps.append(SessionStep(title: "Desaquecimento", detail: nil, minutes: MinutesText.short(cooldown...cooldown)))
        }
        return steps
    }

    var durationText: String? {
        totalMinutes.map { "Duração total: \(MinutesText.text($0))" }
    }

    var instructionLines: [InstructionLine] {
        var lines: [InstructionLine] = []
        if let warmup {
            lines.append(.init(text: "\(MinutesText.text(warmup...warmup)) de aquecimento", isIndented: false))
        }
        for block in intervals {
            let repeated = block.repetitions > 1
            if repeated {
                lines.append(.init(text: "\(block.repetitions) repetições de:", isIndented: false))
            }
            let isContinuous = !repeated && block.steps.count == 1 && block.steps[0].activity == .run
            for step in block.steps {
                let duration = MinutesText.text(step.minutes...(step.maxMinutes ?? step.minutes))
                let text: String = switch step.activity {
                case .run: isContinuous ? "\(duration) de corrida contínua" : "\(duration) correndo"
                case .walk: "\(duration) caminhando"
                }
                lines.append(.init(text: text, isIndented: repeated))
            }
        }
        if let cooldown {
            lines.append(.init(text: "\(MinutesText.text(cooldown...cooldown)) de desaquecimento", isIndented: false))
        }
        if let description {
            lines.append(.init(text: description, isIndented: false))
        }
        return lines
    }

    func hasSameStructure(as other: TrainingSession) -> Bool {
        warmup == other.warmup && intervals == other.intervals
            && cooldown == other.cooldown && description == other.description
    }
}
