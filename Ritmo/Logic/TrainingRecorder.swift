import Foundation
import SwiftData

enum RecordError: Error, Equatable {
    case futureSession
}

/// Aplica as ações do usuário sobre os registros persistidos.
@MainActor
struct TrainingRecorder {
    let context: ModelContext
    let schedule: ProgramSchedule

    func complete(_ entry: ScheduledSession, report: RunReport = .empty, now: Date = .now) throws {
        try setResult(.completed, for: entry, report: report, now: now)
    }

    /// Treino não realizado. O esforço é descartado: só dores e condições fazem sentido aqui.
    func skip(_ entry: ScheduledSession, report: RunReport = .empty, now: Date = .now) throws {
        var report = report
        report.effort = nil
        try setResult(.skipped, for: entry, report: report, now: now)
    }

    /// Edita o registro de um treino que já tem resultado.
    func updateReport(_ report: RunReport, for entry: ScheduledSession, now: Date = .now) throws {
        guard let record = existingRecord(for: entry.id), record.status != .pending else { return }
        var report = report
        if record.status == .skipped { report.effort = nil }
        record.report = report
        record.updatedAt = now
        try context.save()
    }

    /// Remove o resultado registrado. Se o treino não tiver resultado (ou estiver na data original),
    /// apaga o registro por completo, desfazendo também o reagendamento.
    func removeRecord(for entry: ScheduledSession, now: Date = .now) throws {
        guard let record = existingRecord(for: entry.id) else { return }
        let isOnPlannedDate = schedule.calendar.isDate(record.scheduledDate, inSameDayAs: entry.plannedDate)
        if record.status == .pending || isOnPlannedDate {
            context.delete(record)
        } else {
            record.status = .pending
            record.completedDate = nil
            record.report = .empty
            record.updatedAt = now
        }
        try context.save()
    }

    /// Move o treino para outra data mantendo a mesma sessão (mesmo `sessionId`).
    func reschedule(_ entry: ScheduledSession, to date: Date, now: Date = .now) throws {
        let day = schedule.calendar.startOfDay(for: date)
        let record = existingRecord(for: entry.id) ?? insertRecord(for: entry)
        record.scheduledDate = day
        if day > schedule.calendar.startOfDay(for: now), record.status != .pending {
            // Um treino futuro não pode ter resultado.
            record.status = .pending
            record.completedDate = nil
            record.report = .empty
        }
        record.updatedAt = now
        try context.save()
    }

    /// "Não fiz". Sem dor relevante, o treino passa para o dia seguinte (ou hoje, se já passou) e
    /// os próximos se reorganizam. Com dor, fica registrado como não feito: as regras de dor do
    /// `PlanAdapter` remarcam o plano com descanso, e adiar furaria esse descanso.
    func markNotDone(_ entry: ScheduledSession, report: RunReport = .empty, now: Date = .now) throws {
        if schedule.notDoneMovesToNextDay(entry, report: report, today: now) {
            try postpone(entry, now: now)
        } else {
            try skip(entry, report: report, now: now)
        }
    }

    /// Remarca para o dia seguinte: o treino passa para o dia seguinte, sem resultado, e os treinos depois dele
    /// se reorganizam sozinhos (ver `ProgramSchedule`).
    func postpone(_ entry: ScheduledSession, now: Date = .now) throws {
        guard schedule.canPostpone(entry, today: now) else { return }
        let record = existingRecord(for: entry.id) ?? insertRecord(for: entry)
        record.scheduledDate = schedule.postponeDate(for: entry, today: now)
        record.status = .pending
        record.completedDate = nil
        record.report = .empty
        record.updatedAt = now
        try context.save()
    }

    /// Corrida livre: fica fora do plano, mas a dor e os dias sem treinar contam nos ajustes.
    @discardableResult
    func addExtraRun(on day: Date, minutes: Int, report: RunReport, now: Date = .now) throws -> String {
        let record = TrainingRecord(
            sessionId: TrainingRecord.extraRunPrefix + UUID().uuidString,
            scheduledDate: schedule.calendar.startOfDay(for: day),
            completedDate: now,
            status: .completed,
            updatedAt: now
        )
        record.report = report
        record.durationMinutes = minutes
        context.insert(record)
        try context.save()
        return record.sessionId
    }

    func removeExtraRun(id: String) throws {
        guard id.hasPrefix(TrainingRecord.extraRunPrefix), let record = existingRecord(for: id) else { return }
        context.delete(record)
        // Ajustes que essa corrida disparou (dor) deixam de valer junto com ela.
        let prefix = "pain:\(id):"
        for adjustment in (try? context.fetch(FetchDescriptor<PlanAdjustment>())) ?? [] where adjustment.triggerKey.hasPrefix(prefix) {
            adjustment.isUndone = true
        }
        try context.save()
    }

    /// Traz o próximo treino para um dia de descanso.
    func bringForward(to day: Date, now: Date = .now) throws {
        guard let next = schedule.sessionToBringForward(to: day, today: now) else { return }
        try reschedule(next, to: day, now: now)
    }

    private func setResult(_ status: TrainingStatus, for entry: ScheduledSession, report: RunReport, now: Date) throws {
        guard schedule.canRecordResult(for: entry, today: now) else { throw RecordError.futureSession }
        let record = existingRecord(for: entry.id) ?? insertRecord(for: entry)
        record.status = status
        record.completedDate = status == .completed ? now : nil
        record.report = report
        record.updatedAt = now
        try context.save()
    }

    private func existingRecord(for sessionId: String) -> TrainingRecord? {
        var descriptor = FetchDescriptor<TrainingRecord>(predicate: #Predicate { $0.sessionId == sessionId })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    private func insertRecord(for entry: ScheduledSession) -> TrainingRecord {
        let record = TrainingRecord(sessionId: entry.id, scheduledDate: entry.date)
        context.insert(record)
        return record
    }
}

extension RunReport {
    /// Dor que aciona as regras de dor do plano (a partir de 3, joelho ou tornozelo).
    var needsPainRest: Bool { (maxPain ?? 0) >= PlanAdapter.holdPain.lowerBound }
}
