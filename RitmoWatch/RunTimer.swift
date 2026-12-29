import Foundation
import Observation
import WatchKit

/// Conduz um treino no relógio: guarda o `WorkoutClock`, mantém o app ativo com o pulso
/// abaixado (sessão estendida de fisioterapia, até 1 hora) e vibra nas trocas de trecho.
@MainActor
@Observable
final class RunTimer: NSObject {
    let workout: WatchWorkout
    private(set) var clock: WorkoutClock
    private(set) var isFinished = false

    private var runtimeSession: WKExtendedRuntimeSession?
    private var ticker: Task<Void, Never>?
    /// Último trecho anunciado e último segundo de contagem já vibrado, para não repetir.
    private var announcedIndex = -1
    private var lastCountdownTick = -1

    init(workout: WatchWorkout) {
        self.workout = workout
        self.clock = WorkoutClock(segments: workout.segments)
    }

    func start() {
        guard !clock.isStarted else { return }
        let session = WKExtendedRuntimeSession()
        session.delegate = self
        session.start()
        runtimeSession = session
        clock.start(at: .now)
        announce(index: 0)
        runTicker()
    }

    func togglePause() {
        if clock.isPaused {
            clock.resume(at: .now)
            play(.start)
        } else {
            clock.pause(at: .now)
            play(.stop)
        }
    }

    func skip() {
        clock.skip(at: .now)
        tick()
    }

    func stop() {
        ticker?.cancel()
        ticker = nil
        if runtimeSession?.state == .running { runtimeSession?.invalidate() }
        runtimeSession = nil
    }

    // MARK: Avisos

    private func runTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func tick() {
        let now = Date.now
        guard let position = clock.position(at: now) else {
            finish()
            return
        }
        if position.index != announcedIndex {
            announce(index: position.index)
        }
        // 3, 2, 1: toques curtos avisando que o trecho vai trocar.
        if !clock.isPaused, (1...3).contains(position.remaining), position.remaining != lastCountdownTick {
            lastCountdownTick = position.remaining
            play(.click)
        }
    }

    private func announce(index: Int) {
        announcedIndex = index
        lastCountdownTick = -1
        // Começar a correr: toque "start"; desacelerar (caminhar, trotar, desaquecer): "stop".
        switch workout.segments[index].kind {
        case .warmup, .run, .hardRun: play(.start)
        case .walk, .recovery, .cooldown: play(.stop)
        }
    }

    private func finish() {
        guard !isFinished else { return }
        isFinished = true
        play(.success)
        stop()
    }

    private func play(_ haptic: WKHapticType) {
        // Com a sessão estendida ativa, `notifyUser` vibra mesmo com a tela apagada.
        if let runtimeSession, runtimeSession.state == .running {
            runtimeSession.notifyUser(hapticType: haptic, repeatHandler: nil)
        } else {
            WKInterfaceDevice.current().play(haptic)
        }
    }
}

extension RunTimer: WKExtendedRuntimeSessionDelegate {
    nonisolated func extendedRuntimeSession(
        _ session: WKExtendedRuntimeSession,
        didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
        error: Error?
    ) {}

    nonisolated func extendedRuntimeSessionDidStart(_ session: WKExtendedRuntimeSession) {}

    nonisolated func extendedRuntimeSessionWillExpire(_ session: WKExtendedRuntimeSession) {}
}
