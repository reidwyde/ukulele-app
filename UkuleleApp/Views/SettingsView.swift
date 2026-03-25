import SwiftUI

/// A sheet that lets the user adjust drill settings like fret range.
struct SettingsView: View {
    @EnvironmentObject var drillSession: DrillSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            // Title
            Text("Settings")
                .font(.title2)
                .fontWeight(.semibold)
                .padding(.top, 20)

            // Fret Range picker
            VStack(alignment: .leading, spacing: 8) {
                Text("Fret Range")
                    .font(.headline)

                Picker("Fret Range", selection: $drillSession.fretRange) {
                    ForEach(MusicTheory.fretRangeOptions, id: \.self) { range in
                        Text("\(range.lowerBound)-\(range.upperBound)")
                            .tag(range)
                    }
                }
                .pickerStyle(.segmented)
            }
            .padding(.horizontal)

            Spacer()

            // Done button
            Button("Done") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.bottom, 20)
        }
        .frame(width: 360, height: 240)
    }
}

#Preview {
    SettingsView()
        .environmentObject(
            DrillSession(audioEngine: AudioEngine(), statsStore: StatsStore())
        )
        .preferredColorScheme(.dark)
}
