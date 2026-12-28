import Foundation
import Testing
@testable import Ritmo

struct TrainingPlanTests {
    let plan = TrainingPlan.bundled

    @Test func bundledPlanHas24WeeksInFivePhases() {
        #expect(plan.totalWeeks == 24)
        #expect(plan.phases.count == 5)
        #expect(plan.weeks.map(\.weekNumber) == Array(1...24))
        #expect(plan.phases.map { $0.weeks.count } == [3, 5, 6, 6, 4])
    }

    @Test func identifiersAreUniqueAndStable() {
        let sessionIds = plan.weeks.flatMap(\.sessions).map(\.id)
        #expect(Set(sessionIds).count == sessionIds.count)
        #expect(sessionIds.first == "w01-s1")
        #expect(sessionIds.last == "w24-s3")
        #expect(plan.weeks.allSatisfy { $0.sessions.count == 3 })
    }

    @Test func weekFourMatchesPrescription() throws {
        let session = try #require(plan.weeks.first { $0.weekNumber == 4 }?.sessions.first)
        #expect(session.instructionLines.map(\.text) == [
            "5 minutos de aquecimento",
            "3 repetições de:",
            "6 minutos correndo",
            "2 minutos caminhando",
            "5 minutos de desaquecimento",
        ])
        #expect(session.instructionLines.map(\.isIndented) == [false, false, true, true, false])
        #expect(session.durationText == "Duração total: 34 minutos")
    }

    @Test func weekSixHasRunWalkRunWithoutRepetition() throws {
        let session = try #require(plan.weeks.first { $0.weekNumber == 6 }?.sessions.first)
        #expect(session.instructionLines.map(\.text) == [
            "5 minutos de aquecimento",
            "15 minutos correndo",
            "2 minutos caminhando",
            "7 minutos correndo",
            "5 minutos de desaquecimento",
        ])
    }

    @Test func weekEightIsARangeOfContinuousRunning() throws {
        let session = try #require(plan.weeks.first { $0.weekNumber == 8 }?.sessions.first)
        #expect(session.instructionLines[1].text == "26 a 27 minutos de corrida contínua")
        #expect(session.totalMinutes == 36...37)
        #expect(session.durationText == "Duração total: 36 a 37 minutos")
    }

    @Test func weekOneUsesSingularMinute() throws {
        let session = try #require(plan.weeks.first?.sessions.first)
        #expect(session.instructionLines[2].text == "1 minuto correndo")
    }

    @Test func weeksNineToTwentyFourHaveNoInventedPrescription() {
        let later = plan.weeks.filter { $0.weekNumber >= 9 }
        #expect(later.count == 16)
        #expect(later.allSatisfy { $0.focus == nil && $0.sessions.allSatisfy { !$0.hasPrescription } })
        #expect(later.flatMap(\.sessions).allSatisfy { $0.totalMinutes == nil })
    }

    @Test func decodesFutureJSONWithNewPrescriptions() throws {
        let json = """
        {"id":"p","name":"P","startDate":"2026-11-30","totalWeeks":1,"phases":[{"id":"f","name":"F","description":"D",
        "weeks":[{"id":"w","weekNumber":1,"focus":null,"description":null,"sessions":[{"id":"s","sessionNumber":1,
        "warmup":10,"intervals":[{"repetitions":5,"steps":[{"activity":"run","minutes":3},{"activity":"walk","minutes":1}]}],
        "cooldown":5,"description":"Ritmo moderado"}]}]}]}
        """
        let plan = try TrainingPlan.decode(Data(json.utf8))
        let session = try #require(plan.weeks.first?.sessions.first)
        #expect(session.totalMinutes == 35...35)
        #expect(session.instructionLines.last?.text == "Ritmo moderado")
    }

    @Test func compactStepsForIntervalWeek() throws {
        let session = try #require(plan.weeks.first { $0.weekNumber == 5 }?.sessions.first)
        #expect(session.steps.map(\.title) == ["Aquecimento", "Intervalos · 2×", "Desaquecimento"])
        #expect(session.steps.map(\.minutes) == ["5 min", "24 min", "5 min"])
        #expect(session.steps[1].detail == "10 min correndo + 2 min caminhando, 2 vezes")
        #expect(session.shortDurationText == "34 min")
    }

    @Test func intervalStepHasSegmentsInOrderAndLegend() throws {
        let session = try #require(plan.weeks.first { $0.weekNumber == 1 }?.sessions.first)
        let main = session.steps[1]
        #expect(main.segments.count == 16)
        #expect(main.segments.prefix(2) == [IntervalSegment(activity: .run, minutes: 1), IntervalSegment(activity: .walk, minutes: 2)])
        #expect(main.segments.reduce(0) { $0 + $1.minutes } == 24)
        #expect(main.legend.map(\.text) == ["Correr 1 min", "Caminhar 2 min"])
    }

    @Test func singleMixedBlockIsIntervalsWithoutRepetitionCount() throws {
        let session = try #require(plan.weeks.first { $0.weekNumber == 6 }?.sessions.first)
        let main = session.steps[1]
        #expect(main.title == "Intervalos")
        #expect(main.segments.map(\.minutes) == [15, 2, 7])
        #expect(main.legend.map(\.text) == ["Correr 15 min", "Caminhar 2 min", "Correr 7 min"])
    }

    @Test func warmupCooldownAndContinuousRunHaveNoSegments() throws {
        let session = try #require(plan.weeks.first { $0.weekNumber == 8 }?.sessions.first)
        #expect(session.steps.allSatisfy { $0.segments.isEmpty })
    }

    @Test func compactStepsForContinuousRange() throws {
        let session = try #require(plan.weeks.first { $0.weekNumber == 8 }?.sessions.first)
        #expect(session.steps[1] == SessionStep(title: "Corrida contínua", detail: nil, minutes: "26–27 min"))
        #expect(session.shortDurationText == "36–37 min")
    }

    @Test func futureWeeksHaveNoSteps() throws {
        let session = try #require(plan.weeks.first { $0.weekNumber == 12 }?.sessions.first)
        #expect(session.steps.isEmpty)
        #expect(session.shortDurationText == nil)
    }
}
