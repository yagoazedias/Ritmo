import Foundation
import SwiftData
import Testing
@testable import Ritmo

/// O plano começa na segunda, 30/11/2026; os treinos caem em seg/qua/sex.
/// Semana 2: 7, 9 e 11/12. Semana 3: 14, 16 e 18/12. Semana 4: 21, 23 e 25/12.
@MainActor
struct PlanAdapterTests {
    let context: ModelContext

    init() throws {
        context = try makeContext()
    }

    // MARK: Apoio

    private func record(_ id: String, _ status: TrainingStatus = .completed, on date: Date, report: RunReport = .empty) throws {
        let current = try schedule(context)
        let entry = try #require(current.entry(id: id))
        let recorder = TrainingRecorder(context: context, schedule: current)
        if status == .completed {
            try recorder.complete(entry, report: report, now: date)
        } else {
            try recorder.skip(entry, report: report, now: date)
        }
    }

    private func completeWeeks(_ weeks: ClosedRange<Int>) throws {
        for week in weeks {
            for session in 1...3 {
                let id = String(format: "w%02d-s%d", week, session)
                try record(id, on: try schedule(context).entry(id: id)!.date)
            }
        }
    }

    @discardableResult
    private func adapt(on date: Date) throws -> [AdjustmentSpec] {
        try PlanAdaptationService(context: context, plan: .bundled).run(today: date).map(\.spec)
    }

    private func next(after id: String) throws -> ScheduledSession {
        let sequence = try schedule(context).sequence
        let index = try #require(sequence.firstIndex { $0.id == id })
        return sequence[index + 1]
    }

    private func dayOf(_ entry: ScheduledSession) -> DateComponents {
        calendar.dateComponents([.month, .day], from: entry.date)
    }

    // MARK: Dor

    @Test func moderatePainRepeatsTheSessionWithoutDelay() throws {
        try completeWeeks(1...1)
        try record("w02-s1", on: day(2026, 12, 7), report: RunReport(anklePain: 4))

        let created = try adapt(on: day(2026, 12, 7))
        #expect(created.map(\.rule) == [.painHold])

        let repeatEntry = try next(after: "w02-s1")
        #expect(repeatEntry.session.id == "w02-s1")
        #expect(repeatEntry.isRepeat)
        #expect(dayOf(repeatEntry) == DateComponents(month: 12, day: 9))
        #expect(dayOf(try next(after: repeatEntry.id)) == DateComponents(month: 12, day: 11))
    }

    @Test func mildPainChangesNothing() throws {
        try completeWeeks(1...1)
        try record("w02-s1", on: day(2026, 12, 7), report: RunReport(anklePain: 2, kneePain: 1))
        #expect(try adapt(on: day(2026, 12, 7)).isEmpty)
    }

    @Test func kneePainFromThreePostponesAndRollsBackAWeek() throws {
        try completeWeeks(1...2)
        try record("w03-s1", on: day(2026, 12, 14))
        try record("w03-s2", on: day(2026, 12, 16), report: RunReport(kneePain: 3))

        let created = try adapt(on: day(2026, 12, 16))
        let adjustment = try #require(created.first)
        #expect(adjustment.rule == .painRollback)
        #expect(adjustment.repeatSessionIds == ["w02-s1", "w02-s2", "w02-s3", "w03-s1", "w03-s2"])
        #expect(adjustment.reason.contains("Semana 2"))

        // Dois dias inteiros sem correr (17 e 18): sem treino no fim de semana, volta na segunda (21).
        let first = try next(after: "w03-s2")
        #expect(first.session.id == "w02-s1")
        #expect(dayOf(first) == DateComponents(month: 12, day: 21))
        #expect(!first.isRescheduled)
    }

    @Test func severeAnklePainRollsBack() throws {
        try completeWeeks(1...2)
        try record("w03-s1", on: day(2026, 12, 14), report: RunReport(anklePain: 6))
        #expect(try adapt(on: day(2026, 12, 14)).first?.rule == .painRollback)
    }

    @Test func moderatePainTwiceInARowEscalatesToRollback() throws {
        try completeWeeks(1...1)
        try record("w02-s1", on: day(2026, 12, 7), report: RunReport(anklePain: 4))
        try adapt(on: day(2026, 12, 7))
        let repeatId = try next(after: "w02-s1").id
        try record(repeatId, on: day(2026, 12, 9), report: RunReport(anklePain: 5))

        #expect(try adapt(on: day(2026, 12, 9)).first?.rule == .painRollback)
    }

    @Test func secondSeverePainWithinTwoWeeksPausesUntilConfirmed() throws {
        try completeWeeks(1...2)
        try record("w03-s1", on: day(2026, 12, 14), report: RunReport(anklePain: 7))
        try adapt(on: day(2026, 12, 14))
        let firstRepeat = try next(after: "w03-s1")
        try record(firstRepeat.id, on: firstRepeat.date, report: RunReport(kneePain: 6))

        let created = try adapt(on: firstRepeat.date)
        let pause = try #require(created.first)
        #expect(pause.rule == .painPause)
        #expect(pause.requiresConfirmation)

        // Enquanto pausado, nenhuma outra regra dispara, nem por faltas.
        #expect(try adapt(on: day(2026, 12, 30)).isEmpty)

        // Pausado, o próximo treino fica para depois de amanhã e a no mínimo 3 dias da dor.
        let onDec30 = ProgramSchedule(
            plan: .bundled,
            records: try context.fetch(FetchDescriptor<TrainingRecord>()),
            adjustments: try context.fetch(FetchDescriptor<PlanAdjustment>()),
            today: day(2026, 12, 30)
        )
        let index = try #require(onDec30.sequence.firstIndex { $0.id == firstRepeat.id })
        let waiting = onDec30.sequence[index + 1]
        #expect(waiting.date > day(2026, 12, 31))

        let stored = try #require(try context.fetch(FetchDescriptor<PlanAdjustment>()).first { $0.key == pause.key })
        try PlanAdaptationService(context: context, plan: .bundled).confirmPainFree(stored, now: day(2026, 12, 31))
        #expect(try next(after: firstRepeat.id).date >= day(2026, 12, 31))
    }

    // MARK: Faltas

    @Test func fiveToSevenDaysOffRepeatsTheWeek() throws {
        try completeWeeks(1...3)
        // Último treino na sexta, 18/12. Hoje, 25/12: 7 dias depois. Faltou 21 e 23/12.
        let adjustment = try #require(try adapt(on: day(2026, 12, 25)).first)
        #expect(adjustment.rule == .missedSessions)
        #expect(adjustment.reason.contains("repetindo a Semana 3"))
        #expect(adjustment.repeatSessionIds == ["w03-s1", "w03-s2", "w03-s3", "w04-s1", "w04-s2"])

        let first = try next(after: "w04-s2")
        #expect(first.session.id == "w03-s1")
        #expect(dayOf(first) == DateComponents(month: 12, day: 25))
    }

    @Test func shortBreaksChangeNothing() throws {
        try completeWeeks(1...3)
        // Último treino na sexta (18); quarta (23) são 4 dias inteiros sem treinar.
        #expect(try adapt(on: day(2026, 12, 22)).isEmpty)
        #expect(try adapt(on: day(2026, 12, 23)).isEmpty)
    }

    @Test func eightToFourteenDaysOffGoBackOneWeek() throws {
        try completeWeeks(1...3)
        let adjustment = try #require(try adapt(on: day(2026, 12, 28)).first)
        #expect(adjustment.reason.contains("retomando pela Semana 2"))
        #expect(adjustment.repeatSessionIds.first == "w02-s1")
    }

    @Test func aLongerBreakReplacesTheShorterAdjustment() throws {
        try completeWeeks(1...3)
        let first = try #require(try adapt(on: day(2026, 12, 24)).first)
        #expect(first.reason.contains("repetindo a Semana 3"))
        let second = try #require(try adapt(on: day(2027, 1, 1)).first)
        #expect(second.reason.contains("retomando pela Semana 2"))

        // O cronograma tem as repetições do ajuste novo, a partir de hoje, e nenhuma do antigo.
        let resumed = try next(after: "w04-s2")
        #expect(resumed.session.id == "w02-s1")
        #expect(resumed.adjustmentKey == second.key)
        #expect(dayOf(resumed) == DateComponents(month: 1, day: 1))
        #expect(!(try schedule(context).sequence.contains { $0.adjustmentKey == first.key }))

        let stored = try context.fetch(FetchDescriptor<PlanAdjustment>())
        #expect(stored.first { $0.key == first.key }?.isUndone == true)
        #expect(stored.first { $0.key == second.key }?.isUndone == false)
    }

    @Test func spikeGuardRestartsFromWeekOneAfterAMonthWithoutRuns() throws {
        try completeWeeks(1...5)
        // Último treino em 01/01/2027; 40 dias depois não há corrida nos últimos 30 dias.
        let adjustment = try #require(try adapt(on: day(2027, 2, 10)).first)
        #expect(adjustment.repeatSessionIds.first == "w01-s1")
    }

    // MARK: Esforço

    @Test func highEffortTwiceInARowRepeatsTheWeek() throws {
        try completeWeeks(1...1)
        try record("w02-s1", on: day(2026, 12, 7), report: RunReport(effort: 8))
        try record("w02-s2", on: day(2026, 12, 9), report: RunReport(effort: 9))

        let adjustment = try #require(try adapt(on: day(2026, 12, 9)).first)
        #expect(adjustment.rule == .highEffort)
        #expect(adjustment.repeatSessionIds == ["w02-s1", "w02-s2"])
    }

    @Test func highEffortInExcessiveHeatDoesNotCount() throws {
        try completeWeeks(1...1)
        try record("w02-s1", on: day(2026, 12, 7), report: RunReport(effort: 8))
        try record("w02-s2", on: day(2026, 12, 9), report: RunReport(effort: 9, heat: true))
        #expect(try adapt(on: day(2026, 12, 9)).isEmpty)
    }

    // MARK: Idempotência e desfazer

    @Test func runningAgainNeverDuplicatesAnAdjustment() throws {
        try completeWeeks(1...1)
        try record("w02-s1", on: day(2026, 12, 7), report: RunReport(anklePain: 4))
        try adapt(on: day(2026, 12, 7))
        #expect(try adapt(on: day(2026, 12, 7)).isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<PlanAdjustment>()) == 1)
    }

    @Test func undoRestoresThePlanAndIsNotReapplied() throws {
        try completeWeeks(1...1)
        try record("w02-s1", on: day(2026, 12, 7), report: RunReport(anklePain: 4))
        try adapt(on: day(2026, 12, 7))
        let stored = try #require(try context.fetch(FetchDescriptor<PlanAdjustment>()).first)
        try PlanAdaptationService(context: context, plan: .bundled).undo(stored)

        #expect(try next(after: "w02-s1").id == "w02-s2")
        #expect(dayOf(try next(after: "w02-s1")) == DateComponents(month: 12, day: 9))
        #expect(try adapt(on: day(2026, 12, 7)).isEmpty)
    }

    // MARK: Cronograma esticado

    @Test func repeatsExtendTheProgramAndKeepWeekNumbersMeaningful() throws {
        try completeWeeks(1...2)
        try record("w03-s1", on: day(2026, 12, 14), report: RunReport(kneePain: 5))
        try adapt(on: day(2026, 12, 14))

        let current = try schedule(context)
        let original = ProgramSchedule(plan: .bundled, records: [])
        #expect(current.endDate > original.endDate)
        // Na semana de 21/12 o corredor está refazendo a Semana 2, não a Semana 4.
        #expect(current.weekNumber(containing: day(2026, 12, 21)) == 2)
        #expect(current.entries(inWeek: 2).count == 6)
    }

    // MARK: Regressões da revisão

    @Test func painAndHighEffortOnTheSameRunApplyOnlyTheSaferRule() throws {
        try completeWeeks(1...2)
        try record("w03-s1", on: day(2026, 12, 14), report: RunReport(effort: 8))
        try record("w03-s2", on: day(2026, 12, 16), report: RunReport(effort: 9, anklePain: 7))

        #expect(try adapt(on: day(2026, 12, 16)).map(\.rule) == [.painRollback])
        #expect(try adapt(on: day(2026, 12, 16)).isEmpty)
    }

    @Test func undoIsRefusedOnceARepeatHasAResult() throws {
        try completeWeeks(1...1)
        try record("w02-s1", on: day(2026, 12, 7), report: RunReport(anklePain: 4))
        try adapt(on: day(2026, 12, 7))
        let repeatEntry = try next(after: "w02-s1")
        try record(repeatEntry.id, on: repeatEntry.date)

        let stored = try #require(try context.fetch(FetchDescriptor<PlanAdjustment>()).first)
        #expect(!(try schedule(context).canUndo(stored.spec)))
        try PlanAdaptationService(context: context, plan: .bundled).undo(stored)
        #expect(!stored.isUndone)
        #expect(try schedule(context).entry(id: repeatEntry.id)?.status == .completed)
    }

    @Test func painLoggedLateNeverSchedulesInThePast() throws {
        try completeWeeks(1...1)
        try record("w02-s1", on: day(2026, 12, 7), report: RunReport(anklePain: 4))
        try adapt(on: day(2026, 12, 11))
        #expect(try next(after: "w02-s1").date >= day(2026, 12, 11))
    }

    @Test func undoingARollbackDoesNotEraseThePainHistory() throws {
        try completeWeeks(1...2)
        try record("w03-s1", on: day(2026, 12, 14), report: RunReport(anklePain: 7))
        try adapt(on: day(2026, 12, 14))
        let rollback = try #require(try context.fetch(FetchDescriptor<PlanAdjustment>()).first)
        try PlanAdaptationService(context: context, plan: .bundled).undo(rollback)

        try record("w03-s2", on: day(2026, 12, 16), report: RunReport(anklePain: 6))
        #expect(try adapt(on: day(2026, 12, 16)).first?.rule == .painPause)
    }

    @Test func repeatedWeekCountsEachSessionOnce() throws {
        try completeWeeks(1...1)
        try record("w02-s1", on: day(2026, 12, 7), report: RunReport(anklePain: 4))
        try adapt(on: day(2026, 12, 7))
        for _ in 0..<3 {
            let current = try schedule(context)
            let pending = try #require(current.sequence.first { $0.status == .pending })
            try record(pending.id, on: pending.date)
        }
        let current = try schedule(context)
        #expect(current.completedCount(inWeek: 2) == 3)
        #expect(current.status(ofWeek: 2, today: day(2026, 12, 14)) == .completed)
    }

    @Test func missedDaysAfterPainNeverWeakenTheRollback() throws {
        try completeWeeks(1...2)
        try record("w03-s1", on: day(2026, 12, 14))
        try record("w03-s2", on: day(2026, 12, 16))
        try record("w03-s3", on: day(2026, 12, 18), report: RunReport(anklePain: 7))
        try adapt(on: day(2026, 12, 18))

        // Descanso até segunda (21); sem treinar até sábado (26): 5 dias de falta, mas a retomada
        // continua pela Semana 2 da dor, e o descanso não vira falta no dia seguinte.
        let missed = try #require(try adapt(on: day(2026, 12, 26)).first)
        #expect(missed.rule == .missedSessions)
        #expect(missed.reason.contains("5 dias"))
        #expect(missed.repeatSessionIds.first == "w02-s1")
        #expect(try adapt(on: day(2026, 12, 27)).isEmpty)
    }
}
