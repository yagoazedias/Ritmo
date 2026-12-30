import SwiftUI

@main
struct RitmoWatchApp: App {
    init() {
        WatchStore.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

private struct RootView: View {
    @Bindable private var store = WatchStore.shared

    var body: some View {
        NavigationStack {
            WorkoutListView()
                .navigationDestination(isPresented: $store.isShowingTimer) {
                    TimerView()
                }
        }
    }
}

/// Cores do relógio, alinhadas à paleta Céu do iPhone (o relógio é sempre escuro).
enum WatchPalette {
    static let indigo = Color(red: 0x8E / 255, green: 0x9C / 255, blue: 0xFF / 255)
    static let sky = Color(red: 0x9F / 255, green: 0xD8 / 255, blue: 0xFF / 255)
    static let rose = Color(red: 0xFF / 255, green: 0x7D / 255, blue: 0x9C / 255)
    static let calm = Color(red: 0xC0 / 255, green: 0xCB / 255, blue: 0xFF / 255)
}

extension WatchWorkout.Segment.Kind {
    var color: Color {
        switch self {
        case .run: WatchPalette.indigo
        case .hardRun: WatchPalette.rose
        case .walk, .recovery: WatchPalette.sky
        case .warmup, .cooldown: WatchPalette.calm
        }
    }

    var symbol: String {
        switch self {
        case .run, .hardRun: "figure.run"
        case .walk, .warmup, .cooldown: "figure.walk"
        case .recovery: "figure.run.circle"
        }
    }
}
