import Foundation
import Combine

// MARK: - Drill State

enum DrillState: Equatable {
    case idle
    case listening
    case showingResult
}

// MARK: - Drill Session

/// Manages the note drill practice flow.
///
/// Uses a "waterfall" approach: the pitch detector streams continuously,
/// and we track when the same note is held for a minimum duration (~0.3s).
/// Once a note is held long enough, we evaluate it against the prompt.
class DrillSession: ObservableObject {

    // MARK: Published State

    @Published var state: DrillState = .idle
    @Published var currentPrompt: DrillPrompt?
    @Published var lastResult: AttemptResult?
    @Published var attempts: [AttemptResult] = []
    @Published var fretRange: ClosedRange<Int> = 0...5

    /// The note currently being held (for the waterfall display).
    @Published var heldNote: Note?
    /// How long the current note has been held (0.0 to 1.0 for progress display).
    @Published var holdProgress: Double = 0

    // MARK: Dependencies

    let audioEngine: AudioEngine
    private let statsStore: StatsStore

    // MARK: Combine

    private var cancellables = Set<AnyCancellable>()

    // MARK: Timing

    private var promptStartTime: Date?

    /// The MIDI number of the note currently being tracked.
    private var trackedMIDI: Int?
    /// When the tracked note started being held.
    private var holdStartTime: Date?
    /// How long a note must be held to register (seconds).
    private let holdDuration: TimeInterval = 0.3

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

    func start() {
        attempts.removeAll()
        lastResult = nil
        advanceToNextPrompt()
    }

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

    func endSession() {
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
        resetHold()
    }

    // MARK: - Private: Pitch Subscription

    private func subscribeToPitch() {
        audioEngine.$detectedFrequency
            .combineLatest(audioEngine.$confidence)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] frequency, confidence in
                self?.handlePitch(frequency: frequency, confidence: confidence)
            }
            .store(in: &cancellables)
    }

    /// Process each pitch reading — waterfall style.
    private func handlePitch(frequency: Double?, confidence: Double) {
        // Always update the held note display (even when idle, for the tuner).
        guard let freq = frequency, confidence > 0.1 else {
            // No pitch detected — reset hold tracking.
            if trackedMIDI != nil {
                resetHold()
            }
            return
        }

        let (detectedNote, _) = MusicTheory.nearestNote(toFrequency: freq)

        if detectedNote.midiNumber == trackedMIDI {
            // Same note — update hold progress.
            if let start = holdStartTime {
                let elapsed = Date().timeIntervalSince(start)
                holdProgress = min(1.0, elapsed / holdDuration)
                heldNote = detectedNote

                // If held long enough and we're listening, evaluate.
                if elapsed >= holdDuration && state == .listening {
                    evaluate(frequency: freq)
                }
            }
        } else {
            // Different note — start a new hold.
            trackedMIDI = detectedNote.midiNumber
            holdStartTime = Date()
            holdProgress = 0
            heldNote = detectedNote
        }
    }

    // MARK: - Private: Evaluation

    private func evaluate(frequency: Double) {
        guard let prompt = currentPrompt else { return }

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

        if correct {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                guard self?.state == .showingResult else { return }
                self?.advanceToNextPrompt()
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                guard self?.state == .showingResult else { return }
                self?.resetHold()
                self?.state = .listening
            }
        }
    }

    // MARK: - Private: Navigation

    private func advanceToNextPrompt() {
        resetHold()
        let excludingID = currentPrompt?.id
        currentPrompt = MusicTheory.randomPrompt(inFretRange: fretRange, excluding: excludingID)
        promptStartTime = Date()
        state = .listening
    }

    private func resetHold() {
        trackedMIDI = nil
        holdStartTime = nil
        holdProgress = 0
        heldNote = nil
    }

    private func appendResult(_ result: AttemptResult) {
        attempts.append(result)
    }

    private func responseTime() -> TimeInterval {
        guard let start = promptStartTime else { return 0 }
        return Date().timeIntervalSince(start)
    }
}
