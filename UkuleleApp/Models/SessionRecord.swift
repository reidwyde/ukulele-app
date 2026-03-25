import Foundation

/// Stores the results of a complete practice session.
struct SessionRecord: Codable, Identifiable {
    let id: UUID
    let date: Date
    let fretRangeMin: Int
    let fretRangeMax: Int
    let attempts: [AttemptResult]

    // MARK: - Computed Properties

    /// The fret range used for this session as a closed range.
    var fretRange: ClosedRange<Int> {
        fretRangeMin ... fretRangeMax
    }

    /// Number of real attempts (excludes skipped prompts).
    var totalAttempts: Int {
        attempts.filter { !$0.wasSkipped }.count
    }

    /// Number of correct attempts.
    var correctCount: Int {
        attempts.filter { $0.isCorrect }.count
    }

    /// Accuracy as a percentage (0 to 100). Returns 0 when there are no attempts.
    var accuracyPercentage: Double {
        guard totalAttempts > 0 else { return 0.0 }
        return (Double(correctCount) / Double(totalAttempts)) * 100.0
    }
}
