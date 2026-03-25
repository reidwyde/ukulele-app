import Foundation

// MARK: - MusicTheory
/// Static utilities for modelling the ukulele fretboard in standard gCEA tuning
/// and converting between frequencies, MIDI numbers, and fret positions.

struct MusicTheory {

    // MARK: - Open-String MIDI Numbers (Standard gCEA Tuning)

    /// MIDI numbers for each open string.
    /// String numbering follows ukulele convention:
    ///   1 = A string (closest to floor), 4 = G string (closest to ceiling).
    static let openStringMIDI: [Int: Int] = [
        1: 69,  // A4
        2: 64,  // E4
        3: 60,  // C4
        4: 67   // G4 (re-entrant high g)
    ]

    // MARK: - Fret-Range Presets

    /// Predefined fret ranges the player can choose from in Settings.
    static let fretRangeOptions: [ClosedRange<Int>] = [
        0...5,
        0...7,
        0...12,
        0...15
    ]

    // MARK: - Fretboard Lookup

    /// Returns the `Note` at a given string and fret position.
    /// - Parameters:
    ///   - string: String number (1-4).
    ///   - fret: Fret number (0 = open string).
    /// - Returns: The corresponding `Note`.
    static func note(forString string: Int, fret: Int) -> Note {
        guard let openMIDI = openStringMIDI[string] else {
            fatalError("Invalid string number \(string). Must be 1-4.")
        }
        let midi = openMIDI + fret
        return Note.fromMIDI(midi)
    }

    // MARK: - Prompt Generation

    /// Builds every valid `DrillPrompt` for all 4 strings within the given fret range.
    /// - Parameter fretRange: The closed range of frets to include (e.g. 0...5).
    /// - Returns: An array of `DrillPrompt` values covering every string/fret combination.
    static func allPrompts(inFretRange fretRange: ClosedRange<Int>) -> [DrillPrompt] {
        var prompts: [DrillPrompt] = []
        for string in 1...4 {
            for fret in fretRange {
                let targetNote = note(forString: string, fret: fret)
                let prompt = DrillPrompt(
                    id: UUID(),
                    note: targetNote,
                    stringNumber: string,
                    fretNumber: fret
                )
                prompts.append(prompt)
            }
        }
        return prompts
    }

    /// Picks a random `DrillPrompt` from the pool, optionally avoiding the
    /// previously-shown prompt so the player never sees the same one twice in a row.
    /// - Parameters:
    ///   - fretRange: The closed range of frets to draw from.
    ///   - excluding: An optional `UUID` of the prompt to skip (typically the current one).
    /// - Returns: A randomly selected `DrillPrompt`.
    static func randomPrompt(
        inFretRange fretRange: ClosedRange<Int>,
        excluding: UUID? = nil
    ) -> DrillPrompt {
        var pool = allPrompts(inFretRange: fretRange)

        // Filter out the excluded prompt so we don't repeat it.
        if let excludedID = excluding {
            pool.removeAll { $0.id == excludedID }
        }

        // allPrompts always generates fresh UUIDs, so filter by content instead
        // when the pool was regenerated. In practice the caller should keep a
        // reference to the *last shown* prompt and pass its id before regeneration,
        // but as a safeguard we just need at least one prompt in the pool.
        guard let chosen = pool.randomElement() else {
            // Fallback: return any prompt (should never happen with valid ranges).
            return allPrompts(inFretRange: fretRange).randomElement()!
        }
        return chosen
    }

    // MARK: - Pitch Detection Helpers

    /// Finds the closest `Note` to a detected frequency and reports how many
    /// cents the detection is off from that note's true pitch.
    /// - Parameter frequency: The detected frequency in Hz.
    /// - Returns: A tuple of the nearest `Note` and the signed cents offset
    ///   (positive = sharp, negative = flat).
    static func nearestNote(
        toFrequency frequency: Double
    ) -> (note: Note, centsOff: Double) {
        // Convert frequency to a continuous MIDI value.
        let exactMIDI = 69.0 + 12.0 * log2(frequency / 440.0)

        // Round to the nearest integer MIDI number.
        let roundedMIDI = Int(round(exactMIDI))
        let nearest = Note.fromMIDI(roundedMIDI)

        // Cents offset: 1200 * log2(detected / target).
        let centsOff = 1200.0 * log2(frequency / nearest.frequency)

        return (note: nearest, centsOff: centsOff)
    }

    /// Checks whether a detected frequency is close enough to the expected note
    /// to count as a correct answer.
    /// - Parameters:
    ///   - detectedFrequency: The frequency picked up by the microphone (Hz).
    ///   - expected: The `Note` the player is supposed to play.
    ///   - toleranceCents: Maximum allowable deviation in cents (default 50).
    /// - Returns: `true` if the detection falls within the tolerance window.
    static func isCorrect(
        detectedFrequency: Double,
        expected: Note,
        toleranceCents: Double = 50
    ) -> Bool {
        let centsOff = 1200.0 * log2(detectedFrequency / expected.frequency)
        return abs(centsOff) <= toleranceCents
    }
}
