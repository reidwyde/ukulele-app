import AVFoundation
import Combine

private func debugLog(_ msg: String) {
    let url = URL(fileURLWithPath: "/tmp/uke_debug.log")
    let line = "\(Date()): \(msg)\n"
    if let handle = try? FileHandle(forWritingTo: url) {
        handle.seekToEndOfFile()
        handle.write(line.data(using: .utf8)!)
        handle.closeFile()
    } else {
        try? line.data(using: .utf8)!.write(to: url)
    }
}

class AudioEngine: ObservableObject {

    @Published var detectedFrequency: Double?
    @Published var confidence: Double = 0
    @Published var isListening: Bool = false
    @Published var permissionGranted: Bool = false

    /// RMS noise floor — signals below this are ignored. Adjustable via UI slider.
    @Published var noiseFloor: Float = 0.005

    /// Current RMS level (for showing live level next to the slider).
    @Published var currentRMS: Float = 0

    private var audioEngine: AVAudioEngine?
    private let bufferSize: AVAudioFrameCount = 2048
    private let pitchQueue = DispatchQueue(label: "com.ukuleleapp.pitch", qos: .userInteractive)

    /// Count of consecutive nil results — only clear display after several misses.
    private var nilCount = 0
    private let nilThreshold = 5

    func requestPermission() {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        debugLog("permission status = \(status.rawValue)")

        switch status {
        case .authorized:
            self.permissionGranted = true
            debugLog("AUDIO: permission already granted")
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.permissionGranted = granted
                }
            }
        case .denied, .restricted:
            self.permissionGranted = false
        @unknown default:
            self.permissionGranted = false
        }
    }

    func startListening() {
        guard !isListening else { return }

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        let detector = YINPitchDetector(sampleRate: format.sampleRate)
        let queue = self.pitchQueue

        inputNode.installTap(
            onBus: 0,
            bufferSize: bufferSize,
            format: format
        ) { [weak self] (buffer: AVAudioPCMBuffer, _: AVAudioTime) in
            guard let channelData = buffer.floatChannelData else { return }
            let frameCount = Int(buffer.frameLength)
            let samples = Array(UnsafeBufferPointer(start: channelData[0], count: frameCount))

            // Compute RMS for level display.
            var sumSq: Float = 0
            for s in samples { sumSq += s * s }
            let rms = sqrt(sumSq / Float(samples.count))

            let currentNoiseFloor = self?.noiseFloor ?? 0.005
            queue.async {
                let result = detector.detectPitch(in: samples, noiseFloor: currentNoiseFloor)

                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.currentRMS = rms

                    if let freq = result.frequency {
                        debugLog("PITCH: \(String(format: "%.1f Hz  conf: %.3f", freq, result.confidence))")
                        self.nilCount = 0
                        self.detectedFrequency = freq
                        self.confidence = result.confidence
                    } else {
                        self.nilCount += 1
                        if self.nilCount == 1 || self.nilCount % 20 == 0 {
                            debugLog("NO PITCH (nil streak: \(self.nilCount))")
                        }
                        if self.nilCount >= self.nilThreshold {
                            self.detectedFrequency = nil
                            self.confidence = 0
                        }
                        // Otherwise keep the previous value on screen.
                    }
                }
            }
        }

        do {
            try engine.start()
            audioEngine = engine
            isListening = true
            debugLog("AUDIO: Engine started, sampleRate: \(format.sampleRate)")
        } catch {
            debugLog("AUDIO: failed to start – \(error.localizedDescription)")
        }
    }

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
