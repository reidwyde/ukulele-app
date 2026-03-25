import SwiftUI

/// A vertical scrolling waterfall showing detected pitch over time.
/// New readings appear at the top and flow downward. The X axis represents
/// pitch (note), and the Y axis represents time flowing downward.
struct PitchIndicatorView: View {
    @EnvironmentObject var drillSession: DrillSession
    @EnvironmentObject var audioEngine: AudioEngine

    @State private var readings: [PitchReading] = []
    @State private var timer: Timer?

    private let maxReadings = 100
    private let updateInterval: TimeInterval = 0.05 // 20fps

    struct PitchReading: Identifiable {
        let id = UUID()
        let midiNumber: Double? // continuous MIDI (not rounded) for smooth line
        let confidence: Double
    }

    var body: some View {
        VStack(spacing: 8) {
            // Current detected note
            currentNoteDisplay
                .frame(height: 50)

            // Vertical waterfall
            waterfallCanvas
                .frame(height: 160)
                .background(Color.black.opacity(0.3))
                .cornerRadius(8)

            // Frequency
            frequencyLabel
        }
        .frame(width: 360)
        .onAppear { startTimer() }
        .onDisappear { stopTimer() }
    }

    // MARK: - Current Note

    private var currentNoteDisplay: some View {
        Group {
            if let freq = audioEngine.detectedFrequency, audioEngine.confidence > 0.1 {
                let (note, centsOff) = MusicTheory.nearestNote(toFrequency: freq)
                let isTarget = drillSession.currentPrompt.map { $0.note.midiNumber == note.midiNumber } ?? false

                HStack(spacing: 12) {
                    Text(note.displayName)
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(isTarget ? .green : .primary)

                    VStack(alignment: .leading, spacing: 2) {
                        let absCents = Int(abs(centsOff))
                        if centsOff > 2 {
                            Text("\(absCents)¢ sharp")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        } else if centsOff < -2 {
                            Text("\(absCents)¢ flat")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        } else {
                            Text("in tune")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    }
                }
            } else {
                Text("---")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Waterfall Canvas

    private var waterfallCanvas: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let rowHeight = h / CGFloat(maxReadings)

            // MIDI range: 58 (Bb3) to 86 (D6) covers ukulele
            let midiMin: CGFloat = 58
            let midiMax: CGFloat = 86

            // Draw note grid lines (vertical)
            let gridNotes: [(String, Int)] = [("C4", 60), ("E4", 64), ("G4", 67), ("A4", 69), ("C5", 72), ("E5", 76), ("A5", 81)]
            for (name, midi) in gridNotes {
                let x = w * CGFloat(CGFloat(midi) - midiMin) / (midiMax - midiMin)
                let line = Path { p in
                    p.move(to: CGPoint(x: x, y: 0))
                    p.addLine(to: CGPoint(x: x, y: h))
                }
                context.stroke(line, with: .color(.gray.opacity(0.15)), lineWidth: 0.5)

                // Label at top
                context.draw(
                    Text(name).font(.system(size: 7, design: .monospaced)).foregroundStyle(.secondary.opacity(0.4)),
                    at: CGPoint(x: x, y: 6)
                )
            }

            // Draw the pitch line — connect consecutive readings with a line.
            // Newest reading at top (index 0 after reversal), oldest at bottom.
            let reversed = readings.reversed() as [PitchReading]
            var lastPoint: CGPoint? = nil

            for (i, reading) in reversed.enumerated() {
                guard let midi = reading.midiNumber else {
                    lastPoint = nil
                    continue
                }

                let x = w * CGFloat(CGFloat(midi) - midiMin) / CGFloat(midiMax - midiMin)
                let y = CGFloat(i) * rowHeight
                let point = CGPoint(x: x, y: y)

                // Age-based opacity: newer = brighter
                let age = CGFloat(i) / CGFloat(maxReadings)
                let opacity = max(0.1, 1.0 - age * 0.8)

                // Dot color: green if matches target
                let isTarget = drillSession.currentPrompt.map { prompt in
                    Int(midi.rounded()) == prompt.note.midiNumber
                } ?? false
                let color: Color = isTarget ? .green : .cyan

                // Draw dot
                let dotSize: CGFloat = 4
                let dotRect = CGRect(x: point.x - dotSize/2, y: point.y - dotSize/2, width: dotSize, height: dotSize)
                context.fill(Circle().path(in: dotRect), with: .color(color.opacity(opacity)))

                // Draw connecting line to previous point
                if let prev = lastPoint {
                    let line = Path { p in
                        p.move(to: prev)
                        p.addLine(to: point)
                    }
                    context.stroke(line, with: .color(color.opacity(opacity * 0.6)), lineWidth: 1.5)
                }

                lastPoint = point
            }

            // Draw target note indicator (vertical highlight band)
            if let prompt = drillSession.currentPrompt, drillSession.state == .listening {
                let targetMidi = CGFloat(prompt.note.midiNumber)
                let x = w * (targetMidi - midiMin) / (midiMax - midiMin)
                let band = Path { p in
                    p.addRect(CGRect(x: x - 6, y: 0, width: 12, height: h))
                }
                context.fill(band, with: .color(.green.opacity(0.08)))
            }
        }
    }

    // MARK: - Frequency

    private var frequencyLabel: some View {
        Group {
            if let freq = audioEngine.detectedFrequency, audioEngine.confidence > 0.1 {
                Text(String(format: "%.1f Hz", freq))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
            } else {
                Text("--- Hz")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Timer

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: updateInterval, repeats: true) { _ in
            addReading()
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func addReading() {
        let reading: PitchReading
        if let freq = audioEngine.detectedFrequency, audioEngine.confidence > 0.1 {
            // Use continuous MIDI number for smooth positioning (not snapped to nearest note).
            let continuousMidi = 69.0 + 12.0 * log2(freq / 440.0)
            reading = PitchReading(midiNumber: continuousMidi, confidence: audioEngine.confidence)
        } else {
            reading = PitchReading(midiNumber: nil, confidence: 0)
        }

        readings.append(reading)
        if readings.count > maxReadings {
            readings.removeFirst(readings.count - maxReadings)
        }
    }
}
