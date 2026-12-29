import Foundation

/// Relógio regressivo de um treino: em que trecho estamos e quanto falta, a partir do tempo
/// corrido. Valor puro, sem timers: a tela e os avisos perguntam a ele a cada instante.
///
/// O tempo corrido é calculado por datas absolutas (início e pausas), então continua certo
/// mesmo que o app fique suspenso por um tempo.
struct WorkoutClock: Codable, Equatable, Sendable {
    let segments: [WatchWorkout.Segment]
    private(set) var startedAt: Date?
    private(set) var pausedAt: Date?
    /// Tempo total já pausado, descontado do tempo corrido.
    private(set) var pausedSeconds: TimeInterval = 0
    /// Segundos adiantados ao pular trechos.
    private(set) var skippedSeconds: TimeInterval = 0

    init(segments: [WatchWorkout.Segment]) {
        self.segments = segments
    }

    struct Position: Equatable, Sendable {
        let index: Int
        /// Segundos que faltam no trecho atual (arredondado para cima, como num cronômetro).
        let remaining: Int
        /// Fração do trecho atual já cumprida, de 0 a 1.
        let progress: Double
    }

    var isStarted: Bool { startedAt != nil }
    var isPaused: Bool { pausedAt != nil }
    var totalSeconds: Int { segments.reduce(0) { $0 + $1.seconds } }

    mutating func start(at date: Date) {
        guard startedAt == nil else { return }
        startedAt = date
    }

    mutating func pause(at date: Date) {
        guard startedAt != nil, pausedAt == nil else { return }
        pausedAt = date
    }

    mutating func resume(at date: Date) {
        guard let pausedAt else { return }
        pausedSeconds += date.timeIntervalSince(pausedAt)
        self.pausedAt = nil
    }

    /// Termina o trecho atual e começa o próximo na hora.
    mutating func skip(at date: Date) {
        guard let position = position(at: date) else { return }
        let elapsed = elapsed(at: date)
        let segmentEnd = TimeInterval(boundary(after: position.index))
        skippedSeconds += max(0, segmentEnd - elapsed)
    }

    func elapsed(at date: Date) -> TimeInterval {
        guard let startedAt else { return 0 }
        let now = pausedAt ?? date
        return max(0, now.timeIntervalSince(startedAt) - pausedSeconds + skippedSeconds)
    }

    /// `nil` quando o treino terminou.
    func position(at date: Date) -> Position? {
        let elapsed = elapsed(at: date)
        var start = 0
        for (index, segment) in segments.enumerated() {
            let end = start + segment.seconds
            if elapsed < TimeInterval(end) {
                let left = TimeInterval(end) - elapsed
                let done = elapsed - TimeInterval(start)
                return Position(
                    index: index,
                    remaining: Int(left.rounded(.up)),
                    progress: segment.seconds > 0 ? done / TimeInterval(segment.seconds) : 1
                )
            }
            start = end
        }
        return nil
    }

    func isFinished(at date: Date) -> Bool {
        isStarted && position(at: date) == nil
    }

    /// Momento (em tempo real) em que o trecho atual acaba, se o relógio está correndo.
    func endOfCurrentSegment(at date: Date) -> Date? {
        guard !isPaused, let position = position(at: date) else { return nil }
        return date.addingTimeInterval(TimeInterval(boundary(after: position.index)) - elapsed(at: date))
    }

    /// Segundo, contado do início do treino, em que o trecho `index` termina.
    private func boundary(after index: Int) -> Int {
        segments.prefix(index + 1).reduce(0) { $0 + $1.seconds }
    }
}

extension Int {
    /// "9:05", "0:42" ou, a partir de 1 hora, "1:02:05".
    var clockText: String {
        let hours = self / 3600, minutes = (self % 3600) / 60, seconds = self % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }
}
