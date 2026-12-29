import Foundation
import SwiftData

/// Um ajuste automático do plano, como o `PlanAdapter` decidiu (valor puro, sem SwiftData).
///
/// O ajuste insere repetições de sessões do plano logo depois de `insertAfterKey` e, a partir dali,
/// redistribui as datas dos treinos seguintes, começando no mínimo em `resumeDate`.
struct AdjustmentSpec: Hashable, Sendable {
    enum Rule: String, Sendable, CaseIterable {
        /// Dor de 3 a 5: repete a sessão, sem avançar.
        case painHold
        /// Dor de 6 ou mais (ou joelho a partir de 3): 48 h de pausa e volta uma semana.
        case painRollback
        /// Segunda dor forte em 14 dias: plano pausado até o usuário confirmar que está sem dor.
        case painPause
        /// Dias sem treinar: repete a semana ou volta semanas, conforme o tempo parado.
        case missedSessions
        /// Esforço de 8 ou mais em dois treinos seguidos: repete a semana.
        case highEffort
    }

    var key: String
    var createdAt: Date
    var rule: Rule
    var reason: String
    /// Identifica o que disparou o ajuste, para a mesma situação nunca gerar dois ajustes.
    var triggerKey: String
    /// Ocorrência depois da qual as repetições entram e as datas passam a ser redistribuídas.
    var insertAfterKey: String
    /// Sessões do plano a repetir, em ordem (ids como `w04-s1`).
    var repeatSessionIds: [String]
    /// Data mínima para o próximo treino. `nil` mantém o ritmo normal de seg/qua/sex.
    var resumeDate: Date?
    /// Pausa por dor: os treinos seguintes só voltam depois da confirmação do usuário.
    var requiresConfirmation = false
    var confirmedAt: Date?
    var isUndone = false
    var isAcknowledged = false

    var isActive: Bool { !isUndone }
    var isAwaitingConfirmation: Bool { isActive && requiresConfirmation && confirmedAt == nil }
}

/// Persistência de `AdjustmentSpec`. Guardar os ajustes (em vez de reescrever datas) é o que
/// permite explicar cada mudança e desfazê-la.
@Model
final class PlanAdjustment {
    @Attribute(.unique) var key: String
    var createdAt: Date
    var ruleRaw: String
    var reason: String
    var triggerKey: String
    var insertAfterKey: String
    var repeatSessionIds: [String]
    var resumeDate: Date?
    var requiresConfirmation: Bool
    var confirmedAt: Date?
    var isUndone: Bool
    var isAcknowledged: Bool

    init(_ spec: AdjustmentSpec) {
        key = spec.key
        createdAt = spec.createdAt
        ruleRaw = spec.rule.rawValue
        reason = spec.reason
        triggerKey = spec.triggerKey
        insertAfterKey = spec.insertAfterKey
        repeatSessionIds = spec.repeatSessionIds
        resumeDate = spec.resumeDate
        requiresConfirmation = spec.requiresConfirmation
        confirmedAt = spec.confirmedAt
        isUndone = spec.isUndone
        isAcknowledged = spec.isAcknowledged
    }

    var spec: AdjustmentSpec {
        AdjustmentSpec(
            key: key,
            createdAt: createdAt,
            rule: AdjustmentSpec.Rule(rawValue: ruleRaw) ?? .painHold,
            reason: reason,
            triggerKey: triggerKey,
            insertAfterKey: insertAfterKey,
            repeatSessionIds: repeatSessionIds,
            resumeDate: resumeDate,
            requiresConfirmation: requiresConfirmation,
            confirmedAt: confirmedAt,
            isUndone: isUndone,
            isAcknowledged: isAcknowledged
        )
    }
}
