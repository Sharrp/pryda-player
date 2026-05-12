import Foundation

struct HistogramBucket: Codable, Equatable, Sendable {
    let peak: Float
    let rms: Float
}

struct RenderedHistogramBar: Equatable, Sendable {
    let body: Float
    let spike: Float
}

struct TrackHistogram: Codable, Equatable, Sendable {
    static let version = 2
    static let bucketDuration: TimeInterval = 0.25

    let version: Int
    let bucketDuration: TimeInterval
    let checksum: String
    let buckets: [HistogramBucket]

    init(checksum: String, buckets: [HistogramBucket]) {
        self.version = Self.version
        self.bucketDuration = Self.bucketDuration
        self.checksum = checksum
        self.buckets = buckets
    }

    func displayBars(barCount: Int) -> [RenderedHistogramBar] {
        guard !buckets.isEmpty, barCount > 0 else {
            return []
        }

        let rawBars = (0..<barCount).map { index in
            let start = Double(index) / Double(barCount) * Double(buckets.count)
            let end = Double(index + 1) / Double(barCount) * Double(buckets.count)
            let lower = min(Int(start.rounded(.down)), buckets.count - 1)
            let upper = min(max(Int(end.rounded(.up)), lower + 1), buckets.count)
            let window = buckets[lower..<upper]

            let peak = window.reduce(Float.zero) { max($0, $1.peak) }
            let rms = window.reduce(Float.zero) { $0 + $1.rms } / Float(window.count)
            return HistogramBucket(peak: peak, rms: rms)
        }

        let remappedRMS = remapDynamicRange(
            values: rawBars.map(\.rms),
            floorPercentile: 0.10,
            ceilingPercentile: 0.95,
            exponent: 0.78
        )
        let remappedPeak = remapDynamicRange(
            values: rawBars.map(\.peak),
            floorPercentile: 0.20,
            ceilingPercentile: 0.995,
            exponent: 0.58
        )

        return zip(remappedRMS, remappedPeak).map { rms, peak in
            let body = max(0.05, min(rms, 0.9))
            let spike = max(body + 0.02, peak)
            return RenderedHistogramBar(
                body: min(body, 0.92),
                spike: min(max(spike, body), 1)
            )
        }
    }

    private func remapDynamicRange(
        values: [Float],
        floorPercentile: Float,
        ceilingPercentile: Float,
        exponent: Float
    ) -> [Float] {
        guard !values.isEmpty else {
            return []
        }

        let sorted = values.sorted()
        let floorValue = percentile(sorted, fraction: floorPercentile)
        let ceilingValue = max(percentile(sorted, fraction: ceilingPercentile), floorValue + 0.001)

        return values.map { value in
            let normalized = max(0, min(1, (value - floorValue) / (ceilingValue - floorValue)))
            return pow(normalized, exponent)
        }
    }

    private func percentile(_ sortedValues: [Float], fraction: Float) -> Float {
        guard let first = sortedValues.first else {
            return 0
        }

        guard sortedValues.count > 1 else {
            return first
        }

        let position = max(0, min(1, fraction)) * Float(sortedValues.count - 1)
        let lowerIndex = Int(position.rounded(.down))
        let upperIndex = Int(position.rounded(.up))

        if lowerIndex == upperIndex {
            return sortedValues[lowerIndex]
        }

        let weight = position - Float(lowerIndex)
        return sortedValues[lowerIndex] * (1 - weight) + sortedValues[upperIndex] * weight
    }
}
