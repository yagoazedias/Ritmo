import SwiftUI

/// Aviso de ajuste automático do plano, com o motivo e as ações "Entendi" e "Desfazer".
/// Para a pausa por dor, mostra a recomendação e o botão de retomada no lugar do "Desfazer".
struct AdjustmentBanner: View {
    let adjustment: PlanAdjustment
    /// Falso quando desfazer apagaria treinos já registrados nas repetições.
    let canUndo: Bool
    let onAcknowledge: () -> Void
    let onUndo: () -> Void
    let onConfirmPainFree: () -> Void

    private var spec: AdjustmentSpec { adjustment.spec }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: symbol)
                    .font(.headline)
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Palette.ink)
                    Text(spec.reason)
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)

            if spec.isAwaitingConfirmation {
                Text("O Ritmo não substitui avaliação médica. Volte só quando correr não doer.")
                    .font(.footnote)
                    .foregroundStyle(Palette.mutedInk)
                Button("Estou sem dor, retomar", action: onConfirmPainFree)
                    .buttonStyle(SunButtonStyle())
            } else {
                HStack(spacing: 10) {
                    Button("Entendi", action: onAcknowledge)
                        .buttonStyle(SunButtonStyle())
                    if canUndo {
                        Button("Desfazer", action: onUndo)
                            .buttonStyle(SoftButtonStyle())
                            .accessibilityHint("Volta o plano para como estava antes deste ajuste")
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(cornerRadius: 28)
    }

    private var title: String {
        spec.isAwaitingConfirmation ? "Plano pausado" : "Plano ajustado"
    }

    private var symbol: String {
        switch spec.rule {
        case .painHold, .painRollback: "bandage.fill"
        case .painPause: "pause.circle.fill"
        case .missedSessions: "calendar.badge.clock"
        case .highEffort: "heart.text.square.fill"
        }
    }

    private var tint: Color {
        switch spec.rule {
        case .painHold, .painRollback, .painPause: Palette.missedText
        case .missedSessions, .highEffort: Palette.accentText
        }
    }
}

extension Array where Element == PlanAdjustment {
    /// O que mostrar no topo do calendário: uma pausa aguardando confirmação tem prioridade;
    /// senão, o ajuste mais recente ainda não visto.
    var bannerAdjustment: PlanAdjustment? {
        if let pause = first(where: { $0.spec.isAwaitingConfirmation }) { return pause }
        return filter { !$0.isUndone && !$0.isAcknowledged }.max { $0.createdAt < $1.createdAt }
    }
}
