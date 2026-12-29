import SwiftData
import SwiftUI

@main
struct RitmoApp: App {
    private let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: TrainingRecord.self, PlanAdjustment.self)
        } catch {
            fatalError("Não foi possível abrir os dados do Ritmo: \(error)")
        }
        // Nos testes o app só hospeda a suíte: sem conversa com o relógio.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            PhoneWatchBridge.shared.start(container: container)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }
}

extension EnvironmentValues {
    @Entry var trainingPlan: TrainingPlan = .bundled
}

struct ContentView: View {
    @AppStorage(AppearanceMode.storageKey) private var appearance: AppearanceMode = .defaultValue

    var body: some View {
        TabView {
            Tab("Calendário", systemImage: "calendar") {
                CalendarScreen()
            }
            Tab("Evolução", systemImage: "chart.line.uptrend.xyaxis") {
                EvolutionScreen()
            }
            Tab("Ajustes", systemImage: "gearshape") {
                SettingsScreen()
            }
        }
        .tint(Palette.accentText)
        .appearanceMode(appearance)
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
