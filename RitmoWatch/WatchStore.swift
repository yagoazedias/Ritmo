import Foundation
import Observation
import WatchConnectivity

/// Estado do app do relógio: os treinos enviados pelo iPhone, a corrida em andamento e as
/// conclusões que ainda precisam chegar ao iPhone. Tudo é salvo, para sobreviver ao app
/// ser encerrado no meio de uma corrida ou ficar longe do iPhone.
@MainActor
@Observable
final class WatchStore: NSObject {
    static let shared = WatchStore()

    /// Próximos treinos, sem os que já foram concluídos aqui e o iPhone ainda não confirmou.
    var workouts: [WatchWorkout] {
        received.filter { !completedIds.contains($0.id) }
    }

    /// Corrida aberta no cronômetro (preparada, em andamento ou terminada esperando decisão).
    private(set) var activeRun: RunTimer?
    var isShowingTimer = false

    private var received: [WatchWorkout] = []
    /// Concluídos no relógio. Saem da lista quando o iPhone manda uma lista sem eles.
    private var completedIds: Set<String> = []
    /// Conclusões ainda não entregues ao `WCSession` (por exemplo, antes de ele ativar).
    private var pendingCompletions: [PendingCompletion] = []

    private struct PendingCompletion: Codable {
        let id: String
        let date: Date
    }

    private enum Key {
        static let workouts = "ritmo.watch.workouts"
        static let completed = "ritmo.watch.completed"
        static let pending = "ritmo.watch.pendingCompletions"
        static let run = "ritmo.watch.activeRun"
    }

    override init() {
        super.init()
        received = Self.load([WatchWorkout].self, Key.workouts) ?? []
        completedIds = Self.load(Set<String>.self, Key.completed) ?? []
        pendingCompletions = Self.load([PendingCompletion].self, Key.pending) ?? []
        if let snapshot = Self.load(RunTimer.Snapshot.self, Key.run) {
            adopt(RunTimer(restoring: snapshot))
            isShowingTimer = true
        }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: Corrida

    /// Abre o cronômetro para um treino (ou volta para a corrida que já está aberta).
    func open(_ workout: WatchWorkout) {
        if activeRun?.workout.id != workout.id || activeRun?.isFinished == true {
            activeRun?.stop()
            adopt(RunTimer(workout: workout))
        }
        isShowingTimer = true
    }

    /// Fecha o cronômetro sem marcar nada. Uma corrida em andamento continua aberta.
    func closeTimer() {
        isShowingTimer = false
        if let run = activeRun, !run.clock.isStarted || run.isFinished {
            discardRun()
        }
    }

    func discardRun() {
        activeRun?.stop()
        activeRun = nil
        UserDefaults.standard.removeObject(forKey: Key.run)
        isShowingTimer = false
    }

    /// Marca como concluído: some da lista na hora e o aviso fica na fila até chegar ao iPhone.
    func completeRun(at date: Date = .now) {
        guard let run = activeRun else { return }
        completedIds.insert(run.workout.id)
        pendingCompletions.append(PendingCompletion(id: run.workout.id, date: date))
        save(completedIds, Key.completed)
        save(pendingCompletions, Key.pending)
        discardRun()
        flushCompletions()
    }

    private func adopt(_ run: RunTimer) {
        activeRun = run
        run.onChange = { [weak self, weak run] in
            guard let self, let run, self.activeRun === run else { return }
            if run.clock.isStarted {
                self.save(run.snapshot, Key.run)
            }
        }
    }

    // MARK: iPhone

    /// `transferUserInfo` entrega mesmo com o iPhone longe: fica na fila do sistema até os dois
    /// se encontrarem. Antes da sessão ativar, a fila é a nossa.
    private func flushCompletions() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              !pendingCompletions.isEmpty else { return }
        for completion in pendingCompletions {
            WCSession.default.transferUserInfo([
                WatchMessage.completedIdKey: completion.id,
                WatchMessage.completedAtKey: completion.date,
            ])
        }
        pendingCompletions = []
        save(pendingCompletions, Key.pending)
    }

    fileprivate func sessionActivated(_ context: [WatchWorkout]?) {
        receive(context)
        flushCompletions()
    }

    fileprivate func receive(_ workouts: [WatchWorkout]?) {
        guard let workouts else { return }
        received = workouts
        // O iPhone já registrou os que não vêm mais na lista: não precisa mais escondê-los.
        let ids = Set(workouts.map(\.id))
        completedIds = completedIds.intersection(ids)
        save(received, Key.workouts)
        save(completedIds, Key.completed)
    }

    // MARK: Persistência

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

extension WatchStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let received = WatchMessage.decode(session.receivedApplicationContext)
        Task { @MainActor in self.sessionActivated(received) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let received = WatchMessage.decode(context)
        Task { @MainActor in self.receive(received) }
    }
}
