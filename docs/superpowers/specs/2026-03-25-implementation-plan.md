# Ukulele Note Drill — Implementation Plan

## Context

Reid is learning ukulele and wants an interactive macOS app to drill note positions on the fretboard. The app prompts a random note name + string/fret position, listens via microphone, uses YIN pitch detection to verify the played note, and tracks accuracy over time. Full spec: `docs/superpowers/specs/2026-03-25-ukulele-note-drill-design.md`.

---

## Phase 1: Xcode Project Scaffold

**Goal:** Create the project so it compiles and launches an empty window.

- Create Xcode project: macOS > App > SwiftUI, name `UkuleleApp`, deployment target macOS 14.0
- Create folder groups: `Models/`, `Audio/`, `Logic/`, `Storage/`, `Views/`, `Resources/`
- Add `NSMicrophoneUsageDescription` to Info.plist
- Move auto-generated `ContentView.swift` into `Views/`

**Files:** `UkuleleApp.swift`, `Views/ContentView.swift`, `Info.plist`
**Test:** App compiles and launches an empty window.

---

## Phase 2: Data Models

**Goal:** Define all value types. Plain structs, easy Swift warm-up.

- **`Note.swift`** — name, octave, midiNumber, computed frequency via `440.0 * pow(2.0, Double(midiNumber - 69) / 12.0)`. displayName for ♭/♯ symbols. Conform to `Equatable`, `Hashable`, `Codable`, `Identifiable`.
- **`DrillPrompt.swift`** — note, stringNumber (1-4), fretNumber, id. Computed stringLabel/fretLabel.
- **`AttemptResult.swift`** — prompt, detectedNote, detectedFrequency, centsOff, isCorrect, wasSkipped, timestamp, responseTime. `Codable`, `Identifiable`.
- **`SessionRecord.swift`** — id, date, fretRange (encode as min/max ints for Codable), attempts. Computed totalAttempts, correctCount, accuracyPercentage.

**Files:** `Models/Note.swift`, `Models/DrillPrompt.swift`, `Models/AttemptResult.swift`, `Models/SessionRecord.swift`
**Test:** Unit tests for frequency calculation (A4=440Hz, C4≈261.63Hz) and Codable round-trips.

---

## Phase 3: Music Theory & Fretboard Logic

**Goal:** Pure logic layer — fretboard model, frequency-to-note mapping, prompt generation. 100% testable without audio.

- **`MusicTheory.swift`** — Open string MIDI numbers (G4=67, C4=60, E4=64, A4=69)
  - `note(forString:fret:)` — Note at a string/fret position
  - `allPrompts(fretRange:)` — All valid DrillPrompts in range
  - `randomPrompt(fretRange:excluding:)` — Random prompt, avoid repeats
  - `nearestNote(toFrequency:)` — Closest Note + cents offset (`1200 * log2(detected/target)`)
  - `isCorrect(detectedFrequency:expected:toleranceCents:)` — ±50 cents check
  - Fret range options: `[0...5, 0...7, 0...12, 0...15]`

**Files:** `Logic/MusicTheory.swift`
**Test:** Fretboard mapping (string 3 fret 0 = C4), nearestNote accuracy, prompt pool count (4 strings × 6 frets = 24 for 0...5).

---

## Phase 4: Audio Engine & YIN Pitch Detection

**Goal:** Real-time microphone capture and pitch detection. Most technically challenging phase.

- **`YINPitchDetector.swift`** — Pure Swift YIN implementation:
  1. Difference function
  2. Cumulative mean normalized difference
  3. Absolute threshold (0.10-0.15)
  4. Parabolic interpolation
  5. Convert tau to frequency: `sampleRate / interpolatedTau`
  - Input: `[Float]` samples + sample rate. Output: frequency + confidence.
  - Buffer size: 2048 samples.

- **`AudioEngine.swift`** — `ObservableObject` wrapping `AVAudioEngine`:
  - Published: `detectedFrequency`, `confidence`, `isListening`
  - Install tap on input node, pass buffers to YINPitchDetector
  - Publish results on main thread
  - Handle mic permission via `AVCaptureDevice.authorizationStatus(for: .audio)`
  - Methods: `startListening()`, `stopListening()`

**Files:** `Audio/YINPitchDetector.swift`, `Audio/AudioEngine.swift`
**Test:** Generate synthetic sine wave at 440Hz, pass to YIN, verify detection within 1-2Hz. Test across ukulele range (392-880Hz).

---

## Phase 5: Drill Session & Storage

**Goal:** Wire music theory + audio into the practice loop. Persist results.

- **`DrillSession.swift`** — `ObservableObject` with state machine:
  - States: `idle` → `prompting` → `listening` → `evaluating` → `showingResult` → `prompting`
  - Stability timer: ~0.5s consistent pitch before locking result
  - Auto-advance: 1s (correct), 2s (incorrect)
  - `start()`, `skip()`, `endSession()`
  - Skip not counted in accuracy

- **`StatsStore.swift`** — JSON persistence:
  - Path: `~/Library/Application Support/UkuleleApp/sessions.json`
  - `save(session:)`, `loadAll()`, create directory on first save
  - `JSONEncoder` with `.prettyPrinted`

**Files:** `Logic/DrillSession.swift`, `Storage/StatsStore.swift`
**Test:** State machine transitions with mock audio, StatsStore save/load round-trip, skip behavior.

---

## Phase 6: UI Views

**Goal:** Build all SwiftUI views, wire to session and storage.

- **`ContentView.swift`** — Navigation between drill and stats screens
- **`DrillView.swift`** — Main practice screen (centered minimal, dark theme):
  - "PLAY THIS NOTE" label → large note name → string/fret → PitchIndicator → stats bar → settings
- **`PitchIndicatorView.swift`** — Circular ring: gray (idle), green (correct), red (incorrect), shows cents offset
- **`SettingsView.swift`** — Fret range picker (0-5, 0-7, 0-12, 0-15)
- **`StatsView.swift`** — List of past sessions: date, fret range, accuracy
- **`UkuleleApp.swift`** — Update: instantiate AudioEngine/DrillSession/StatsStore, inject via `@StateObject`/`.environmentObject()`, apply `.preferredColorScheme(.dark)`

**Files:** All in `Views/` + update `UkuleleApp.swift`
**Test:** Full end-to-end: launch → see prompt → play note → feedback → stats accumulate. Navigation between screens.

---

## Phase 7: Polish & Edge Cases

**Goal:** Error states, UX refinement, real-world tuning.

- Mic permission denied: clear message + button to System Settings
- Empty states: no sessions message, pre-start invitation
- Window sizing: default 480×640, set minimum
- Tune YIN threshold/confidence/stability based on real ukulele testing
- Fine-tune auto-advance timing
- Accessibility labels
- Code cleanup and doc comments

**Test:** Full manual QA — permission flow, drill cycle, skip, end session, stats, fret range change, ambient noise, quiet playing.

---

## Phase Dependency Graph

```
Phase 1 (Scaffold)
   ↓
Phase 2 (Models)
   ↓
Phase 3 (Theory)  ←→  Phase 4 (Audio)  [independent, but sequential for beginner]
   ↓                    ↓
Phase 5 (Session + Storage)
   ↓
Phase 6 (UI Views)
   ↓
Phase 7 (Polish)
```

## Verification

After each phase, verify by building in Xcode (`Cmd+B`) and running unit tests where specified. After Phase 6, the app should be fully functional end-to-end — play a note on the ukulele and see the app respond. Phase 7 refines the experience based on real-world testing.
