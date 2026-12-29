import SwiftUI

/// Cronômetro regressivo do treino: o trecho atual em destaque, quanto falta e o próximo.
struct TimerView: View {
    @State private var timer: RunTimer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    init(workout: WatchWorkout) {
        _timer = State(initialValue: RunTimer(workout: workout))
    }

    var body: some View {
        Group {
            if timer.isFinished {
                FinishView(workout: timer.workout) { dismiss() }
            } else if timer.clock.isStarted {
                running
            } else {
                preview
            }
        }
        .navigationBarBackButtonHidden(timer.clock.isStarted && !timer.isFinished)
        .onDisappear { timer.stop() }
    }

    // MARK: Antes de começar

    private var preview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(timer.workout.title)
                    .font(.headline)
                Text("\(timer.workout.totalSeconds / 60) min no total")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button {
                    timer.start()
                } label: {
                    Label("Começar", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .tint(WatchPalette.indigo)
                .padding(.vertical, 4)
                ForEach(Array(timer.workout.segments.enumerated()), id: \.offset) { _, segment in
                    HStack {
                        Circle().fill(segment.kind.color).frame(width: 8, height: 8)
                        Text(segment.title).font(.caption)
                        Spacer()
                        Text(segment.seconds.clockText).font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: Correndo

    private var running: some View {
        TimelineView(.periodic(from: .now, by: isLuminanceReduced ? 1 : 0.25)) { context in
            let clock = timer.clock
            if let position = clock.position(at: context.date) {
                let segment = timer.workout.segments[position.index]
                let next = timer.workout.segments.indices.contains(position.index + 1)
                    ? timer.workout.segments[position.index + 1] : nil
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: segment.kind.symbol)
                        Text(segment.title)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if let repetition = segment.repetition {
                            Text(repetition).foregroundStyle(.secondary)
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(segment.kind.color)

                    ZStack {
                        Circle()
                            .stroke(segment.kind.color.opacity(0.25), lineWidth: 7)
                        Circle()
                            .trim(from: 0, to: 1 - position.progress)
                            .stroke(segment.kind.color, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(position.remaining.clockText)
                            .font(.system(size: 38, weight: .semibold, design: .rounded).monospacedDigit())
                            .minimumScaleFactor(0.6)
                            .contentTransition(.numericText(countsDown: true))
                    }
                    .padding(.horizontal, 10)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(segment.title), faltam \(position.remaining / 60) minutos e \(position.remaining % 60) segundos")

                    if let target = segment.target {
                        Text(target)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    Text(next.map { "A seguir: \($0.title) · \($0.seconds.clockText)" } ?? "Último trecho")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)

                    if !isLuminanceReduced {
                        HStack {
                            Button {
                                timer.togglePause()
                            } label: {
                                Image(systemName: clock.isPaused ? "play.fill" : "pause.fill")
                            }
                            .accessibilityLabel(clock.isPaused ? "Continuar" : "Pausar")
                            Button {
                                timer.skip()
                            } label: {
                                Image(systemName: "forward.end.fill")
                            }
                            .accessibilityLabel("Pular trecho")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            } else {
                ProgressView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Encerrar", systemImage: "xmark") {
                    timer.stop()
                    dismiss()
                }
            }
        }
    }
}

/// Fim do treino: marcar como concluído no iPhone ou só fechar.
private struct FinishView: View {
    let workout: WatchWorkout
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(WatchPalette.indigo)
                Text("Treino concluído!")
                    .font(.headline)
                Text("Registre no iPhone como foi: esforço, dor e clima.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Marcar como concluído") {
                    WatchStore.shared.markCompleted(workout)
                    onClose()
                }
                .tint(WatchPalette.indigo)
                Button("Fechar", role: .cancel, action: onClose)
            }
        }
    }
}
