import SwiftUI

/// Ações de um dia sem treino do plano (ou com corridas livres).
enum DayAction {
    /// Traz o próximo treino do plano para este dia de descanso.
    case bringForward
    case addExtraRun
    case removeExtraRun(String)
}

/// Cartão do dia escolhido no calendário: os treinos do dia com as ações principais,
/// ou o descanso com o próximo treino; e as corridas livres do dia.
struct DayDetailCard: View {
    let day: Date
    let schedule: ProgramSchedule
    let today: Date
    let celebration: Int
    let onAction: (ScheduledSession, SessionAction) -> Void
    let onMore: (ScheduledSession) -> Void
    let onSelectDay: (Date) -> Void
    var onDayAction: (DayAction) -> Void = { _ in }

    var body: some View {
        let entries = schedule.entries(on: day)
        VStack(spacing: 16) {
            if entries.isEmpty {
                RestCard(day: day, schedule: schedule, today: today, onSelectDay: onSelectDay, onDayAction: onDayAction)
            } else {
                ForEach(entries) { entry in
                    SessionCard(
                        entry: entry,
                        schedule: schedule,
                        today: today,
                        celebration: celebration,
                        onAction: { onAction(entry, $0) },
                        onMore: { onMore(entry) }
                    )
                }
            }
            ForEach(schedule.extraRuns(on: day)) { run in
                ExtraRunCard(run: run) { onDayAction(.removeExtraRun(run.id)) }
            }
        }
    }
}

// MARK: - Treino

struct SessionCard: View {
    let entry: ScheduledSession
    let schedule: ProgramSchedule
    let today: Date
    let celebration: Int
    let onAction: (SessionAction) -> Void
    let onMore: () -> Void

    private var state: DayState { schedule.state(of: entry, today: today) }
    private var isFuture: Bool { schedule.isFuture(entry, today: today) }
    private var isToday: Bool { schedule.calendar.isDate(entry.date, inSameDayAs: today) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 4) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Chip(text: chipText, foreground: chipColors.fg, background: chipColors.bg)
                        if let duration = entry.session.shortDurationText {
                            Chip(text: duration, foreground: Palette.secondaryInk, background: Palette.tint)
                        }
                        if entry.isRepeat {
                            Chip(text: "Repetição", foreground: Palette.secondaryInk, background: Palette.tint)
                        }
                    }
                    Text("Treino \(entry.session.sessionNumber) de \(entry.week.sessions.count)")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Palette.ink)
                    Text(subtitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.mutedInk)
                    if entry.isRescheduled {
                        Label(
                            "Reagendado de \(entry.plannedDate.formatted(.dateTime.day().month(.abbreviated).locale(.ptBR)))",
                            systemImage: "arrow.uturn.forward"
                        )
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Palette.mutedInk)
                    }
                }
                .accessibilityElement(children: .combine)

                Spacer(minLength: 0)

                SneakerIllustration(width: 128, hopTrigger: celebration)
                    .padding(.trailing, -10)
                    .padding(.top, -6)
            }

            if entry.status != .pending {
                ReportCallout(entry: entry) { onAction(.editReport) }
            }

            SessionInstructionsView(session: entry.session, phase: entry.phase)

            actions

            if isFuture {
                Text("Treinos futuros não podem ser registrados.")
                    .font(.footnote)
                    .foregroundStyle(Palette.mutedInk)
            }
        }
        .padding(20)
        .cardBackground(cornerRadius: 32)
        .animation(.ritmoSpring, value: entry.status)
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 10) {
            switch entry.status {
            case .completed:
                Label("Concluído", systemImage: "checkmark")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Palette.done, in: Capsule())
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                    .accessibilityAddTraits(.isStaticText)
                undoButton
            case .skipped:
                Button("Concluir treino") { onAction(.complete) }
                    .buttonStyle(SunButtonStyle())
                undoButton
            case .pending:
                Button(isFuture ? "Disponível no dia" : "Concluir treino") { onAction(.complete) }
                    .buttonStyle(SunButtonStyle())
                    .disabled(isFuture)
                if !isFuture {
                    Button("Não fiz") { onAction(.skip) }
                        .buttonStyle(SoftButtonStyle())
                        .accessibilityHint(schedule.canPostpone(entry, today: today) ? "Sem dor forte, passa o treino para o próximo dia" : "")
                }
            }
            Button("Mais opções", systemImage: "ellipsis", action: onMore)
                .labelStyle(.iconOnly)
                .buttonStyle(SoftButtonStyle())
                .accessibilityHint("Reagendar ou remover o registro")
        }
    }

    private var undoButton: some View {
        Button("Remover registro", systemImage: "arrow.uturn.backward") { onAction(.remove) }
            .labelStyle(.iconOnly)
            .buttonStyle(SoftButtonStyle())
            .transition(.scale.combined(with: .opacity))
    }

    private var subtitle: String {
        let date = entry.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.ptBR)).capitalizedFirst
        return "\(date) · Semana \(entry.week.weekNumber)"
    }

    private var chipText: String {
        if state == .planned && isToday { return "Hoje" }
        return state.label
    }

    private var chipColors: (fg: Color, bg: Color) {
        switch state {
        case .completed: (Palette.doneText, Palette.doneSoft)
        case .skipped: (Palette.missedText, Palette.missedSoft)
        case .pending: (Palette.missedText, Palette.tint)
        default: (Palette.accentText, Palette.tint)
        }
    }
}

struct Chip: View {
    let text: String
    var foreground: Color = Palette.accentText
    var background: Color = Palette.tint

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(background, in: Capsule())
    }
}

// MARK: - Descanso

private struct RestCard: View {
    let day: Date
    let schedule: ProgramSchedule
    let today: Date
    let onSelectDay: (Date) -> Void
    let onDayAction: (DayAction) -> Void

    var body: some View {
        let next = nextSession
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Image(systemName: isInProgram ? "moon.stars.fill" : "flag.fill")
                    .font(.title)
                    .foregroundStyle(Palette.sun)
                    .frame(width: 64, height: 64)
                    .background(Palette.tint, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Palette.ink)
                    Text(message(next: next))
                        .font(.subheadline)
                        .foregroundStyle(Palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)

            if schedule.sessionToBringForward(to: day, today: today) != nil {
                Button {
                    onDayAction(.bringForward)
                } label: {
                    Label(isToday ? "Treinar hoje" : "Treinar neste dia", systemImage: "figure.run")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SunButtonStyle())
                .accessibilityHint("Traz o próximo treino do plano para este dia")
            }

            if canLogExtraRun {
                Button {
                    onDayAction(.addExtraRun)
                } label: {
                    Label("Registrar corrida livre", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButtonStyle(foreground: Palette.ink, fullWidth: true))
                .accessibilityHint("Uma corrida fora do plano, com duração, esforço e dor")
            }

            if let next {
                Button("Ver próximo treino") { onSelectDay(next.date) }
                    .buttonStyle(SoftButtonStyle(foreground: Palette.ink, fullWidth: true))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(cornerRadius: 32)
    }

    private var isInProgram: Bool { schedule.weekNumber(containing: day) != nil }
    private var isToday: Bool { schedule.calendar.isDate(day, inSameDayAs: today) }
    /// Corrida já feita: hoje ou antes, a partir do início do programa, uma por dia.
    private var canLogExtraRun: Bool {
        day <= schedule.calendar.startOfDay(for: today) && day >= schedule.startDate
            && schedule.extraRuns(on: day).isEmpty
    }

    private var nextSession: ScheduledSession? {
        let calendar = schedule.calendar
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day)) else { return nil }
        return schedule.nextSession(today: tomorrow)
    }

    private var title: String {
        if isInProgram { return "Dia de descanso" }
        return day < schedule.startDate ? "Antes do programa" : "Programa finalizado"
    }

    private func message(next: ScheduledSession?) -> String {
        guard let next else { return "Não há treinos pendentes depois deste dia." }
        let calendar = schedule.calendar
        let date: String
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: day), calendar.isDate(next.date, inSameDayAs: tomorrow) {
            date = "amanhã"
        } else {
            date = next.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.ptBR))
        }
        return "Próximo treino: \(date), Semana \(next.week.weekNumber) • Treino \(next.session.sessionNumber) de \(next.week.sessions.count)."
    }
}

#Preview("Treino de hoje") {
    let schedule = ProgramSchedule(plan: .bundled, records: [])
    let entry = PreviewData.entry(PreviewData.todayOrNextSessionId())
    ScrollView {
        DayDetailCard(day: entry.date, schedule: schedule, today: .now, celebration: 0,
                      onAction: { _, _ in }, onMore: { _ in }, onSelectDay: { _ in })
            .padding()
    }
    .background(RitmoBackground())
}

#Preview("A definir, escuro") {
    let schedule = ProgramSchedule(plan: .bundled, records: [])
    let entry = PreviewData.entry("w12-s1")
    ScrollView {
        DayDetailCard(day: entry.date, schedule: schedule, today: .now, celebration: 0,
                      onAction: { _, _ in }, onMore: { _ in }, onSelectDay: { _ in })
            .padding()
    }
    .background(RitmoBackground())
    .preferredColorScheme(.dark)
}
