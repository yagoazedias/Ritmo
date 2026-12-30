import SwiftUI

/// Pedido para abrir a folha de registro: concluir, marcar como não feito ou editar um registro.
struct ReportRequest: Identifiable {
    enum Purpose { case complete, skip, edit }

    let entry: ScheduledSession
    let purpose: Purpose
    /// Para "Não fiz": se, sem dor que peça descanso, o treino pode ser remarcado.
    var canMoveToNextDay = false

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
                            EffortSlider(value: $report.effort)
                        }
                    }

                    section("Dor", footer: "Toque onde doeu e ajuste a intensidade. Dor acima de 5 é sinal para pegar leve.") {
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
        case .skip:
            return request.canMoveToNextDay
                ? "\(base). Sem dor forte, o treino passa para o próximo dia e os seguintes se reorganizam. Com dor a partir de 3, o plano se ajusta para você descansar."
                : "\(base). Se foi por dor ou pelo clima, marque aqui. É opcional."
        case .edit: return base
        }
    }

    private var saveTitle: String {
        switch request.purpose {
        case .complete: "Concluir treino"
        case .skip: request.canMoveToNextDay && !report.needsPainRest ? "Remarcar treino" : "Marcar como não feito"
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

/// Escala 1–10 em slider. O mascote aparece no primeiro toque e reage a cada nível;
/// "Limpar" volta para sem registro.
private struct EffortSlider: View {
    @Binding var value: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let range = EffortScale.range

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let current = value {
                HStack {
                    Spacer()
                    EffortMascot(effort: current)
                    Spacer()
                }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.4, anchor: .bottom).combined(with: .opacity))
            }

            VStack(alignment: .leading, spacing: 6) {
                Slider(
                    value: Binding(
                        get: { Double(value ?? 5) },
                        set: { newValue in
                            let number = Int(newValue.rounded())
                            if value == nil {
                                withAnimation(reduceMotion ? .smooth : .spring(duration: 0.45, bounce: 0.4)) { value = number }
                            } else {
                                value = number
                            }
                        }
                    ),
                    in: Double(Self.range.lowerBound)...Double(Self.range.upperBound),
                    step: 1
                ) {
                    Text("Esforço")
                } minimumValueLabel: {
                    Text("1").font(.caption).foregroundStyle(Palette.mutedInk)
                } maximumValueLabel: {
                    Text("10").font(.caption).foregroundStyle(Palette.mutedInk)
                } onEditingChanged: { editing in
                    // Tocar no controle sem arrastar registra o 5 em que ele está.
                    if editing, value == nil {
                        withAnimation(reduceMotion ? .smooth : .spring(duration: 0.45, bounce: 0.4)) { value = 5 }
                    }
                }
                .tint(value.map(color) ?? Palette.line)
                .opacity(value == nil ? 0.6 : 1)
                .accessibilityValue(value.map { "\($0) de 10, \(EffortScale.label($0))" } ?? "Sem registro")

                HStack {
                    Text(value.map { "\($0)/10 · \(EffortScale.label($0))" } ?? "Arraste para registrar")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(value.map(color) ?? Palette.mutedInk)
                        .contentTransition(.numericText())
                    Spacer()
                    if value != nil {
                        Button("Limpar") {
                            withAnimation(.smooth) { value = nil }
                        }
                        .font(.footnote.weight(.semibold))
                        .tint(Palette.accentText)
                        .accessibilityHint("Remove o registro de esforço")
                    }
                }
            }
            .padding(14)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .animation(.smooth, value: value)
        .sensoryFeedback(trigger: value) { _, new in
            guard let new else { return .selection }
            return new >= 9 ? .impact(weight: .heavy) : .selection
        }
    }

    private func color(_ value: Int) -> Color {
        value <= 6 ? Palette.accentText : Palette.missedText
    }
}

/// Dois botões ilustrados (tornozelo e joelho). Marcado, o local "se machuca" na ilustração
/// e aparece a escala 0–10 logo abaixo.
private struct PainSelector: View {
    @Binding var ankle: Int?
    @Binding var knee: Int?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 10) {
            let buttons = Group {
                PainButton(title: "Tornozelo", joint: .ankle, value: $ankle)
                PainButton(title: "Joelho", joint: .knee, value: $knee)
            }
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 10) { buttons }
            } else {
                HStack(spacing: 10) { buttons }
            }
            if ankle != nil {
                PainSlider(title: "Tornozelo", value: $ankle)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if knee != nil {
                PainSlider(title: "Joelho", value: $knee)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.smooth, value: ankle == nil)
        .animation(.smooth, value: knee == nil)
    }
}

private struct PainButton: View {
    let title: String
    let joint: InjuryIllustration.Joint
    @Binding var value: Int?

    var body: some View {
        Button {
            // Começa em 1 ("Leve"): um valor que, sozinho, não dispara nenhuma regra de adaptação.
            value = value == nil ? 1 : nil
        } label: {
            VStack(spacing: 6) {
                InjuryIllustration(joint: joint, pain: value)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(value.map { "\($0)/10 · \(PainScale.label($0))" } ?? "Sem dor")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(value.map(PainColor.of) ?? Palette.mutedInk)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder((value ?? 0) > 0 ? Palette.missedText.opacity(0.6) : Color.clear, lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dor no \(title.lowercased())")
        .accessibilityValue(value.map { "\($0) de 10, \(PainScale.label($0))" } ?? "Sem dor")
        .accessibilityAddTraits(.isToggle)
        .sensoryFeedback(trigger: value == nil) { _, isNil in isNil ? .selection : .impact(weight: .medium) }
    }
}

private struct PainSlider: View {
    let title: String
    @Binding var value: Int?

    var body: some View {
        if let current = value {
            VStack(alignment: .leading, spacing: 4) {
                Text("Dor no \(title.lowercased())")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.ink)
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
                .tint(PainColor.of(current))
                .accessibilityValue("\(current) de 10, \(PainScale.label(current))")
            }
            .padding(14)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}

private enum PainColor {
    static func of(_ value: Int) -> Color {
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
