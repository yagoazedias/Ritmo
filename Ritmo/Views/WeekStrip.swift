import SwiftUI

/// Os sete dias da semana em pílulas. A pílula amarela desliza até o dia escolhido.
struct WeekStrip: View {
    let days: [Date]
    let schedule: ProgramSchedule
    let today: Date
    @Binding var selectedDay: Date

    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 5) {
            ForEach(days, id: \.self) { day in
                let isSelected = schedule.calendar.isDate(day, inSameDayAs: selectedDay)
                Button {
                    withAnimation(.ritmoSpring) { selectedDay = day }
                } label: {
                    DayPill(
                        day: day,
                        state: schedule.dayState(on: day, today: today),
                        isToday: schedule.calendar.isDate(day, inSameDayAs: today),
                        isSelected: isSelected,
                        namespace: namespace
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

private struct DayPill: View {
    let day: Date
    let state: DayState
    let isToday: Bool
    let isSelected: Bool
    let namespace: Namespace.ID

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 20, style: .continuous) }

    var body: some View {
        VStack(spacing: 4) {
            Text(weekdayText)
                .font(.footnote.weight(.medium))
                .opacity(0.85)
            Text(day, format: .dateTime.day())
                .font(.title3.weight(.bold))
                .monospacedDigit()
            StateMark(state: state)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(isSelected ? Palette.onSun : Palette.ink)
        .frame(maxWidth: .infinity, minHeight: 88)
        .background {
            if isSelected {
                shape
                    .fill(Palette.sunGradient)
                    .shadow(color: Palette.sun.opacity(0.55), radius: 10, y: 8)
                    .matchedGeometryEffect(id: "selection", in: namespace)
            } else {
                shape.fill(Palette.surface)
            }
        }
        .overlay {
            if isToday && !isSelected {
                shape.strokeBorder(Palette.ink, lineWidth: 2)
            }
        }
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var weekdayText: String {
        day.formatted(.dateTime.weekday(.abbreviated).locale(.ptBR))
            .replacingOccurrences(of: ".", with: "")
            .capitalizedFirst
    }

    private var accessibilityText: String {
        var parts = [day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.ptBR))]
        if state != .outsideProgram { parts.append(state.label) }
        if isToday { parts.append("Hoje") }
        return parts.joined(separator: ", ")
    }
}

/// Marcador pequeno do estado do dia, com símbolo para não depender só da cor.
struct StateMark: View {
    let state: DayState
    var size: CGFloat = 18

    var body: some View {
        ZStack {
            switch state {
            case .completed:
                Circle().fill(Palette.done)
                symbol("checkmark", color: .white)
            case .skipped:
                Circle().fill(Palette.missedSoft)
                symbol("xmark", color: Palette.missedText)
            case .planned:
                Circle().fill(Palette.surface)
                Circle().strokeBorder(Palette.plannedRing, lineWidth: 2)
            case .pending:
                Circle().fill(Palette.surface)
                Circle().strokeBorder(Palette.missedText, style: StrokeStyle(lineWidth: 1.6, dash: [2.5, 2]))
            case .rest, .outsideProgram:
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .transition(.scale.combined(with: .opacity))
        .animation(.spring(response: 0.4, dampingFraction: 0.55), value: state)
        .accessibilityHidden(true)
    }

    private func symbol(_ name: String, color: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: size * 0.5, weight: .heavy))
            .foregroundStyle(color)
            .transition(.scale)
    }
}

#Preview {
    @Previewable @State var selected = Calendar.ritmo.startOfDay(for: .now)
    let schedule = ProgramSchedule(plan: .bundled, records: PreviewData.sampleRecords(until: .now))
    let start = Calendar.ritmo.dateInterval(of: .weekOfYear, for: .now)!.start
    let days = (0..<7).map { Calendar.ritmo.date(byAdding: .day, value: $0, to: start)! }
    WeekStrip(days: days, schedule: schedule, today: .now, selectedDay: $selected)
        .padding()
        .background(RitmoBackground())
}
