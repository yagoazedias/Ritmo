import SwiftData
import SwiftUI

@main
struct RitmoApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [TrainingRecord.self, PlanAdjustment.self])
    }
}

extension EnvironmentValues {
    @Entry var trainingPlan: TrainingPlan = .bundled
}

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Calendário", systemImage: "calendar") {
                CalendarScreen()
            }
            Tab("Evolução", systemImage: "chart.line.uptrend.xyaxis") {
                EvolutionScreen()
            }
        }
        .tint(Palette.accentText)
        .environment(\.locale, .ptBR)
    }
}

#Preview("Claro") {
    ContentView()
        .modelContainer(PreviewData.container())
}

#Preview("Escuro") {
    ContentView()
        .modelContainer(PreviewData.container())
        .preferredColorScheme(.dark)
}
