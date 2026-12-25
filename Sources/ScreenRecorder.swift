import AppKit
@preconcurrency import AVFoundation
import ScreenCaptureKit

struct RecordingOptions {
    var resolution = "native"   // "native", "1080p" or "720p"
    var fps = 60
    var quality = "balanced"    // "low", "medium", "balanced", "high" or "ultra"
    var usesMicrophone = false
    var area: CGRect?           // In screen coordinates; nil records the whole screen
}

enum RecordingError: LocalizedError {
    case screenAccess, microphoneAccess, microphoneMuted, noMicrophone, noDisplay
    
    var errorDescription: String? {
        switch self {
        case .screenAccess: return "Allow Mac ASC under Screen Recording in System Settings, then reopen the app."
        case .microphoneAccess: return "Allow Mac ASC under Microphone in System Settings, or turn the microphone off."
        case .microphoneMuted: return "The microphone is muted on the System page. Unmute it there, or turn the microphone off here."
        case .noMicrophone: return "No microphone found. Connect one, or turn the microphone off."
        case .noDisplay: return "The screen to record was not found."
        }
    }
    
    /// Page of System Settings where the user can fix the problem
    var settingsURL: URL? {
        switch self {
        case .screenAccess: return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        case .microphoneAccess: return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        default: return nil
        }
    }
}

/// Records a screen with ScreenCaptureKit, and optionally the microphone, into one movie file.
@MainActor
final class ScreenRecorder: NSObject {
    /// Called when a recording ends for any reason. The URL is nil if nothing was saved.
    var onFinish: ((URL?, Error?) -> Void)?
    
    private var stream: SCStream?
    private var microphone: AVCaptureSession?
    private var writer: RecordingWriter?
    private var activity: NSObjectProtocol?
    
    func start(savingTo url: URL, options: RecordingOptions) async throws {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else { throw RecordingError.screenAccess }
        if options.usesMicrophone {
            guard await AVCaptureDevice.requestAccess(for: .audio) else { throw RecordingError.microphoneAccess }
        }
        
        // Record the screen holding the selected area, or the one the user is working on
        let point = options.area.map { CGPoint(x: $0.midX, y: $0.midY) } ?? NSEvent.mouseLocation
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }) ?? NSScreen.main,
              let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let display = content.displays.first(where: { $0.displayID == displayID }) else { throw RecordingError.noDisplay }
        
        let source = Self.sourceRect(for: options.area, on: screen.frame)
        let size = Self.outputSize(for: source.size, scale: screen.backingScaleFactor, resolution: options.resolution)
        
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = source
        configuration.width = size.width
        configuration.height = size.height
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(options.fps))
        configuration.queueDepth = 6
        // The encoder's own format, so frames reach it without being converted or copied
        configuration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        configuration.colorMatrix = CGDisplayStream.yCbCrMatrix_ITU_R_709_2
        configuration.colorSpaceName = CGColorSpace.sRGB
        configuration.showsCursor = true
        if #available(macOS 14.0, *) { configuration.captureResolution = .best }
        if #available(macOS 15.0, *) { configuration.showMouseClicks = true }
        
        let isCareful = await EncoderSpeed.canEncodeCarefully(width: size.width, height: size.height, fps: options.fps)
        let writer = try RecordingWriter(url: url, width: size.width, height: size.height, fps: options.fps,
                                         quality: options.quality, isCareful: isCareful, hasAudio: options.usesMicrophone)
        writer.onFailure = { [weak self] error in
            Task { @MainActor in await self?.finish(error: error) }
        }
        self.writer = writer
        
        do {
            // The microphone takes a moment to start, so it goes first: sound is then there from the first frame
            if options.usesMicrophone { try await startMicrophone(writer) }
            
            // Keep Mac ASC's own windows out of the picture
            let ownApp = content.applications.filter { $0.processID == getpid() }
            let filter = SCContentFilter(display: display, excludingApplications: ownApp, exceptingWindows: [])
            let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
            try stream.addStreamOutput(writer, type: .screen, sampleHandlerQueue: writer.queue)
            try await stream.startCapture()
            self.stream = stream
        } catch {
            stopMicrophone()
            self.writer = nil
            await writer.cancel()
            throw error
        }
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleDisplaySleepDisabled], reason: "Recording the screen")
    }
    
    func pause() { writer?.pause() }
    func resume() { writer?.resume() }
    func stop() async { await finish(error: nil) }
    
    private func finish(error: Error?) async {
        // Whoever gets here first takes the writer, so a recording is only finished once
        guard let writer else { return }
        self.writer = nil
        let stream = self.stream
        self.stream = nil
        
        writer.markEnd()
        try? await stream?.stopCapture()
        stopMicrophone()
        let result = await writer.finish()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        onFinish?(result.url, error ?? result.error)
    }
    
    // MARK: - Microphone
    
    private func startMicrophone(_ writer: RecordingWriter) async throws {
        guard let device = AVCaptureDevice.default(for: .audio) else { throw RecordingError.noMicrophone }
        let session = AVCaptureSession()
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = RecordingWriter.microphoneFormat
        output.setSampleBufferDelegate(writer, queue: writer.queue)
        guard session.canAddInput(input), session.canAddOutput(output) else { throw RecordingError.noMicrophone }
        session.addInput(input)
        session.addOutput(output)
        microphone = session
        
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                session.startRunning()
                continuation.resume()
            }
        }
        writer.setMicrophoneClock(session.synchronizationClock)
    }
    
    private func stopMicrophone() {
        guard let session = microphone else { return }
        microphone = nil
        DispatchQueue.global(qos: .userInitiated).async { session.stopRunning() }
    }
    
    // MARK: - Geometry
    
    /// Converts an area from AppKit's coordinates (origin at the bottom left of the main screen)
    /// to the display's own (origin at its top left)
    nonisolated static func sourceRect(for area: CGRect?, on screen: CGRect) -> CGRect {
        let whole = CGRect(origin: .zero, size: screen.size)
        guard let area else { return whole }
        let local = CGRect(x: area.minX - screen.minX, y: screen.maxY - area.maxY, width: area.width, height: area.height)
        let visible = local.intersection(whole).integral
        return visible.isEmpty ? whole : visible
    }
    
    /// Video size in pixels. Never larger than what is on screen, and even, as the encoder requires.
    nonisolated static func outputSize(for size: CGSize, scale: CGFloat, resolution: String) -> (width: Int, height: Int) {
        let pixels = CGSize(width: size.width * scale, height: size.height * scale)
        let limit: CGFloat = resolution == "1080p" ? 1080 : (resolution == "720p" ? 720 : .infinity)
        let factor = min(1, limit / pixels.height, 8192 / max(pixels.width, pixels.height))
        func even(_ value: CGFloat) -> Int { max(2, Int((value * factor / 2).rounded()) * 2) }
        return (even(pixels.width), even(pixels.height))
    }
}

extension ScreenRecorder: SCStreamDelegate {
    /// The system ended the capture, for example because the display was unplugged or the user
    /// clicked Stop Sharing in the menu bar. What was recorded so far is still saved.
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        let wasStoppedByUser = (error as NSError).code == SCStreamError.Code.userStopped.rawValue
        Task { @MainActor in await self.finish(error: wasStoppedByUser ? nil : error) }
    }
}
