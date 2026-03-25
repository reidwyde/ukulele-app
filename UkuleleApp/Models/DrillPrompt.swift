import Foundation

/// A single drill prompt telling the player which note to play and where to find it.
struct DrillPrompt: Codable, Identifiable {
    let id: UUID
    let note: Note              // The note to play
    let stringNumber: Int       // 1 = A string, 2 = E, 3 = C, 4 = G
    let fretNumber: Int         // 0 = open string, 1..12+ = fretted

    // MARK: - Computed Labels

    /// Human-readable string label, e.g. "1st string (A)".
    var stringLabel: String {
        let ordinal: String
        switch stringNumber {
        case 1: ordinal = "1st"
        case 2: ordinal = "2nd"
        case 3: ordinal = "3rd"
        default: ordinal = "\(stringNumber)th"
        }
        return "\(ordinal) string"
    }

    /// Human-readable fret label, e.g. "open string" or "3rd fret".
    var fretLabel: String {
        switch fretNumber {
        case 0: return "open string"
        case 1: return "1st fret"
        case 2: return "2nd fret"
        case 3: return "3rd fret"
        default: return "\(fretNumber)th fret"
        }
    }
}
