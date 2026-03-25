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
        .onAppear {
            audioEngine.requestPermission()
            // Start listening immediately so the tuner display is always live.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if audioEngine.permissionGranted {
                    audioEngine.startListening()
                }
            }
        }
        .onChange(of: audioEngine.permissionGranted) { granted in
            if granted {
                audioEngine.startListening()
            }
        }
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

            // Live tuner always visible
            PitchIndicatorView()
                .padding(.vertical, 12)

            Button("Start Practice") {
                drillSession.start()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Spacer()

            noiseFloorSlider
                .padding(.bottom, 8)

            stringReference
                .padding(.bottom, 12)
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

                // String info only (no fret — that's what we're drilling)
                Text(prompt.stringLabel)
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
                .padding(.bottom, 12)

            noiseFloorSlider
                .padding(.bottom, 8)

            stringReference
                .padding(.bottom, 12)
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

    // MARK: - Noise Floor Slider

    private var noiseFloorSlider: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Text("Noise")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                // Slider: log scale from 0.00001 to 0.1
                Slider(
                    value: Binding(
                        get: { Double(log10(audioEngine.noiseFloor)) },
                        set: { audioEngine.noiseFloor = Float(pow(10, $0)) }
                    ),
                    in: -5 ... -1
                )
                .frame(width: 140)

                // Live RMS level indicator
                let rmsDisplay = audioEngine.currentRMS
                let barWidth = min(1.0, CGFloat(rmsDisplay / 0.05)) * 60
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(width: 60, height: 6)
                        .cornerRadius(3)
                    Rectangle()
                        .fill(rmsDisplay > audioEngine.noiseFloor ? Color.green : Color.gray.opacity(0.4))
                        .frame(width: barWidth, height: 6)
                        .cornerRadius(3)
                }

                Text(String(format: "%.4f", audioEngine.noiseFloor))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .frame(width: 45, alignment: .trailing)
            }
        }
    }

    // MARK: - String Reference

    /// Small reference showing which string is which note.
    private var stringReference: some View {
        HStack(spacing: 16) {
            Text("4th: G")
            Text("3rd: C")
            Text("2nd: E")
            Text("1st: A")
        }
        .font(.caption2.monospaced())
        .foregroundStyle(.tertiary)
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
