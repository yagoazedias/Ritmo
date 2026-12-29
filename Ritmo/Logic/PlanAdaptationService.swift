import Foundation
import SwiftData

/// Roda o `PlanAdapter` sobre os dados persistidos e grava os ajustes decididos.
@MainActor
struct PlanAdaptationService {
    let context: ModelContext
    let plan: TrainingPlan

    /// Aplica ajustes até não haver mais nenhum (no máximo alguns por rodada), e devolve os novos.
    @discardableResult
    func run(today: Date = .now) throws -> [PlanAdjustment] {
        var created: [PlanAdjustment] = []
        for _ in 0..<3 {
            let records = try context.fetch(FetchDescriptor<TrainingRecord>())
            let stored = try context.fetch(FetchDescriptor<PlanAdjustment>())
            let schedule = ProgramSchedule(plan: plan, records: records, adjustments: stored.map(\.spec), today: today)
            guard let decision = PlanAdapter(schedule: schedule, today: today).evaluate() else { break }
            for adjustment in stored where decision.supersedes.contains(adjustment.key) {
                adjustment.isUndone = true
                adjustment.isAcknowledged = true
            }
            let adjustment = PlanAdjustment(decision.adjustment)
            context.insert(adjustment)
            created.append(adjustment)
            try context.save()
        }
        return created
    }

    func acknowledge(_ adjustment: PlanAdjustment) throws {
        adjustment.isAcknowledged = true
        try context.save()
    }

    /// Desfaz um ajuste. Ele continua guardado (desfeito), para a mesma situação não gerar outro.
    func undo(_ adjustment: PlanAdjustment, today: Date = .now) throws {
        let records = try context.fetch(FetchDescriptor<TrainingRecord>())
        let stored = try context.fetch(FetchDescriptor<PlanAdjustment>())
        let schedule = ProgramSchedule(plan: plan, records: records, adjustments: stored.map(\.spec), today: today)
        guard schedule.canUndo(adjustment.spec) else { return }
        adjustment.isUndone = true
        adjustment.isAcknowledged = true
        try context.save()
    }

    /// "Estou sem dor": libera a pausa. Os treinos voltam respeitando o mínimo de dias de pausa.
    func confirmPainFree(_ adjustment: PlanAdjustment, now: Date = .now) throws {
        adjustment.confirmedAt = now
        adjustment.isAcknowledged = true
        try context.save()
    }
}

extension ProgramSchedule {
    init(plan: TrainingPlan, records: [TrainingRecord], adjustments: [PlanAdjustment], today: Date = .now) {
        self.init(plan: plan, records: records, adjustments: adjustments.map(\.spec), today: today)
    }
}
