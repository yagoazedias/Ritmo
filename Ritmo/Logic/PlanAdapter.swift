import Foundation

/// Decide se o plano precisa de ajuste, seguindo as regras de `docs/discovery/plan-adaptation.md`.
///
/// É uma função pura: recebe o cronograma (com os ajustes atuais) e a data de hoje e devolve no
/// máximo um ajuste novo, o mais conservador entre os que se aplicam. Cada situação tem um
/// `triggerKey`, então rodar de novo nunca repete um ajuste, nem um que o usuário desfez.
struct PlanAdapter {
    struct Decision: Equatable {
        var adjustment: AdjustmentSpec
        /// Ajustes anteriores que este substitui (por exemplo, a dor do mesmo treino piorou).
        var supersedes: [String] = []
    }

    let schedule: ProgramSchedule
    let today: Date
    var makeKey: () -> String = { String(UUID().uuidString.prefix(6)).lowercased() }

    private var calendar: Calendar { schedule.calendar }
    private var todayStart: Date { calendar.startOfDay(for: today) }

    // Limites das regras.
    static let holdPain = 3...5
    static let severePain = 6
    static let kneePainToPostpone = 3
    static let highEffort = 8
    static let painRestDays = 2
    static let pauseWindowDays = 14
    static let spikeGuardWindowDays = 30
    static let spikeGuardRatio = 1.10

    func evaluate() -> Decision? {
        // Pausa aguardando confirmação: nada mais muda até o usuário dizer que está sem dor.
        if schedule.adjustments.contains(where: \.isAwaitingConfirmation) { return nil }
        let candidates = [painDecision(), missedDecision(), effortDecision()].compactMap { $0 }
        return candidates.max { severity($0.adjustment.rule) < severity($1.adjustment.rule) }
    }

    private func severity(_ rule: AdjustmentSpec.Rule) -> Int {
        switch rule {
        case .painPause: 4
        case .painRollback: 3
        case .missedSessions: 2
        case .highEffort: 1
        case .painHold: 0
        }
    }

    // MARK: Dor

    private func painDecision() -> Decision? {
        guard let latest = latestResult else { return nil }
        let report = latest.report
        guard let pain = report.maxPain, pain >= Self.holdPain.lowerBound else { return nil }

        let knee = report.kneePain ?? 0
        let location = knee >= (report.anklePain ?? 0) ? "no joelho" : "no tornozelo"
        let painText = "Dor de \(pain)/10 \(location)"
        let previousPain = previousResult(before: latest)?.report.maxPain ?? 0
        let isSevere = pain >= Self.severePain
            || knee >= Self.kneePainToPostpone
            || Self.holdPain.contains(previousPain)

        guard isSevere else {
            return decision(
                rule: .painHold,
                trigger: "pain:\(latest.id)",
                reason: "\(painText): o próximo treino repete este, sem avançar no plano.",
                after: latest.id,
                repeating: [latest.session.id]
            )
        }

        let pauseStart = calendar.date(byAdding: .day, value: -Self.pauseWindowDays, to: todayStart)!
        let hadRecentSeverePain = schedule.adjustments.contains {
            $0.isActive && ($0.rule == .painRollback || $0.rule == .painPause)
                && $0.createdAt >= pauseStart && !$0.triggerKey.hasPrefix("pain:\(latest.id)")
        }
        let fromWeek = max(1, latest.week.weekNumber - 1)
        let repeats = sessions(fromWeek: fromWeek, throughWeek: latest.week.weekNumber - 1)
            + latest.week.sessions.filter { $0.sessionNumber <= latest.session.sessionNumber }.map(\.id)
        let supersedes = schedule.adjustments
            .filter { $0.isActive && $0.triggerKey == "pain:\(latest.id)" }
            .map(\.key)

        if hadRecentSeverePain {
            return decision(
                rule: .painPause,
                trigger: "pain:\(latest.id):pause",
                reason: "\(painText), a segunda dor forte em \(Self.pauseWindowDays) dias. O plano está pausado: "
                    + "procure um profissional de saúde antes de voltar a correr.",
                after: latest.id,
                repeating: repeats,
                requiresConfirmation: true,
                supersedes: supersedes
            )
        }
        let resume = max(todayStart, calendar.date(byAdding: .day, value: Self.painRestDays, to: latest.date)!)
        return decision(
            rule: .painRollback,
            trigger: "pain:\(latest.id):rollback",
            reason: "\(painText): \(Self.painRestDays) dias sem correr e retomada pela Semana \(fromWeek).",
            after: latest.id,
            repeating: repeats,
            resume: resume,
            supersedes: supersedes
        )
    }

    // MARK: Faltas

    private func missedDecision() -> Decision? {
        let lastCompleted = schedule.sequence.last { $0.status == .completed }
        let referenceDate = lastCompleted?.date ?? calendar.date(byAdding: .day, value: -1, to: schedule.startDate)!
        // Descanso imposto por dor não conta como falta.
        let restUntil = schedule.adjustments
            .filter { $0.isActive && ($0.rule == .painRollback || $0.rule == .painPause) }
            .compactMap { $0.confirmedAt ?? $0.resumeDate }
            .max()
        let since = max(referenceDate, restUntil.map { calendar.date(byAdding: .day, value: -1, to: $0)! } ?? .distantPast)
        let gap = calendar.dateComponents([.day], from: since, to: todayStart).day ?? 0
        guard gap >= 5, let insertAfter = lastConsumed else { return nil }

        let week = lastCompleted?.week ?? schedule.plan.weeks[0]
        let (bucket, weeksBack): (String, Int) = switch gap {
        case 5...7: ("5-7", 0)
        case 8...14: ("8-14", 1)
        case 15...28: ("15-28", 2)
        default: ("29+", halfPhaseStepBack(from: week))
        }
        var fromWeek = max(1, week.weekNumber - weeksBack)
        while fromWeek > 1, violatesSpikeGuard(firstSessionOf: fromWeek) { fromWeek -= 1 }

        let reference = lastCompleted?.id ?? "start"
        let trigger = "missed:\(reference):\(bucket)"
        let supersedes = schedule.adjustments
            .filter { $0.isActive && $0.triggerKey.hasPrefix("missed:\(reference):") && $0.triggerKey != trigger }
            .map(\.key)
        let what = fromWeek == week.weekNumber
            ? "repetindo a Semana \(fromWeek)"
            : "retomando pela Semana \(fromWeek)"
        return decision(
            rule: .missedSessions,
            trigger: trigger,
            reason: "\(gap) dias sem treinar: \(what), a partir de hoje.",
            after: insertAfter.id,
            // Refaz da semana de retomada até onde o programa já tinha chegado (inclusive treinos
            // perdidos), para nenhuma etapa da progressão ser pulada.
            repeating: sessions(fromWeek: fromWeek, throughWeek: insertAfter.week.weekNumber - 1)
                + insertAfter.week.sessions.filter { $0.sessionNumber <= insertAfter.session.sessionNumber }.map(\.id),
            resume: todayStart,
            supersedes: supersedes
        )
    }

    /// Mais de 28 dias parado: volta à metade do caminho percorrido na fase atual.
    private func halfPhaseStepBack(from week: TrainingWeek) -> Int {
        guard let phase = schedule.plan.phases.first(where: { $0.weeks.contains(week) }),
              let first = phase.weeks.first?.weekNumber else { return 0 }
        let target = first + (week.weekNumber - first) / 2
        return max(1, week.weekNumber - target)
    }

    /// Trava de pico: a primeira sessão da retomada não pode ter mais de 10% de corrida a mais que a
    /// maior sessão concluída nos últimos 30 dias (Garmin-RUNSAFE, BJSM 2025).
    private func violatesSpikeGuard(firstSessionOf weekNumber: Int) -> Bool {
        guard let session = schedule.plan.weeks.first(where: { $0.weekNumber == weekNumber })?.sessions.first,
              let minutes = session.runMinutes else { return false }
        let windowStart = calendar.date(byAdding: .day, value: -Self.spikeGuardWindowDays, to: todayStart)!
        let recentMax = schedule.sequence
            .filter { $0.status == .completed && $0.date >= windowStart }
            .compactMap(\.session.runMinutes)
            .max() ?? 0
        return Double(minutes) > Double(recentMax) * Self.spikeGuardRatio
    }

    // MARK: Esforço

    private func effortDecision() -> Decision? {
        guard let latest = latestResult, latest.status == .completed, isHard(latest),
              let previous = previousResult(before: latest), previous.status == .completed, isHard(previous)
        else { return nil }
        return decision(
            rule: .highEffort,
            trigger: "effort:\(latest.id)",
            reason: "Esforço \(latest.report.effort ?? 0) em dois treinos seguidos: a Semana \(latest.week.weekNumber) "
                + "vai ser repetida antes de avançar.",
            after: latest.id,
            repeating: latest.week.sessions.map(\.id)
        )
    }

    /// Esforço alto em dia de calor excessivo não conta: o calor por si só aumenta o esforço percebido.
    private func isHard(_ entry: ScheduledSession) -> Bool {
        (entry.report.effort ?? 0) >= Self.highEffort && !entry.report.heat
    }

    // MARK: Apoio

    /// Último treino com resultado (concluído ou não feito), na ordem do programa.
    private var latestResult: ScheduledSession? {
        schedule.sequence.last { $0.status != .pending }
    }

    private func previousResult(before entry: ScheduledSession) -> ScheduledSession? {
        guard let index = schedule.sequence.firstIndex(where: { $0.id == entry.id }) else { return nil }
        return schedule.sequence[..<index].last { $0.status != .pending }
    }

    /// Última ocorrência já "usada": com resultado ou com data passada.
    private var lastConsumed: ScheduledSession? {
        schedule.sequence.last { $0.status != .pending || $0.date < todayStart }
    }

    private func sessions(fromWeek: Int, throughWeek: Int) -> [String] {
        guard fromWeek <= throughWeek else { return [] }
        return schedule.plan.weeks
            .filter { (fromWeek...throughWeek).contains($0.weekNumber) }
            .flatMap(\.sessions)
            .map(\.id)
    }

    private func decision(
        rule: AdjustmentSpec.Rule,
        trigger: String,
        reason: String,
        after key: String,
        repeating sessionIds: [String],
        resume: Date? = nil,
        requiresConfirmation: Bool = false,
        supersedes: [String] = []
    ) -> Decision? {
        guard !schedule.adjustments.contains(where: { $0.triggerKey == trigger }) else { return nil }
        return Decision(
            adjustment: AdjustmentSpec(
                key: makeKey(),
                createdAt: today,
                rule: rule,
                reason: reason,
                triggerKey: trigger,
                insertAfterKey: key,
                repeatSessionIds: sessionIds,
                resumeDate: resume,
                requiresConfirmation: requiresConfirmation
            ),
            supersedes: supersedes
        )
    }
}

extension TrainingSession {
    /// Minutos de corrida da parte principal (sem aquecimento e desaquecimento), ou `nil` sem prescrição.
    var runMinutes: Int? {
        guard !intervals.isEmpty else { return nil }
        return intervals.reduce(0) { total, block in
            total + block.repetitions * block.steps.filter { $0.activity == .run }.reduce(0) { $0 + $1.minutes }
        }
    }
}
