import VideoToolbox

/// Finds out whether this Mac's video encoder can record live in its careful mode.
///
/// That mode makes noticeably smaller and sharper files, but runs at about half the speed. On a
/// large screen a slower Mac would drop frames, so it is only used when there is enough time.
enum EncoderSpeed {
    /// Pixels per second in careful mode, measured once per launch. Takes about 0.2 seconds.
    private static let measurement = Task.detached(priority: .userInitiated) { measure() }
    
    static func canEncodeCarefully(width: Int, height: Int, fps: Int) async -> Bool {
        await measurement.value >= Double(width * height * fps)
    }
    
    private static func measure() -> Double {
        let width = 1920, height = 1080, warmUp = 4, count = 20
        var newSession: VTCompressionSession?
        VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height), codecType: kCMVideoCodecType_HEVC,
                                   encoderSpecification: nil, imageBufferAttributes: nil, compressedDataAllocator: nil,
                                   outputCallback: nil, refcon: nil, compressionSessionOut: &newSession)
        guard let session = newSession else { return 0 }
        defer { VTCompressionSessionInvalidate(session) }
        
        let properties: [CFString: Any] = [
            kVTCompressionPropertyKey_RealTime: true,
            kVTCompressionPropertyKey_AllowFrameReordering: true,
            kVTCompressionPropertyKey_Quality: 0.5,
            kVTCompressionPropertyKey_PrioritizeEncodingSpeedOverQuality: false
        ]
        guard VTSessionSetProperties(session, propertyDictionary: properties as CFDictionary) == noErr else { return 0 }
        
        // Two different frames in turn, so that every frame is a full change
        let frames = [UInt8(60), 150].compactMap { solidFrame(width: width, height: height, brightness: $0) }
        guard frames.count == 2 else { return 0 }
        
        func encode(_ range: Range<Int>) {
            for index in range {
                VTCompressionSessionEncodeFrame(session, imageBuffer: frames[index % 2], presentationTimeStamp: CMTime(value: CMTimeValue(index), timescale: 60),
                                                duration: .invalid, frameProperties: nil, infoFlagsOut: nil) { _, _, _ in }
            }
            VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        }
        encode(0..<warmUp)
        let start = CMClockGetHostTimeClock().time
        encode(warmUp..<warmUp + count)
        let seconds = (CMClockGetHostTimeClock().time - start).seconds
        return seconds > 0 ? Double(width * height * count) / seconds : 0
    }
    
    private static func solidFrame(width: Int, height: Int, brightness: UInt8) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: Any]] as CFDictionary, &buffer)
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        for plane in 0..<2 {
            guard let address = CVPixelBufferGetBaseAddressOfPlane(buffer, plane) else { return nil }
            memset(address, plane == 0 ? Int32(brightness) : 128,
                   CVPixelBufferGetBytesPerRowOfPlane(buffer, plane) * CVPixelBufferGetHeightOfPlane(buffer, plane))
        }
        return buffer
    }
}
