import SwiftUI

/// Pedido para abrir a folha de registro: concluir, marcar como não feito ou editar um registro.
struct ReportRequest: Identifiable {
    enum Purpose { case complete, skip, edit }

    let entry: ScheduledSession
    let purpose: Purpose

    var id: String { entry.id }

    /// Esforço só faz sentido quando o treino foi feito.
    var asksEffort: Bool {
        switch purpose {
        case .complete: true
        case .skip: false
        case .edit: entry.status == .completed
        }
    }
}

/// Folha "Como foi o treino?": esforço (RPE 1–10), dor por local (0–10) e condições.
struct RunReportSheet: View {
    let request: ReportRequest
    let onSave: (RunReport) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var report: RunReport

    init(request: ReportRequest, onSave: @escaping (RunReport) -> Void) {
        self.request = request
        self.onSave = onSave
        // Sempre parte do registro salvo: trocar "não fiz" por "concluído" (ou o contrário)
        // não pode apagar a dor ou as condições já registradas.
        _report = State(initialValue: request.entry.report)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Palette.mutedInk)

                    if request.asksEffort {
                        section("Esforço", footer: "Quão pesado foi, de 1 (muito leve) a 10 (máximo).") {
                            EffortPicker(value: $report.effort)
                        }
                    }

                    section("Dor", footer: "Marque só se sentiu dor. Dor acima de 5 é sinal para pegar leve.") {
                        VStack(spacing: 10) {
                            PainRow(title: "Tornozelo", value: $report.anklePain)
                            PainRow(title: "Joelho", value: $report.kneePain)
                        }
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
            // Arrastar para baixo descartaria o registro (e não concluiria o treino) sem aviso.
            .interactiveDismissDisabled()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button(saveTitle) {
                    onSave(report)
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

    private var title: String {
        switch request.purpose {
        case .complete: "Como foi o treino?"
        case .skip: "Por que não rolou?"
        case .edit: "Registro do treino"
        }
    }

    private var subtitle: String {
        let entry = request.entry
        let base = "Semana \(entry.week.weekNumber) • Treino \(entry.session.sessionNumber)"
        switch request.purpose {
        case .complete: return "\(base). Tudo é opcional: registre o que for útil."
        case .skip: return "\(base). Se foi por dor ou pelo clima, marque aqui. É opcional."
        case .edit: return base
        }
    }

    private var saveTitle: String {
        switch request.purpose {
        case .complete: "Concluir treino"
        case .skip: "Marcar como não feito"
        case .edit: "Salvar"
        }
    }

    private func section<Content: View>(_ title: String, footer: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            content()
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(Palette.mutedInk)
            }
        }
    }
}

/// Grade 1–10; tocar de novo no valor escolhido limpa a seleção.
private struct EffortPicker: View {
    @Binding var value: Int?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Linhas de 5 números; nos tamanhos de acessibilidade, linhas de 4 para o "10" caber.
    private var rows: [ClosedRange<Int>] {
        dynamicTypeSize.isAccessibilitySize ? [1...4, 5...8, 9...10] : [1...5, 6...10]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(rows, id: \.lowerBound) { row in
                    GridRow {
                        ForEach(Array(row), id: \.self) { number in
                            Button {
                                value = value == number ? nil : number
                            } label: {
                                Text("\(number)")
                                    .font(.headline)
                                    .monospacedDigit()
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .foregroundStyle(value == number ? Palette.onSun : Palette.ink)
                                    .background(
                                        value == number ? AnyShapeStyle(Palette.sunGradient) : AnyShapeStyle(Palette.surface),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(number), \(EffortScale.label(number))")
                            .accessibilityAddTraits(value == number ? .isSelected : [])
                        }
                    }
                }
            }
            Text(value.map { "\($0) · \(EffortScale.label($0))" } ?? "Sem registro")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(value == nil ? Palette.mutedInk : Palette.accentText)
                .animation(.smooth, value: value)
        }
        .sensoryFeedback(.selection, trigger: value)
    }
}

/// Liga/desliga a dor em um local; quando ligada, mostra a escala 0–10.
private struct PainRow: View {
    let title: String
    @Binding var value: Int?

    private var isOn: Binding<Bool> {
        // Começa em 1 ("Leve"): um valor que, sozinho, não dispara nenhuma regra de adaptação.
        Binding(get: { value != nil }, set: { value = $0 ? (value ?? 1) : nil })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: isOn.animation(.smooth)) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.ink)
            }
            .tint(Palette.sun)

            if let current = value {
                VStack(alignment: .leading, spacing: 4) {
                    Slider(
                        value: Binding(get: { Double(current) }, set: { value = Int($0.rounded()) }),
                        in: Double(PainScale.range.lowerBound)...Double(PainScale.range.upperBound),
                        step: 1
                    ) {
                        Text("Dor no \(title.lowercased())")
                    } minimumValueLabel: {
                        Text("0").font(.caption).foregroundStyle(Palette.mutedInk)
                    } maximumValueLabel: {
                        Text("10").font(.caption).foregroundStyle(Palette.mutedInk)
                    }
                    .tint(painColor(current))
                    .accessibilityValue("\(current) de 10, \(PainScale.label(current))")

                    Text("\(current)/10 · \(PainScale.label(current))")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(painColor(current))
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(14)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func painColor(_ value: Int) -> Color {
        value <= 2 ? Palette.doneText : (value <= 5 ? Palette.accentText : Palette.missedText)
    }
}

private struct ConditionToggle: View {
    let title: String
    let systemImage: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(isOn ? Palette.onSun : Palette.ink)
                .background(
                    isOn ? AnyShapeStyle(Palette.sunGradient) : AnyShapeStyle(Palette.surface),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? "Ativado" : "Desativado")
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

/// Chips com o registro do treino, para o card do dia e o detalhe da sessão.
struct ReportSummaryView: View {
    let report: RunReport

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chips }
            VStack(alignment: .leading, spacing: 6) { chips }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Registro: \(report.spokenSummary)")
    }

    private var chips: some View {
        ForEach(report.summary, id: \.self) { item in
            Chip(text: item.text, foreground: color(item).fg, background: color(item).bg)
        }
    }

    private func color(_ item: ReportItem) -> (fg: Color, bg: Color) {
        switch item.kind {
        case .pain: (Palette.missedText, Palette.missedSoft)
        case .effort, .condition: (Palette.accentText, Palette.tint)
        }
    }
}

/// No card do dia: os chips do registro (toque para editar) ou um convite para registrar.
struct ReportCallout: View {
    let entry: ScheduledSession
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            if entry.report.isEmpty {
                Label("Registrar como foi", systemImage: "square.and.pencil")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.accentText)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    ReportSummaryView(report: entry.report)
                    Spacer(minLength: 0)
                    Image(systemName: "pencil")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.mutedInk)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Editar o registro do treino")
    }
}

#Preview("Concluir") {
    let plan = TrainingPlan.bundled
    let week = plan.weeks[0]
    let entry = ScheduledSession(session: week.sessions[0], week: week, phase: plan.phases[0],
                                 date: .now, plannedDate: .now, status: .pending)
    RunReportSheet(request: ReportRequest(entry: entry, purpose: .complete)) { _ in }
}
