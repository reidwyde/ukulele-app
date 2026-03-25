import AVFoundation
import Combine

/// Manages microphone input and real-time pitch detection for the ukulele tuner.
///
/// Uses AVAudioEngine to capture audio from the default input device and runs
/// YIN pitch detection on each buffer to publish the detected frequency.
@MainActor
class AudioEngine: ObservableObject {

    // MARK: - Published State

    /// The most recently detected pitch frequency in Hz, or nil if no pitch found.
    @Published var detectedFrequency: Double?

    /// Confidence of the current pitch estimate (0 = low, 1 = high).
    @Published var confidence: Double = 0

    /// Whether the engine is actively capturing audio.
    @Published var isListening: Bool = false

    /// Whether the user has granted microphone permission.
    @Published var permissionGranted: Bool = false

    // MARK: - Private Properties

    private var audioEngine: AVAudioEngine?
    private let bufferSize: AVAudioFrameCount = 2048

    // MARK: - Permission

    /// Checks the current microphone authorization status and requests access
    /// if it has not yet been determined.
    func requestPermission() {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)

        switch status {
        case .authorized:
            permissionGranted = true

        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                Task { @MainActor in
                    self?.permissionGranted = granted
                }
            }

        case .denied, .restricted:
            permissionGranted = false

        @unknown default:
            permissionGranted = false
        }
    }

    // MARK: - Listening

    /// Creates an AVAudioEngine, installs a tap on the input node, and begins
    /// capturing audio for pitch detection.
    func startListening() {
        guard !isListening else { return }

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode

        // Use the input node's native format (typically 44100 Hz, 1 channel).
        let format = inputNode.outputFormat(forBus: 0)

        // The pitch detector runs on the audio thread — it's a value type with no
        // shared mutable state, so it's safe to use from the tap callback.
        let detector = YINPitchDetector(sampleRate: format.sampleRate)

        // Install a tap to receive audio buffers. The callback runs on a
        // background audio thread, so we do the heavy pitch detection there
        // and only hop to MainActor to publish the result.
        inputNode.installTap(onBus: 0, bufferSize: bufferSize, format: format) { [weak self] buffer, _ in
            guard let channelData = buffer.floatChannelData else { return }
            let frameCount = Int(buffer.frameLength)
            let samples = Array(UnsafeBufferPointer(start: channelData[0], count: frameCount))

            let result = detector.detectPitch(in: samples)

            Task { @MainActor [weak self] in
                self?.detectedFrequency = result.frequency
                self?.confidence = result.confidence
            }
        }

        do {
            try engine.start()
            audioEngine = engine
            isListening = true
        } catch {
            print("AudioEngine: failed to start – \(error.localizedDescription)")
        }
    }

    /// Stops capturing audio, removes the tap, and resets published state.
    func stopListening() {
        guard let engine = audioEngine else { return }

        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        audioEngine = nil

        isListening = false
        detectedFrequency = nil
        confidence = 0
    }
}
