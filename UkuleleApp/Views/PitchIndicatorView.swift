import SwiftUI

/// A circular indicator that shows pitch detection state and results.
struct PitchIndicatorView: View {
    @EnvironmentObject var drillSession: DrillSession
    @EnvironmentObject var audioEngine: AudioEngine

    // MARK: - Computed Properties

    /// The color of the circle border based on the current state.
    private var circleColor: Color {
        switch drillSession.state {
        case .showingResult:
            if let result = drillSession.lastResult {
                return result.isCorrect ? .green : .red
            }
            return .gray
        default:
            return .gray
        }
    }

    var body: some View {
        ZStack {
            // Background circle with stroke border
            Circle()
                .strokeBorder(circleColor, lineWidth: 3)
                .frame(width: 120, height: 120)

            // Inner content based on state
            innerContent
        }
        .animation(.easeInOut(duration: 0.3), value: drillSession.state)
    }

    // MARK: - Inner Content

    @ViewBuilder
    private var innerContent: some View {
        switch drillSession.state {
        case .idle:
            // Nothing to show when idle
            EmptyView()

        case .prompting:
            Text("Get ready...")
                .font(.caption)
                .foregroundStyle(.secondary)

        case .listening:
            listeningContent

        case .evaluating:
            Text("Checking...")
                .font(.callout)
                .foregroundStyle(.secondary)

        case .showingResult:
            resultContent
        }
    }

    // MARK: - Listening Content

    /// Shown while the app is listening for pitch input.
    private var listeningContent: some View {
        VStack(spacing: 6) {
            Text("\u{1F3A4} Listening...")
                .font(.callout)
                .foregroundStyle(.secondary)

            // Show cents offset when a frequency is detected
            if let frequency = audioEngine.detectedFrequency,
               audioEngine.confidence > 0.5 {
                let (_, centsOff) = MusicTheory.nearestNote(toFrequency: frequency)
                centsOffLabel(centsOff: centsOff)
            }
        }
    }

    // MARK: - Result Content

    /// Shown after the pitch has been evaluated.
    @ViewBuilder
    private var resultContent: some View {
        if let result = drillSession.lastResult {
            if result.isCorrect {
                // Correct answer
                Text("\u{2713}")
                    .font(.system(size: 48, weight: .bold))
                    .foregroundStyle(.green)
            } else {
                // Incorrect answer
                VStack(spacing: 6) {
                    Text("\u{2717}")
                        .font(.system(size: 48, weight: .bold))
                        .foregroundStyle(.red)

                    if let detected = result.detectedNote {
                        Text("Heard: \(detected.displayName)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Cents Offset Label

    /// Displays how many cents sharp or flat the detected pitch is.
    private func centsOffLabel(centsOff: Double) -> some View {
        let absCents = Int(abs(centsOff))

        let arrow: String
        let direction: String

        if centsOff > 2 {
            arrow = "\u{25B2}"   // up arrow
            direction = "sharp"
        } else if centsOff < -2 {
            arrow = "\u{25BC}"   // down arrow
            direction = "flat"
        } else {
            arrow = ""
            direction = "in tune"
        }

        return Text("\(arrow) \(absCents)\u{00A2} \(direction)")
            .font(.caption2)
            .foregroundStyle(.secondary)
    }
}

#Preview {
    PitchIndicatorView()
        .environmentObject(AudioEngine())
        .environmentObject(
            DrillSession(audioEngine: AudioEngine(), statsStore: StatsStore())
        )
        .preferredColorScheme(.dark)
        .frame(width: 200, height: 200)
}
