import Foundation

nonisolated struct RGBSample: Sendable {
    let red: Double
    let green: Double
    let blue: Double
}

nonisolated struct HeartRateEstimate: Sendable {
    let bpm: Double
    let quality: Double
    let fps: Double
}

nonisolated final class RPPGProcessor: @unchecked Sendable {
    private let windowSeconds: Double
    private let minHz: Double
    private let maxHz: Double
    private var timestamps: [Double] = []
    private var samples: [RGBSample] = []
    private var cachedPulse: [Double] = []

    init(windowSeconds: Double, minBPM: Double, maxBPM: Double) {
        self.windowSeconds = windowSeconds
        self.minHz = minBPM / 60
        self.maxHz = maxBPM / 60
    }

    func addSample(timestamp: Double, rgb: RGBSample) {
        timestamps.append(timestamp)
        samples.append(rgb)

        let cutoff = timestamp - windowSeconds
        while let first = timestamps.first, first < cutoff {
            timestamps.removeFirst()
            samples.removeFirst()
        }
    }

    func latestPulse(maxCount: Int) -> [Double] {
        let pulse = cachedPulse.isEmpty ? posPulse(samples) : cachedPulse
        guard pulse.count > maxCount else { return pulse }
        return Array(pulse.suffix(maxCount))
    }

    func estimate() -> HeartRateEstimate? {
        guard samples.count >= 96, let first = timestamps.first, let last = timestamps.last else {
            return nil
        }

        let duration = last - first
        guard duration > 0 else { return nil }

        let fps = Double(samples.count - 1) / duration
        guard fps >= 12 else { return nil }

        cachedPulse = bandLimited(posPulse(samples), fps: fps, minHz: minHz, maxHz: maxHz)
        let spectrum = dominantFrequency(signal: cachedPulse, fps: fps, minHz: minHz, maxHz: maxHz)

        guard let spectrum else { return nil }
        return HeartRateEstimate(bpm: spectrum.frequency * 60, quality: spectrum.quality, fps: fps)
    }

    private func posPulse(_ samples: [RGBSample]) -> [Double] {
        guard samples.count > 2 else { return [] }

        let meanR = samples.map(\.red).reduce(0, +) / Double(samples.count)
        let meanG = samples.map(\.green).reduce(0, +) / Double(samples.count)
        let meanB = samples.map(\.blue).reduce(0, +) / Double(samples.count)

        guard meanR > 0, meanG > 0, meanB > 0 else { return [] }

        var xValues: [Double] = []
        var yValues: [Double] = []

        for sample in samples {
            let r = sample.red / meanR - 1
            let g = sample.green / meanG - 1
            let b = sample.blue / meanB - 1
            xValues.append(g - b)
            yValues.append(-2 * r + g + b)
        }

        let alpha = standardDeviation(xValues) / max(standardDeviation(yValues), 0.000_001)
        let pulse = zip(xValues, yValues).map { $0 + alpha * $1 }
        return standardized(pulse)
    }

    private func bandLimited(_ signal: [Double], fps: Double, minHz: Double, maxHz: Double) -> [Double] {
        guard signal.count > 8 else { return signal }

        let n = signal.count
        let mean = signal.reduce(0, +) / Double(n)
        var filtered = Array(repeating: 0.0, count: n)

        for bin in 1..<(n / 2) {
            let hz = Double(bin) * fps / Double(n)
            guard hz >= minHz, hz <= maxHz else { continue }

            var real = 0.0
            var imag = 0.0
            for index in 0..<n {
                let angle = -2 * Double.pi * Double(bin * index) / Double(n)
                let value = signal[index] - mean
                real += value * cos(angle)
                imag += value * sin(angle)
            }

            for index in 0..<n {
                let angle = 2 * Double.pi * Double(bin * index) / Double(n)
                filtered[index] += 2 * (real * cos(angle) - imag * sin(angle)) / Double(n)
            }
        }

        return standardized(filtered)
    }

    private func dominantFrequency(
        signal: [Double],
        fps: Double,
        minHz: Double,
        maxHz: Double
    ) -> (frequency: Double, quality: Double)? {
        let n = signal.count
        guard n > 8 else { return nil }

        var powers: [(hz: Double, power: Double)] = []

        for bin in 1..<(n / 2) {
            let hz = Double(bin) * fps / Double(n)
            guard hz >= minHz, hz <= maxHz else { continue }

            var real = 0.0
            var imag = 0.0
            for index in 0..<n {
                let angle = -2 * Double.pi * Double(bin * index) / Double(n)
                real += signal[index] * cos(angle)
                imag += signal[index] * sin(angle)
            }
            powers.append((hz, real * real + imag * imag))
        }

        guard let best = powers.max(by: { $0.power < $1.power }) else { return nil }
        let total = powers.map(\.power).reduce(0, +)
        let quality = total > 0 ? min(max(best.power / total, 0), 1) : 0
        return (best.hz, quality)
    }

    private func standardized(_ values: [Double]) -> [Double] {
        guard !values.isEmpty else { return [] }
        let mean = values.reduce(0, +) / Double(values.count)
        let centered = values.map { $0 - mean }
        let sd = max(standardDeviation(centered), 0.000_001)
        return centered.map { $0 / sd }
    }

    private func standardDeviation(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.map { pow($0 - mean, 2) }.reduce(0, +) / Double(values.count)
        return sqrt(variance)
    }
}
