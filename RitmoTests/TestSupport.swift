import Foundation
import SwiftData
@testable import Ritmo

let calendar = Calendar.ritmo

func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

func record(_ sessionId: String, _ status: TrainingStatus, on date: Date) -> TrainingRecord {
    TrainingRecord(sessionId: sessionId, scheduledDate: date, status: status, updatedAt: date)
}

@MainActor
func makeContext() throws -> ModelContext {
    let container = try ModelContainer(
        for: TrainingRecord.self, PlanAdjustment.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    return ModelContext(container)
}

@MainActor
func schedule(_ context: ModelContext) throws -> ProgramSchedule {
    ProgramSchedule(
        plan: .bundled,
        records: try context.fetch(FetchDescriptor<TrainingRecord>()),
        adjustments: try context.fetch(FetchDescriptor<PlanAdjustment>())
    )
}
