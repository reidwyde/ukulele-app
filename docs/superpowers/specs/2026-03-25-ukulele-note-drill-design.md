# Ukulele Note Drill — Design Spec

## Overview

A native macOS app (SwiftUI) that helps users learn the ukulele fretboard. The app prompts a random note name and string position, the user plays it on their ukulele, and the app uses real-time pitch detection to verify correctness.

## Target User

Beginner ukulele player and beginner Swift developer. Code should be clean, well-structured, and approachable.

## Core Interaction

1. App displays a note prompt: note name (e.g., "E♭") + string/fret position (e.g., "3rd string · 3rd fret")
2. App listens via microphone using AVAudioEngine
3. YIN pitch detection algorithm identifies the played frequency
4. Frequency is mapped to the nearest note and compared to the expected note
5. Visual feedback shows correct/incorrect with pitch accuracy indicator
6. Auto-advance to next random note after ~1 second on success

## Architecture

Four modules with clear responsibilities:

### AudioEngine
- Captures microphone input via `AVAudioEngine` at 44.1kHz
- Processes audio buffers through YIN algorithm to detect fundamental frequency
- Outputs: detected frequency (Hz), confidence level
- Requires microphone permission (`NSMicrophoneUsageDescription`)

### MusicTheory
- Maps frequencies to note names using equal temperament (A4 = 440Hz)
- Models the ukulele fretboard in standard gCEA tuning:
  - String 4 (G4): G4, G#4, A4, A#4, B4, C5, ...
  - String 3 (C4): C4, C#4, D4, D#4, E4, F4, ...
  - String 2 (E4): E4, F4, F#4, G4, G#4, A4, ...
  - String 1 (A4): A4, A#4, B4, C5, C#5, D5, ...
- Generates random drill prompts within a configurable fret range
- Tolerance: ±50 cents from target frequency for correct/incorrect determination

### DrillSession
- Manages the practice flow state machine:
  - `idle` → `prompting` → `listening` → `evaluating` → `showingResult` → `prompting`
- Presents random note prompts from MusicTheory
- Compares detected note to expected note
- Records each attempt (note, expected, detected, correct/incorrect, timestamp)
- Provides skip functionality to advance without playing

### StatsStore
- Persists session history using JSON file storage (simple for v1, SwiftData possible later)
- Per-session data: date, fret range, total attempts, correct count, accuracy percentage
- Per-attempt data: note prompted, note detected, correct/incorrect, response time
- Provides aggregated stats: overall accuracy, accuracy per note, sessions over time

## UI Design

**Style:** Centered & Minimal (dark theme)

### Main Practice Screen
- Top: "Play this note" label (small, uppercase, muted)
- Center: Large note name (e.g., "E♭") — dominant visual element
- Below note: String and fret position (e.g., "3rd string · 3rd fret")
- Center-lower: Circular pitch indicator showing listening state and pitch accuracy (flat/sharp visualization)
- Bottom: Running session stats (✓ correct, ✗ incorrect, accuracy %)
- Bottom bar: Settings gear icon, fret range indicator

### Settings/Configuration
- Fret range selector (button to cycle or picker: 0-5, 0-7, 0-12, 0-15)
- Future: tuning selection, tolerance adjustment

### Stats View
- List of past sessions with date, fret range, accuracy
- Simple and functional for v1

## Pitch Detection Details

### YIN Algorithm
- Autocorrelation-based pitch detection, well-suited for monophonic instruments
- Processing: operates on overlapping audio buffer windows
- Output: fundamental frequency estimate + confidence (aperiodicity measure)
- Stable detection: require ~0.5 seconds of consistent pitch before locking in result

### Tolerance
- ±50 cents from the target note's frequency
- 50 cents = halfway between two semitones — generous enough for beginners
- Visual indicator shows how sharp/flat the played note is relative to target

## Feedback

- **Correct:** Green flash on the circular indicator, brief success state, auto-advance after ~1s
- **Incorrect:** Red flash, display detected note vs. expected note so user can learn from the mistake. Stays on screen for ~2s then auto-advances (same as correct, just longer pause to read the feedback).
- **Skip:** Button to advance without playing (no penalty, not counted in accuracy)

## Technical Requirements

- **Platform:** macOS (SwiftUI, minimum macOS 14 Sonoma)
- **Language:** Swift
- **Audio:** AVFoundation / AVAudioEngine
- **Storage:** JSON files in Application Support directory
- **Permissions:** Microphone access
- **Dependencies:** None (pure Swift implementation of YIN)

## Project Structure

```
UkuleleApp/
├── UkuleleApp.swift              # App entry point
├── Models/
│   ├── Note.swift                # Note, frequency, string/fret data
│   ├── DrillPrompt.swift         # What the user is asked to play
│   ├── AttemptResult.swift       # Result of a single attempt
│   └── SessionRecord.swift       # Persisted session data
├── Audio/
│   ├── AudioEngine.swift         # AVAudioEngine wrapper + mic capture
│   └── YINPitchDetector.swift    # YIN algorithm implementation
├── Logic/
│   ├── MusicTheory.swift         # Fretboard model, note mapping, prompt generation
│   └── DrillSession.swift        # Practice flow state machine
├── Storage/
│   └── StatsStore.swift          # JSON persistence for session history
├── Views/
│   ├── ContentView.swift         # Main navigation
│   ├── DrillView.swift           # Practice screen UI
│   ├── PitchIndicatorView.swift  # Circular pitch accuracy indicator
│   ├── SettingsView.swift        # Fret range config
│   └── StatsView.swift           # Session history list
└── Resources/
    └── Info.plist                # Microphone permission description
```

## Out of Scope for v1

- Reference tone playback (playing the target note as audio)
- Fretboard diagram visualization
- Multiple tuning support
- Chord recognition
- Guided lessons / curriculum
- App Store distribution (just run from Xcode)
