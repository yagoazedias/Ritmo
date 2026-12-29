import Foundation

extension WatchWorkout {
    /// Expande a prescrição em trechos para o cronômetro do relógio.
    init(entry: ScheduledSession) {
        let session = entry.session
        var segments: [Segment] = []
        if let warmup = session.warmup, warmup > 0 {
            segments.append(Segment(kind: .warmup, title: "Aquecimento", repetition: nil, target: nil, seconds: warmup * 60))
        }
        for block in session.intervals {
            for round in 1...max(1, block.repetitions) {
                for step in block.steps {
                    segments.append(Segment(
                        kind: Self.kind(of: step),
                        title: Self.title(of: step),
                        repetition: block.repetitions > 1 ? "\(round) de \(block.repetitions)" : nil,
                        target: step.intensity?.targetText,
                        // Numa faixa (ex.: 26 a 27 min), o cronômetro conta o mínimo.
                        seconds: step.minutes * 60
                    ))
                }
            }
        }
        if let cooldown = session.cooldown, cooldown > 0 {
            segments.append(Segment(kind: .cooldown, title: "Desaquecimento", repetition: nil, target: nil, seconds: cooldown * 60))
        }
        self.init(
            id: entry.id,
            title: "Semana \(entry.week.weekNumber) · Treino \(session.sessionNumber)",
            date: entry.date,
            segments: segments
        )
    }

    private static func kind(of step: IntervalStep) -> Segment.Kind {
        guard step.activity == .run else { return .walk }
        guard let intensity = step.intensity else { return .run }
        if intensity == .jog { return .recovery }
        return intensity.isHard ? .hardRun : .run
    }

    private static func title(of step: IntervalStep) -> String {
        switch step.activity {
        case .walk: "Caminhando"
        case .run: step.intensity.map { $0 == .easy ? "Correndo leve" : $0.label } ?? "Correndo"
        }
    }
}

extension ProgramSchedule {
    /// Treinos que fazem sentido no relógio: os pendentes a partir de ontem, na ordem, até `limit`.
    /// Só até 3 dias à frente (cobre sexta → segunda): terminar no relógio um treino mais distante
    /// o traria para hoje e empurraria o resto do plano sem o corredor ver.
    func upcomingWatchWorkouts(today: Date = .now, limit: Int = 4) -> [WatchWorkout] {
        let start = calendar.startOfDay(for: today)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: start)!
        let horizon = calendar.date(byAdding: .day, value: 4, to: start)!
        return entries
            .filter { $0.status == .pending && $0.date >= yesterday && $0.date < horizon && $0.session.hasPrescription }
            .prefix(limit)
            .map(WatchWorkout.init(entry:))
    }
}
