import Foundation
import SwiftData
import Testing
@testable import Ritmo

/// Dia de descanso: antecipar o próximo treino ou registrar uma corrida livre.
@MainActor
struct RestDayTests {
    // Plano: seg 28/12 w05-s1, qua 30/12 w05-s2, sex 01/01 w05-s3, seg 04/01 w06-s1, qua 06/01 w06-s2.

    private func complete(_ id: String, on date: Date, in context: ModelContext) throws {
        let current = try schedule(context)
        try TrainingRecorder(context: context, schedule: current).complete(try #require(current.entry(id: id)), now: date)
    }

    private func addExtra(on date: Date, minutes: Int = 30, report: RunReport = .empty, in context: ModelContext) throws {
        try TrainingRecorder(context: context, schedule: try schedule(context)).addExtraRun(on: date, minutes: minutes, report: report, now: date)
    }

    // MARK: Antecipar

    @Test func bringsTheNextSessionToARestDay() throws {
        let context = try makeContext()
        try complete("w05-s1", on: day(2026, 12, 28), in: context)
        let today = day(2026, 12, 31)
        try complete("w05-s2", on: day(2026, 12, 30), in: context)
        #expect(try schedule(context).sessionToBringForward(to: today, today: today) == nil, "treinou ontem")

        // Domingo 03/01, depois do treino de sexta: o de segunda vem para domingo.
        try complete("w05-s3", on: day(2027, 1, 1), in: context)
        let sunday = day(2027, 1, 3)
        try TrainingRecorder(context: context, schedule: try schedule(context)).bringForward(to: sunday, now: sunday)
        let result = try schedule(context)
        #expect(result.entry(id: "w06-s1")?.date == sunday)
        // O resto continua nas datas do plano.
        #expect(result.entry(id: "w06-s2")?.date == day(2027, 1, 6))
    }

    @Test func noBringingForwardTheDayAfterARunOrAnExtraRun() throws {
        let context = try makeContext()
        try complete("w05-s3", on: day(2027, 1, 1), in: context)
        #expect(try schedule(context).sessionToBringForward(to: day(2027, 1, 2), today: day(2027, 1, 2)) == nil)

        try addExtra(on: day(2027, 1, 2), in: context)
        #expect(try schedule(context).sessionToBringForward(to: day(2027, 1, 3), today: day(2027, 1, 3)) == nil)
    }

    @Test func aMissedSessionYesterdayDoesNotBlockBringingForward() throws {
        let context = try makeContext()
        let tuesday = day(2026, 12, 29)
        // w05-s1 (segunda) ficou pendente: não correu ontem.
        let next = try schedule(context).sessionToBringForward(to: tuesday, today: tuesday)
        #expect(next?.id == "w05-s2")
    }

    @Test func onlyTodayOrLaterAndOnlyOnRestDays() throws {
        let context = try makeContext()
        let current = try schedule(context)
        #expect(current.sessionToBringForward(to: day(2026, 12, 29), today: day(2026, 12, 31)) == nil, "passado")
        #expect(current.sessionToBringForward(to: day(2026, 12, 30), today: day(2026, 12, 30)) == nil, "já tem treino")
    }

    @Test func aBroughtForwardSessionStaysOnAWeekendDuringAnAdjustment() throws {
        // Dentro de um ajuste (redistribuição em seg/qua/sex), o treino antecipado para domingo fica no domingo.
        let context = try makeContext()
        let today = day(2027, 1, 20)
        try PlanAdaptationService(context: context, plan: .bundled).run(today: today)
        let current = try schedule(context)
        let sunday = day(2027, 1, 24)
        let next = try #require(current.nextSession(today: sunday))
        try TrainingRecorder(context: context, schedule: current).reschedule(next, to: sunday, now: today)
        #expect(try schedule(context).entry(id: next.id)?.date == sunday)
    }

    // MARK: Corrida livre

    @Test func extraRunIsStoredOutsideThePlan() throws {
        let context = try makeContext()
        var report = RunReport.empty
        report.effort = 6
        try addExtra(on: day(2026, 12, 29), minutes: 25, report: report, in: context)

        let result = try schedule(context)
        #expect(result.entries.count == 72)
        let run = try #require(result.extraRuns(on: day(2026, 12, 29)).first)
        #expect(run.minutes == 25)
        #expect(run.report.effort == 6)
        #expect(result.entry(id: "w05-s2")?.date == day(2026, 12, 30))

        try TrainingRecorder(context: context, schedule: result).removeExtraRun(id: run.id)
        #expect(try schedule(context).extraRuns.isEmpty)
    }

    @Test func extraRunCountsAsTrainingForMissedDays() throws {
        let context = try makeContext()
        let today = day(2026, 12, 28)
        #expect(PlanAdapter(schedule: try schedule(context), today: today).evaluate()?.adjustment.rule == .missedSessions)

        try addExtra(on: day(2026, 12, 26), in: context)
        #expect(PlanAdapter(schedule: try schedule(context), today: today).evaluate() == nil)
    }

    @Test func moderatePainOnAnExtraRunHoldsThePlan() throws {
        let context = try makeContext()
        try complete("w05-s1", on: day(2026, 12, 28), in: context)
        var report = RunReport.empty
        report.anklePain = 4
        try addExtra(on: day(2026, 12, 29), report: report, in: context)

        let decision = try #require(PlanAdapter(schedule: try schedule(context), today: day(2026, 12, 29)).evaluate())
        #expect(decision.adjustment.rule == .painHold)
        #expect(decision.adjustment.insertAfterKey == "w05-s1")
        #expect(decision.adjustment.repeatSessionIds == ["w05-s1"])
    }

    @Test func severePainOnAnExtraRunRollsBackWithRest() throws {
        let context = try makeContext()
        try complete("w05-s1", on: day(2026, 12, 28), in: context)
        var report = RunReport.empty
        report.kneePain = 6
        try addExtra(on: day(2026, 12, 29), report: report, in: context)

        let decision = try #require(PlanAdapter(schedule: try schedule(context), today: day(2026, 12, 29)).evaluate())
        #expect(decision.adjustment.rule == .painRollback)
        #expect(decision.adjustment.resumeDate == day(2027, 1, 1))
    }

    @Test func painAdjustmentFromAnExtraRunIsNotRepeated() throws {
        let context = try makeContext()
        try complete("w05-s1", on: day(2026, 12, 28), in: context)
        var report = RunReport.empty
        report.anklePain = 4
        try addExtra(on: day(2026, 12, 29), report: report, in: context)
        try PlanAdaptationService(context: context, plan: .bundled).run(today: day(2026, 12, 29))
        try PlanAdaptationService(context: context, plan: .bundled).run(today: day(2026, 12, 29))
        #expect(try context.fetchCount(FetchDescriptor<PlanAdjustment>()) == 1)
    }
}
