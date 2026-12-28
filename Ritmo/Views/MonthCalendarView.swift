import SwiftUI

struct MonthCalendarView: View {
    let month: Date
    let schedule: ProgramSchedule
    let today: Date
    var selectedDay: Date?
    let onSelect: (Date) -> Void

    private var calendar: Calendar { schedule.calendar }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)

    var body: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(calendar.orderedWeekdaySymbols, id: \.self) { symbol in
                    Text(symbol.prefix(1))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Palette.mutedInk)
                        .accessibilityHidden(true)
                }

                ForEach(Array(calendar.monthGrid(containing: month).enumerated()), id: \.offset) { _, day in
                    if let day {
                        Button { onSelect(calendar.startOfDay(for: day)) } label: {
                            DayCell(
                                date: day,
                                state: schedule.dayState(on: day, today: today),
                                isToday: calendar.isDate(day, inSameDayAs: today),
                                isSelected: selectedDay.map { calendar.isDate(day, inSameDayAs: $0) } ?? false
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(height: 1)
                    }
                }
            }

            CalendarLegend()
        }
    }
}

struct DayCell: View {
    let date: Date
    let state: DayState
    let isToday: Bool
    var isSelected = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }

    var body: some View {
        VStack(spacing: 1) {
            Text(date, format: .dateTime.day())
                .font(.subheadline.weight(isToday || isSelected ? .bold : .semibold))
                .monospacedDigit()
            Image(systemName: state.symbol ?? "circle")
                .font(.system(size: 8, weight: .heavy))
                .opacity(state.symbol == nil || state == .rest ? 0 : 1)
        }
        .foregroundStyle(foreground)
        .frame(maxWidth: .infinity, minHeight: 42)
        .background {
            if isSelected {
                shape.fill(Palette.sunGradient)
            } else {
                shape.fill(fill)
            }
        }
        .overlay {
            if !isSelected, state == .planned || state == .pending {
                shape.strokeBorder(
                    state == .pending ? Palette.missedText : Palette.plannedRing,
                    style: StrokeStyle(lineWidth: 1.6, dash: state == .pending ? [3, 2.5] : [])
                )
            }
        }
        .overlay {
            if isToday {
                shape.stroke(Palette.ink, lineWidth: 2).padding(-3)
            }
        }
        .contentShape(shape)
        .animation(.ritmoSpring, value: isSelected)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: state)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var fill: Color {
        switch state {
        case .completed: Palette.done
        case .skipped: Palette.missedSoft
        case .planned, .pending: Palette.surface
        case .rest: Palette.glass
        case .outsideProgram: .clear
        }
    }

    private var foreground: Color {
        if isSelected { return Palette.onSun }
        return switch state {
        case .completed: .white
        case .skipped: Palette.missedText
        case .planned, .pending: Palette.accentText
        case .rest: Palette.faintInk
        case .outsideProgram: Palette.faintInk.opacity(0.7)
        }
    }

    private var accessibilityText: String {
        var parts = [date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.ptBR))]
        if state != .outsideProgram { parts.append(state.label) }
        if isToday { parts.append("Hoje") }
        return parts.joined(separator: ", ")
    }
}

private struct CalendarLegend: View {
    private let items: [DayState] = [.completed, .skipped, .planned, .pending]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(items, id: \.label) { state in
                HStack(spacing: 5) {
                    StateMark(state: state, size: 12)
                    Text(state.label)
                }
            }
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(Palette.mutedInk)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

#Preview("Dezembro de 2026") {
    let schedule = ProgramSchedule(plan: .bundled, records: PreviewData.sampleRecords(until: .now))
    MonthCalendarView(month: .now, schedule: schedule, today: .now, selectedDay: .now) { _ in }
        .padding()
        .background(RitmoBackground())
}
