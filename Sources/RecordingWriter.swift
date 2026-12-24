@preconcurrency import AVFoundation
import ScreenCaptureKit
import VideoToolbox

/// Encodes screen frames and microphone sound into a movie file.
///
/// Picture and sound carry timestamps from the same clock and are shifted by the same amount after
/// a pause, which keeps them in sync. Everything runs on `queue`, where the samples also arrive.
final class RecordingWriter: NSObject, @unchecked Sendable {
    private static let audioRate = 48_000
    /// The microphone delivers one channel of 16-bit samples
    static let microphoneFormat: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: audioRate,
        AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsFloatKey: false,
        AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsNonInterleaved: false
    ]
    
    let queue = DispatchQueue(label: "com.rian445.MacASC.recording", qos: .userInitiated)
    var onFailure: ((Error) -> Void)?
    
    private let url: URL
    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let audio: AVAssetWriterInput?
    private let frameDuration: CMTime
    private let hostClock: CMClock
    private var microphoneClock: CMClock?
    private var heartbeat: DispatchSourceTimer?
    
    private var hasStarted = false
    private var hasFailed = false
    /// Time spent paused so far, removed from every timestamp
    private var pausedTime = CMTime.zero
    private var pauseStart: CMTime?
    private var lastResume = CMTime.negativeInfinity
    private var end: CMTime?
    private var lastFrame: CVPixelBuffer?
    private var lastVideoTime = CMTime.negativeInfinity
    /// Movie time of the first sound sample, and the number of samples written since
    private var audioStart: CMTime?
    private var audioSampleCount = 0
    
    init(url: URL, width: Int, height: Int, fps: Int, quality: String, isCareful: Bool, hasAudio: Bool, clock: CMClock = CMClockGetHostTimeClock()) throws {
        self.url = url
        hostClock = clock
        frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        // Saves regularly, so a crash or power cut doesn't lose the recording
        writer.movieFragmentInterval = CMTime(value: 10, timescale: 1)
        
        video = AVAssetWriterInput(mediaType: .video, outputSettings: Self.videoSettings(
            width: width, height: height, fps: fps, quality: quality, isCareful: isCareful
        ))
        video.expectsMediaDataInRealTime = true
        video.mediaTimeScale = 600
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: nil)
        writer.add(video)
        
        if hasAudio {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: Self.audioRate,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: quality == "high" || quality == "ultra" ? 128_000 : 64_000   // Plenty for a voice
            ])
            input.expectsMediaDataInRealTime = true
            writer.add(input)
            audio = input
        } else {
            audio = nil
        }
        super.init()
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }
    
    static func videoSettings(width: Int, height: Int, fps: Int, quality: String, isCareful: Bool) -> [String: Any] {
        [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoQualityKey: encoderQuality(quality, isCareful: isCareful),
                kVTCompressionPropertyKey_PrioritizeEncodingSpeedOverQuality as String: !isCareful,
                AVVideoAllowFrameReorderingKey: true,
                AVVideoExpectedSourceFrameRateKey: fps,
                // Complete frames are large on a screen full of text. Fewer of them make smaller files,
                // but jumping to a moment in the movie takes longer the further apart they are.
                AVVideoMaxKeyFrameIntervalKey: fps * 30,
                AVVideoMaxKeyFrameIntervalDurationKey: 30
            ] as [String: Any]
        ]
    }
    
    /// Constant quality rather than a fixed bitrate: still screens take almost no space, and movement
    /// gets the data it needs. The careful encoder reaches the same picture with a lower value.
    private static func encoderQuality(_ quality: String, isCareful: Bool) -> Double {
        switch quality {
        case "low": return isCareful ? 0.4 : 0.45   // Below this, small text smudges while scrolling
        case "medium": return isCareful ? 0.5 : 0.55
        case "high": return isCareful ? 0.65 : 0.7
        case "ultra": return isCareful ? 0.8 : 0.85
        default: return isCareful ? 0.6 : 0.65
        }
    }
    
    // MARK: - Control
    
    /// Call before the first frame arrives
    func setMicrophoneClock(_ clock: CMClock?) {
        queue.sync { microphoneClock = clock }
    }
    
    func pause() {
        let now = hostClock.time
        queue.async {
            guard self.pauseStart == nil else { return }
            self.pauseStart = now
        }
    }
    
    func resume() {
        let now = hostClock.time
        queue.async {
            guard let start = self.pauseStart else { return }
            self.pausedTime = self.pausedTime + (now - start)
            self.lastResume = now
            self.pauseStart = nil
            // The screen may have changed during the pause and be still now
            if let frame = self.lastFrame { self.write(frame, at: now) }
        }
    }
    
    /// Sets where the movie ends. Later samples are ignored.
    func markEnd() {
        let now = hostClock.time
        queue.async { if self.end == nil { self.end = self.pauseStart ?? now } }
    }
    
    /// Completes the file. The URL is nil if nothing was recorded.
    func finish() async -> (url: URL?, error: Error?) {
        markEnd()
        return await withCheckedContinuation { continuation in
            queue.async {
                self.heartbeat?.cancel()
                guard self.hasStarted, let end = self.end, self.writer.status == .writing else {
                    let error = self.writer.error
                    self.discard()
                    // A failed movie with saved fragments can still be opened
                    let isRecoverable = error != nil && self.hasStarted && FileManager.default.fileExists(atPath: self.url.path)
                    continuation.resume(returning: (isRecoverable ? self.url : nil, error))
                    return
                }
                // The capture only sends changed frames, so hold the last one until the end
                if let frame = self.lastFrame { self.write(frame, at: end - self.frameDuration) }
                self.video.markAsFinished()
                self.audio?.markAsFinished()
                self.writer.endSession(atSourceTime: end - self.pausedTime)
                self.writer.finishWriting {
                    let isSaved = self.writer.status == .completed
                    continuation.resume(returning: (isSaved ? self.url : nil, self.writer.error))
                }
            }
        }
    }
    
    /// Gives up on a recording that couldn't start
    func cancel() async {
        await withCheckedContinuation { continuation in
            queue.async {
                self.heartbeat?.cancel()
                self.discard()
                continuation.resume()
            }
        }
    }
    
    /// Cancelling also deletes the file. A writer that already failed keeps what it saved.
    private func discard() {
        if writer.status == .writing { writer.cancelWriting() }
    }
    
    // MARK: - Samples (called on `queue`)
    
    func appendFrame(_ frame: CVPixelBuffer, at time: CMTime) {
        lastFrame = frame
        guard time < pauseStart ?? .positiveInfinity, time < end ?? .positiveInfinity else { return }
        write(frame, at: max(time, lastResume))
    }
    
    private func write(_ frame: CVPixelBuffer, at time: CMTime) {
        guard !hasFailed else { return }
        var movieTime = CMTimeConvertScale(time - pausedTime, timescale: 600, method: .roundHalfAwayFromZero)
        if !hasStarted {
            hasStarted = true
            writer.startSession(atSourceTime: movieTime)
            startHeartbeat()
        } else if movieTime <= lastVideoTime {
            // A repeated frame got in just before this newer one. Keep this one, right after it.
            movieTime = lastVideoTime + CMTime(value: 1, timescale: 600)
        }
        guard video.isReadyForMoreMediaData else { return }
        if adaptor.append(frame, withPresentationTime: movieTime) {
            lastVideoTime = movieTime
        } else {
            reportFailure()
        }
    }
    
    func appendAudio(_ sample: CMSampleBuffer) {
        guard let audio, hasStarted, !hasFailed else { return }
        // Microphones run on their own clock. Screen frames use the host clock, so convert to that one.
        let time = microphoneClock.map { CMSyncConvertTime(sample.presentationTimeStamp, from: $0, to: hostClock) } ?? sample.presentationTimeStamp
        // Sound arrives slightly late, so go by when it was heard, not by when it got here
        guard time >= lastResume, time < pauseStart ?? .positiveInfinity, time < end ?? .positiveInfinity,
              audio.isReadyForMoreMediaData, var sound = Self.samples(in: sample) else { return }
        
        let movieTime = time - pausedTime
        let start = audioStart ?? movieTime
        audioStart = start
        
        // The encoder joins sound end to end and ignores gaps, so any difference between where this
        // piece belongs and where it would land has to be corrected here to stay in sync.
        let rate = Double(Self.audioRate)
        let offset = Int(((movieTime - start).seconds * rate).rounded()) - audioSampleCount
        if offset > Self.audioRate / 50 {
            sound.insert(contentsOf: repeatElement(0, count: offset), at: 0)   // A pause or lost sound
        } else if offset < -Self.audioRate / 50 {
            sound.removeFirst(min(-offset, sound.count))
        } else {
            // The microphone's clock runs slightly fast or slow. A few samples per piece are inaudible.
            let correction = max(-4, min(4, offset / (Self.audioRate / 1000)))
            if correction > 0, let last = sound.last {
                sound.append(contentsOf: repeatElement(last, count: correction))
            } else {
                sound.removeLast(min(-correction, sound.count))
            }
        }
        guard !sound.isEmpty else { return }
        
        let position = start + CMTime(value: CMTimeValue(audioSampleCount), timescale: CMTimeScale(Self.audioRate))
        guard let corrected = Self.sampleBuffer(of: sound, at: position, format: sample.formatDescription) else { return }
        if audio.append(corrected) {
            audioSampleCount += sound.count
        } else {
            reportFailure()
        }
    }
    
    /// Repeats the last frame once a second on a still screen, so the movie can be searched smoothly
    private func startHeartbeat() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(100))
        timer.setEventHandler { [weak self] in
            guard let self, self.pauseStart == nil, self.end == nil, let frame = self.lastFrame else { return }
            let now = self.hostClock.time
            if (now - self.pausedTime - self.lastVideoTime).seconds > 0.9 { self.write(frame, at: now) }
        }
        timer.resume()
        heartbeat = timer
    }
    
    private func reportFailure() {
        guard !hasFailed else { return }
        hasFailed = true
        onFailure?(writer.error ?? CocoaError(.fileWriteUnknown))
    }
    
    private static func samples(in buffer: CMSampleBuffer) -> [Int16]? {
        guard let block = buffer.dataBuffer, block.dataLength >= 2 else { return nil }
        var samples = [Int16](repeating: 0, count: block.dataLength / 2)
        let status = samples.withUnsafeMutableBytes {
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!)
        }
        return status == kCMBlockBufferNoErr ? samples : nil
    }
    
    private static func sampleBuffer(of samples: [Int16], at time: CMTime, format: CMFormatDescription?) -> CMSampleBuffer? {
        guard let format else { return nil }
        let length = samples.count * 2
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: length, blockAllocator: nil, customBlockSource: nil,
                                           offsetToData: 0, dataLength: length, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard let block else { return nil }
        let status = samples.withUnsafeBytes {
            CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: length)
        }
        guard status == kCMBlockBufferNoErr else { return nil }
        var buffer: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: samples.count,
                                                             presentationTimeStamp: time, packetDescriptions: nil, sampleBufferOut: &buffer)
        return buffer
    }
}

extension RecordingWriter: SCStreamOutput {
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        // Still screens produce empty "idle" samples, which are skipped
        guard type == .screen, let frame = sample.imageBuffer,
              let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              let status = info[.status] as? Int, status == SCFrameStatus.complete.rawValue else { return }
        appendFrame(frame, at: sample.presentationTimeStamp)
    }
}

extension RecordingWriter: AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        appendAudio(sample)
    }
}
