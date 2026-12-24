@preconcurrency import AVFoundation
import CoreImage

/// Makes a small 1080p copy of a recording. The original is never touched.
///
/// The space is saved by shrinking the picture, so there are far fewer pixels to store, and encoding
/// it again without the time limit of live recording. Frame times and sound are kept as they are.
final class RecordingCompressor: @unchecked Sendable {
    enum Failure: LocalizedError {
        case unreadable, incomplete, notSmaller
        
        var errorDescription: String? {
            switch self {
            case .unreadable: return "The recording couldn't be read, so it wasn't compressed."
            case .incomplete: return "Compressing didn't finish properly. Your recording is unchanged."
            case .notSmaller: return "This recording is already small. Compressing it wouldn't save space."
            }
        }
    }
    
    private static let suffix = "_1080p"
    
    /// Where the compressed copy of a recording goes
    static func destination(for url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(url.deletingPathExtension().lastPathComponent + suffix + ".mov")
    }
    
    /// Whether this is one of our recordings, is larger than 1080p and has no compressed copy yet
    static func canCompress(_ url: URL) async -> Bool {
        let name = url.deletingPathExtension().lastPathComponent
        guard name.hasPrefix("recording_"), !name.hasSuffix(suffix),
              !FileManager.default.fileExists(atPath: destination(for: url).path),
              let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
              let size = try? await track.load(.naturalSize) else { return false }
        return size.height > 1080
    }
    
    private let lock = NSLock()
    private var _isPaused = false
    private var _isCancelled = false
    
    /// Set while recording, which needs the video encoder for itself
    var isPaused: Bool {
        get { lock.withLock { _isPaused } }
        set { lock.withLock { _isPaused = newValue } }
    }
    private var isCancelled: Bool { lock.withLock { _isCancelled } }
    func cancel() { lock.withLock { _isCancelled = true } }
    
    /// Returns the compressed copy, or nil if cancelled
    func compress(_ url: URL, onProgress: @escaping @Sendable (Double) -> Void) async throws -> URL? {
        let fileManager = FileManager.default
        let destination = Self.destination(for: url)
        // Work in a temporary folder on the same disk, so an unfinished file never shows up among the recordings
        let folder = try fileManager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: destination, create: true)
        defer { try? fileManager.removeItem(at: folder) }
        let output = folder.appendingPathComponent(destination.lastPathComponent)
        
        guard try await encode(url, to: output, onProgress: onProgress) else { return nil }
        try await check(output, against: url)
        guard let oldSize = Self.size(of: url), let newSize = Self.size(of: output), newSize < oldSize else { throw Failure.notSmaller }
        try fileManager.moveItem(at: output, to: destination)
        return destination
    }
    
    // MARK: - Encoding
    
    private func encode(_ url: URL, to output: URL, onProgress: @escaping @Sendable (Double) -> Void) async throws -> Bool {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else { throw Failure.unreadable }
        let (naturalSize, frameRate) = try await videoTrack.load(.naturalSize, .nominalFrameRate)
        let audioTrack = try await asset.loadTracks(withMediaType: .audio).first
        let audioFormat = try await audioTrack?.load(.formatDescriptions).first
        let size = ScreenRecorder.outputSize(for: naturalSize, scale: 1, resolution: "1080p")
        
        let reader = try AVAssetReader(asset: asset)
        let writer = try AVAssetWriter(outputURL: output, fileType: .mov)
        
        let pixelFormat: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ]
        let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: pixelFormat)
        videoOutput.alwaysCopiesSampleData = false
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: RecordingWriter.videoSettings(
            width: size.width, height: size.height, fps: max(30, Int(frameRate.rounded(.up))), quality: "balanced", isCareful: true
        ))
        videoInput.mediaTimeScale = 600
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: pixelFormat.merging([
            kCVPixelBufferWidthKey as String: size.width,
            kCVPixelBufferHeightKey as String: size.height
        ]) { $1 })
        reader.add(videoOutput)
        writer.add(videoInput)
        
        let shrinker = Shrinker(from: naturalSize, to: CGSize(width: size.width, height: size.height))
        var tracks = [Track(input: videoInput) {
            guard let sample = videoOutput.copyNextSampleBuffer() else { return false }
            guard let frame = sample.imageBuffer else { return true }
            guard let pool = adaptor.pixelBufferPool, let smaller = shrinker.shrink(frame, using: pool) else { return false }
            let time = sample.presentationTimeStamp
            onProgress(min(1, time.seconds / max(0.1, duration.seconds)))
            return adaptor.append(smaller, withPresentationTime: time)
        }]
        
        if let audioTrack, let audioFormat {
            // The sound is already small, so it is copied as it is
            let audioOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: nil)
            let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: audioFormat)
            reader.add(audioOutput)
            writer.add(audioInput)
            tracks.append(Track(input: audioInput) {
                guard let sample = audioOutput.copyNextSampleBuffer() else { return false }
                return sample.numSamples == 0 || audioInput.append(sample)
            })
        }
        guard reader.startReading() else { throw reader.error ?? Failure.unreadable }
        guard writer.startWriting() else { throw writer.error ?? Failure.incomplete }
        writer.startSession(atSourceTime: .zero)
        
        await withTaskGroup(of: Void.self) { group in
            for track in tracks { group.addTask { await self.copy(track) } }
        }
        guard !isCancelled, reader.status == .completed, writer.status == .writing else {
            let error = writer.error ?? reader.error ?? Failure.incomplete
            reader.cancelReading()
            writer.cancelWriting()
            if isCancelled { return false }
            throw error
        }
        writer.endSession(atSourceTime: duration)
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure.incomplete }
        return true
    }
    
    /// A track being copied. `copyNext` moves one sample and returns false at the end. Each is only used on its own queue.
    private struct Track: @unchecked Sendable {
        let input: AVAssetWriterInput
        let copyNext: () -> Bool
    }
    
    private func copy(_ track: Track) async {
        let queue = DispatchQueue(label: "com.rian445.MacASC.compressing", qos: .utility)
        await withCheckedContinuation { continuation in
            var isDone = false
            track.input.requestMediaDataWhenReady(on: queue) {
                while !isDone && track.input.isReadyForMoreMediaData {
                    while self.isPaused && !self.isCancelled { usleep(200_000) }
                    if self.isCancelled || !autoreleasepool(invoking: track.copyNext) {
                        isDone = true
                        track.input.markAsFinished()
                        continuation.resume()
                    }
                }
            }
        }
    }
    
    /// Makes sure nothing is missing before the copy is shown
    private func check(_ copy: URL, against original: URL) async throws {
        let new = AVURLAsset(url: copy), old = AVURLAsset(url: original)
        for type in [AVMediaType.video, .audio] {
            guard let oldTrack = try await old.loadTracks(withMediaType: type).first else { continue }
            guard let newTrack = try await new.loadTracks(withMediaType: type).first else { throw Failure.incomplete }
            let oldRange = try await oldTrack.load(.timeRange), newRange = try await newTrack.load(.timeRange)
            guard abs((oldRange.duration - newRange.duration).seconds) < 0.1 else { throw Failure.incomplete }
        }
    }
    
    private static func size(of url: URL) -> Int? {
        try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int
    }
}

/// Shrinks frames on the graphics chip with a Lanczos filter, which keeps small text crisp
private final class Shrinker {
    // Without color spaces, the values pass through as they are and colors can't shift
    private let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(), .cacheIntermediates: false])
    private let filter = CIFilter(name: "CILanczosScaleTransform")
    private let size: CGSize
    
    init(from oldSize: CGSize, to newSize: CGSize) {
        size = newSize
        let scale = newSize.height / oldSize.height
        filter?.setValue(scale, forKey: kCIInputScaleKey)
        filter?.setValue(newSize.width / oldSize.width / scale, forKey: kCIInputAspectRatioKey)
    }
    
    func shrink(_ frame: CVPixelBuffer, using pool: CVPixelBufferPool) -> CVPixelBuffer? {
        var output: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &output)
        filter?.setValue(CIImage(cvPixelBuffer: frame, options: [.colorSpace: NSNull()]).clampedToExtent(), forKey: kCIInputImageKey)
        guard let output, let image = filter?.outputImage else { return nil }
        CVBufferPropagateAttachments(frame, output)
        context.render(image, to: output, bounds: CGRect(origin: .zero, size: size), colorSpace: nil)
        return output
    }
}
