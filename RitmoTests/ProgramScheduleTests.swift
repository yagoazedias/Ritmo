import Foundation
import Testing
@testable import Ritmo

@MainActor
struct ProgramScheduleTests {
    let today = day(2026, 12, 28)

    private func makeSchedule(_ records: [TrainingRecord] = []) -> ProgramSchedule {
        ProgramSchedule(plan: .bundled, records: records)
    }

    // MARK: Datas

    @Test func startsOnMondayNovember30() {
        let schedule = makeSchedule()
        #expect(schedule.startDate == day(2026, 11, 30))
        #expect(calendar.component(.weekday, from: schedule.startDate) == 2)
    }

    @Test func sessionsFallOnMondayWednesdayFriday() {
        let schedule = makeSchedule()
        #expect(schedule.entries(inWeek: 1).map(\.date) == [day(2026, 11, 30), day(2026, 12, 2), day(2026, 12, 4)])
        #expect(schedule.entry(id: "w05-s1")?.date == day(2026, 12, 28))
        #expect(schedule.entry(id: "w24-s3")?.date == day(2027, 5, 14))
        #expect(schedule.entries.count == 72)
    }

    @Test func weekNumberForDates() {
        let schedule = makeSchedule()
        #expect(schedule.weekNumber(containing: day(2026, 11, 29)) == nil)
        #expect(schedule.weekNumber(containing: day(2026, 11, 30)) == 1)
        #expect(schedule.weekNumber(containing: day(2026, 12, 6)) == 1)
        #expect(schedule.weekNumber(containing: day(2026, 12, 7)) == 2)
        #expect(schedule.weekNumber(containing: today) == 5)
        #expect(schedule.weekNumber(containing: day(2027, 5, 16)) == 24)
        #expect(schedule.weekNumber(containing: day(2027, 5, 17)) == nil)
        #expect(schedule.endDate == day(2027, 5, 16))
    }

    @Test func monthGridStartsOnMonday() {
        let grid = calendar.monthGrid(containing: day(2026, 12, 15))
        #expect(grid.prefix(1).allSatisfy { $0 == nil })
        #expect(grid[1] == day(2026, 12, 1))
        #expect(grid.compactMap { $0 }.count == 31)

        let february = calendar.monthGrid(containing: day(2027, 2, 10))
        #expect(february.first == day(2027, 2, 1))
        #expect(february.count == 28)
        #expect(calendar.orderedWeekdaySymbols.first == "SEG")
    }

    // MARK: Estados do calendário

    @Test func dayStates() {
        let schedule = makeSchedule([
            record("w04-s1", .completed, on: day(2026, 12, 21)),
            record("w04-s3", .skipped, on: day(2026, 12, 25)),
        ])
        #expect(schedule.dayState(on: day(2026, 12, 21), today: today) == .completed)
        #expect(schedule.dayState(on: day(2026, 12, 23), today: today) == .pending)
        #expect(schedule.dayState(on: day(2026, 12, 25), today: today) == .skipped)
        #expect(schedule.dayState(on: today, today: today) == .planned)
        #expect(schedule.dayState(on: day(2026, 12, 30), today: today) == .planned)
        #expect(schedule.dayState(on: day(2026, 12, 29), today: today) == .rest)
        #expect(schedule.dayState(on: day(2026, 11, 29), today: today) == .outsideProgram)
    }

    @Test func pastSessionsStayPendingUntilRecorded() {
        let schedule = makeSchedule()
        let entry = schedule.entry(id: "w01-s1")!
        #expect(entry.status == .pending)
        #expect(schedule.state(of: entry, today: day(2027, 3, 1)) == .pending)
    }

    @Test func onlyPastOrTodaySessionsAcceptResults() {
        let schedule = makeSchedule()
        #expect(schedule.canRecordResult(for: schedule.entry(id: "w05-s1")!, today: today))
        #expect(schedule.canRecordResult(for: schedule.entry(id: "w04-s1")!, today: today))
        #expect(!schedule.canRecordResult(for: schedule.entry(id: "w05-s2")!, today: today))
    }

    // MARK: Semanas

    @Test func weekStatuses() {
        let weekOne = ["w01-s1", "w01-s2", "w01-s3"].map { record($0, .completed, on: day(2026, 11, 30)) }
        let schedule = makeSchedule(weekOne + [record("w05-s1", .completed, on: today)])
        #expect(schedule.status(ofWeek: 1, today: today) == .completed)
        #expect(schedule.status(ofWeek: 2, today: today) == .incomplete)
        #expect(schedule.status(ofWeek: 5, today: today) == .inProgress)
        #expect(schedule.status(ofWeek: 6, today: today) == .future)
        #expect(schedule.completedCount(inWeek: 5) == 1)
    }

    @Test func passingTimeNeverCompletesAWeek() {
        let schedule = makeSchedule()
        let farFuture = day(2027, 12, 1)
        #expect(plan(schedule).weeks.allSatisfy { schedule.status(ofWeek: $0.weekNumber, today: farFuture) == .incomplete })
    }

    @Test func completedWeekStaysCompletedEvenInTheFuture() {
        let records = ["w10-s1", "w10-s2", "w10-s3"].map { record($0, .completed, on: today) }
        #expect(makeSchedule(records).status(ofWeek: 10, today: today) == .completed)
    }

    // MARK: Próximo treino

    @Test func nextSessionIsFirstPendingFromToday() {
        #expect(makeSchedule().nextSession(today: today)?.id == "w05-s1")
        #expect(makeSchedule().nextSession(today: day(2026, 12, 29))?.id == "w05-s2")
        let done = makeSchedule([record("w05-s1", .completed, on: today)])
        #expect(done.nextSession(today: today)?.id == "w05-s2")
        #expect(makeSchedule().nextSession(today: day(2027, 6, 1)) == nil)
    }

    @Test func rescheduledRecordOverridesDate() {
        let schedule = makeSchedule([record("w04-s2", .pending, on: day(2026, 12, 24))])
        let entry = schedule.entry(id: "w04-s2")!
        #expect(entry.date == day(2026, 12, 24))
        #expect(entry.plannedDate == day(2026, 12, 23))
        #expect(entry.isRescheduled)
        #expect(entry.week.weekNumber == 4)
    }

    @Test func orphanRecordsFromOldPlanVersionsAreIgnored() {
        let schedule = makeSchedule([record("removed-session", .completed, on: today)])
        #expect(schedule.entries.count == 72)
    }

    private func plan(_ schedule: ProgramSchedule) -> TrainingPlan { schedule.plan }
}
