import SwiftUI

/// The main practice screen where users play notes on their ukulele.
struct DrillView: View {
    @EnvironmentObject var drillSession: DrillSession
    @EnvironmentObject var audioEngine: AudioEngine

    var body: some View {
        Group {
            if !audioEngine.permissionGranted {
                microphonePermissionView
            } else if drillSession.state == .idle {
                idleView
            } else {
                practiceView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Microphone Permission

    /// Shown when the app does not yet have microphone access.
    private var microphonePermissionView: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "mic.slash")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)

            Text("Microphone Access Required")
                .font(.title2)

            Text("This app needs your microphone to hear the notes you play.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)

            Button("Grant Microphone Access") {
                audioEngine.requestPermission()
            }
            .buttonStyle(.borderedProminent)

            Spacer()
        }
        .padding()
    }

    // MARK: - Idle View

    /// Shown when no session is active.
    private var idleView: some View {
        VStack(spacing: 20) {
            Spacer()

            Text("Ukulele Note Drill")
                .font(.title)
                .fontWeight(.semibold)

            Text("Practice finding notes on the fretboard")
                .font(.body)
                .foregroundStyle(.secondary)

            Button("Start Practice") {
                drillSession.start()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Spacer()
        }
        .padding()
    }

    // MARK: - Practice View

    /// Active drill session layout with note prompt, pitch indicator, and controls.
    private var practiceView: some View {
        VStack(spacing: 0) {
            Spacer()

            // Instruction label
            Text("PLAY THIS NOTE")
                .font(.caption)
                .fontWeight(.medium)
                .tracking(2)
                .foregroundStyle(.secondary)
                .padding(.bottom, 12)

            // Large note display
            if let prompt = drillSession.currentPrompt {
                Text(prompt.note.displayName)
                    .font(.system(size: 96, weight: .bold, design: .rounded))
                    .padding(.bottom, 4)

                // String and fret info
                Text("\(prompt.stringLabel) \u{2022} \(prompt.fretLabel)")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 32)
            }

            // Pitch indicator circle
            PitchIndicatorView()
                .padding(.bottom, 32)

            Spacer()

            // Stats bar
            statsBar
                .padding(.bottom, 16)

            // Bottom toolbar
            bottomToolbar
                .padding(.bottom, 16)
        }
        .padding(.horizontal)
    }

    // MARK: - Stats Bar

    /// Shows correct/incorrect counts and accuracy percentage.
    private var statsBar: some View {
        let incorrect = drillSession.totalAttempted - drillSession.correctCount

        return HStack(spacing: 20) {
            Label("\(drillSession.correctCount)", systemImage: "checkmark")
                .foregroundStyle(.green)

            Label("\(incorrect)", systemImage: "xmark")
                .foregroundStyle(.red)

            Text(String(format: "%.0f%%", drillSession.accuracyPercentage))
                .foregroundStyle(.secondary)
        }
        .font(.body.monospacedDigit())
    }

    // MARK: - Bottom Toolbar

    /// Skip, fret range display, and End Session controls.
    private var bottomToolbar: some View {
        HStack {
            Button("Skip") {
                drillSession.skip()
            }
            .buttonStyle(.bordered)

            Spacer()

            Text("Frets \(drillSession.fretRange.lowerBound)-\(drillSession.fretRange.upperBound)")
                .font(.caption)
                .foregroundStyle(.tertiary)

            Spacer()

            Button("End Session") {
                drillSession.endSession()
            }
            .buttonStyle(.bordered)
            .tint(.red)
        }
    }
}

#Preview {
    DrillView()
        .environmentObject(AudioEngine())
        .environmentObject(StatsStore())
        .environmentObject(
            DrillSession(audioEngine: AudioEngine(), statsStore: StatsStore())
        )
        .preferredColorScheme(.dark)
}
