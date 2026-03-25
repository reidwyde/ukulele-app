import Foundation

/// Represents a musical note with pitch information.
struct Note: Equatable, Hashable, Codable, Identifiable {
    let name: String        // e.g. "C", "C#", "Eb"
    let octave: Int         // e.g. 4
    let midiNumber: Int     // MIDI note number (middle C = 60)

    var id: Int { midiNumber }

    /// Frequency in Hz computed from MIDI number using equal temperament (A4 = 440 Hz).
    var frequency: Double {
        440.0 * pow(2.0, Double(midiNumber - 69) / 12.0)
    }

    /// Display name with proper musical symbols (sharp and flat).
    var displayName: String {
        name.replacingOccurrences(of: "#", with: "\u{266F}")
            .replacingOccurrences(of: "b", with: "\u{266D}")
    }

    /// All note names in chromatic order using sharps.
    static let chromaticScale = [
        "C", "C#", "D", "D#", "E", "F",
        "F#", "G", "G#", "A", "A#", "B"
    ]

    /// Create a Note from a MIDI number.
    static func fromMIDI(_ midi: Int) -> Note {
        let octave = (midi / 12) - 1
        let noteIndex = midi % 12
        let name = chromaticScale[noteIndex]
        return Note(name: name, octave: octave, midiNumber: midi)
    }
}
