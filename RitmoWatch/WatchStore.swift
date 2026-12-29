import Foundation
import Observation
import WatchConnectivity

/// Treinos enviados pelo iPhone, guardados para o relógio funcionar mesmo longe dele.
@MainActor
@Observable
final class WatchStore: NSObject {
    static let shared = WatchStore()

    private(set) var workouts: [WatchWorkout] = []
    private static let cacheKey = "ritmo.watch.workouts"

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: Self.cacheKey),
           let cached = try? JSONDecoder().decode([WatchWorkout].self, from: data) {
            workouts = cached
        }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Avisa o iPhone que o treino foi feito. `transferUserInfo` entrega mesmo que o iPhone
    /// esteja longe agora: a mensagem fica na fila até os dois se encontrarem.
    func markCompleted(_ workout: WatchWorkout, at date: Date = .now) {
        workouts.removeAll { $0.id == workout.id }
        save()
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo([
            WatchMessage.completedIdKey: workout.id,
            WatchMessage.completedAtKey: date,
        ])
    }

    fileprivate func receive(_ received: [WatchWorkout]?) {
        guard let received else { return }
        workouts = received
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(workouts) {
            UserDefaults.standard.set(data, forKey: Self.cacheKey)
        }
    }
}

extension WatchStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let received = WatchMessage.decode(session.receivedApplicationContext)
        Task { @MainActor in self.receive(received) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let received = WatchMessage.decode(context)
        Task { @MainActor in self.receive(received) }
    }
}
