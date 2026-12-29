import Foundation
import Observation
import WatchKit

/// Conduz um treino no relógio: guarda o `WorkoutClock`, mantém o app ativo com o pulso
/// abaixado (sessão estendida de fisioterapia, até cerca de 1 hora) e vibra nas trocas de trecho.
///
/// Fica no `WatchStore`, não na tela: fechar a tela ou reabrir o app não perde a corrida.
@MainActor
@Observable
final class RunTimer: NSObject {
    /// O que é salvo para retomar a corrida se o app for encerrado no meio.
    struct Snapshot: Codable {
        let workout: WatchWorkout
        let clock: WorkoutClock
        let endedEarly: Bool
    }

    let workout: WatchWorkout
    private(set) var clock: WorkoutClock
    private(set) var isFinished = false
    /// Encerrado antes do fim pelo botão "Encerrar".
    private(set) var endedEarly = false
    /// Aviso quando a sessão estendida acabou: sem ela, o relógio não vibra com a tela apagada.
    private(set) var backgroundNotice: String?

    /// Chamado a cada mudança que precisa ser salva (início, pausa, pulo, fim).
    var onChange: (() -> Void)?

    private var runtimeSession: WKExtendedRuntimeSession?
    private var ticker: Task<Void, Never>?
    /// Último trecho anunciado e último segundo de contagem já vibrado, para não repetir.
    private var announcedIndex = -1
    private var lastCountdownTick = -1

    init(workout: WatchWorkout) {
        self.workout = workout
        self.clock = WorkoutClock(segments: workout.segments)
    }

    /// Retoma uma corrida salva. Se já passou do fim enquanto o app estava fechado, termina.
    init(restoring snapshot: Snapshot) {
        workout = snapshot.workout
        clock = snapshot.clock
        endedEarly = snapshot.endedEarly
        super.init()
        if endedEarly || clock.isFinished(at: .now) {
            isFinished = true
        } else if clock.isStarted {
            announcedIndex = clock.position(at: .now)?.index ?? -1
            beginRuntimeSession()
            runTicker()
        }
    }

    var snapshot: Snapshot { Snapshot(workout: workout, clock: clock, endedEarly: endedEarly) }

    func start() {
        guard !clock.isStarted else { return }
        beginRuntimeSession()
        clock.start(at: .now)
        announce(index: 0)
        runTicker()
        onChange?()
    }

    func togglePause() {
        if clock.isPaused {
            clock.resume(at: .now)
            play(.start)
        } else {
            clock.pause(at: .now)
            play(.stop)
        }
        onChange?()
    }

    func skip() {
        clock.skip(at: .now)
        tick()
        onChange?()
    }

    /// "Encerrar": para de contar e vai para a tela final, onde dá para marcar como feito.
    func end() {
        endedEarly = true
        isFinished = true
        stop()
        onChange?()
    }

    /// Volta a manter o app ativo com o pulso abaixado, depois que a sessão acabou.
    /// Só funciona com o app na frente, por isso é um botão.
    func renewBackground() {
        backgroundNotice = nil
        beginRuntimeSession()
    }

    func stop() {
        ticker?.cancel()
        ticker = nil
        if let runtimeSession, runtimeSession.state != .invalid {
            runtimeSession.invalidate()
        }
        runtimeSession = nil
    }

    // MARK: Sessão estendida

    private func beginRuntimeSession() {
        let session = WKExtendedRuntimeSession()
        session.delegate = self
        session.start()
        runtimeSession = session
    }

    fileprivate func runtimeSessionEnded(_ session: ObjectIdentifier) {
        guard let runtimeSession, session == ObjectIdentifier(runtimeSession), !isFinished else { return }
        self.runtimeSession = nil
        backgroundNotice = "Com a tela apagada o relógio não vai mais vibrar."
        play(.notification)
    }

    fileprivate func runtimeSessionWillExpire(_ session: ObjectIdentifier) {
        guard let runtimeSession, session == ObjectIdentifier(runtimeSession), !isFinished else { return }
        backgroundNotice = "Os avisos com a tela apagada vão parar em instantes."
        play(.notification)
    }

    // MARK: Avisos

    private func runTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.tick()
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
        // Pulando trecho com o treino pausado: sem vibrar, o aviso vem ao continuar.
        guard !clock.isPaused else { return }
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
        onChange?()
    }

    /// Com a sessão estendida rodando, o app continua ativo com a tela apagada e `play`
    /// vibra normalmente. (`notifyUser` da sessão só vale para alarmes agendados.)
    private func play(_ haptic: WKHapticType) {
        WKInterfaceDevice.current().play(haptic)
    }
}

extension RunTimer: WKExtendedRuntimeSessionDelegate {
    nonisolated func extendedRuntimeSession(
        _ session: WKExtendedRuntimeSession,
        didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
        error: Error?
    ) {
        let id = ObjectIdentifier(session)
        Task { @MainActor in self.runtimeSessionEnded(id) }
    }

    nonisolated func extendedRuntimeSessionDidStart(_ session: WKExtendedRuntimeSession) {}

    nonisolated func extendedRuntimeSessionWillExpire(_ session: WKExtendedRuntimeSession) {
        let id = ObjectIdentifier(session)
        Task { @MainActor in self.runtimeSessionWillExpire(id) }
    }
}
