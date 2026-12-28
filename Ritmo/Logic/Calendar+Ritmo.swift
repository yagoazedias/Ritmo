import Foundation

extension Locale {
    static let ptBR = Locale(identifier: "pt_BR")
}

extension Calendar {
    /// Calendário gregoriano em português, com semanas começando na segunda-feira
    /// para alinhar as linhas do calendário às semanas do programa.
    static let ritmo: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .ptBR
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Dias do mês de `date`, precedidos de `nil` para alinhar o primeiro dia à coluna correta.
    func monthGrid(containing date: Date) -> [Date?] {
        guard let month = dateInterval(of: .month, for: date),
              let days = range(of: .day, in: .month, for: date)
        else { return [] }
        let leading = (component(.weekday, from: month.start) - firstWeekday + 7) % 7
        let dates = days.compactMap { self.date(byAdding: .day, value: $0 - 1, to: month.start) }
        return Array(repeating: nil, count: leading) + dates
    }

    /// Abreviações dos dias da semana na ordem de `firstWeekday` (ex.: "SEG").
    var orderedWeekdaySymbols: [String] {
        let symbols = shortStandaloneWeekdaySymbols.map {
            $0.replacingOccurrences(of: ".", with: "").uppercased()
        }
        let start = firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
