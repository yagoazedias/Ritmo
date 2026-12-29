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
    /// Intensidade da corrida. `nil` nas semanas de adaptação, em que o ritmo é livre.
    var intensity: Intensity? = nil
}

/// Zonas de intensidade, ancoradas no objetivo: 5 km a 13 km/h (4:37/km, VDOT ≈ 42).
/// Ritmos de Jack Daniels (Daniels' Running Formula) para esse VDOT, com o esforço
/// percebido (RPE 1–10) que o corredor já registra. Nos dias de calor, vale o esforço.
enum Intensity: String, Codable, Sendable, CaseIterable {
    case jog
    case easy
    case steady
    case threshold
    case race
    case interval

    var label: String {
        switch self {
        case .jog: "Trote"
        case .easy: "Leve"
        case .steady: "Moderado"
        case .threshold: "Limiar"
        case .race: "Ritmo de prova"
        case .interval: "Tiro"
        }
    }

    /// Título de um trecho contínuo nesta intensidade.
    var continuousTitle: String {
        switch self {
        case .jog: "Trote"
        case .easy: "Corrida leve"
        case .steady: "Corrida moderada"
        case .threshold: "Corrida no limiar"
        case .race: "Ritmo de prova"
        case .interval: "Tiro"
        }
    }

    /// Ritmo em segundos por km, do mais rápido ao mais lento.
    var pace: ClosedRange<Int> {
        switch self {
        case .jog: 420...480
        case .easy: 360...400
        case .steady: 315...335
        case .threshold: 290...300
        case .race: 277...277
        case .interval: 260...265
        }
    }

    var effort: ClosedRange<Int> {
        switch self {
        case .jog: 2...3
        case .easy: 3...4
        case .steady: 5...6
        case .threshold: 7...7
        case .race: 8...8
        case .interval: 9...9
        }
    }

    /// Mais forte que o limiar: muda a cor na barra de intervalos.
    var isHard: Bool { self == .race || self == .interval }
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
