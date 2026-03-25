import Foundation

/// Records the outcome of a single drill attempt.
struct AttemptResult: Codable, Identifiable {
    let id: UUID
    let prompt: DrillPrompt         // What the player was asked to play
    let detectedNote: Note?         // The note the mic picked up (nil if nothing detected)
    let detectedFrequency: Double?  // Raw frequency in Hz from the pitch detector
    let centsOff: Double?           // How many cents away from the target pitch
    let isCorrect: Bool             // Whether the detected note matched the prompt
    let wasSkipped: Bool            // True if the player skipped this prompt
    let timestamp: Date             // When the attempt was recorded
    let responseTime: TimeInterval  // Seconds between prompt shown and answer recorded
}
