import Foundation

struct PitchResult {
    let frequency: Double?
    let confidence: Double
}

/// Simple autocorrelation pitch detector optimized for ukulele (200-1500 Hz).
struct YINPitchDetector {

    let sampleRate: Double
    private let minFrequency: Double = 200.0
    private let maxFrequency: Double = 1500.0

    init(sampleRate: Double = 48000.0, threshold: Double = 0.5) {
        self.sampleRate = sampleRate
    }

    func detectPitch(in buffer: [Float], noiseFloor: Float = 0.005) -> PitchResult {
        let count = buffer.count
        guard count >= 256 else {
            return PitchResult(frequency: nil, confidence: 0.0)
        }

        // RMS energy check.
        var sumSq: Float = 0
        for i in 0..<count { sumSq += buffer[i] * buffer[i] }
        let rms = sqrt(sumSq / Float(count))
        guard rms > noiseFloor else {
            return PitchResult(frequency: nil, confidence: 0.0)
        }

        // Lag range for ukulele frequencies.
        let minLag = max(2, Int(sampleRate / maxFrequency))     // ~32 at 48kHz
        let maxLag = min(count / 2, Int(sampleRate / minFrequency))  // ~240 at 48kHz

        guard minLag < maxLag else {
            return PitchResult(frequency: nil, confidence: 0.0)
        }

        // Use a fixed window size for the correlation.
        let windowSize = min(count - maxLag, 2048)
        guard windowSize >= 128 else {
            return PitchResult(frequency: nil, confidence: 0.0)
        }

        // Compute energy of the window (for normalization).
        var energy0: Float = 0
        for i in 0..<windowSize { energy0 += buffer[i] * buffer[i] }

        // Compute normalized autocorrelation for each lag.
        var correlations = [Float](repeating: 0, count: maxLag + 1)

        for lag in minLag...maxLag {
            var crossCorr: Float = 0
            var energyLag: Float = 0

            for i in 0..<windowSize {
                crossCorr += buffer[i] * buffer[i + lag]
                energyLag += buffer[i + lag] * buffer[i + lag]
            }

            let denom = sqrt(energy0 * energyLag)
            guard denom > 0 else { continue }
            correlations[lag] = crossCorr / denom
        }

        // Find the best lag, but prefer shorter lags (higher frequencies) to
        // avoid octave-down errors. We search from the shortest lag upward and
        // accept the first peak that exceeds the threshold.
        let threshold: Float = 0.85
        var bestLag = minLag
        var bestCorr: Float = -1

        // First pass: find the first lag whose correlation exceeds threshold
        // and is a local peak (higher than neighbors).
        for lag in minLag...maxLag {
            if correlations[lag] > threshold {
                // Check it's a local peak.
                let prev = lag > minLag ? correlations[lag - 1] : 0
                let next = lag < maxLag ? correlations[lag + 1] : 0
                if correlations[lag] >= prev && correlations[lag] >= next {
                    bestLag = lag
                    bestCorr = correlations[lag]
                    break
                }
            }
        }

        // Fallback: if no peak above threshold, use global max.
        if bestCorr < threshold {
            for lag in minLag...maxLag {
                if correlations[lag] > bestCorr {
                    bestCorr = correlations[lag]
                    bestLag = lag
                }
            }
        }

        guard bestCorr > 0.7 else {
            return PitchResult(frequency: nil, confidence: 0.0)
        }

        // Parabolic interpolation for sub-sample accuracy.
        let refinedLag = parabolicRefine(buffer: buffer, windowSize: windowSize,
                                          energy0: energy0, lag: bestLag, maxLag: maxLag)

        let frequency = sampleRate / refinedLag
        guard frequency >= minFrequency, frequency <= maxFrequency else {
            return PitchResult(frequency: nil, confidence: 0.0)
        }

        return PitchResult(frequency: frequency, confidence: Double(bestCorr))
    }

    private func parabolicRefine(buffer: [Float], windowSize: Int,
                                  energy0: Float, lag: Int, maxLag: Int) -> Double {
        guard lag > 2, lag < maxLag else { return Double(lag) }

        func normalizedCorr(at tau: Int) -> Float {
            var cc: Float = 0
            var el: Float = 0
            for i in 0..<windowSize {
                cc += buffer[i] * buffer[i + tau]
                el += buffer[i + tau] * buffer[i + tau]
            }
            let d = sqrt(energy0 * el)
            return d > 0 ? cc / d : 0
        }

        let s0 = Double(normalizedCorr(at: lag - 1))
        let s1 = Double(normalizedCorr(at: lag))
        let s2 = Double(normalizedCorr(at: lag + 1))

        let denom = 2.0 * (s0 - 2.0 * s1 + s2)
        guard abs(denom) > 1e-12 else { return Double(lag) }

        // For autocorrelation (peak, not valley), the offset is negated.
        let offset = (s0 - s2) / denom
        return Double(lag) - offset
    }
}
