import Foundation
import SwiftData
import Testing
@testable import Ritmo

@MainActor
struct RunReportTests {
    let today = day(2026, 12, 28)
    let sample = RunReport(effort: 7, anklePain: nil, kneePain: 4, rain: true, heat: false)

    @Test func completingStoresTheReportOnTheSchedule() throws {
        let context = try makeContext()
        let entry = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).complete(entry, report: sample, now: today)

        #expect(try schedule(context).entry(id: "w04-s1")?.report == sample)
    }

    @Test func skippingDropsEffortButKeepsPainAndConditions() throws {
        let context = try makeContext()
        let entry = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).skip(entry, report: sample, now: today)

        let report = try #require(try schedule(context).entry(id: "w04-s1")?.report)
        #expect(report.effort == nil)
        #expect(report.kneePain == 4)
        #expect(report.rain)
    }

    @Test func editingUpdatesOnlySessionsWithAResult() throws {
        let context = try makeContext()
        let pending = try schedule(context).entry(id: "w04-s2")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).updateReport(sample, for: pending, now: today)
        #expect(try context.fetchCount(FetchDescriptor<TrainingRecord>()) == 0)

        let entry = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).complete(entry, now: today)
        let edited = RunReport(effort: 3, heat: true)
        try TrainingRecorder(context: context, schedule: try schedule(context)).updateReport(edited, for: entry, now: today)
        #expect(try schedule(context).entry(id: "w04-s1")?.report == edited)
    }

    @Test func removingTheResultClearsTheReport() throws {
        let context = try makeContext()
        let entry = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).complete(entry, report: sample, now: today)
        let moved = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).reschedule(moved, to: day(2026, 12, 26), now: today)
        try TrainingRecorder(context: context, schedule: try schedule(context)).removeRecord(for: try schedule(context).entry(id: "w04-s1")!, now: today)

        #expect(try schedule(context).entry(id: "w04-s1")?.report == .empty)
    }

    @Test func movingAReportedResultToTheFutureClearsTheReport() throws {
        let context = try makeContext()
        let entry = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).complete(entry, report: sample, now: today)
        let done = try schedule(context).entry(id: "w04-s1")!
        try TrainingRecorder(context: context, schedule: try schedule(context)).reschedule(done, to: day(2026, 12, 30), now: today)

        let moved = try #require(try schedule(context).entry(id: "w04-s1"))
        #expect(moved.status == .pending)
        #expect(moved.report == .empty)
    }

    @Test func summaryListsEffortPainsAndConditionsInOrder() {
        #expect(sample.summary.map(\.text) == ["Esforço 7", "Joelho 4/10", "Chuva"])
        #expect(sample.spokenSummary == "Esforço 7, Joelho 4 de 10, Chuva")
        #expect(sample.maxPain == 4)
        #expect(RunReport.empty.isEmpty)
    }

    @Test func scalesDescribeTheBands() {
        #expect(EffortScale.label(1) == "Muito leve")
        #expect(EffortScale.label(6) == "Moderado")
        #expect(EffortScale.label(10) == "Máximo")
        #expect(PainScale.label(0) == "Sem dor")
        #expect(PainScale.label(2) == "Leve")
        #expect(PainScale.label(5) == "Moderada")
        #expect(PainScale.label(6) == "Forte")
    }
}
