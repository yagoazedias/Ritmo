import Foundation
import SwiftData
import Testing
@testable import Ritmo

/// "Não fiz" sem dor: o treino vai para o dia seguinte e os próximos se reorganizam sozinhos.
@MainActor
struct PostponeTests {
    /// Segunda-feira 28/12: w05-s1 hoje, w05-s2 qua 30/12, w05-s3 sex 01/01, w06-s1 seg 04/01.
    let today = day(2026, 12, 28)

    private func postpone(_ id: String, in context: ModelContext, now: Date? = nil) throws {
        let current = try schedule(context)
        try TrainingRecorder(context: context, schedule: current).postpone(try #require(current.entry(id: id)), now: now ?? today)
    }

    private func dates(_ ids: [String], _ schedule: ProgramSchedule) -> [Date?] {
        ids.map { schedule.entry(id: $0)?.date }
    }

    @Test func postponingTodayMovesItToTomorrowAndShiftsTheRest() throws {
        let context = try makeContext()
        try postpone("w05-s1", in: context)

        let result = try schedule(context)
        #expect(result.entry(id: "w05-s1")?.date == day(2026, 12, 29))
        #expect(result.entry(id: "w05-s1")?.status == .pending)
        // Terça → (descanso) → sexta → segunda → quarta: um dia de descanso e só seg/qua/sex.
        #expect(dates(["w05-s2", "w05-s3", "w06-s1", "w06-s2"], result)
            == [day(2027, 1, 1), day(2027, 1, 4), day(2027, 1, 6), day(2027, 1, 8)])
        // A ordem do plano não muda e o plano termina um treino depois.
        #expect(result.sequence.map(\.id) == ProgramSchedule(plan: .bundled, records: []).sequence.map(\.id))
        #expect(result.endDate > ProgramSchedule(plan: .bundled, records: []).endDate)
    }

    @Test func missedSessionFromThePastComesToToday() throws {
        let context = try makeContext()
        // w04-s3 era sexta 25/12 e ficou para trás.
        try postpone("w04-s3", in: context)

        let result = try schedule(context)
        #expect(result.entry(id: "w04-s3")?.date == today)
        #expect(dates(["w05-s1", "w05-s2"], result) == [day(2026, 12, 30), day(2027, 1, 1)])
    }

    @Test func postponingAFutureSessionMovesItOneDayAndKeepsEarlierOnes() throws {
        let context = try makeContext()
        try postpone("w05-s2", in: context)

        let result = try schedule(context)
        #expect(result.entry(id: "w05-s1")?.date == today)
        #expect(result.entry(id: "w05-s2")?.date == day(2026, 12, 31))
        // Quinta → sábado no mínimo → segunda.
        #expect(result.entry(id: "w05-s3")?.date == day(2027, 1, 4))
    }

    @Test func postponingTwiceKeepsPushing() throws {
        let context = try makeContext()
        try postpone("w05-s1", in: context)
        try postpone("w05-s1", in: context)

        let result = try schedule(context)
        #expect(result.entry(id: "w05-s1")?.date == day(2026, 12, 30))
        #expect(result.entry(id: "w05-s2")?.date == day(2027, 1, 1))
    }

    @Test func removingThePostponementRestoresThePlan() throws {
        let context = try makeContext()
        try postpone("w05-s1", in: context)
        let current = try schedule(context)
        try TrainingRecorder(context: context, schedule: current).removeRecord(for: try #require(current.entry(id: "w05-s1")))

        let result = try schedule(context)
        #expect(dates(["w05-s1", "w05-s2", "w05-s3"], result) == [today, day(2026, 12, 30), day(2027, 1, 1)])
    }

    @Test func movingASessionEarlierDoesNotShiftTheRest() throws {
        let context = try makeContext()
        let current = try schedule(context)
        try TrainingRecorder(context: context, schedule: current)
            .reschedule(try #require(current.entry(id: "w05-s2")), to: day(2026, 12, 29), now: today)

        let result = try schedule(context)
        #expect(dates(["w05-s3", "w06-s1"], result) == [day(2027, 1, 1), day(2027, 1, 4)])
    }

    @Test func completedSessionsAreNotPostponedAndKeepTheirDate() throws {
        let context = try makeContext()
        let current = try schedule(context)
        let recorder = TrainingRecorder(context: context, schedule: current)
        try recorder.complete(try #require(current.entry(id: "w05-s1")), now: today)
        try postpone("w05-s1", in: context)

        let result = try schedule(context)
        #expect(result.entry(id: "w05-s1")?.date == today)
        #expect(result.entry(id: "w05-s1")?.status == .completed)
        #expect(result.entry(id: "w05-s2")?.date == day(2026, 12, 30))
    }

    @Test func skippedSessionsAreNotPostponed() throws {
        // Um "Não fiz" pode carregar dor: adiar apagaria o relato e furaria o descanso.
        let context = try makeContext()
        let current = try schedule(context)
        var report = RunReport.empty
        report.kneePain = 5
        try TrainingRecorder(context: context, schedule: current).skip(try #require(current.entry(id: "w04-s3")), report: report, now: today)
        try postpone("w04-s3", in: context)

        let result = try schedule(context)
        let entry = try #require(result.entry(id: "w04-s3"))
        #expect(entry.status == .skipped)
        #expect(entry.report.kneePain == 5)
        #expect(!result.canPostpone(entry, today: today))
    }

    @Test func sessionsAnAdjustmentAlreadyReplacedAreNotPostponed() throws {
        let context = try makeContext()
        let later = day(2027, 1, 20)
        try PlanAdaptationService(context: context, plan: .bundled).run(today: later)
        let current = try schedule(context)
        let replaced = try #require(current.entries.first { $0.status == .pending && current.state(of: $0, today: later) == .skipped })
        #expect(!current.canPostpone(replaced, today: later))
        try TrainingRecorder(context: context, schedule: current).postpone(replaced, now: later)
        #expect(try context.fetchCount(FetchDescriptor<TrainingRecord>()) == 0)
    }

    @Test func pushedSessionsShowTheirOriginalDateAndTheRestReturnsToPlan() throws {
        let context = try makeContext()
        try postpone("w05-s1", in: context)
        let pushed = try #require(try schedule(context).entry(id: "w05-s2"))
        #expect(pushed.isRescheduled)
        #expect(pushed.plannedDate == day(2026, 12, 30))

        // O treino empurrado é feito na data original (dado antigo): o plano volta ao normal depois dele.
        context.insert(record("w05-s2", .completed, on: day(2026, 12, 30)))
        try context.save()
        let result = try schedule(context)
        #expect(result.entry(id: "w05-s2")?.isRescheduled == false)
        #expect(dates(["w05-s3", "w06-s1"], result) == [day(2027, 1, 1), day(2027, 1, 4)])
    }

    @Test func postponeSkipsDaysThatAlreadyHaveARecordedSession() throws {
        let context = try makeContext()
        let current = try schedule(context)
        let recorder = TrainingRecorder(context: context, schedule: current)
        // w05-s2 adiantado para terça e concluído; adiar o de segunda pula a terça.
        try recorder.reschedule(try #require(current.entry(id: "w05-s2")), to: day(2026, 12, 29), now: day(2026, 12, 29))
        try recorder.complete(try #require(try schedule(context).entry(id: "w05-s2")), now: day(2026, 12, 29))
        try postpone("w05-s1", in: context)
        #expect(try schedule(context).entry(id: "w05-s1")?.date == day(2026, 12, 30))
    }

    @Test func postponingTheLastSessionMovesOnlyIt() throws {
        let context = try makeContext()
        let last = try #require(try schedule(context).sequence.last)
        try postpone(last.id, in: context, now: last.date)
        let moved = try #require(try schedule(context).entry(id: last.id))
        #expect(moved.date == Calendar.ritmo.date(byAdding: .day, value: 1, to: last.date))
    }

    @Test func alreadyRecordedLaterSessionsKeepTheirDates() throws {
        let context = try makeContext()
        // Treino da sexta já concluído (adiantado) antes de adiar o de segunda.
        let current = try schedule(context)
        let recorder = TrainingRecorder(context: context, schedule: current)
        try recorder.reschedule(try #require(current.entry(id: "w05-s3")), to: today, now: today)
        try recorder.complete(try #require(try schedule(context).entry(id: "w05-s3")), now: today)
        try postpone("w05-s1", in: context)

        let result = try schedule(context)
        #expect(result.entry(id: "w05-s3")?.date == today)
        #expect(result.entry(id: "w05-s3")?.status == .completed)
    }

    // MARK: "Não fiz"

    private func markNotDone(_ id: String, _ report: RunReport = .empty, in context: ModelContext) throws {
        let current = try schedule(context)
        try TrainingRecorder(context: context, schedule: current).markNotDone(try #require(current.entry(id: id)), report: report, now: today)
    }

    @Test func notDoneWithoutPainMovesTheSessionToTheNextDay() throws {
        let context = try makeContext()
        var report = RunReport.empty
        report.anklePain = 2
        try markNotDone("w05-s1", report, in: context)

        let result = try schedule(context)
        #expect(result.entry(id: "w05-s1")?.status == .pending)
        #expect(result.entry(id: "w05-s1")?.date == day(2026, 12, 29))
        #expect(result.entry(id: "w05-s2")?.date == day(2027, 1, 1))
    }

    @Test func notDoneOnAMissedSessionBringsItToToday() throws {
        let context = try makeContext()
        try markNotDone("w04-s3", in: context)
        #expect(try schedule(context).entry(id: "w04-s3")?.date == today)
    }

    @Test func notDoneWithPainStaysSkippedForThePainRules() throws {
        let context = try makeContext()
        var report = RunReport.empty
        report.anklePain = 4
        try markNotDone("w05-s1", report, in: context)

        let entry = try #require(try schedule(context).entry(id: "w05-s1"))
        #expect(entry.status == .skipped)
        #expect(entry.report.anklePain == 4)
        #expect(entry.date == today)
    }

    @Test func notDoneWithKneePainStaysSkipped() throws {
        let context = try makeContext()
        var report = RunReport.empty
        report.kneePain = 3
        try markNotDone("w05-s1", report, in: context)
        #expect(try schedule(context).entry(id: "w05-s1")?.status == .skipped)
    }

    @Test func notDoneWithAnklePainThreeStaysSkipped() throws {
        let context = try makeContext()
        var report = RunReport.empty
        report.anklePain = 3
        try markNotDone("w05-s1", report, in: context)
        #expect(try schedule(context).entry(id: "w05-s1")?.status == .skipped)
    }

    @Test func notDoneFallsBackToSkipWhenTheSessionCannotMove() throws {
        let context = try makeContext()
        let later = day(2027, 1, 20)
        try PlanAdaptationService(context: context, plan: .bundled).run(today: later)
        let current = try schedule(context)
        let replaced = try #require(current.entries.first { $0.status == .pending && current.state(of: $0, today: later) == .skipped })
        #expect(!current.notDoneMovesToNextDay(replaced, report: .empty, today: later))
        try TrainingRecorder(context: context, schedule: current).markNotDone(replaced, now: later)
        #expect(try schedule(context).entry(id: replaced.id)?.status == .skipped)
    }

    @Test func notDoneWithPainTriggersThePainAdjustment() throws {
        let context = try makeContext()
        var report = RunReport.empty
        report.anklePain = 4
        try markNotDone("w05-s1", report, in: context)
        try PlanAdaptationService(context: context, plan: .bundled).run(today: today)
        let adjustments = try context.fetch(FetchDescriptor<PlanAdjustment>())
        let holds = adjustments.filter { $0.ruleRaw == AdjustmentSpec.Rule.painHold.rawValue }
        #expect(!holds.isEmpty)
    }
}
