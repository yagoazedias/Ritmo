import Foundation
import SwiftData
import Testing
@testable import Ritmo

/// "Adiar treino": o treino vai para o dia seguinte e os próximos se reorganizam sozinhos.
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

    @Test func postponingASkippedSessionMakesItPendingAgain() throws {
        let context = try makeContext()
        let current = try schedule(context)
        try TrainingRecorder(context: context, schedule: current).skip(try #require(current.entry(id: "w04-s3")), now: today)
        try postpone("w04-s3", in: context)

        let result = try schedule(context)
        #expect(result.entry(id: "w04-s3")?.status == .pending)
        #expect(result.entry(id: "w04-s3")?.date == today)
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
}
