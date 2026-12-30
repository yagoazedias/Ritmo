import Foundation
import SwiftData

enum TrainingStatus: String, Codable, Sendable, CaseIterable {
    case pending
    case completed
    case skipped
}

/// Registro de execução do usuário. Relaciona-se com o plano apenas pelo `sessionId`,
/// para que mudanças no JSON não apaguem o histórico.
@Model
final class TrainingRecord {
    var id: UUID
    @Attribute(.unique) var sessionId: String
    var scheduledDate: Date
    var completedDate: Date?
    var status: TrainingStatus
    var updatedAt: Date

    // Registro do treino (todos opcionais para a migração leve do SwiftData).
    var effort: Int?
    var anklePain: Int?
    var kneePain: Int?
    var hadRain: Bool?
    var hadExcessiveHeat: Bool?
    /// Só para corridas livres (fora do plano): quantos minutos durou.
    var durationMinutes: Int?

    init(
        id: UUID = UUID(),
        sessionId: String,
        scheduledDate: Date,
        completedDate: Date? = nil,
        status: TrainingStatus = .pending,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.sessionId = sessionId
        self.scheduledDate = scheduledDate
        self.completedDate = completedDate
        self.status = status
        self.updatedAt = updatedAt
    }
}

extension TrainingRecord {
    /// Corridas livres usam um `sessionId` próprio, que nunca coincide com um treino do plano.
    static let extraRunPrefix = "extra-"
    var isExtraRun: Bool { sessionId.hasPrefix(Self.extraRunPrefix) }

    var report: RunReport {
        get {
            RunReport(
                effort: effort,
                anklePain: anklePain,
                kneePain: kneePain,
                rain: hadRain ?? false,
                heat: hadExcessiveHeat ?? false
            )
        }
        set {
            effort = newValue.effort
            anklePain = newValue.anklePain
            kneePain = newValue.kneePain
            hadRain = newValue.rain ? true : nil
            hadExcessiveHeat = newValue.heat ? true : nil
        }
    }
}
