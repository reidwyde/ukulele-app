import SwiftUI

@main
struct UkuleleApp: App {
    @StateObject private var audioEngine = AudioEngine()
    @StateObject private var statsStore = StatsStore()

    var body: some Scene {
        WindowGroup {
            MainView(audioEngine: audioEngine, statsStore: statsStore)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 480, height: 640)
    }
}

/// Intermediate view that creates the DrillSession once audio engine and store
/// are available, avoiding @MainActor init ordering issues.
struct MainView: View {
    @ObservedObject var audioEngine: AudioEngine
    @ObservedObject var statsStore: StatsStore
    @StateObject private var drillSession: DrillSession

    init(audioEngine: AudioEngine, statsStore: StatsStore) {
        self.audioEngine = audioEngine
        self.statsStore = statsStore
        _drillSession = StateObject(wrappedValue: DrillSession(audioEngine: audioEngine, statsStore: statsStore))
    }

    var body: some View {
        ContentView()
            .environmentObject(audioEngine)
            .environmentObject(statsStore)
            .environmentObject(drillSession)
    }
}
