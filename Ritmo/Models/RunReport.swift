import Foundation

/// O que aconteceu em um treino, registrado ao concluir (ou ao marcar que não foi feito).
///
/// Escalas:
/// - Esforço: RPE de 1 a 10 (escala CR10 de Borg), só para treinos concluídos.
/// - Dor: 0 a 10 por local; `nil` significa que o local não foi marcado.
struct RunReport: Hashable, Sendable {
    var effort: Int?
    var anklePain: Int?
    var kneePain: Int?
    var rain = false
    var heat = false

    static let empty = RunReport()

    var isEmpty: Bool { self == .empty }

    /// Maior dor registrada em qualquer local, ou `nil` se nenhum local foi marcado.
    var maxPain: Int? { [anklePain, kneePain].compactMap { $0 }.max() }

    /// Itens curtos para exibir o registro em chips, na ordem: esforço, dores, condições.
    var summary: [ReportItem] {
        var items: [ReportItem] = []
        if let effort { items.append(.init(kind: .effort, text: "Esforço \(effort)")) }
        if let anklePain { items.append(.init(kind: .pain, text: "Tornozelo \(anklePain)/10")) }
        if let kneePain { items.append(.init(kind: .pain, text: "Joelho \(kneePain)/10")) }
        if rain { items.append(.init(kind: .condition, text: "Chuva")) }
        if heat { items.append(.init(kind: .condition, text: "Calor excessivo")) }
        return items
    }

    /// Frase para o VoiceOver.
    var spokenSummary: String {
        summary.map(\.text).joined(separator: ", ").replacingOccurrences(of: "/10", with: " de 10")
    }
}

struct ReportItem: Hashable, Sendable {
    enum Kind: Sendable { case effort, pain, condition }
    let kind: Kind
    let text: String
}

enum EffortScale {
    static let range = 1...10

    /// Descrição em pt-BR da escala CR10 de Borg adaptada para corrida.
    static func label(_ value: Int) -> String {
        switch value {
        case ...2: "Muito leve"
        case 3...4: "Leve"
        case 5...6: "Moderado"
        case 7...8: "Difícil"
        case 9: "Muito difícil"
        default: "Máximo"
        }
    }
}

enum PainScale {
    static let range = 0...10

    /// Faixas usadas no modelo de monitoramento da dor (0–2 aceitável, 3–5 moderada, 6+ forte).
    static func label(_ value: Int) -> String {
        switch value {
        case 0: "Sem dor"
        case 1...2: "Leve"
        case 3...5: "Moderada"
        default: "Forte"
        }
    }
}
