import SwiftUI

/// Root view that switches between Practice and History screens.
struct ContentView: View {

    // MARK: - Navigation State

    enum Tab {
        case practice
        case history
    }

    @State private var selectedTab: Tab = .practice
    @State private var showingSettings = false

    var body: some View {
        VStack(spacing: 0) {
            // Main content area
            Group {
                switch selectedTab {
                case .practice:
                    DrillView()
                case .history:
                    StatsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                // Practice tab button
                Button {
                    selectedTab = .practice
                } label: {
                    Label("Practice", systemImage: "music.note")
                }
                .help("Practice")

                // History tab button
                Button {
                    selectedTab = .history
                } label: {
                    Label("History", systemImage: "clock")
                }
                .help("History")

                Spacer()

                // Settings gear button
                Button {
                    showingSettings = true
                } label: {
                    Label("Settings", systemImage: "gear")
                }
                .help("Settings")
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AudioEngine())
        .environmentObject(StatsStore())
        .environmentObject(
            DrillSession(audioEngine: AudioEngine(), statsStore: StatsStore())
        )
}
