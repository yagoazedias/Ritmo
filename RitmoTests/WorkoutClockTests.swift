import Foundation
import Testing
@testable import Ritmo

struct WorkoutClockTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func segment(_ kind: WatchWorkout.Segment.Kind, minutes: Int) -> WatchWorkout.Segment {
        WatchWorkout.Segment(kind: kind, title: "\(kind)", repetition: nil, target: nil, seconds: minutes * 60)
    }

    /// O exemplo do pedido: 10 min correndo, 2 min caminhando, 10 min correndo.
    private var example: WorkoutClock {
        var clock = WorkoutClock(segments: [segment(.run, minutes: 10), segment(.walk, minutes: 2), segment(.run, minutes: 10)])
        clock.start(at: start)
        return clock
    }

    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    @Test func countsDownEachSegmentAndMovesToTheNext() {
        let clock = example
        #expect(clock.position(at: at(0)) == .init(index: 0, remaining: 600, progress: 0))
        #expect(clock.position(at: at(599.5))?.remaining == 1)
        #expect(clock.position(at: at(600))?.index == 1)
        #expect(clock.position(at: at(600))?.remaining == 120)
        #expect(clock.position(at: at(720))?.index == 2)
        #expect(clock.position(at: at(1319))?.remaining == 1)
        #expect(clock.position(at: at(1320)) == nil)
        #expect(clock.isFinished(at: at(1320)))
    }

    @Test func pauseFreezesTheCountdown() {
        var clock = example
        clock.pause(at: at(100))
        #expect(clock.position(at: at(400))?.remaining == 500)
        clock.resume(at: at(400))
        #expect(clock.position(at: at(400))?.remaining == 500)
        #expect(clock.position(at: at(1000))?.index == 1)
    }

    @Test func skipJumpsToTheNextSegment() {
        var clock = example
        clock.skip(at: at(30))
        #expect(clock.position(at: at(30)) == .init(index: 1, remaining: 120, progress: 0))
        #expect(clock.endOfCurrentSegment(at: at(30)) == at(150))
    }

    @Test func skippingTheLastSegmentFinishesTheWorkout() {
        var clock = example
        clock.skip(at: at(10))
        clock.skip(at: at(20))
        #expect(clock.position(at: at(20))?.index == 2)
        clock.skip(at: at(30))
        #expect(clock.isFinished(at: at(30)))
        clock.skip(at: at(40))
        #expect(clock.isFinished(at: at(40)))
    }

    @Test func skippingWhilePausedStartsTheNextSegmentOnResume() {
        var clock = example
        clock.pause(at: at(100))
        clock.skip(at: at(200))
        #expect(clock.position(at: at(300)) == .init(index: 1, remaining: 120, progress: 0))
        clock.resume(at: at(400))
        #expect(clock.position(at: at(460))?.remaining == 60)
    }

    @Test func clockSurvivesBeingSavedAndRestored() throws {
        var clock = example
        clock.pause(at: at(100))
        clock.resume(at: at(130))
        clock.skip(at: at(200))
        let restored = try JSONDecoder().decode(WorkoutClock.self, from: JSONEncoder().encode(clock))
        #expect(restored == clock)
        #expect(restored.position(at: at(700)) == clock.position(at: at(700)))
    }

    @Test func notStartedStaysAtTheBeginning() {
        let clock = WorkoutClock(segments: [segment(.run, minutes: 1)])
        #expect(!clock.isStarted)
        #expect(clock.position(at: at(500))?.remaining == 60)
        #expect(!clock.isFinished(at: at(500)))
    }

    @Test func clockTextFormatsMinutesAndHours() {
        #expect(545.clockText == "9:05")
        #expect(42.clockText == "0:42")
        #expect(3725.clockText == "1:02:05")
    }

    @Test func workoutTravelsAsApplicationContext() {
        let workout = WatchWorkout(id: "w05-s1", title: "Semana 5 · Treino 1", date: start, segments: [segment(.run, minutes: 10)])
        #expect(WatchMessage.decode(WatchMessage.encode([workout])) == [workout])
    }
}

struct WatchWorkoutBuilderTests {
    private let schedule = ProgramSchedule(plan: .bundled, records: [])

    @Test func expandsWarmupRepetitionsAndCooldown() throws {
        // Semana 6: 5 aquecimento, 15 correndo + 2 caminhando + 7 correndo, 5 desaquecimento.
        let workout = WatchWorkout(entry: try #require(schedule.entry(id: "w06-s1")))
        #expect(workout.title == "Semana 6 · Treino 1")
        #expect(workout.segments.map(\.kind) == [.warmup, .run, .walk, .run, .cooldown])
        #expect(workout.segments.map(\.seconds) == [300, 900, 120, 420, 300])
        #expect(workout.segments.map(\.title) == ["Aquecimento", "Correndo", "Caminhando", "Correndo", "Desaquecimento"])
    }

    @Test func numbersEachRoundOfARepeatedBlock() throws {
        // Semana 1: 8 × (1 correndo + 2 caminhando).
        let workout = WatchWorkout(entry: try #require(schedule.entry(id: "w01-s1")))
        #expect(workout.segments.count == 1 + 16 + 1)
        #expect(workout.segments[1].repetition == "1 de 8")
        #expect(workout.segments[16].repetition == "8 de 8")
        #expect(workout.totalSeconds == 34 * 60)
    }

    @Test func intensitiesBecomeTitlesTargetsAndKinds() throws {
        // Semana 19, treino 2: 10 leve + 5 × (3 tiro + 2 trote) + 5 leve.
        let workout = WatchWorkout(entry: try #require(schedule.entry(id: "w19-s2")))
        let tiro = workout.segments[2]
        #expect(tiro.kind == .hardRun)
        #expect(tiro.title == "Tiro")
        #expect(tiro.target == Intensity.interval.targetText)
        #expect(workout.segments[3].kind == .recovery)
        #expect(workout.segments[1].title == "Correndo leve")
    }

    @Test func sendsPendingSessionsFromYesterdayToThreeDaysAhead() {
        // Ontem (29/12) não tinha treino; 30/12 e 01/01 entram, 04/01 fica de fora.
        #expect(schedule.upcomingWatchWorkouts(today: day(2026, 12, 30)).map(\.id) == ["w05-s2", "w05-s3"])
        // Sexta 01/01 → segunda 04/01 cabe nos 3 dias.
        #expect(schedule.upcomingWatchWorkouts(today: day(2027, 1, 1)).map(\.id) == ["w05-s3", "w06-s1"])
    }
}
