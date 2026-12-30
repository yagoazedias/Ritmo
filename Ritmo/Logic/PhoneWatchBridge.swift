import Foundation
import SwiftData
import WatchConnectivity

/// Lado do iPhone da conversa com o Apple Watch: envia os próximos treinos e recebe os
/// treinos terminados no cronômetro, marcando-os como concluídos.
@MainActor
final class PhoneWatchBridge: NSObject {
    static let shared = PhoneWatchBridge()

    private var container: ModelContainer?
    private var plan: TrainingPlan = .bundled
    private var lastSent: [WatchWorkout]?

    func start(container: ModelContainer, plan: TrainingPlan = .bundled) {
        self.container = container
        self.plan = plan
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Manda ao relógio os próximos treinos, se mudaram desde o último envio.
    func sync(_ workouts: [WatchWorkout]) {
        guard workouts != lastSent, WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        do {
            try session.updateApplicationContext(WatchMessage.encode(workouts))
            lastSent = workouts
        } catch {
            assertionFailure("Falha ao enviar treinos ao relógio: \(error)")
        }
    }

    private func resync() {
        guard let context = container?.mainContext else { return }
        lastSent = nil
        sync(currentSchedule(context).upcomingWatchWorkouts())
    }

    private func currentSchedule(_ context: ModelContext) -> ProgramSchedule {
        ProgramSchedule(
            plan: plan,
            records: (try? context.fetch(FetchDescriptor<TrainingRecord>())) ?? [],
            adjustments: (try? context.fetch(FetchDescriptor<PlanAdjustment>())) ?? []
        )
    }

    /// Treino terminado no relógio: concluído no dia em que foi feito. Se estava marcado para
    /// depois, vem para hoje antes (um treino futuro não aceita resultado).
    ///
    /// Já registrado no iPhone: ignora. Repetição que sumiu (o ajuste foi desfeito): vale para
    /// o treino original, se ele ainda estiver pendente.
    private func complete(id: String, at date: Date) {
        guard let context = container?.mainContext else { return }
        var schedule = currentSchedule(context)
        let baseId = String(id.split(separator: "#").first ?? Substring(id))
        guard var entry = schedule.entry(id: id) ?? schedule.entry(id: baseId),
              entry.status == .pending else {
            resync()
            return
        }
        let id = entry.id
        do {
            if schedule.isFuture(entry, today: date) {
                try TrainingRecorder(context: context, schedule: schedule).reschedule(entry, to: date, now: date)
                schedule = currentSchedule(context)
                guard let moved = schedule.entry(id: id) else { return }
                entry = moved
            }
            try TrainingRecorder(context: context, schedule: schedule).complete(entry, now: date)
            // A adaptação olha para a frente a partir de hoje, mesmo que o aviso chegue atrasado.
            try PlanAdaptationService(context: context, plan: plan).run(today: .now)
            resync()
        } catch {
            assertionFailure("Falha ao concluir treino vindo do relógio: \(error)")
        }
    }
}

extension PhoneWatchBridge: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.resync() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.resync() }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let id = userInfo[WatchMessage.completedIdKey] as? String else { return }
        let date = userInfo[WatchMessage.completedAtKey] as? Date ?? .now
        Task { @MainActor in self.complete(id: id, at: date) }
    }
}
