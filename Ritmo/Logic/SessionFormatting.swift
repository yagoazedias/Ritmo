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
    /// Ritmo alvo de cada intensidade do bloco, ex.: "Tiro: 4:20–4:25/km · 13,6–13,8 km/h · esforço 9".
    var paces: [String] = []
}

struct IntervalSegment: Hashable {
    let activity: IntervalStep.Activity
    let minutes: Int
    var intensity: Intensity? = nil
}

struct IntervalLegendItem: Hashable {
    let activity: IntervalStep.Activity
    let text: String
    var intensity: Intensity? = nil
}

extension Intensity {
    /// "4:37/km · 13,0 km/h · esforço 8" ou, em faixa, "6:00–6:40/km · 9,0–10,0 km/h · esforço 3–4".
    var targetText: String {
        func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
        func speed(_ seconds: Int) -> String {
            (3600 / Double(seconds)).formatted(.number.precision(.fractionLength(1)).locale(.ptBR))
        }
        let range = pace
        let paceText = range.lowerBound == range.upperBound
            ? clock(range.lowerBound) : "\(clock(range.lowerBound))–\(clock(range.upperBound))"
        let speedText = range.lowerBound == range.upperBound
            ? speed(range.lowerBound) : "\(speed(range.upperBound))–\(speed(range.lowerBound))"
        let effortText = effort.lowerBound == effort.upperBound
            ? "\(effort.lowerBound)" : "\(effort.lowerBound)–\(effort.upperBound)"
        return "\(paceText)/km · \(speedText) km/h · esforço \(effortText)"
    }
}

extension IntervalStep {
    /// Como o trecho aparece dentro de um bloco: "3 min tiro", "1 min correndo", "2 min caminhando".
    var partText: String {
        let duration = MinutesText.short(minutes...(maxMinutes ?? minutes))
        if activity == .walk { return "\(duration) caminhando" }
        guard let intensity else { return "\(duration) correndo" }
        return "\(duration) \(intensity.label.lowercased())"
    }

    var legendText: String {
        let duration = MinutesText.short(minutes...(maxMinutes ?? minutes))
        if activity == .walk { return "Caminhar \(duration)" }
        return "\(intensity?.label ?? "Correr") \(duration)"
    }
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
            let parts = block.steps.map(\.partText)
            let lower = block.repetitions * block.steps.reduce(0) { $0 + $1.minutes }
            let upper = block.repetitions * block.steps.reduce(0) { $0 + ($1.maxMinutes ?? $1.minutes) }
            let minutes = MinutesText.short(lower...upper)
            if block.steps.count == 1, block.repetitions == 1, block.steps[0].activity == .run {
                let intensity = block.steps[0].intensity
                steps.append(SessionStep(
                    title: intensity?.continuousTitle ?? "Corrida contínua",
                    detail: intensity?.targetText,
                    minutes: minutes
                ))
                continue
            }
            let title = block.repetitions > 1 ? "Intervalos · \(block.repetitions)×" : "Intervalos"
            let segments = (0..<block.repetitions).flatMap { _ in
                block.steps.map { IntervalSegment(activity: $0.activity, minutes: $0.minutes, intensity: $0.intensity) }
            }
            let legend = block.steps.map { step in
                IntervalLegendItem(activity: step.activity, text: step.legendText, intensity: step.intensity)
            }
            var seen: Set<Intensity> = []
            let paces = block.steps.compactMap(\.intensity).filter { seen.insert($0).inserted }
                .map { "\($0.label): \($0.targetText)" }
            steps.append(SessionStep(
                title: title,
                detail: parts.joined(separator: " + ") + (block.repetitions > 1 ? ", \(block.repetitions) vezes" : ""),
                minutes: minutes,
                segments: segments,
                legend: legend,
                paces: paces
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
                let text: String = switch (step.activity, step.intensity) {
                case (.walk, _): "\(duration) caminhando"
                case (.run, let intensity?): "\(duration) \(intensity.label.lowercased()) (\(intensity.targetText))"
                case (.run, nil): isContinuous ? "\(duration) de corrida contínua" : "\(duration) correndo"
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
