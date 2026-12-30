import SwiftData
import SwiftUI

enum SessionAction {
    case complete
    case skip
    case remove
    case reschedule(Date)
    /// Falta avisada: passa o treino para o dia seguinte e reorganiza os próximos.
    case postpone
    /// Abre a folha para registrar ou editar o que aconteceu no treino.
    case editReport
}

/// Bottom sheet com os treinos selecionados. Identifica as sessões pelo id,
/// para continuar exibindo o treino mesmo após um reagendamento.
struct SessionSheet: View {
    let sessionIds: [String]

    @Environment(\.trainingPlan) private var plan
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var records: [TrainingRecord]
    @Query private var adjustments: [PlanAdjustment]
    @State private var reportRequest: ReportRequest?

    var body: some View {
        let schedule = ProgramSchedule(plan: plan, records: records, adjustments: adjustments)
        let entries = sessionIds.compactMap(schedule.entry(id:))

        NavigationStack {
            ScrollView {
                VStack(spacing: 40) {
                    ForEach(entries) { entry in
                        SessionDetailView(entry: entry, schedule: schedule, today: .now) { action in
                            perform(action, on: entry, schedule: schedule, dismissAfterResult: entries.count == 1)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(RitmoBackground())
            .navigationTitle("Treino")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                        .fontWeight(.semibold)
                        .tint(Palette.accentText)
                }
            }
            .sheet(item: $reportRequest) { request in
                RunReportSheet(request: request) { report in
                    save(report, for: request, dismissAfterResult: entries.count == 1)
                }
                .presentationCornerRadius(32)
            }
        }
    }

    private func save(_ report: RunReport, for request: ReportRequest, dismissAfterResult: Bool) {
        let schedule = ProgramSchedule(plan: plan, records: records, adjustments: adjustments)
        let recorder = TrainingRecorder(context: context, schedule: schedule)
        do {
            switch request.purpose {
            case .complete: try recorder.complete(request.entry, report: report)
            case .skip: try recorder.skip(request.entry, report: report)
            case .edit: try recorder.updateReport(report, for: request.entry)
            }
            try PlanAdaptationService(context: context, plan: plan).run()
            if dismissAfterResult, request.purpose != .edit { dismiss() }
        } catch {
            assertionFailure("Falha ao registrar treino: \(error)")
        }
    }

    private func perform(_ action: SessionAction, on entry: ScheduledSession, schedule: ProgramSchedule, dismissAfterResult: Bool) {
        let recorder = TrainingRecorder(context: context, schedule: schedule)
        do {
            switch action {
            case .complete:
                reportRequest = ReportRequest(entry: entry, purpose: .complete)
            case .skip:
                reportRequest = ReportRequest(entry: entry, purpose: .skip)
            case .editReport:
                reportRequest = ReportRequest(entry: entry, purpose: .edit)
            case .remove:
                try recorder.removeRecord(for: entry)
            case .reschedule(let date):
                try recorder.reschedule(entry, to: date)
            case .postpone:
                try recorder.postpone(entry)
            }
        } catch {
            assertionFailure("Falha ao registrar treino: \(error)")
        }
    }
}

struct SessionDetailView: View {
    let entry: ScheduledSession
    let schedule: ProgramSchedule
    let today: Date
    let onAction: (SessionAction) -> Void

    private var isFuture: Bool { schedule.isFuture(entry, today: today) }
    private var state: DayState { schedule.state(of: entry, today: today) }
    private var hasRecord: Bool { entry.status != .pending || entry.isRescheduled }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text(entry.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.ptBR)).capitalizedFirst)
                    .font(.title2.bold())
                    .foregroundStyle(Palette.ink)
                Text("Semana \(entry.week.weekNumber) • Treino \(entry.session.sessionNumber) de \(entry.week.sessions.count)\(entry.isRepeat ? " • repetição" : "")")
                    .font(.headline)
                    .foregroundStyle(Palette.secondaryInk)
                Text(entry.phase.name)
                    .font(.subheadline)
                    .foregroundStyle(Palette.mutedInk)
            }

            HStack(spacing: 12) {
                Label(state.label, systemImage: state.symbol ?? "circle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(state.color)
                if entry.isRescheduled {
                    Label(
                        "Reagendado de \(entry.plannedDate.formatted(.dateTime.day().month(.abbreviated).locale(.ptBR)))",
                        systemImage: "arrow.uturn.forward"
                    )
                    .font(.subheadline)
                    .foregroundStyle(Palette.mutedInk)
                }
            }

            if entry.status != .pending {
                ReportCallout(entry: entry) { onAction(.editReport) }
            }

            SessionInstructionsView(session: entry.session, phase: entry.phase)

            VStack(spacing: 12) {
                Button { onAction(.complete) } label: {
                    Label("Concluir treino", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SunButtonStyle())
                .disabled(isFuture || entry.status == .completed)

                if schedule.canPostpone(entry, today: today) {
                    Button { onAction(.postpone) } label: {
                        Label(schedule.postponeTitle(for: entry, today: today), systemImage: "arrow.turn.down.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SoftButtonStyle(foreground: Palette.ink, fullWidth: true))
                    .accessibilityHint(PostponeNote.text)
                }

                Button { onAction(.skip) } label: {
                    Label("Não realizei o treino", systemImage: "xmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButtonStyle(foreground: Palette.missedText, background: Palette.missedSoft, fullWidth: true))
                .disabled(isFuture || entry.status == .skipped)

                Button("Remover registro", role: .destructive) { onAction(.remove) }
                    .font(.subheadline.weight(.semibold))
                    .tint(Palette.missedText)
                    .disabled(!hasRecord)
                    .padding(.top, 4)

                if isFuture {
                    Text("Treinos futuros não podem ser registrados.")
                        .font(.footnote)
                        .foregroundStyle(Palette.mutedInk)
                }
                if schedule.canPostpone(entry, today: today) {
                    PostponeNote()
                }
            }

            DatePicker(
                "Reagendar para",
                selection: Binding(get: { entry.date }, set: { onAction(.reschedule($0)) }),
                displayedComponents: .date
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.ink)
            .tint(Palette.accentText)
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .sensoryFeedback(.selection, trigger: entry.date)
        }
        .animation(.smooth, value: entry)
    }
}

#Preview("Hoje, pendente") {
    Text("Calendário")
        .sheet(isPresented: .constant(true)) {
            SessionSheet(sessionIds: [PreviewData.todayOrNextSessionId()])
                .presentationDetents([.medium, .large])
        }
        .modelContainer(PreviewData.container(seeded: false))
        .environment(\.locale, .ptBR)
}

#Preview("Concluído") {
    SessionSheet(sessionIds: ["w01-s1"])
        .modelContainer(PreviewData.container())
        .environment(\.locale, .ptBR)
}

#Preview("Futuro") {
    SessionSheet(sessionIds: ["w20-s3"])
        .modelContainer(PreviewData.container())
        .environment(\.locale, .ptBR)
}

/// Explica o que acontece com o resto do plano quando um treino é adiado.
struct PostponeNote: View {
    static let text = "Os próximos treinos se reorganizam sozinhos, sempre com um dia de descanso entre eles."

    var body: some View {
        Text(Self.text)
            .font(.footnote)
            .foregroundStyle(Palette.mutedInk)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }
}
