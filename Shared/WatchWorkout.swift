import Foundation

/// Treino como o Apple Watch o recebe do iPhone: uma lista plana de trechos com duração,
/// já com as repetições expandidas. É o que o cronômetro conta, um trecho de cada vez.
struct WatchWorkout: Codable, Hashable, Identifiable, Sendable {
    /// Chave da ocorrência no cronograma (`w05-s1`, ou `w04-s1#abc` numa repetição).
    let id: String
    /// "Semana 5 · Treino 1".
    let title: String
    /// Data prevista, para o relógio mostrar "Hoje" ou "Qua, 31".
    let date: Date
    let segments: [Segment]

    struct Segment: Codable, Hashable, Sendable {
        enum Kind: String, Codable, Sendable {
            case warmup
            case run
            case hardRun
            case recovery
            case walk
            case cooldown
        }

        let kind: Kind
        /// "Correndo", "Caminhando", "Tiro", "Aquecimento".
        let title: String
        /// "2 de 8", ou `nil` fora de um bloco repetido.
        let repetition: String?
        /// "4:37/km · 13,0 km/h · esforço 8", quando o trecho tem intensidade.
        let target: String?
        let seconds: Int
    }

    var totalSeconds: Int { segments.reduce(0) { $0 + $1.seconds } }
}

/// Mensagens trocadas entre o iPhone e o relógio.
enum WatchMessage {
    /// Contexto do iPhone para o relógio: os próximos treinos, codificados em JSON.
    static let workoutsKey = "workouts"
    /// Do relógio para o iPhone: um treino terminado no cronômetro.
    static let completedIdKey = "completedId"
    static let completedAtKey = "completedAt"

    static func encode(_ workouts: [WatchWorkout]) -> [String: Any] {
        let data = (try? JSONEncoder().encode(workouts)) ?? Data()
        return [workoutsKey: data]
    }

    static func decode(_ context: [String: Any]) -> [WatchWorkout]? {
        guard let data = context[workoutsKey] as? Data else { return nil }
        return try? JSONDecoder().decode([WatchWorkout].self, from: data)
    }
}
