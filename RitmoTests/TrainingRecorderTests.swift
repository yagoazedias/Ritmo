import Foundation
import SwiftData
import Testing
@testable import Ritmo

@MainActor
struct TrainingRecorderTests {
    let today = day(2026, 12, 28)

    @Test func completesPastAndTodaySessions() throws {
        let context = try makeContext()
        let recorder = TrainingRecorder(context: context, schedule: try schedule(context))
        try recorder.complete(try schedule(context).entry(id: "w04-s2")!, now: today)
        try recorder.complete(try schedule(context).entry(id: "w05-s1")!, now: today)

        let result = try schedule(context)
        #expect(result.entry(id: "w04-s2")?.status == .completed)
        #expect(result.entry(id: "w05-s1")?.status == .completed)
        let records = try context.fetch(FetchDescriptor<TrainingRecord>())
        #expect(records.allSatisfy { $0.completedDate == today })
    }

    @Test func refusesToCompleteOrSkipFutureSessions() throws {
        let context = try makeContext()
        let current = try schedule(context)
        let recorder = TrainingRecorder(context: context, schedule: current)
        let future = current.entry(id: "w05-s2")!
        #expect(throws: RecordError.futureSession) { try recorder.complete(future, now: today) }
        #expect(throws: RecordError.futureSession) { try recorder.skip(future, now: today) }
        #expect(try context.fetchCount(FetchDescriptor<TrainingRecord>()) == 0)
    }

    @Test func changingAResultKeepsASingleRecord() throws {
        let context = try makeContext()
        let entry = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).complete(entry, now: today)
        try TrainingRecorder(context: context, schedule: try schedule(context)).skip(entry, now: today)

        let records = try context.fetch(FetchDescriptor<TrainingRecord>())
        #expect(records.count == 1)
        #expect(records.first?.status == .skipped)
        #expect(records.first?.completedDate == nil)
    }

    @Test func removingAResultDeletesTheRecord() throws {
        let context = try makeContext()
        let entry = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).complete(entry, now: today)
        try TrainingRecorder(context: context, schedule: try schedule(context)).removeRecord(for: entry, now: today)

        #expect(try context.fetchCount(FetchDescriptor<TrainingRecord>()) == 0)
        #expect(try schedule(context).entry(id: "w04-s1")?.status == .pending)
    }

    @Test func reschedulingKeepsSessionIdentity() throws {
        let context = try makeContext()
        let entry = try schedule(context).entry(id: "w04-s2")!
        try TrainingRecorder(context: context, schedule: try schedule(context))
            .reschedule(entry, to: day(2026, 12, 24), now: today)

        let result = try schedule(context)
        #expect(result.entries.count == 72)
        #expect(result.entries(on: day(2026, 12, 23)).isEmpty)
        #expect(result.entries(on: day(2026, 12, 24)).map(\.id) == ["w04-s2"])
        #expect(result.entries(inWeek: 4).count == 3)
        #expect(result.entry(id: "w04-s2")?.week.weekNumber == 4)
    }

    @Test func rescheduledSessionCanBeCompletedOnItsNewDate() throws {
        let context = try makeContext()
        let future = try schedule(context).entry(id: "w05-s2")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).reschedule(future, to: today, now: today)

        let moved = try schedule(context).entry(id: "w05-s2")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).complete(moved, now: today)
        #expect(try schedule(context).entry(id: "w05-s2")?.status == .completed)
    }

    @Test func reschedulingAResultToTheFutureResetsIt() throws {
        let context = try makeContext()
        let entry = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).complete(entry, now: today)
        try TrainingRecorder(context: context, schedule: try schedule(context))
            .reschedule(entry, to: day(2027, 1, 2), now: today)

        let moved = try schedule(context).entry(id: "w04-s1")!
        #expect(moved.status == .pending)
        #expect(moved.date == day(2027, 1, 2))
    }

    @Test func removingFromARescheduledSessionUndoesResultThenDate() throws {
        let context = try makeContext()
        let entry = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context))
            .reschedule(entry, to: day(2026, 12, 22), now: today)
        try TrainingRecorder(context: context, schedule: try schedule(context))
            .skip(try schedule(context).entry(id: "w04-s1")!, now: today)

        try TrainingRecorder(context: context, schedule: try schedule(context))
            .removeRecord(for: try schedule(context).entry(id: "w04-s1")!, now: today)
        var current = try schedule(context).entry(id: "w04-s1")!
        #expect(current.status == .pending)
        #expect(current.date == day(2026, 12, 22))

        try TrainingRecorder(context: context, schedule: try schedule(context)).removeRecord(for: current, now: today)
        current = try schedule(context).entry(id: "w04-s1")!
        #expect(current.date == day(2026, 12, 21))
        #expect(!current.isRescheduled)
    }
}
