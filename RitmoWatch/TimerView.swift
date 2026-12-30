import SwiftUI

/// Cronômetro regressivo da corrida aberta no `WatchStore`: o trecho atual em destaque,
/// quanto falta e o próximo.
struct TimerView: View {
    private let store = WatchStore.shared
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        Group {
            if let timer = store.activeRun {
                if timer.isFinished {
                    FinishView(timer: timer)
                } else if timer.clock.isStarted {
                    running(timer)
                } else {
                    preview(timer)
                }
            } else {
                ProgressView()
            }
        }
        .navigationBarBackButtonHidden(store.activeRun.map { $0.clock.isStarted } ?? false)
        // Voltar sem ter começado descarta; uma corrida em andamento continua no store.
        .onDisappear { store.closeTimer() }
    }

    // MARK: Antes de começar

    private func preview(_ timer: RunTimer) -> some View {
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

    private func running(_ timer: RunTimer) -> some View {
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

                    Text(position.remaining.clockText)
                        .font(.system(size: 56, weight: .semibold, design: .rounded).monospacedDigit())
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .contentTransition(.numericText(countsDown: true))
                        .accessibilityLabel("\(segment.title), faltam \(position.remaining / 60) minutos e \(position.remaining % 60) segundos")

                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(segment.kind.color.opacity(0.25))
                            Capsule().fill(segment.kind.color)
                                .frame(width: proxy.size.width * position.progress)
                        }
                    }
                    .frame(height: 6)
                    .padding(.horizontal, 8)
                    .accessibilityHidden(true)

                    if let notice = timer.backgroundNotice {
                        Button {
                            timer.renewBackground()
                        } label: {
                            Text("\(notice) Toque para continuar vibrando.")
                                .font(.system(size: 11))
                                .foregroundStyle(WatchPalette.rose)
                                .multilineTextAlignment(.center)
                        }
                        .buttonStyle(.plain)
                    } else if let target = segment.target {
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
                    timer.end()
                }
            }
        }
    }
}

/// Fim do treino (ou encerrado antes): marcar como concluído no iPhone ou descartar.
private struct FinishView: View {
    let timer: RunTimer
    private let store = WatchStore.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: timer.endedEarly ? "stop.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(WatchPalette.indigo)
                Text(timer.endedEarly ? "Treino encerrado" : "Treino concluído!")
                    .font(.headline)
                Text("Depois, registre no iPhone como foi: esforço, dor e clima.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Marcar como concluído") {
                    store.completeRun()
                }
                .tint(WatchPalette.indigo)
                Button(timer.endedEarly ? "Descartar" : "Fechar", role: .cancel) {
                    store.discardRun()
                }
            }
        }
        .navigationBarBackButtonHidden(true)
    }
}
