import SwiftData
import SwiftUI

enum CalendarMode: String, CaseIterable, Identifiable {
    case week = "Semana"
    case month = "Mês"
    var id: Self { self }
}

struct CalendarScreen: View {
    @Environment(\.trainingPlan) private var plan
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var records: [TrainingRecord]
    @Query private var adjustments: [PlanAdjustment]
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedDay = Calendar.ritmo.startOfDay(for: .now)
    @State private var displayedMonth = Date.now
    @State private var mode = CalendarMode.week
    @State private var sheetSelection: SessionSelection?
    @State private var celebration = 0
    @State private var showsToast = false
    @State private var reportRequest: ReportRequest?
    @State private var extraRunRequest: ExtraRunRequest?

    private let calendar = Calendar.ritmo

    var body: some View {
        let schedule = ProgramSchedule(plan: plan, records: records, adjustments: adjustments)
        let today = Date.now

        ScrollView {
            VStack(spacing: 16) {
                CalendarHeader(
                    month: focusDate,
                    schedule: schedule,
                    today: today,
                    isShowingToday: isShowingToday(today),
                    onToday: showToday,
                    onMove: move
                )

                VStack(spacing: 12) {
                    AdaptiveRow(spacing: 8, titleMinimumScale: 0.7) {
                        Text(mode == .week ? weekTitle(schedule) : "Mês")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Palette.ink)
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    } trailing: {
                        ModePicker(mode: $mode)
                    }
                    .padding(.leading, 6)

                    Group {
                        switch mode {
                        case .week:
                            WeekStrip(days: weekDays, schedule: schedule, today: today, selectedDay: $selectedDay)
                        case .month:
                            MonthCalendarView(
                                month: displayedMonth,
                                schedule: schedule,
                                today: today,
                                selectedDay: selectedDay
                            ) { day in
                                withAnimation(.ritmoSpring) { selectedDay = day }
                            }
                        }
                    }
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 12)),
                        removal: .opacity
                    ))
                }
                .padding(14)
                .glassBackground()

                if let adjustment = adjustments.bannerAdjustment {
                    AdjustmentBanner(
                        adjustment: adjustment,
                        canUndo: schedule.canUndo(adjustment.spec),
                        onAcknowledge: { updateAdjustment { try $0.acknowledge(adjustment) } },
                        onUndo: { updateAdjustment { try $0.undo(adjustment) } },
                        onConfirmPainFree: { updateAdjustment { try $0.confirmPainFree(adjustment) } }
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                DayDetailCard(
                    day: selectedDay,
                    schedule: schedule,
                    today: today,
                    celebration: celebration,
                    onAction: { perform($1, on: $0, schedule: schedule) },
                    onMore: { sheetSelection = SessionSelection(sessionIds: [$0.id]) },
                    onSelectDay: { day in
                        withAnimation(.ritmoSpring) {
                            selectedDay = calendar.startOfDay(for: day)
                            displayedMonth = day
                        }
                    },
                    onDayAction: { perform($0, on: selectedDay, schedule: schedule) }
                )
                .id(selectedDay)
                .transition(.opacity.combined(with: .offset(y: 14)))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .animation(.ritmoSpring, value: mode)
            .animation(.ritmoSpring, value: selectedDay)
        }
        .scrollIndicators(.hidden)
        .background(RitmoBackground())
        .overlay(alignment: .top) {
            if showsToast {
                CompletionToast()
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .sheet(item: $sheetSelection) { selection in
            SessionSheet(sessionIds: selection.sessionIds)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
        }
        .sheet(item: $extraRunRequest) { request in
            ExtraRunSheet(request: request) { minutes, report in
                saveExtraRun(on: request.day, minutes: minutes, report: report)
            }
            .presentationCornerRadius(32)
        }
        .sheet(item: $reportRequest) { request in
            RunReportSheet(request: request) { save($0, for: request) }
                .presentationCornerRadius(32)
        }
        .task { adaptPlan() }
        // O relógio recebe os próximos treinos sempre que eles mudam.
        .onChange(of: schedule.upcomingWatchWorkouts(today: today), initial: true) { _, workouts in
            PhoneWatchBridge.shared.sync(workouts)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { adaptPlan() }
        }
        .animation(.ritmoSpring, value: adjustments.bannerAdjustment?.key)
        .onChange(of: mode) { _, newMode in
            if newMode == .month { displayedMonth = selectedDay }
        }
        .sensoryFeedback(.selection, trigger: selectedDay)
        .sensoryFeedback(trigger: ResultSummary(records)) { old, new in
            if new.completed > old.completed { return .success }
            if new.skipped > old.skipped || new.movedLater > old.movedLater { return .impact(weight: .light) }
            return nil
        }
    }

    // MARK: Datas

    /// Data usada no título: o dia escolhido na semana ou o mês exibido.
    private var focusDate: Date { mode == .week ? selectedDay : displayedMonth }

    private var weekDays: [Date] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: selectedDay)?.start else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    private func weekTitle(_ schedule: ProgramSchedule) -> String {
        if let week = schedule.weekNumber(containing: selectedDay) { return "Semana \(week)" }
        return "Semana"
    }

    private func isShowingToday(_ today: Date) -> Bool {
        switch mode {
        case .week: calendar.isDate(selectedDay, inSameDayAs: today)
        case .month: calendar.isDate(displayedMonth, equalTo: today, toGranularity: .month)
                && calendar.isDate(selectedDay, inSameDayAs: today)
        }
    }

    private func showToday() {
        withAnimation(.ritmoSpring) {
            selectedDay = calendar.startOfDay(for: .now)
            displayedMonth = .now
        }
    }

    private func move(by value: Int) {
        withAnimation(.ritmoSpring) {
            switch mode {
            case .week:
                if let day = calendar.date(byAdding: .day, value: 7 * value, to: selectedDay) {
                    selectedDay = day
                }
            case .month:
                if let month = calendar.date(byAdding: .month, value: value, to: displayedMonth) {
                    displayedMonth = month
                }
            }
        }
    }

    // MARK: Ações

    private func perform(_ action: SessionAction, on entry: ScheduledSession, schedule: ProgramSchedule) {
        let recorder = TrainingRecorder(context: context, schedule: schedule)
        do {
            switch action {
            case .complete:
                reportRequest = ReportRequest(entry: entry, purpose: .complete)
            case .skip:
                reportRequest = ReportRequest(entry: entry, purpose: .skip, canMoveToNextDay: schedule.canPostpone(entry, today: .now))
            case .editReport:
                reportRequest = ReportRequest(entry: entry, purpose: .edit)
            case .remove:
                try recorder.removeRecord(for: entry)
            case .reschedule(let date):
                try recorder.reschedule(entry, to: date)
            }
        } catch {
            assertionFailure("Falha ao registrar treino: \(error)")
        }
    }

    private func perform(_ action: DayAction, on day: Date, schedule: ProgramSchedule) {
        let recorder = TrainingRecorder(context: context, schedule: schedule)
        do {
            switch action {
            case .bringForward:
                try recorder.bringForward(to: day)
            case .addExtraRun:
                extraRunRequest = ExtraRunRequest(day: day)
            case .removeExtraRun(let id):
                try recorder.removeExtraRun(id: id)
                try PlanAdaptationService(context: context, plan: plan).run()
            }
        } catch {
            assertionFailure("Falha ao registrar: \(error)")
        }
    }

    private func saveExtraRun(on day: Date, minutes: Int, report: RunReport) {
        let schedule = ProgramSchedule(plan: plan, records: records, adjustments: adjustments)
        do {
            try TrainingRecorder(context: context, schedule: schedule).addExtraRun(on: day, minutes: minutes, report: report)
            try PlanAdaptationService(context: context, plan: plan).run()
        } catch {
            assertionFailure("Falha ao registrar corrida livre: \(error)")
        }
    }

    private func save(_ report: RunReport, for request: ReportRequest) {
        let recorder = TrainingRecorder(
            context: context,
            schedule: ProgramSchedule(plan: plan, records: records, adjustments: adjustments)
        )
        do {
            switch request.purpose {
            case .complete:
                try recorder.complete(request.entry, report: report)
                // Espera a folha sair da frente para a comemoração aparecer inteira.
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    celebrate()
                }
            case .skip:
                try recorder.markNotDone(request.entry, report: report)
            case .edit:
                try recorder.updateReport(report, for: request.entry)
            }
            adaptPlan()
        } catch {
            assertionFailure("Falha ao registrar treino: \(error)")
        }
    }

    // MARK: Adaptação do plano

    private func adaptPlan() {
        do {
            try PlanAdaptationService(context: context, plan: plan).run()
        } catch {
            assertionFailure("Falha ao adaptar o plano: \(error)")
        }
    }

    private func updateAdjustment(_ change: (PlanAdaptationService) throws -> Void) {
        do {
            try withAnimation(.ritmoSpring) { try change(PlanAdaptationService(context: context, plan: plan)) }
        } catch {
            assertionFailure("Falha ao atualizar ajuste: \(error)")
        }
    }

    private func celebrate() {
        celebration += 1
        withAnimation(.ritmoSpring) { showsToast = true }
        let current = celebration
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            guard current == celebration else { return }
            withAnimation(.smooth) { showsToast = false }
        }
    }
}

struct SessionSelection: Identifiable {
    let sessionIds: [String]
    var id: String { sessionIds.joined(separator: ",") }
}

private struct ResultSummary: Equatable {
    let completed: Int
    let skipped: Int
    /// Soma das datas dos treinos remarcados: cresce quando um treino vai para mais tarde.
    let movedLater: TimeInterval

    init(_ records: [TrainingRecord]) {
        completed = records.filter { $0.status == .completed }.count
        skipped = records.filter { $0.status == .skipped }.count
        movedLater = records.filter { $0.status == .pending }.reduce(0) { $0 + $1.scheduledDate.timeIntervalSinceReferenceDate }
    }
}

// MARK: - Cabeçalho

private struct CalendarHeader: View {
    let month: Date
    let schedule: ProgramSchedule
    let today: Date
    let isShowingToday: Bool
    let onToday: () -> Void
    let onMove: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AdaptiveRow(alignment: .bottom, spacing: 8, titleMinimumScale: 0.6) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(month.formatted(.dateTime.year().locale(.ptBR)))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.accentText)
                    Text(month.formatted(.dateTime.month(.wide).locale(.ptBR)).capitalizedFirst)
                        .font(.largeTitle.weight(.heavy))
                        .foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            } trailing: {
                HStack(spacing: 8) {
                    Button("Hoje", action: onToday)
                        .font(.subheadline.weight(.semibold))
                        // Sem efeito lado a lado (os controles recebem a largura ideal);
                        // só atua quando empilhado e ainda falta largura.
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .disabled(isShowingToday)
                    Button("Anterior", systemImage: "chevron.left") { onMove(-1) }
                        .labelStyle(.iconOnly)
                    Button("Próximo", systemImage: "chevron.right") { onMove(1) }
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(CircleButtonStyle())
            }

            Text(progressText)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Palette.mutedInk)
                .contentTransition(.numericText())
        }
        .padding(.top, 8)
    }

    private var progressText: String {
        if let week = schedule.weekNumber(containing: today) {
            let total = schedule.plan.weeks.first { $0.weekNumber == week }?.sessions.count ?? 0
            let done = schedule.completedCount(inWeek: week)
            return "Semana \(week) de \(schedule.plan.totalWeeks) · \(done) de \(total) concluídos"
        }
        if today < schedule.startDate {
            return "O programa começa em \(schedule.startDate.formatted(.dateTime.day().month(.wide).year().locale(.ptBR)))"
        }
        return "Programa finalizado"
    }
}

// MARK: - Linha adaptável

/// Título à esquerda e controles à direita. Os controles nunca são
/// comprimidos (o texto deles não quebra); quem cede espaço é o título,
/// que reduz a fonte até `titleMinimumScale`. Se nem assim couber — telas
/// estreitas, como 320pt com Zoom de Tela — ou em tamanhos de texto de
/// acessibilidade, os controles passam para uma linha própria, abaixo do título.
private struct AdaptiveRow<Leading: View, Trailing: View>: View {
    /// Alinhamento vertical lado a lado; ignorado quando empilhado.
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = 8
    /// Deve ser igual ao `minimumScaleFactor` aplicado ao título.
    var titleMinimumScale: CGFloat = 1
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        AdaptiveRowLayout(
            alignment: alignment,
            spacing: spacing,
            titleMinimumScale: titleMinimumScale,
            forcesStacked: dynamicTypeSize.isAccessibilitySize
        ) {
            leading
            trailing
        }
    }
}

/// Layout de `AdaptiveRow`: espera exatamente dois filhos (título, controles).
private struct AdaptiveRowLayout: Layout {
    var alignment: VerticalAlignment
    var spacing: CGFloat
    var titleMinimumScale: CGFloat
    var forcesStacked: Bool
    var stackedSpacing: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let width = proposal.width
        if isStacked(width: width, subviews: subviews) {
            let (leading, trailing) = stackedSizes(width: width, subviews: subviews)
            return CGSize(
                width: width ?? max(leading.width, trailing.width),
                height: leading.height + stackedSpacing + trailing.height
            )
        }
        let (leading, trailing) = inlineSizes(width: width, subviews: subviews)
        return CGSize(
            width: width ?? leading.width + spacing + trailing.width,
            height: max(leading.height, trailing.height)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        if isStacked(width: bounds.width, subviews: subviews) {
            let (leading, trailing) = stackedSizes(width: bounds.width, subviews: subviews)
            subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(leading))
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + leading.height + stackedSpacing),
                proposal: ProposedViewSize(trailing)
            )
            return
        }
        let (leading, trailing) = inlineSizes(width: bounds.width, subviews: subviews)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + yOffset(leading.height, in: bounds.height)),
            proposal: ProposedViewSize(leading)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.maxX - trailing.width, y: bounds.minY + yOffset(trailing.height, in: bounds.height)),
            proposal: ProposedViewSize(trailing)
        )
    }

    /// Empilha se o título, mesmo reduzido ao mínimo, não cabe ao lado dos controles.
    private func isStacked(width: CGFloat?, subviews: Subviews) -> Bool {
        if forcesStacked { return true }
        guard let width else { return false }
        let leadingIdeal = subviews[0].sizeThatFits(.unspecified).width
        let trailingIdeal = subviews[1].sizeThatFits(.unspecified).width
        return leadingIdeal * titleMinimumScale + spacing + trailingIdeal > width
    }

    private func inlineSizes(width: CGFloat?, subviews: Subviews) -> (CGSize, CGSize) {
        let trailing = subviews[1].sizeThatFits(.unspecified)
        let available = width.map { max(0, $0 - spacing - trailing.width) }
        let leading = subviews[0].sizeThatFits(ProposedViewSize(width: available, height: nil))
        return (leading, trailing)
    }

    private func stackedSizes(width: CGFloat?, subviews: Subviews) -> (CGSize, CGSize) {
        let proposal = ProposedViewSize(width: width, height: nil)
        return (subviews[0].sizeThatFits(proposal), subviews[1].sizeThatFits(proposal))
    }

    private func yOffset(_ height: CGFloat, in total: CGFloat) -> CGFloat {
        switch alignment {
        case .top: 0
        case .bottom: total - height
        default: (total - height) / 2
        }
    }
}

// MARK: - Seletor Semana | Mês

private struct ModePicker: View {
    @Binding var mode: CalendarMode
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(CalendarMode.allCases) { option in
                Button {
                    mode = option
                } label: {
                    Text(option.rawValue)
                        .font(.subheadline.weight(.semibold))
                        // Só atua quando empilhado e ainda falta largura.
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(mode == option ? Palette.onSegmentThumb : Palette.secondaryInk)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 34)
                        .background {
                            if mode == option {
                                Capsule()
                                    .fill(Palette.segmentThumb)
                                    .matchedGeometryEffect(id: "thumb", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == option ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Palette.surface.opacity(0.85), in: Capsule())
        .animation(.ritmoSpring, value: mode)
    }
}

// MARK: - Aviso de conclusão

private struct CompletionToast: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Palette.done, in: Circle())
            Text("Treino concluído")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.ink)
        }
        .padding(.vertical, 10)
        .padding(.leading, 10)
        .padding(.trailing, 18)
        .background {
            Capsule()
                .fill(Palette.surface)
                .shadow(color: Palette.shadow.opacity(0.5), radius: 16, y: 10)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

#Preview("Com registros") {
    CalendarScreen()
        .modelContainer(PreviewData.container())
        .environment(\.locale, .ptBR)
}

#Preview("Sem registros, escuro") {
    CalendarScreen()
        .modelContainer(PreviewData.container(seeded: false))
        .environment(\.locale, .ptBR)
        .preferredColorScheme(.dark)
}
