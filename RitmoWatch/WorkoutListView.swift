import SwiftUI

/// Próximos treinos vindos do iPhone. Tocar em um abre o cronômetro.
struct WorkoutListView: View {
    private let store = WatchStore.shared

    var body: some View {
        Group {
            if store.workouts.isEmpty && store.activeRun == nil {
                ContentUnavailableView(
                    "Sem treinos",
                    systemImage: "iphone.radiowaves.left.and.right",
                    description: Text("Abra o Ritmo no iPhone para enviar os próximos treinos.")
                )
            } else {
                List {
                    if let run = store.activeRun, run.clock.isStarted, !run.isFinished {
                        Button {
                            store.open(run.workout)
                        } label: {
                            Label("Em andamento: \(run.workout.title)", systemImage: "timer")
                                .foregroundStyle(WatchPalette.indigo)
                        }
                    }
                    ForEach(store.workouts) { workout in
                        Button {
                            store.open(workout)
                        } label: {
                            WorkoutRow(workout: workout)
                        }
                    }
                }
            }
        }
        .navigationTitle("Ritmo")
    }
}

private struct WorkoutRow: View {
    let workout: WatchWorkout

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(dayText)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(WatchPalette.indigo)
            Text(workout.title)
                .font(.headline)
            Text("\(workout.totalSeconds / 60) min · \(workout.segments.count) trechos")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var dayText: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(workout.date) { return "Hoje" }
        if calendar.isDateInYesterday(workout.date) { return "Ontem" }
        if calendar.isDateInTomorrow(workout.date) { return "Amanhã" }
        return workout.date.formatted(.dateTime.weekday(.abbreviated).day().locale(Locale(identifier: "pt_BR")))
    }
}
