import Foundation

// MARK: - Pitch Result

/// Result of pitch detection.
struct PitchResult {
    /// Detected fundamental frequency in Hz, or nil if no pitch was found.
    let frequency: Double?
    /// How confident the detector is in the result (0.0 = no confidence, 1.0 = very confident).
    let confidence: Double
}

// MARK: - YIN Pitch Detector

/// YIN autocorrelation-based pitch detection algorithm.
///
/// YIN is a well-known algorithm for estimating the fundamental frequency (F0) of
/// monophonic audio signals. It works especially well for instruments like the ukulele.
///
/// Reference: De Cheveigné, A., & Kawahara, H. (2002).
/// "YIN, a fundamental frequency estimator for speech and music."
///
/// The algorithm has five steps:
/// 1. Difference function
/// 2. Cumulative mean normalized difference function
/// 3. Absolute threshold search
/// 4. Parabolic interpolation for sub-sample accuracy
/// 5. Conversion from lag (period in samples) to frequency (Hz)
struct YINPitchDetector {

    // MARK: - Properties

    /// Audio sample rate in Hz (e.g., 44100.0).
    let sampleRate: Double

    /// Threshold for the cumulative mean normalized difference function.
    /// Lower values are stricter (fewer false positives, more missed detections).
    /// Typical range: 0.10 to 0.15.
    let threshold: Double

    /// Minimum detectable frequency in Hz. Anything below this is rejected.
    private let minFrequency: Double = 50.0

    /// Maximum detectable frequency in Hz. Anything above this is rejected.
    private let maxFrequency: Double = 2000.0

    /// Minimum number of samples required for a usable analysis.
    private let minBufferSize: Int = 2048

    // MARK: - Initialization

    /// Creates a YIN pitch detector.
    /// - Parameters:
    ///   - sampleRate: Audio sample rate in Hz. Defaults to 44100.
    ///   - threshold: Detection threshold (0.10 – 0.15 is typical). Defaults to 0.15.
    init(sampleRate: Double = 44100.0, threshold: Double = 0.15) {
        self.sampleRate = sampleRate
        self.threshold = threshold
    }

    // MARK: - Public API

    /// Detects the fundamental pitch in a buffer of audio samples.
    ///
    /// - Parameter buffer: A mono audio buffer of Float samples. Should be at least 2048 samples.
    /// - Returns: A `PitchResult` containing the frequency (or nil) and confidence.
    func detectPitch(in buffer: [Float]) -> PitchResult {
        // Guard: buffer must be large enough to produce meaningful results.
        guard buffer.count >= minBufferSize else {
            return PitchResult(frequency: nil, confidence: 0.0)
        }

        let halfBuffer = buffer.count / 2

        // Guard: the signal must have some energy — skip silence / all-zeros.
        let energy = buffer.prefix(halfBuffer).reduce(Float(0)) { $0 + $1 * $1 }
        guard energy > 1e-8 else {
            return PitchResult(frequency: nil, confidence: 0.0)
        }

        // Step 1 — Difference function.
        let diff = differenceFunction(buffer: buffer, halfBuffer: halfBuffer)

        // Step 2 — Cumulative mean normalized difference.
        let cmndf = cumulativeMeanNormalizedDifference(diff: diff, halfBuffer: halfBuffer)

        // Step 3 — Absolute threshold search.
        guard let tauEstimate = absoluteThreshold(cmndf: cmndf, halfBuffer: halfBuffer) else {
            return PitchResult(frequency: nil, confidence: 0.0)
        }

        // Step 4 — Parabolic interpolation for sub-sample accuracy.
        let refinedTau = parabolicInterpolation(cmndf: cmndf, tau: tauEstimate)

        // Step 5 — Convert lag to frequency.
        let frequency = sampleRate / refinedTau

        // Reject frequencies outside the plausible range for ukulele.
        guard frequency >= minFrequency, frequency <= maxFrequency else {
            return PitchResult(frequency: nil, confidence: 0.0)
        }

        let confidence = 1.0 - Double(cmndf[tauEstimate])
        return PitchResult(frequency: frequency, confidence: max(0.0, min(1.0, confidence)))
    }

    // MARK: - Step 1: Difference Function

    /// Computes the squared-difference function for each lag τ.
    ///
    /// `d(τ) = Σ_{j=0}^{W-1} (x[j] - x[j + τ])²`
    ///
    /// where W = halfBuffer (the integration window size).
    private func differenceFunction(buffer: [Float], halfBuffer: Int) -> [Float] {
        var diff = [Float](repeating: 0.0, count: halfBuffer)

        // τ = 0 always yields 0 by definition, so start from 1.
        for tau in 1..<halfBuffer {
            var sum: Float = 0.0
            for j in 0..<halfBuffer {
                let delta = buffer[j] - buffer[j + tau]
                sum += delta * delta
            }
            diff[tau] = sum
        }

        return diff
    }

    // MARK: - Step 2: Cumulative Mean Normalized Difference

    /// Normalises the difference function so that dips are easier to threshold.
    ///
    /// `d'(0) = 1`
    /// `d'(τ) = d(τ) / ((1/τ) * Σ_{j=1}^{τ} d(j))`   for τ ≥ 1
    ///
    /// This helps avoid choosing τ = 0 trivially and makes the threshold
    /// independent of signal amplitude.
    private func cumulativeMeanNormalizedDifference(diff: [Float], halfBuffer: Int) -> [Float] {
        var cmndf = [Float](repeating: 0.0, count: halfBuffer)
        cmndf[0] = 1.0 // by definition

        var runningSum: Float = 0.0

        for tau in 1..<halfBuffer {
            runningSum += diff[tau]
            // Avoid division by zero (runningSum can only be zero if all diffs so far are zero).
            if runningSum == 0.0 {
                cmndf[tau] = 1.0
            } else {
                cmndf[tau] = diff[tau] * Float(tau) / runningSum
            }
        }

        return cmndf
    }

    // MARK: - Step 3: Absolute Threshold

    /// Searches for the first lag τ (starting from 2) where the CMNDF dips below
    /// the threshold, then walks forward to find the local minimum in that dip.
    ///
    /// Starting from τ = 2 avoids trivially short periods that would map to
    /// impossibly high frequencies.
    ///
    /// - Returns: The integer lag of the best candidate, or nil if none found.
    private func absoluteThreshold(cmndf: [Float], halfBuffer: Int) -> Int? {
        // Start at τ = 2 to skip the trivial zero-lag region.
        var tau = 2

        // Walk until we find a value below the threshold.
        while tau < halfBuffer - 1 {
            if cmndf[tau] < Float(threshold) {
                // Found a dip — now walk to the bottom of it.
                while tau + 1 < halfBuffer - 1, cmndf[tau + 1] < cmndf[tau] {
                    tau += 1
                }
                return tau
            }
            tau += 1
        }

        // No dip below threshold was found — no reliable pitch.
        return nil
    }

    // MARK: - Step 4: Parabolic Interpolation

    /// Refines the integer lag estimate to sub-sample precision using parabolic
    /// (quadratic) interpolation around the three points at tau-1, tau, tau+1.
    ///
    /// The vertex of the parabola through those three points gives a better
    /// estimate of the true minimum.
    ///
    /// - Returns: The refined lag as a Double.
    private func parabolicInterpolation(cmndf: [Float], tau: Int) -> Double {
        // If tau is at the boundary, we can't interpolate — just return as-is.
        guard tau >= 1, tau < cmndf.count - 1 else {
            return Double(tau)
        }

        let s0 = Double(cmndf[tau - 1])
        let s1 = Double(cmndf[tau])
        let s2 = Double(cmndf[tau + 1])

        // Standard parabolic interpolation: offset from tau of the vertex.
        // offset = (s0 - s2) / (2 * (s0 - 2*s1 + s2))
        let denominator = 2.0 * (s0 - 2.0 * s1 + s2)

        // If the denominator is effectively zero the three points are collinear;
        // interpolation would be meaningless, so return the integer tau.
        guard abs(denominator) > 1e-12 else {
            return Double(tau)
        }

        let offset = (s0 - s2) / denominator
        return Double(tau) + offset
    }
}
