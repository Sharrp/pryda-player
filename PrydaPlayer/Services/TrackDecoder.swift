import Accelerate
import AVFoundation
import CoreMedia
import CryptoKit
import Foundation

/// Everything one decode pass produces.
///
/// The file is read once and both the histogram and the beat grid come out of this. Reading a
/// track twice is the cost the whole cache design exists to avoid.
struct DecodedTrack: Sendable {
    let checksum: String
    let buckets: [HistogramBucket]
    let kickEnvelope: [Float]
    let framesPerSecond: Double
    let duration: TimeInterval
}

/// Turns one audio file into histogram buckets and a kick-band envelope.
///
/// The arithmetic is the same as the sample-at-a-time loop this replaces; Accelerate just runs it
/// a buffer at a time. That matters twice over: indexing finishes sooner, and it leaves more CPU
/// for playback now that indexing keeps running while music plays.
enum TrackDecoder {
    enum Failure: LocalizedError {
        case audioTrackMissing
        case readFailed(String)

        var errorDescription: String? {
            switch self {
            case .audioTrackMissing:
                return "No audio track found."
            case .readFailed(let message):
                return message
            }
        }
    }

    /// Enough audio for a dependable tempo estimate on four-to-the-floor material.
    static let partialAnalysisSeconds: Double = 100

    /// Snapshot of the envelope partway through the decode, enough to publish a provisional beat
    /// grid before the whole file has been read.
    struct PartialEnvelope: Sendable {
        let samples: [Float]
        let framesPerSecond: Double
        let seconds: TimeInterval
    }

    static func decode(
        url: URL,
        expectedDuration: TimeInterval?,
        onProgress: @escaping @Sendable (Double) -> Void,
        onPartialEnvelope: (@Sendable (PartialEnvelope) -> Void)? = nil
    ) async throws -> DecodedTrack {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw Failure.audioTrackMissing
        }

        let formatDescriptions = try await track.load(.formatDescriptions)
        guard
            let formatDescription = formatDescriptions.first,
            let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)
        else {
            throw Failure.readFailed("Audio format description missing.")
        }

        let sampleRate = streamDescription.pointee.mSampleRate
        let channels = max(Int(streamDescription.pointee.mChannelsPerFrame), 1)
        guard sampleRate > 0 else {
            throw Failure.readFailed("Audio format reports a zero sample rate.")
        }

        guard let envelopeBuilder = KickEnvelopeBuilder(sampleRate: sampleRate) else {
            throw Failure.readFailed("Kick-band filter setup failed.")
        }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
        )
        output.alwaysCopiesSampleData = false

        guard reader.canAdd(output) else {
            throw Failure.readFailed("AVAssetReader output setup failed.")
        }

        reader.add(output)
        guard reader.startReading() else {
            throw Failure.readFailed(reader.error?.localizedDescription ?? "AVAssetReader failed to start.")
        }
        defer { reader.cancelReading() }

        let framesPerBucket = max(Int(sampleRate * TrackHistogram.bucketDuration), 1)
        let expectedBucketCount = expectedDuration.map { max(Int($0 / TrackHistogram.bucketDuration), 1) }

        let buffers = DecodeBuffers()
        var buckets: [HistogramBucket] = []
        if let expectedBucketCount {
            buckets.reserveCapacity(expectedBucketCount + 8)
        }

        var bucketPeak: Float = 0
        var bucketSquareSum: Float = 0
        var framesInBucket = 0
        var bufferCounter = 0
        var digest = SHA256()
        var didEmitPartialEnvelope = false

        while reader.status == .reading {
            try Task.checkCancellation()

            guard let sampleBuffer = output.copyNextSampleBuffer() else {
                break
            }

            defer { CMSampleBufferInvalidate(sampleBuffer) }

            guard
                let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer),
                case let dataLength = CMBlockBufferGetDataLength(blockBuffer),
                dataLength > 0
            else {
                continue
            }

            let sampleCount = dataLength / MemoryLayout<Int16>.stride
            let frameCount = sampleCount / channels
            guard frameCount > 0 else {
                continue
            }

            buffers.grow(samples: sampleCount, frames: frameCount)
            let copyResult = CMBlockBufferCopyDataBytes(
                blockBuffer,
                atOffset: 0,
                dataLength: dataLength,
                destination: buffers.pcm
            )
            guard copyResult == noErr else {
                throw Failure.readFailed("Failed to copy audio sample data.")
            }

            digest.update(bufferPointer: UnsafeRawBufferPointer(start: buffers.pcm, count: dataLength))

            buffers.normalize(sampleCount: sampleCount)

            // Bucket peak and RMS are both symmetric across channels, so they can be taken
            // straight off the interleaved block instead of frame by frame.
            var frameOffset = 0
            while frameOffset < frameCount {
                let take = min(framesPerBucket - framesInBucket, frameCount - frameOffset)
                let start = buffers.interleaved + frameOffset * channels
                let span = vDSP_Length(take * channels)

                var peak: Float = 0
                vDSP_maxmgv(start, 1, &peak, span)
                var squareSum: Float = 0
                vDSP_svesq(start, 1, &squareSum, span)

                bucketPeak = max(bucketPeak, peak)
                bucketSquareSum += squareSum
                framesInBucket += take
                frameOffset += take

                if framesInBucket == framesPerBucket {
                    buckets.append(
                        HistogramBucket(
                            peak: min(bucketPeak, 1),
                            rms: sqrt(bucketSquareSum / Float(framesPerBucket * channels))
                        )
                    )
                    bucketPeak = 0
                    bucketSquareSum = 0
                    framesInBucket = 0
                }
            }

            buffers.downmix(frameCount: frameCount, channels: channels)
            envelopeBuilder.append(mono: buffers.mono, count: frameCount)

            if !didEmitPartialEnvelope,
               let onPartialEnvelope,
               case let seconds = Double(envelopeBuilder.envelope.count) / envelopeBuilder.framesPerSecond,
               seconds >= partialAnalysisSeconds {
                didEmitPartialEnvelope = true
                onPartialEnvelope(
                    PartialEnvelope(
                        samples: envelopeBuilder.envelope,
                        framesPerSecond: envelopeBuilder.framesPerSecond,
                        seconds: seconds
                    )
                )
            }

            bufferCounter += 1
            if bufferCounter.isMultiple(of: 24) {
                if let expectedBucketCount {
                    onProgress(min(Double(buckets.count) / Double(expectedBucketCount), 1))
                }
                await Task.yield()
            }
        }

        if reader.status == .failed {
            throw Failure.readFailed(reader.error?.localizedDescription ?? "Audio decode failed.")
        }

        if framesInBucket > 0 {
            buckets.append(
                HistogramBucket(
                    peak: min(bucketPeak, 1),
                    rms: sqrt(bucketSquareSum / Float(framesInBucket * channels))
                )
            )
        }

        envelopeBuilder.finish()

        return DecodedTrack(
            checksum: digest.finalize().map { String(format: "%02x", $0) }.joined(),
            buckets: buckets,
            kickEnvelope: envelopeBuilder.envelope,
            framesPerSecond: envelopeBuilder.framesPerSecond,
            duration: Double(buckets.count) * TrackHistogram.bucketDuration
        )
    }
}

/// Scratch space reused across every sample buffer in a decode.
///
/// Sample buffers arrive a few thousand frames at a time, so allocating per buffer costs more than
/// the arithmetic does. Held as a class purely so `deinit` frees the allocations.
private final class DecodeBuffers {
    private(set) var pcm: UnsafeMutablePointer<Int16>
    private(set) var interleaved: UnsafeMutablePointer<Float>
    private(set) var mono: UnsafeMutablePointer<Double>
    private var monoFloat: UnsafeMutablePointer<Float>
    private var sampleCapacity = 0
    private var frameCapacity = 0

    init() {
        pcm = UnsafeMutablePointer<Int16>.allocate(capacity: 1)
        interleaved = UnsafeMutablePointer<Float>.allocate(capacity: 1)
        mono = UnsafeMutablePointer<Double>.allocate(capacity: 1)
        monoFloat = UnsafeMutablePointer<Float>.allocate(capacity: 1)
    }

    deinit {
        pcm.deallocate()
        interleaved.deallocate()
        mono.deallocate()
        monoFloat.deallocate()
    }

    func grow(samples: Int, frames: Int) {
        if samples > sampleCapacity {
            pcm.deallocate()
            interleaved.deallocate()
            sampleCapacity = samples
            pcm = UnsafeMutablePointer<Int16>.allocate(capacity: samples)
            interleaved = UnsafeMutablePointer<Float>.allocate(capacity: samples)
        }

        if frames > frameCapacity {
            mono.deallocate()
            monoFloat.deallocate()
            frameCapacity = frames
            mono = UnsafeMutablePointer<Double>.allocate(capacity: frames)
            monoFloat = UnsafeMutablePointer<Float>.allocate(capacity: frames)
        }
    }

    /// 16-bit PCM to normalised float, in place from `pcm` into `interleaved`.
    func normalize(sampleCount: Int) {
        vDSP_vflt16(pcm, 1, interleaved, 1, vDSP_Length(sampleCount))
        var divisor = Float(Int16.max)
        vDSP_vsdiv(interleaved, 1, &divisor, interleaved, 1, vDSP_Length(sampleCount))
    }

    /// Signed channel average into `mono`. The kick-band filter needs signal, not magnitude.
    func downmix(frameCount: Int, channels: Int) {
        let length = vDSP_Length(frameCount)

        guard channels > 1 else {
            vDSP_vspdp(interleaved, 1, mono, 1, length)
            return
        }

        // Sum the channels straight out of the interleaved block; no copy pass needed.
        let stride = vDSP_Stride(channels)
        vDSP_vadd(interleaved, stride, interleaved + 1, stride, monoFloat, 1, length)
        for channel in 2..<channels {
            vDSP_vadd(monoFloat, 1, interleaved + channel, stride, monoFloat, 1, length)
        }

        var scale = 1 / Float(channels)
        vDSP_vsmul(monoFloat, 1, &scale, monoFloat, 1, length)
        vDSP_vspdp(monoFloat, 1, mono, 1, length)
    }
}
