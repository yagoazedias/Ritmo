import Foundation

/// Decide se o plano precisa de ajuste, seguindo as regras de `docs/discovery/plan-adaptation.md`.
///
/// É uma função pura: recebe o cronograma (com os ajustes atuais) e a data de hoje e devolve no
/// máximo um ajuste novo, o mais conservador entre os que se aplicam. Cada situação tem um
/// `triggerKey` (`"<tipo>:<ocorrência>[:detalhe]"`), então rodar de novo nunca repete um ajuste,
/// nem um que o usuário desfez.
struct PlanAdapter {
    struct Decision: Equatable {
        var adjustment: AdjustmentSpec
        /// Ajustes anteriores que este substitui (marcados como desfeitos ao gravar).
        var supersedes: [String] = []
    }

    let schedule: ProgramSchedule
    let today: Date
    var makeKey: () -> String = { String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)).lowercased() }

    private var calendar: Calendar { schedule.calendar }
    private var todayStart: Date { calendar.startOfDay(for: today) }

    // Limites das regras.
    static let holdPain = 3...5
    static let severePain = 6
    static let kneePainToPostpone = 3
    static let highEffort = 8
    /// Dias inteiros sem correr depois de uma dor forte (o treino volta no dia seguinte a eles).
    static let painRestDays = 2
    static let pauseWindowDays = 14
    /// Até este número de dias inteiros sem treinar, o plano segue normalmente.
    static let toleratedDaysOff = 4
    static let spikeGuardWindowDays = 30
    static let spikeGuardRatio = 1.10

    func evaluate() -> Decision? {
        // Pausa aguardando confirmação: nada mais muda até o usuário dizer que está sem dor.
        if schedule.adjustments.contains(where: \.isAwaitingConfirmation) { return nil }
        let candidates = [painDecision(), extraRunPainDecision(), missedDecision(), effortDecision()].compactMap { $0 }
        return candidates.max { Self.severity($0.adjustment.rule) < Self.severity($1.adjustment.rule) }
    }

    static func severity(_ rule: AdjustmentSpec.Rule) -> Int {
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
        let previous = previousResult(before: latest)
        let windowStart = calendar.date(byAdding: .day, value: -Self.pauseWindowDays, to: latest.date)!
        let moderateTwiceInARow = (previous.map {
            Self.holdPain.contains($0.report.maxPain ?? 0) && $0.date >= windowStart
        } ?? false) || schedule.extraRuns.contains {
            $0.date >= windowStart && $0.date <= latest.date && Self.holdPain.contains($0.report.maxPain ?? 0)
        }

        guard Self.isSevere(report) || moderateTwiceInARow else {
            return entryDecision(
                for: latest,
                rule: .painHold,
                trigger: "pain:\(latest.id)",
                reason: "\(painText): o próximo treino repete este, sem avançar no plano.",
                repeating: [latest.session.id]
            )
        }

        // A dor forte é um fato registrado: conta mesmo que um ajuste anterior tenha sido desfeito.
        let hadRecentSeverePain = schedule.sequence.contains {
            $0.id != latest.id && $0.status != .pending && $0.date >= windowStart && $0.date <= latest.date
                && Self.isSevere($0.report)
        } || schedule.extraRuns.contains {
            $0.date >= windowStart && $0.date <= latest.date && Self.isSevere($0.report)
        }
        let fromWeek = max(1, latest.week.weekNumber - 1)
        let repeats = sessions(fromWeek: fromWeek, throughWeek: latest.week.weekNumber - 1)
            + latest.week.sessions.filter { $0.sessionNumber <= latest.session.sessionNumber }.map(\.id)

        if hadRecentSeverePain {
            return entryDecision(
                for: latest,
                rule: .painPause,
                trigger: "pain:\(latest.id):pause",
                reason: "\(painText), a segunda dor forte em \(Self.pauseWindowDays) dias. O plano está pausado: "
                    + "procure um profissional de saúde antes de voltar a correr.",
                repeating: repeats,
                requiresConfirmation: true
            )
        }
        let resume = Self.painResumeDate(after: latest.date, today: todayStart, calendar: calendar)
        let resumeText = resume.formatted(.dateTime.weekday(.wide).day().locale(.ptBR))
        return entryDecision(
            for: latest,
            rule: .painRollback,
            trigger: "pain:\(latest.id):rollback",
            reason: "\(painText): pausa de \(Self.painRestDays) dias, de volta na \(resumeText) pela Semana \(fromWeek).",
            repeating: repeats,
            resume: resume
        )
    }

    /// Dor que pede adiamento: 6 ou mais em qualquer lugar, ou joelho a partir de 3.
    static func isSevere(_ report: RunReport) -> Bool {
        (report.maxPain ?? 0) >= severePain || (report.kneePain ?? 0) >= kneePainToPostpone
    }

    /// Depois de `painRestDays` dias inteiros sem correr, no primeiro dia de treino disponível.
    static func painResumeDate(after painDate: Date, today: Date, calendar: Calendar) -> Date {
        let earliest = calendar.date(byAdding: .day, value: painRestDays + 1, to: calendar.startOfDay(for: painDate))!
        return ProgramSchedule.nextTrainingDay(onOrAfter: max(earliest, today), calendar: calendar)
    }

    // MARK: Dor numa corrida livre

    /// Dor registrada numa corrida livre, mais recente que o último resultado do plano. Como ela
    /// não é um treino do plano, o ajuste entra depois do último treino já usado: com dor moderada
    /// o próximo treino repete esse; com dor forte, recua uma semana depois do descanso; a segunda
    /// dor forte em 14 dias pausa o plano.
    private func extraRunPainDecision() -> Decision? {
        guard let run = schedule.extraRuns.last(where: { $0.date <= todayStart }),
              let pain = run.report.maxPain, pain >= Self.holdPain.lowerBound,
              run.date >= (latestResult?.date ?? .distantPast),
              let anchor = lastConsumed else { return nil }
        let report = run.report
        let knee = report.kneePain ?? 0
        let location = knee >= (report.anklePain ?? 0) ? "no joelho" : "no tornozelo"
        let painText = "Dor de \(pain)/10 \(location) na corrida livre"
        let windowStart = calendar.date(byAdding: .day, value: -Self.pauseWindowDays, to: run.date)!
        let painsInWindow = schedule.sequence
            .filter { $0.status != .pending && $0.date >= windowStart && $0.date <= run.date }
            .map(\.report)
            + schedule.extraRuns.filter { $0.id != run.id && $0.date >= windowStart && $0.date <= run.date }.map(\.report)
        let moderateBefore = painsInWindow.contains { Self.holdPain.contains($0.maxPain ?? 0) }
        let severeBefore = painsInWindow.contains { Self.isSevere($0) }

        let rule: AdjustmentSpec.Rule
        let reason: String
        var repeats = [anchor.session.id]
        var resume = todayStart
        if Self.isSevere(report) || moderateBefore {
            let fromWeek = max(1, anchor.week.weekNumber - 1)
            repeats = sessions(fromWeek: fromWeek, throughWeek: anchor.week.weekNumber - 1)
                + anchor.week.sessions.filter { $0.sessionNumber <= anchor.session.sessionNumber }.map(\.id)
            if severeBefore && Self.isSevere(report) {
                rule = .painPause
                resume = calendar.date(byAdding: .day, value: ProgramSchedule.minimumPainPauseDays, to: run.date)!
                reason = "\(painText), a segunda dor forte em \(Self.pauseWindowDays) dias. O plano está pausado: "
                    + "procure um profissional de saúde antes de voltar a correr."
            } else {
                rule = .painRollback
                resume = Self.painResumeDate(after: run.date, today: todayStart, calendar: calendar)
                let resumeText = resume.formatted(.dateTime.weekday(.wide).day().locale(.ptBR))
                reason = "\(painText): pausa de \(Self.painRestDays) dias, de volta na \(resumeText) pela Semana \(fromWeek)."
            }
        } else {
            rule = .painHold
            reason = "\(painText): o próximo treino repete o último, sem avançar no plano."
        }
        let trigger = "pain:\(run.id):\(rule.rawValue)"
        // Um ajuste igual ou mais forte já ativo vale; os mais fracos e não começados saem.
        let painRules: Set<AdjustmentSpec.Rule> = [.painHold, .painRollback, .painPause]
        let active = schedule.adjustments.filter { $0.isActive && painRules.contains($0.rule) }
        guard !schedule.adjustments.contains(where: { $0.triggerKey == trigger }),
              !active.contains(where: { Self.severity($0.rule) >= Self.severity(rule) })
        else { return nil }
        let superseded = active.filter { Self.severity($0.rule) < Self.severity(rule) && isUntouched($0) }
        return Decision(adjustment: spec(
            rule: rule,
            trigger: trigger,
            reason: reason,
            after: anchor.id,
            repeating: repeats,
            resume: resume,
            requiresConfirmation: rule == .painPause
        ), supersedes: superseded.map(\.key))
    }

    // MARK: Faltas

    private func missedDecision() -> Decision? {
        guard let firstWeek = schedule.plan.weeks.first else { return nil }
        let lastCompleted = schedule.sequence.last { $0.status == .completed }
        // Uma corrida livre também é treino: conta como o último dia em que correu.
        let lastExtra = schedule.extraRuns.last { $0.date <= todayStart }
        let planReference = lastCompleted?.date ?? calendar.date(byAdding: .day, value: -1, to: schedule.startDate)!
        let referenceDate = max(planReference, lastExtra?.date ?? .distantPast)
        // Descanso imposto por dor não conta como falta. Vem do registro de dor (um fato), não do
        // ajuste, para continuar valendo se o ajuste for substituído. A espera pela confirmação
        // da pausa conta: depois de muito tempo parado, a retomada recua como em qualquer falta.
        let lastSeverePainDate = (schedule.sequence.filter { $0.status != .pending && Self.isSevere($0.report) }.map(\.date)
            + schedule.extraRuns.filter { Self.isSevere($0.report) }.map(\.date)).max()
        let painRestEnd = lastSeverePainDate.map {
            Self.painResumeDate(after: $0, today: .distantPast, calendar: calendar)
        }
        let since = max(referenceDate, painRestEnd.map { calendar.date(byAdding: .day, value: -1, to: $0)! } ?? .distantPast)
        let daysOff = (calendar.dateComponents([.day], from: since, to: todayStart).day ?? 0) - 1
        guard daysOff > Self.toleratedDaysOff, var anchor = lastConsumed else { return nil }

        // Ajustes ainda não começados (nenhuma repetição registrada) que ficaram para trás são
        // substituídos por este, e as repetições entram no ponto em que eles entravam.
        var supersedes: [String] = []
        while let key = anchor.adjustmentKey,
              let adjustment = activeAdjustment(key), isUntouched(adjustment),
              let previous = schedule.entry(id: adjustment.insertAfterKey) {
            supersedes.append(key)
            anchor = previous
        }
        supersedes += schedule.adjustments
            .filter { $0.isActive && $0.insertAfterKey == anchor.id && isUntouched($0) && !supersedes.contains($0.key) }
            .map(\.key)

        let week = lastCompleted?.week ?? firstWeek
        let (bucket, weeksBack): (String, Int) = switch daysOff {
        case ...7: ("5-7", 0)
        case 8...14: ("8-14", 1)
        case 15...28: ("15-28", 2)
        default: ("29+", max(2, halfPhaseStepBack(from: week)))
        }
        var fromWeek = max(1, week.weekNumber - weeksBack)
        // Nunca mais fraco que um ajuste por dor que esteja sendo substituído.
        let supersededPainWeeks = schedule.adjustments
            .filter { supersedes.contains($0.key) && ($0.rule == .painRollback || $0.rule == .painPause) }
            .flatMap(\.repeatSessionIds)
            .compactMap { id in schedule.plan.weeks.first { $0.sessions.contains { $0.id == id } }?.weekNumber }
        fromWeek = min(fromWeek, supersededPainWeeks.min() ?? fromWeek)
        while fromWeek > 1, violatesSpikeGuard(firstSessionOf: fromWeek) { fromWeek -= 1 }

        let referenceId = (lastExtra.map { $0.date > planReference } ?? false) ? lastExtra!.id : (lastCompleted?.id ?? "start")
        let trigger = "missed:\(referenceId):\(bucket)"
        guard !schedule.adjustments.contains(where: { $0.triggerKey == trigger }) else { return nil }
        let what = fromWeek == week.weekNumber
            ? "repetindo a Semana \(fromWeek)"
            : "retomando pela Semana \(fromWeek)"
        return Decision(
            adjustment: spec(
                rule: .missedSessions,
                trigger: trigger,
                reason: "\(daysOff) dias sem treinar: \(what), a partir de hoje.",
                after: anchor.id,
                // Refaz da semana de retomada até onde o programa já tinha chegado (inclusive treinos
                // perdidos), para nenhuma etapa da progressão ser pulada.
                repeating: sessions(fromWeek: fromWeek, throughWeek: anchor.week.weekNumber - 1)
                    + anchor.week.sessions.filter { $0.sessionNumber <= anchor.session.sessionNumber }.map(\.id),
                resume: todayStart
            ),
            supersedes: supersedes
        )
    }

    /// Mais de 28 dias parado: volta à metade do caminho percorrido na fase atual.
    private func halfPhaseStepBack(from week: TrainingWeek) -> Int {
        guard let phase = schedule.plan.phases.first(where: { $0.weeks.contains(week) }),
              let first = phase.weeks.first?.weekNumber else { return 0 }
        let target = first + (week.weekNumber - first) / 2
        return week.weekNumber - target
    }

    /// Trava de pico: a primeira sessão da retomada não pode ter mais de 10% de corrida a mais que a
    /// maior sessão concluída nos últimos 30 dias (Garmin-RUNSAFE, BJSM 2025).
    private func violatesSpikeGuard(firstSessionOf weekNumber: Int) -> Bool {
        guard let session = schedule.plan.weeks.first(where: { $0.weekNumber == weekNumber })?.sessions.first,
              let minutes = session.runMinutes else { return false }
        let windowStart = calendar.date(byAdding: .day, value: -Self.spikeGuardWindowDays, to: todayStart)!
        // Só treinos do plano: a corrida livre tem a duração total, não os minutos correndo.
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
        return entryDecision(
            for: latest,
            rule: .highEffort,
            trigger: "effort:\(latest.id)",
            reason: "Esforço \(latest.report.effort ?? 0) em dois treinos seguidos: os treinos da "
                + "Semana \(latest.week.weekNumber) até aqui vão ser repetidos antes de avançar.",
            // Só o que já foi feito: o restante da semana vem em seguida, uma vez só.
            repeating: latest.week.sessions.filter { $0.sessionNumber <= latest.session.sessionNumber }.map(\.id)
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

    private func activeAdjustment(_ key: String) -> AdjustmentSpec? {
        schedule.adjustments.first { $0.key == key && $0.isActive }
    }

    /// Nenhuma repetição do ajuste tem resultado: dá para substituí-lo sem perder registros.
    private func isUntouched(_ adjustment: AdjustmentSpec) -> Bool {
        !schedule.sequence.contains { $0.adjustmentKey == adjustment.key && $0.status != .pending }
    }

    private func sessions(fromWeek: Int, throughWeek: Int) -> [String] {
        guard fromWeek <= throughWeek else { return [] }
        return schedule.plan.weeks
            .filter { (fromWeek...throughWeek).contains($0.weekNumber) }
            .flatMap(\.sessions)
            .map(\.id)
    }

    /// Ajuste disparado por um treino (dor ou esforço). Para o mesmo treino vale só o mais
    /// conservador: um ajuste igual ou mais forte bloqueia; os mais fracos, se não começados,
    /// são substituídos.
    private func entryDecision(
        for entry: ScheduledSession,
        rule: AdjustmentSpec.Rule,
        trigger: String,
        reason: String,
        repeating sessionIds: [String],
        resume: Date? = nil,
        requiresConfirmation: Bool = false
    ) -> Decision? {
        let related = schedule.adjustments.filter { $0.triggerEntryId == entry.id }
        guard !related.contains(where: { $0.triggerKey == trigger }),
              !related.contains(where: { $0.isActive && Self.severity($0.rule) >= Self.severity(rule) })
        else { return nil }
        let supersedes = related
            .filter { $0.isActive && $0.insertAfterKey == entry.id && isUntouched($0) }
            .map(\.key)
        return Decision(
            adjustment: spec(
                rule: rule,
                trigger: trigger,
                reason: reason,
                after: entry.id,
                repeating: sessionIds,
                // Nunca no passado: um registro feito com atraso começa a valer a partir de hoje.
                resume: resume ?? todayStart,
                requiresConfirmation: requiresConfirmation
            ),
            supersedes: supersedes
        )
    }

    private func spec(
        rule: AdjustmentSpec.Rule,
        trigger: String,
        reason: String,
        after key: String,
        repeating sessionIds: [String],
        resume: Date?,
        requiresConfirmation: Bool = false
    ) -> AdjustmentSpec {
        AdjustmentSpec(
            key: makeKey(),
            createdAt: today,
            rule: rule,
            reason: reason,
            triggerKey: trigger,
            insertAfterKey: key,
            repeatSessionIds: sessionIds,
            resumeDate: resume,
            requiresConfirmation: requiresConfirmation
        )
    }
}

extension AdjustmentSpec {
    /// Ocorrência que disparou o ajuste, para regras ligadas a um treino (`pain:` e `effort:`).
    var triggerEntryId: String? {
        let parts = triggerKey.split(separator: ":")
        guard parts.count >= 2, parts[0] == "pain" || parts[0] == "effort" else { return nil }
        return String(parts[1])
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
