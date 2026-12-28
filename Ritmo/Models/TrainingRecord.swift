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
