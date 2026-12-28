import Foundation

/// Definição estática do programa, carregada de `training-plan.json`.
struct TrainingPlan: Codable, Hashable, Sendable {
    let id: String
    let name: String
    /// Data de início no formato `yyyy-MM-dd`.
    let startDate: String
    let totalWeeks: Int
    let phases: [TrainingPhase]
}

struct TrainingPhase: Codable, Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let description: String
    let weeks: [TrainingWeek]
}

struct TrainingWeek: Codable, Hashable, Sendable, Identifiable {
    let id: String
    let weekNumber: Int
    let focus: String?
    let description: String?
    let sessions: [TrainingSession]
}

struct TrainingSession: Codable, Hashable, Sendable, Identifiable {
    let id: String
    let sessionNumber: Int
    /// Minutos de aquecimento.
    let warmup: Int?
    let intervals: [IntervalBlock]
    /// Minutos de desaquecimento.
    let cooldown: Int?
    let description: String?
}

/// Um bloco de passos repetido `repetitions` vezes.
struct IntervalBlock: Codable, Hashable, Sendable {
    let repetitions: Int
    let steps: [IntervalStep]
}

struct IntervalStep: Codable, Hashable, Sendable {
    enum Activity: String, Codable, Sendable {
        case run
        case walk
    }

    let activity: Activity
    let minutes: Int
    /// Limite superior quando a prescrição é uma faixa (ex.: 26 a 27 minutos).
    let maxMinutes: Int?
}

// MARK: - Carregamento

extension TrainingPlan {
    static let bundled: TrainingPlan = load()

    static func load(from bundle: Bundle = .main, resource: String = "training-plan") -> TrainingPlan {
        guard let url = bundle.url(forResource: resource, withExtension: "json") else {
            fatalError("\(resource).json não encontrado no bundle.")
        }
        do {
            return try decode(Data(contentsOf: url))
        } catch {
            fatalError("Falha ao ler \(resource).json: \(error)")
        }
    }

    static func decode(_ data: Data) throws -> TrainingPlan {
        try JSONDecoder().decode(TrainingPlan.self, from: data)
    }

    func startDay(in calendar: Calendar) -> Date {
        let parts = startDate.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { fatalError("startDate inválida: \(startDate)") }
        return date
    }

    var weeks: [TrainingWeek] { phases.flatMap(\.weeks) }

    func phase(containingWeek weekNumber: Int) -> TrainingPhase? {
        phases.first { $0.weeks.contains { $0.weekNumber == weekNumber } }
    }
}
