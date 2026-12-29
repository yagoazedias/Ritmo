import SwiftData
import SwiftUI

struct EvolutionScreen: View {
    @Environment(\.trainingPlan) private var plan
    @Query private var records: [TrainingRecord]
    @Query private var adjustments: [PlanAdjustment]
    @State private var expandedWeeks: Set<Int> = []

    var body: some View {
        let schedule = ProgramSchedule(plan: plan, records: records, adjustments: adjustments)
        let today = Date.now
        let currentWeek = currentWeekNumber(schedule, today: today)

        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Evolução")
                        .font(.largeTitle.weight(.heavy))
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 8)

                    PhaseHeroCard(schedule: schedule, currentWeek: currentWeek, today: today)

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(plan.phases.enumerated()), id: \.element.id) { index, phase in
                            PhaseHeader(phase: phase, number: index + 1)

                            ForEach(phase.weeks) { week in
                                WeekRow(
                                    week: week,
                                    phase: phase,
                                    entries: schedule.entries(inWeek: week.weekNumber),
                                    schedule: schedule,
                                    status: schedule.status(ofWeek: week.weekNumber, today: today),
                                    today: today,
                                    isExpanded: expandedWeeks.contains(week.weekNumber)
                                ) {
                                    toggle(week.weekNumber)
                                }
                                .id(week.weekNumber)
                            }
                        }
                    }
                    .background(alignment: .topLeading) {
                        DashedTimeline()
                            .padding(.leading, 33)
                            .padding(.vertical, 40)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(RitmoBackground())
            .task {
                expandedWeeks.insert(currentWeek)
                // Espera o primeiro layout para posicionar na semana atual.
                try? await Task.sleep(for: .milliseconds(60))
                proxy.scrollTo(currentWeek, anchor: .center)
            }
        }
    }

    private func currentWeekNumber(_ schedule: ProgramSchedule, today: Date) -> Int {
        if let week = schedule.weekNumber(containing: today) { return week }
        return today < schedule.startDate ? 1 : plan.totalWeeks
    }

    private func toggle(_ week: Int) {
        withAnimation(.ritmoSpring) {
            if expandedWeeks.contains(week) {
                expandedWeeks.remove(week)
            } else {
                expandedWeeks.insert(week)
            }
        }
    }
}

// MARK: - Destaque da fase atual

private struct PhaseHeroCard: View {
    let schedule: ProgramSchedule
    let currentWeek: Int
    let today: Date

    @State private var filled = false

    var body: some View {
        let phases = schedule.plan.phases
        let phaseIndex = phases.firstIndex { phase in phase.weeks.contains { $0.weekNumber == currentWeek } } ?? 0
        let phase = phases[phaseIndex]

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Fase \(phaseIndex + 1) de \(phases.count)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.accentText)
                    Text(phase.name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Semana \(currentWeek) de \(schedule.plan.totalWeeks)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.mutedInk)
                }
                Spacer(minLength: 0)
                SneakerIllustration(width: 140)
                    .padding(.trailing, -12)
            }
            .accessibilityElement(children: .combine)

            GeometryReader { proxy in
                let spacing: CGFloat = 4
                let available = proxy.size.width - spacing * CGFloat(max(phases.count - 1, 0))
                HStack(spacing: spacing) {
                    ForEach(phases) { phase in
                        let width = available * CGFloat(phase.weeks.count) / CGFloat(max(schedule.plan.totalWeeks, 1))
                        Capsule()
                            .fill(Palette.surface.opacity(0.9))
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(Palette.sunGradient)
                                    .frame(width: width * (filled ? progress(of: phase) : 0))
                            }
                            .clipShape(Capsule())
                            .frame(width: width)
                    }
                }
            }
            .frame(height: 10)
            .accessibilityElement()
            .accessibilityLabel("Progresso do programa")
            .accessibilityValue("\(completedWeeks) de \(schedule.plan.totalWeeks) semanas concluídas")
        }
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(
                    RadialGradient(
                        colors: [Palette.surface, Palette.tint, Palette.backgroundBottom.opacity(0.8)],
                        center: UnitPoint(x: 0.8, y: 0.1), startRadius: 0, endRadius: 360
                    )
                )
                .shadow(color: Palette.shadow.opacity(0.35), radius: 24, y: 14)
        }
        .onAppear {
            withAnimation(.spring(response: 1.2, dampingFraction: 0.85).delay(0.2)) { filled = true }
        }
    }

    private var completedWeeks: Int {
        (1...schedule.plan.totalWeeks).filter { schedule.status(ofWeek: $0, today: today) == .completed }.count
    }

    /// Fração da fase já percorrida: semanas anteriores à atual, mais meia semana para a atual.
    private func progress(of phase: TrainingPhase) -> CGFloat {
        let numbers = phase.weeks.map(\.weekNumber)
        guard !numbers.isEmpty else { return 0 }
        let passed = Double(numbers.filter { $0 < currentWeek }.count)
        let current = numbers.contains(currentWeek) ? 0.5 : 0
        return CGFloat((passed + current) / Double(numbers.count))
    }
}

// MARK: - Linha do tempo

private struct DashedTimeline: View {
    var body: some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: 0, y: proxy.size.height))
            }
            .stroke(Palette.dashedLine, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [6, 6]))
        }
        .frame(width: 2)
        .accessibilityHidden(true)
    }
}

struct PhaseHeader: View {
    let phase: TrainingPhase
    let number: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Fase \(number)".uppercased())
                .font(.caption.weight(.bold))
                .tracking(0.6)
                .foregroundStyle(Palette.accentText)
            Text(phase.name)
                .font(.headline)
                .foregroundStyle(Palette.ink)
            Text(phase.description)
                .font(.footnote)
                .foregroundStyle(Palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 68)
        .padding(.top, 12)
        .padding(.bottom, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct WeekRow: View {
    let week: TrainingWeek
    let phase: TrainingPhase
    let entries: [ScheduledSession]
    let schedule: ProgramSchedule
    let status: WeekStatus
    let today: Date
    let isExpanded: Bool
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onToggle) { summary }
                .buttonStyle(.plain)
                .accessibilityHint(isExpanded ? "Oculta os detalhes" : "Mostra os detalhes")

            if isExpanded {
                details
                    .transition(.opacity.combined(with: .offset(y: -8)))
            }
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(status == .inProgress ? Palette.surface : Palette.surface.opacity(status == .future ? 0.5 : 0.75))
                .shadow(color: status == .inProgress ? Palette.shadow.opacity(0.4) : .clear, radius: 20, y: 12)
        }
    }

    private var summary: some View {
        HStack(spacing: 12) {
            WeekBadge(number: week.weekNumber, status: status)
            VStack(alignment: .leading, spacing: 3) {
                Text("Semana \(week.weekNumber)")
                    .font(.headline)
                    .foregroundStyle(Palette.ink)
                HStack(spacing: 8) {
                    Text(status.label)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(status.color)
                    SessionDots(statuses: entries.map(\.status))
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.mutedInk)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(entries.filter { $0.status == .completed }.count) de \(entries.count) treinos concluídos")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(week.focus ?? phase.description)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.ink)
                if let description = week.description {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(Palette.mutedInk)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            if let first = week.sessions.first, week.sessions.allSatisfy({ $0.hasSameStructure(as: first) }) {
                SessionInstructionsView(session: first, phase: phase)
            } else {
                ForEach(week.sessions) { session in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Treino \(session.sessionNumber)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.ink)
                        SessionInstructionsView(session: session, phase: phase)
                    }
                }
            }

            VStack(spacing: 8) {
                ForEach(entries) { entry in
                    let state = schedule.state(of: entry, today: today)
                    HStack(spacing: 10) {
                        StateMark(state: state, size: 20)
                        Text("Treino \(entry.session.sessionNumber)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.ink)
                        if entry.isRepeat {
                            Chip(text: "Repetição")
                        }
                        Spacer()
                        Text(entry.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(.ptBR)))
                            .font(.subheadline)
                            .foregroundStyle(Palette.mutedInk)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Treino \(entry.session.sessionNumber)\(entry.isRepeat ? ", repetição" : ""), \(entry.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.ptBR))), \(state.label)")
                }
            }
        }
        .padding(.leading, 56)
        .padding(.trailing, 4)
        .padding(.bottom, 4)
    }
}

/// Selo da semana: verde com visto se concluída, amarelo pulsando se em andamento.
private struct WeekBadge: View {
    let number: Int
    let status: WeekStatus

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }

    var body: some View {
        ZStack {
            switch status {
            case .completed:
                shape.fill(LinearGradient(colors: [Color(hex: 0x5BD892), Color(hex: 0x26A862)], startPoint: .top, endPoint: .bottom))
                Image(systemName: "checkmark").font(.headline).foregroundStyle(.white)
            case .inProgress:
                shape.fill(Palette.sun.opacity(0.35))
                    .scaleEffect(pulsing ? 1.35 : 1)
                    .opacity(pulsing ? 0 : 1)
                shape.fill(Palette.sunGradient)
                Text("\(number)").font(.headline).foregroundStyle(Palette.onSun)
            case .incomplete:
                shape.fill(Palette.missedSoft)
                Text("\(number)").font(.headline).foregroundStyle(Palette.missedText)
            case .future:
                shape.fill(Palette.surface)
                shape.strokeBorder(Palette.line, lineWidth: 2)
                Text("\(number)").font(.headline).foregroundStyle(Palette.mutedInk)
            }
        }
        .frame(width: 44, height: 44)
        .onAppear {
            guard status == .inProgress, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulsing = true }
        }
        .accessibilityHidden(true)
    }
}

#Preview("Com registros") {
    EvolutionScreen()
        .modelContainer(PreviewData.container())
        .environment(\.locale, .ptBR)
}

#Preview("Sem registros, escuro") {
    EvolutionScreen()
        .modelContainer(PreviewData.container(seeded: false))
        .environment(\.locale, .ptBR)
        .preferredColorScheme(.dark)
}
