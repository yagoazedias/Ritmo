import Foundation
import SwiftData

/// Dados para as SwiftUI Previews.
@MainActor
enum PreviewData {
    static func container(seeded: Bool = true) -> ModelContainer {
        let container = try! ModelContainer(
            for: TrainingRecord.self, PlanAdjustment.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        if seeded {
            sampleRecords(until: .now).forEach(container.mainContext.insert)
        }
        return container
    }

    /// Treinos passados concluídos, com um não realizado e o mais recente ainda pendente.
    static func sampleRecords(until today: Date) -> [TrainingRecord] {
        let schedule = ProgramSchedule(plan: .bundled, records: [])
        let past = schedule.entries.filter { $0.date < Calendar.ritmo.startOfDay(for: today) }
        return past.dropLast().enumerated().map { index, entry in
            let status: TrainingStatus = index == 4 ? .skipped : .completed
            return TrainingRecord(
                sessionId: entry.id,
                scheduledDate: entry.date,
                completedDate: status == .completed ? entry.date : nil,
                status: status,
                updatedAt: entry.date
            )
        }
    }

    static func entry(_ id: String) -> ScheduledSession {
        ProgramSchedule(plan: .bundled, records: []).entry(id: id)!
    }

    static func todayOrNextSessionId() -> String {
        ProgramSchedule(plan: .bundled, records: []).nextSession(today: .now)?.id ?? "w01-s1"
    }
}
