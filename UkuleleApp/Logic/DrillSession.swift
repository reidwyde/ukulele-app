import Foundation
import Combine

// MARK: - Drill State

enum DrillState: Equatable {
    case idle
    case prompting
    case listening
    case evaluating
    case showingResult
}

// MARK: - Drill Session

/// Manages the flow of a note-drilling practice session.
/// Listens for pitch via AudioEngine, checks answers via MusicTheory,
/// and tracks results so they can be saved when the session ends.
@MainActor
class DrillSession: ObservableObject {

    // MARK: Published State

    @Published var state: DrillState = .idle
    @Published var currentPrompt: DrillPrompt?
    @Published var lastResult: AttemptResult?
    @Published var attempts: [AttemptResult] = []
    @Published var fretRange: ClosedRange<Int> = 0...5

    // MARK: Dependencies

    let audioEngine: AudioEngine
    private let statsStore: StatsStore

    // MARK: Combine

    private var cancellables = Set<AnyCancellable>()

    // MARK: Timing & Stability

    private var promptStartTime: Date?

    /// How many consecutive readings must agree before we accept the pitch.
    /// At a typical audio-callback rate this is roughly half a second.
    private let requiredStableReadings = 8

    /// The frequency that is currently being "confirmed."
    private var stableFrequency: Double?

    /// How many consecutive readings have matched `stableFrequency`.
    private var stablePitchCount: Int = 0

    // MARK: Computed Properties

    var correctCount: Int {
        attempts.filter { $0.isCorrect }.count
    }

    var totalAttempted: Int {
        attempts.filter { !$0.wasSkipped }.count
    }

    var accuracyPercentage: Double {
        guard totalAttempted > 0 else { return 0 }
        return Double(correctCount) / Double(totalAttempted) * 100
    }

    // MARK: - Init

    init(audioEngine: AudioEngine, statsStore: StatsStore) {
        self.audioEngine = audioEngine
        self.statsStore = statsStore

        subscribeToPitch()
    }

    // MARK: - Public Actions

    /// Begin a new drill session.
    func start() {
        attempts.removeAll()
        lastResult = nil
        advanceToNextPrompt()
    }

    /// Skip the current note without attempting it.
    func skip() {
        guard let prompt = currentPrompt else { return }

        let result = AttemptResult(
            id: UUID(),
            prompt: prompt,
            detectedNote: nil,
            detectedFrequency: nil,
            centsOff: nil,
            isCorrect: false,
            wasSkipped: true,
            timestamp: Date(),
            responseTime: responseTime()
        )

        appendResult(result)
        advanceToNextPrompt()
    }

    /// Stop listening, save the session, and return to idle.
    func endSession() {
        audioEngine.stopListening()

        let record = SessionRecord(
            id: UUID(),
            date: Date(),
            fretRangeMin: fretRange.lowerBound,
            fretRangeMax: fretRange.upperBound,
            attempts: attempts
        )

        statsStore.save(session: record)

        state = .idle
        currentPrompt = nil
        lastResult = nil
    }

    // MARK: - Private Helpers

    /// Subscribe to the audio engine's frequency and confidence streams.
    private func subscribeToPitch() {
        // Combine the two publishers so we always have both values together.
        audioEngine.$detectedFrequency
            .combineLatest(audioEngine.$confidence)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] frequency, confidence in
                self?.handlePitchReading(frequency: frequency, confidence: confidence)
            }
            .store(in: &cancellables)
    }

    /// Process a single pitch reading from the audio engine.
    private func handlePitchReading(frequency: Double?, confidence: Double) {
        // Only care about readings while we are actively listening.
        guard state == .listening,
              let freq = frequency,
              confidence > 0.5 else {
            return
        }

        // Figure out which note this frequency corresponds to.
        let (detectedNote, _) = MusicTheory.nearestNote(toFrequency: freq)

        // Check if the reading matches the note we've been tracking.
        if let stableFreq = stableFrequency {
            let (previousNote, _) = MusicTheory.nearestNote(toFrequency: stableFreq)

            if detectedNote.midiNumber == previousNote.midiNumber {
                // Same note — keep counting.
                stablePitchCount += 1
                stableFrequency = freq // update to latest reading
            } else {
                // Different note — reset.
                resetStability(to: freq)
            }
        } else {
            // First valid reading — start tracking.
            resetStability(to: freq)
        }

        // Once we have enough consistent readings, evaluate.
        if stablePitchCount >= requiredStableReadings {
            evaluate(frequency: freq)
        }
    }

    /// Evaluate the detected frequency against the current prompt.
    private func evaluate(frequency: Double) {
        guard let prompt = currentPrompt else { return }

        state = .evaluating

        let (detectedNote, centsOff) = MusicTheory.nearestNote(toFrequency: frequency)
        let correct = MusicTheory.isCorrect(
            detectedFrequency: frequency,
            expected: prompt.note,
            toleranceCents: 50
        )

        let result = AttemptResult(
            id: UUID(),
            prompt: prompt,
            detectedNote: detectedNote,
            detectedFrequency: frequency,
            centsOff: centsOff,
            isCorrect: correct,
            wasSkipped: false,
            timestamp: Date(),
            responseTime: responseTime()
        )

        lastResult = result
        appendResult(result)
        state = .showingResult

        // Auto-advance after a short delay (shorter for correct answers).
        let delay: Double = correct ? 1.0 : 2.0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard self?.state == .showingResult else { return }
            self?.advanceToNextPrompt()
        }
    }

    /// Move to the next randomly chosen prompt.
    private func advanceToNextPrompt() {
        resetStability(to: nil)

        let excludingID = currentPrompt?.id
        let nextPrompt = MusicTheory.randomPrompt(
            inFretRange: fretRange,
            excluding: excludingID
        )

        currentPrompt = nextPrompt
        promptStartTime = Date()
        state = .prompting

        // Brief moment to read the prompt, then start listening.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard self?.state == .prompting else { return }
            self?.state = .listening
            self?.audioEngine.startListening()
        }
    }

    /// Reset pitch-stability tracking, optionally starting with a new frequency.
    private func resetStability(to frequency: Double?) {
        stableFrequency = frequency
        stablePitchCount = frequency != nil ? 1 : 0
    }

    /// Append a result to the attempts list.
    private func appendResult(_ result: AttemptResult) {
        attempts.append(result)
    }

    /// Seconds elapsed since the current prompt was shown.
    private func responseTime() -> TimeInterval {
        guard let start = promptStartTime else { return 0 }
        return Date().timeIntervalSince(start)
    }
}
