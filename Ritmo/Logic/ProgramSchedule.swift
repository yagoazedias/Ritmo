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

/// Uma ocorrência de sessão do plano combinada com seu registro (data efetiva e status).
///
/// Cada sessão do plano aparece uma vez com `key == session.id`. Ajustes podem inserir repetições,
/// com chave `"<id>#<ajuste>"`, que reaproveitam a prescrição da sessão original.
struct ScheduledSession: Identifiable, Hashable {
    let session: TrainingSession
    let week: TrainingWeek
    let phase: TrainingPhase
    /// Data efetiva: a registrada, a calculada pelo plano ou a redistribuída por um ajuste.
    let date: Date
    let plannedDate: Date
    let status: TrainingStatus
    /// Eventos registrados ao concluir ou ao marcar como não feito.
    var report: RunReport = .empty
    /// Chave da ocorrência. É o `sessionId` gravado no `TrainingRecord`.
    var key: String = ""
    /// Ajuste que inseriu esta repetição, ou `nil` para a ocorrência original do plano.
    var adjustmentKey: String?

    var id: String { key.isEmpty ? session.id : key }
    var isRepeat: Bool { adjustmentKey != nil }
    /// Movido manualmente para longe da data prevista (a do plano ou a redistribuída por um ajuste).
    var isRescheduled: Bool { date != plannedDate }
}

/// Combina o plano estático, os registros do usuário e os ajustes automáticos.
/// Valor imutável e sem efeitos colaterais.
struct ProgramSchedule {
    /// Dias após a segunda-feira para cada sessão: segunda, quarta, sexta, e depois os demais.
    static let defaultDayOffsets = [0, 2, 4, 5, 1, 3, 6]
    /// Dias da semana de treino ao redistribuir datas (seg, qua, sex), no padrão do `Calendar`.
    static let trainingWeekdays: Set<Int> = [2, 4, 6]

    let plan: TrainingPlan
    let calendar: Calendar
    let startDate: Date
    /// Todas as ocorrências, na ordem do programa (que, sem reagendamentos manuais, é a ordem das datas).
    let sequence: [ScheduledSession]
    /// Todas as ocorrências, ordenadas por data efetiva.
    let entries: [ScheduledSession]
    let adjustments: [AdjustmentSpec]
    /// Corridas livres registradas fora do plano, em ordem de data.
    let extraRuns: [ExtraRun]

    init(
        plan: TrainingPlan,
        records: [TrainingRecord],
        adjustments: [AdjustmentSpec] = [],
        today: Date = .now,
        calendar: Calendar = .ritmo
    ) {
        self.plan = plan
        self.calendar = calendar
        let start = plan.startDay(in: calendar)
        self.startDate = start
        let active = adjustments.filter(\.isActive).sorted { $0.createdAt < $1.createdAt }
        self.adjustments = adjustments

        self.extraRuns = records.filter(\.isExtraRun).map {
            ExtraRun(id: $0.sessionId, date: calendar.startOfDay(for: $0.scheduledDate),
                     minutes: $0.durationMinutes ?? 0, report: $0.report)
        }.sorted { $0.date < $1.date }

        let recordsBySession = Dictionary(records.map { ($0.sessionId, $0) }) {
            $0.updatedAt >= $1.updatedAt ? $0 : $1
        }

        // 1. Sequência: o plano em ordem, com as repetições inseridas pelos ajustes.
        struct Slot {
            let key: String
            let session: TrainingSession
            let week: TrainingWeek
            let phase: TrainingPhase
            let adjustmentKey: String?
        }
        var lookup: [String: (TrainingSession, TrainingWeek, TrainingPhase)] = [:]
        var slots: [Slot] = []
        for phase in plan.phases {
            for week in phase.weeks {
                for session in week.sessions {
                    lookup[session.id] = (session, week, phase)
                    slots.append(Slot(key: session.id, session: session, week: week, phase: phase, adjustmentKey: nil))
                }
            }
        }
        var anchors: [String: AdjustmentSpec] = [:]
        for adjustment in active {
            guard let index = slots.firstIndex(where: { $0.key == adjustment.insertAfterKey }) else { continue }
            let inserted = adjustment.repeatSessionIds.compactMap { id -> Slot? in
                guard let (session, week, phase) = lookup[id] else { return nil }
                return Slot(key: "\(id)#\(adjustment.key)", session: session, week: week, phase: phase,
                            adjustmentKey: adjustment.key)
            }
            slots.insert(contentsOf: inserted, at: index + 1)
            // Vale o ajuste mais recente para cada ponto; ajustes anteriores no mesmo ponto já
            // ficaram para trás das novas repetições.
            anchors[adjustment.insertAfterKey] = adjustment
        }

        // 2. Datas. Até o primeiro ajuste, vale a data do plano. Depois de cada ponto de ajuste,
        // os treinos sem data registrada seguem em seg/qua/sex, com um dia de descanso entre eles.
        let todayStart = calendar.startOfDay(for: today)
        var entries: [ScheduledSession] = []
        var flowing = false
        var minimumNext: Date?
        var previous: Date?
        // Fora de um ajuste: depois de um treino adiado, primeiro dia em que o próximo pode cair
        // (um dia de descanso, seg/qua/sex). `nil` quando o plano já voltou às datas originais.
        var pushFloor: Date?
        for slot in slots {
            let record = recordsBySession[slot.key]
            let planned = Self.defaultDate(
                week: slot.week.weekNumber, session: slot.session.sessionNumber, start: start, calendar: calendar
            )
            // Data "natural" da ocorrência: a do plano ou, depois de um ajuste, a redistribuída.
            // Um registro (reagendamento manual ou resultado) prevalece sobre ela.
            let natural: Date
            if flowing, let previous {
                let earliest = max(minimumNext ?? .distantPast, calendar.date(byAdding: .day, value: 2, to: previous)!)
                natural = Self.nextTrainingDay(onOrAfter: earliest, calendar: calendar)
                minimumNext = nil
            } else if let pushFloor {
                natural = max(planned, pushFloor)
            } else {
                natural = planned
            }
            var date = record.map { calendar.startOfDay(for: $0.scheduledDate) } ?? natural
            // Um treino adiado (registro pendente) nunca fica colado no anterior enquanto o plano está
            // sendo reorganizado, nem antes de repetições que um ajuste inseriu na frente dele.
            if record?.status == .pending, flowing || pushFloor != nil, let previous {
                // Só o dia de descanso; não precisa cair em seg/qua/sex (pode ter sido antecipado).
                date = max(date, calendar.date(byAdding: .day, value: 2, to: previous)!)
            }
            entries.append(ScheduledSession(
                session: slot.session,
                week: slot.week,
                phase: slot.phase,
                date: date,
                // Num ajuste, a data redistribuída; num adiamento, a do plano ("Reagendado de ...").
                plannedDate: flowing ? natural : planned,
                status: record?.status ?? .pending,
                report: record?.report ?? .empty,
                key: slot.key,
                adjustmentKey: slot.adjustmentKey
            ))
            // Quem anda junto parte do treino mais tarde até aqui: um treino feito antes da data não
            // puxa os seguintes para trás de um adiado.
            previous = max(previous ?? date, date)
            // Treino depois da data do plano (adiado, ou empurrado por um adiado): o próximo anda junto,
            // com um dia de descanso. Quando um treino volta à data do plano, a reorganização acaba.
            if !flowing, let previous {
                pushFloor = date > planned
                    ? Self.nextTrainingDay(onOrAfter: calendar.date(byAdding: .day, value: 2, to: previous)!, calendar: calendar)
                    : nil
            }
            if let anchor = anchors[slot.key] {
                flowing = true
                minimumNext = Self.resumeDate(for: anchor, after: date, today: todayStart, calendar: calendar)
            }
        }
        self.sequence = entries
        self.entries = entries.enumerated().sorted {
            ($0.element.date, $0.offset) < ($1.element.date, $1.offset)
        }.map(\.element)
    }

    static func defaultDate(week: Int, session: Int, start: Date, calendar: Calendar) -> Date {
        let offset = defaultDayOffsets[max(0, session - 1) % defaultDayOffsets.count]
        return calendar.date(byAdding: .day, value: (week - 1) * 7 + offset, to: start)!
    }

    /// Primeiro dia de treino (seg, qua ou sex) a partir de `date`, inclusive.
    static func nextTrainingDay(onOrAfter date: Date, calendar: Calendar) -> Date {
        var day = calendar.startOfDay(for: date)
        while !trainingWeekdays.contains(calendar.component(.weekday, from: day)) {
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        return day
    }

    /// Pausa por dor sem confirmação: os treinos seguintes ficam para depois de amanhã, no mínimo
    /// 3 dias após o treino com dor. Confirmada, vale a confirmação (respeitando os mesmos 3 dias).
    static let minimumPainPauseDays = 3

    private static func resumeDate(for adjustment: AdjustmentSpec, after date: Date, today: Date, calendar: Calendar) -> Date? {
        guard adjustment.requiresConfirmation else { return adjustment.resumeDate }
        // `resumeDate` de uma pausa é o mínimo dela (numa corrida livre, 3 dias depois da corrida).
        let afterPause = max(calendar.date(byAdding: .day, value: minimumPainPauseDays, to: date)!,
                             adjustment.resumeDate ?? .distantPast)
        if let confirmedAt = adjustment.confirmedAt {
            return max(afterPause, calendar.startOfDay(for: confirmedAt))
        }
        return max(afterPause, calendar.date(byAdding: .day, value: 1, to: today)!)
    }

    // MARK: - Consultas

    /// Só treinos pendentes de verdade: não os já registrados nem os que um ajuste já repôs.
    func canPostpone(_ entry: ScheduledSession, today: Date) -> Bool {
        entry.status == .pending && state(of: entry, today: today) != .skipped
    }

    /// Dia para onde o treino vai ao ser remarcado: o dia seguinte ao dele, ou hoje se ele já passou,
    /// pulando dias que já têm outro treino registrado.
    func postponeDate(for entry: ScheduledSession, today: Date) -> Date {
        let nextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: entry.date))!
        var target = max(nextDay, calendar.startOfDay(for: today))
        while entries(on: target).contains(where: { $0.id != entry.id && $0.status != .pending }) {
            target = calendar.date(byAdding: .day, value: 1, to: target)!
        }
        return target
    }

    /// O que "Não fiz" faz com este treino: `true` remarca para o dia seguinte; `false` registra
    /// como não feito (dor que pede descanso, ou treino que não pode mais ser remarcado).
    /// Usado pelo `TrainingRecorder` e pelo texto do botão da ficha, para os dois concordarem.
    func notDoneMovesToNextDay(_ entry: ScheduledSession, report: RunReport, today: Date) -> Bool {
        !report.needsPainRest && canPostpone(entry, today: today)
    }

    func entry(id: String) -> ScheduledSession? {
        entries.first { $0.id == id }
    }

    func entries(on day: Date) -> [ScheduledSession] {
        entries.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }

    /// Ocorrências de uma semana do plano, incluindo repetições, em ordem de data.
    func entries(inWeek weekNumber: Int) -> [ScheduledSession] {
        entries.filter { $0.week.weekNumber == weekNumber }
    }

    /// Último dia do programa: o fim da semana do último treino (o plano pode ter sido esticado).
    var endDate: Date {
        let planEnd = calendar.date(byAdding: .day, value: plan.totalWeeks * 7 - 1, to: startDate)!
        guard let last = entries.last?.date, last > planEnd else { return planEnd }
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: last)?.start ?? last
        return calendar.date(byAdding: .day, value: 6, to: weekStart)!
    }

    /// Semana do plano em andamento em `day`: a dos treinos daquela semana do calendário ou, se
    /// não houver, a do último treino anterior. `nil` fora do período do programa.
    func weekNumber(containing day: Date) -> Int? {
        let day = calendar.startOfDay(for: day)
        guard day >= startDate, day <= endDate else { return nil }
        if let interval = calendar.dateInterval(of: .weekOfYear, for: day),
           let first = entries.first(where: { interval.contains($0.date) }) {
            return first.week.weekNumber
        }
        return entries.last(where: { $0.date <= day })?.week.weekNumber ?? 1
    }

    /// Período coberto pelos treinos de uma semana do plano (de segunda a domingo).
    func dateRange(ofWeek weekNumber: Int) -> ClosedRange<Date> {
        let dates = entries(inWeek: weekNumber).map(\.date)
        let fallback = calendar.date(byAdding: .day, value: (weekNumber - 1) * 7, to: startDate)!
        let first = dates.min() ?? fallback
        let last = dates.max() ?? fallback
        let start = calendar.dateInterval(of: .weekOfYear, for: first)?.start ?? first
        let lastWeekStart = calendar.dateInterval(of: .weekOfYear, for: last)?.start ?? last
        return start...calendar.date(byAdding: .day, value: 6, to: lastWeekStart)!
    }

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
        case .pending:
            if entry.date >= calendar.startOfDay(for: today) {
                .planned
            } else if hasLaterOccurrence(of: entry) {
                // Um ajuste já repôs este treino mais adiante: não há o que confirmar aqui.
                .skipped
            } else {
                .pending
            }
        }
    }

    private func hasLaterOccurrence(of entry: ScheduledSession) -> Bool {
        guard let index = sequence.firstIndex(where: { $0.id == entry.id }) else { return false }
        return sequence[(index + 1)...].contains { $0.session.id == entry.session.id }
    }

    /// Dá para desfazer sem perder nada: nenhuma repetição do ajuste tem resultado e nenhum outro
    /// ajuste ativo depende delas.
    func canUndo(_ adjustment: AdjustmentSpec) -> Bool {
        guard adjustment.isActive else { return false }
        let repeatKeys = Set(sequence.filter { $0.adjustmentKey == adjustment.key }.map(\.id))
        if sequence.contains(where: { repeatKeys.contains($0.id) && $0.status != .pending }) { return false }
        return !adjustments.contains { $0.isActive && $0.key != adjustment.key && repeatKeys.contains($0.insertAfterKey) }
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
        if let week = weekEntries.first?.week, completedCount(inWeek: weekNumber) == week.sessions.count {
            return .completed
        }
        let range = dateRange(ofWeek: weekNumber)
        let day = calendar.startOfDay(for: today)
        if day < range.lowerBound { return .future }
        if day > range.upperBound { return .incomplete }
        return .inProgress
    }

    /// Sessões distintas da semana concluídas ao menos uma vez (repetições não contam em dobro).
    func completedCount(inWeek weekNumber: Int) -> Int {
        Set(entries(inWeek: weekNumber).filter { $0.status == .completed }.map(\.session.id)).count
    }

    func extraRuns(on day: Date) -> [ExtraRun] {
        extraRuns.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }

    /// Treino que dá para trazer para um dia de descanso: o primeiro ainda por fazer depois do último
    /// treino com resultado, na ordem do programa (um treino perdido vem antes dos seguintes). Só hoje ou no futuro, sem outro treino
    /// no dia, com um dia de descanso antes e depois (contando corridas livres) e nunca dentro do
    /// descanso de uma dor ou de uma pausa esperando confirmação.
    func sessionToBringForward(to day: Date, today: Date) -> ScheduledSession? {
        let day = calendar.startOfDay(for: day)
        guard day >= calendar.startOfDay(for: today), entries(on: day).isEmpty,
              !adjustments.contains(where: \.isAwaitingConfirmation),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: day),
              let next = sequence[(sequence.lastIndex { $0.status != .pending }.map { $0 + 1 } ?? 0)...]
                .first(where: { $0.status == .pending && state(of: $0, today: today) != .skipped }),
              !calendar.isDate(next.date, inSameDayAs: day) else { return nil }
        // Descanso de dor: a primeira repetição de um recuo ou pausa ainda por fazer marca a volta.
        let painRestEnd = adjustments
            .filter { $0.isActive && ($0.rule == .painRollback || $0.rule == .painPause) }
            .compactMap { adjustment in sequence.first { $0.adjustmentKey == adjustment.key && $0.status == .pending }?.plannedDate }
            .max()
        if let painRestEnd, day < painRestEnd { return nil }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: day)!
        let todayStart = calendar.startOfDay(for: today)
        // Correu (ou vai correr) na véspera: treino concluído, corrida livre ou treino ainda por vir.
        let ranYesterday = entries(on: yesterday).contains {
            $0.status == .completed || ($0.status == .pending && $0.date >= todayStart)
        } || !extraRuns(on: yesterday).isEmpty
        let afterNext = sequence.drop { $0.id != next.id }.dropFirst().first { $0.status == .pending }
        let tooCloseAfter = afterNext.map { $0.date <= tomorrow } ?? false
        guard !ranYesterday, !tooCloseAfter, extraRuns(on: day).isEmpty else { return nil }
        return next
    }

    func nextSession(today: Date) -> ScheduledSession? {
        let day = calendar.startOfDay(for: today)
        return entries.first { $0.status == .pending && $0.date >= day }
    }
}

/// Corrida feita fora do plano, num dia de descanso ou a mais.
struct ExtraRun: Identifiable, Hashable, Sendable {
    let id: String
    let date: Date
    let minutes: Int
    let report: RunReport
}
