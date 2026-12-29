import Foundation

/// Estado visual de um dia (ou de um treino) no calendário.
enum DayState: Equatable, Sendable {
    case outsideProgram
    case rest
    /// Treino de hoje ou futuro, ainda sem resultado.
    case planned
    /// Treino passado sem confirmação.
    case pending
    case completed
    case skipped
}

enum WeekStatus: Equatable, Sendable {
    case completed
    case inProgress
    case future
    case incomplete
}

/// Uma sessão do plano combinada com seu registro (data efetiva e status).
struct ScheduledSession: Identifiable, Hashable {
    let session: TrainingSession
    let week: TrainingWeek
    let phase: TrainingPhase
    /// Data efetiva: a reagendada, se houver, ou a calculada pelo plano.
    let date: Date
    let plannedDate: Date
    let status: TrainingStatus
    /// Eventos registrados ao concluir ou ao marcar como não feito.
    var report: RunReport = .empty

    var id: String { session.id }
    var isRescheduled: Bool { date != plannedDate }
}

/// Combina o plano estático com os registros do usuário. Valor imutável e sem efeitos colaterais.
struct ProgramSchedule {
    /// Dias após a segunda-feira para cada sessão: segunda, quarta, sexta, e depois os demais.
    static let defaultDayOffsets = [0, 2, 4, 5, 1, 3, 6]

    let plan: TrainingPlan
    let calendar: Calendar
    let startDate: Date
    /// Todas as sessões, ordenadas por data efetiva.
    let entries: [ScheduledSession]

    init(plan: TrainingPlan, records: [TrainingRecord], calendar: Calendar = .ritmo) {
        self.plan = plan
        self.calendar = calendar
        let start = plan.startDay(in: calendar)
        self.startDate = start

        let recordsBySession = Dictionary(records.map { ($0.sessionId, $0) }) {
            $0.updatedAt >= $1.updatedAt ? $0 : $1
        }

        var entries: [ScheduledSession] = []
        for phase in plan.phases {
            for week in phase.weeks {
                for session in week.sessions {
                    let planned = Self.defaultDate(
                        week: week.weekNumber, session: session.sessionNumber, start: start, calendar: calendar
                    )
                    let record = recordsBySession[session.id]
                    entries.append(ScheduledSession(
                        session: session,
                        week: week,
                        phase: phase,
                        date: record.map { calendar.startOfDay(for: $0.scheduledDate) } ?? planned,
                        plannedDate: planned,
                        status: record?.status ?? .pending,
                        report: record?.report ?? .empty
                    ))
                }
            }
        }
        self.entries = entries.sorted {
            ($0.date, $0.week.weekNumber, $0.session.sessionNumber)
                < ($1.date, $1.week.weekNumber, $1.session.sessionNumber)
        }
    }

    static func defaultDate(week: Int, session: Int, start: Date, calendar: Calendar) -> Date {
        let offset = defaultDayOffsets[max(0, session - 1) % defaultDayOffsets.count]
        return calendar.date(byAdding: .day, value: (week - 1) * 7 + offset, to: start)!
    }

    // MARK: - Consultas

    func entry(id: String) -> ScheduledSession? {
        entries.first { $0.id == id }
    }

    func entries(on day: Date) -> [ScheduledSession] {
        entries.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }

    func entries(inWeek weekNumber: Int) -> [ScheduledSession] {
        entries.filter { $0.week.weekNumber == weekNumber }
            .sorted { $0.session.sessionNumber < $1.session.sessionNumber }
    }

    /// Semana do programa que contém `day`, ou `nil` fora do período do programa.
    func weekNumber(containing day: Date) -> Int? {
        let days = calendar.dateComponents([.day], from: startDate, to: calendar.startOfDay(for: day)).day ?? -1
        guard days >= 0, days < plan.totalWeeks * 7 else { return nil }
        return days / 7 + 1
    }

    func dateRange(ofWeek weekNumber: Int) -> ClosedRange<Date> {
        let start = calendar.date(byAdding: .day, value: (weekNumber - 1) * 7, to: startDate)!
        return start...calendar.date(byAdding: .day, value: 6, to: start)!
    }

    var endDate: Date { dateRange(ofWeek: plan.totalWeeks).upperBound }

    func isFuture(_ entry: ScheduledSession, today: Date) -> Bool {
        entry.date > calendar.startOfDay(for: today)
    }

    /// Resultados só podem ser registrados para treinos de hoje ou anteriores.
    func canRecordResult(for entry: ScheduledSession, today: Date) -> Bool {
        !isFuture(entry, today: today)
    }

    func state(of entry: ScheduledSession, today: Date) -> DayState {
        switch entry.status {
        case .completed: .completed
        case .skipped: .skipped
        case .pending: entry.date < calendar.startOfDay(for: today) ? .pending : .planned
        }
    }

    func dayState(on day: Date, today: Date) -> DayState {
        let states = entries(on: day).map { state(of: $0, today: today) }
        if states.isEmpty {
            return weekNumber(containing: day) == nil ? .outsideProgram : .rest
        }
        // Prioriza o que ainda exige ação do usuário.
        for candidate in [DayState.pending, .planned, .skipped] where states.contains(candidate) {
            return candidate
        }
        return .completed
    }

    /// O status da semana depende apenas dos registros: o passar do tempo nunca a conclui.
    func status(ofWeek weekNumber: Int, today: Date) -> WeekStatus {
        let weekEntries = entries(inWeek: weekNumber)
        if !weekEntries.isEmpty, weekEntries.allSatisfy({ $0.status == .completed }) {
            return .completed
        }
        let range = dateRange(ofWeek: weekNumber)
        let day = calendar.startOfDay(for: today)
        if day < range.lowerBound { return .future }
        if day > range.upperBound { return .incomplete }
        return .inProgress
    }

    func completedCount(inWeek weekNumber: Int) -> Int {
        entries(inWeek: weekNumber).filter { $0.status == .completed }.count
    }

    /// Próximo treino pendente a partir de hoje (inclusive).
    func nextSession(today: Date) -> ScheduledSession? {
        let day = calendar.startOfDay(for: today)
        return entries.first { $0.status == .pending && $0.date >= day }
    }
}
