# Ritmo

[![Tests](https://github.com/yagoazedias/Ritmo/actions/workflows/tests.yml/badge.svg?branch=develop)](https://github.com/yagoazedias/Ritmo/actions/workflows/tests.yml)

App iOS para acompanhar um plano de treino de corrida, semana a semana: do primeiro trote até correr **5 km a 13 km/h** em 24 semanas.

## Funcionalidades

- **Calendário** — visão do mês e da semana com o status de cada treino; toque num dia para ver o detalhe.
- **Registro de sessões** — marque um treino como concluído, pulado, ou reagende para outra data.
- **Evolução** — progresso por fase e por semana ao longo do programa.
- Tema claro e escuro, interface em português.

## O plano

O programa fica em [`Ritmo/Resources/training-plan.json`](Ritmo/Resources/training-plan.json) e é dividido em cinco fases:

1. Adaptação ao impacto
2. Desenvolvimento da corrida contínua
3. Desenvolvimento aeróbico
4. Desenvolvimento de velocidade
5. Preparação específica

Os registros do usuário ficam no aparelho (SwiftData) e se ligam ao plano só pelo id da sessão, então dá para editar o JSON sem perder o histórico.

## Stack

- Swift 6 · SwiftUI · SwiftData
- iOS 18+
- Testes com Swift Testing em `RitmoTests/`

## Rodando

1. Abra `Ritmo.xcodeproj` no Xcode.
2. Em *Signing & Capabilities*, troque o time pelo seu (e o bundle id, se precisar).
3. Rode no simulador ou num iPhone com ⌘R. Os testes rodam com ⌘U.

## Licença

[MIT](LICENSE)
