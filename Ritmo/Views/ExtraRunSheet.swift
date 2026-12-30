import SwiftUI

/// Dia escolhido para registrar uma corrida livre.
struct ExtraRunRequest: Identifiable {
    let day: Date
    var id: Date { day }
}

/// Registro de uma corrida fora do plano: duração, esforço, dor e condições.
struct ExtraRunSheet: View {
    let request: ExtraRunRequest
    let onSave: (_ minutes: Int, _ report: RunReport) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var minutes = 30
    @State private var report = RunReport.empty

    static let minuteRange = 5...120

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("\(request.day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.ptBR)).capitalizedFirst). Fica fora do plano, mas conta como dia de treino, e a dor ajusta o plano.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.mutedInk)

                    section("Duração", footer: nil) {
                        Stepper(value: $minutes, in: Self.minuteRange, step: 5) {
                            Text("\(minutes) min")
                                .font(.title3.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Palette.ink)
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 16)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityLabel("Duração")
                        .accessibilityValue("\(minutes) minutos")
                    }

                    section("Esforço", footer: "Quão pesado foi, de 1 (muito leve) a 10 (máximo).") {
                        EffortSlider(value: $report.effort)
                    }

                    section("Dor", footer: "Toque onde doeu e ajuste a intensidade. Dor a partir de 3 segura o plano; dor forte pede descanso.") {
                        PainSelector(ankle: $report.anklePain, knee: $report.kneePain)
                    }

                    section("Condições", footer: nil) {
                        let conditions = Group {
                            ConditionToggle(title: "Chuva", systemImage: "cloud.rain.fill", isOn: $report.rain)
                            ConditionToggle(title: "Calor excessivo", systemImage: "thermometer.sun.fill", isOn: $report.heat)
                        }
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(spacing: 10) { conditions }
                        } else {
                            HStack(spacing: 10) { conditions }
                        }
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .background(RitmoBackground())
            .interactiveDismissDisabled()
            .navigationTitle("Corrida livre")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button("Registrar corrida") {
                    onSave(minutes, report)
                    dismiss()
                }
                .buttonStyle(SunButtonStyle())
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .tint(Palette.accentText)
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, footer: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Palette.ink)
            content()
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(Palette.mutedInk)
            }
        }
    }
}

/// Corrida livre registrada no dia, com opção de apagar.
struct ExtraRunCard: View {
    let run: ExtraRun
    let onRemove: () -> Void
    @State private var confirmingRemoval = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "figure.run")
                    .font(.title3)
                    .foregroundStyle(Palette.accentText)
                    .frame(width: 44, height: 44)
                    .background(Palette.tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Corrida livre")
                        .font(.headline)
                        .foregroundStyle(Palette.ink)
                    Text("\(run.minutes) min · fora do plano")
                        .font(.subheadline)
                        .foregroundStyle(Palette.mutedInk)
                }
                Spacer()
                Button("Apagar corrida livre", systemImage: "trash") { confirmingRemoval = true }
                    .labelStyle(.iconOnly)
                    .buttonStyle(SoftButtonStyle())
                    .confirmationDialog("Apagar esta corrida livre?", isPresented: $confirmingRemoval, titleVisibility: .visible) {
                        Button("Apagar", role: .destructive, action: onRemove)
                    } message: {
                        Text("Os ajustes de dor que ela causou também deixam de valer.")
                    }
            }
            if !run.report.summary.isEmpty {
                ReportSummaryView(report: run.report)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(cornerRadius: 32)
    }
}
