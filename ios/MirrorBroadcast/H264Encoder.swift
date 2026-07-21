import VideoToolbox
import CoreMedia

/// Hardware H.264 encoder for the screen frames delivered by ReplayKit.
/// Recreates the compression session whenever the frame size changes,
/// which happens when the phone is rotated between portrait/landscape.
final class H264Encoder {
    private var session: VTCompressionSession?
    private var width: Int32 = 0
    private var height: Int32 = 0
    private var currentOrientation: UInt32 = 1 // CGImagePropertyOrientation.up

    var onEncodedFrame: ((Data, Int32, Int32, UInt32) -> Void)?
    private var loggedFirstFrame = false

    private func log(_ msg: String) {
        NSLog("IPHONEDUMP H264Encoder: \(msg)")
    }

    func encode(_ sampleBuffer: CMSampleBuffer, orientation: UInt32) {
        currentOrientation = orientation
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let w = Int32(CVPixelBufferGetWidth(pixelBuffer))
        let h = Int32(CVPixelBufferGetHeight(pixelBuffer))
        if session == nil || w != width || h != height {
            rebuildSession(width: w, height: h)
        }
        guard let session else { return }

        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: pixelBuffer,
            presentationTimeStamp: presentationTime,
            duration: .invalid,
            frameProperties: nil,
            sourceFrameRefcon: nil,
            infoFlagsOut: nil
        )
    }

    func invalidate() {
        guard let session else { return }
        VTCompressionSessionInvalidate(session)
        self.session = nil
    }

    private func rebuildSession(width: Int32, height: Int32) {
        invalidate()
        self.width = width
        self.height = height

        let callback: VTCompressionOutputCallback = { refcon, _, status, _, sampleBuffer in
            guard status == noErr, let sampleBuffer, let refcon else { return }
            let encoder = Unmanaged<H264Encoder>.fromOpaque(refcon).takeUnretainedValue()
            encoder.handleEncodedSampleBuffer(sampleBuffer)
        }

        var newSession: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil,
            width: width,
            height: height,
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: callback,
            refcon: Unmanaged.passUnretained(self).toOpaque(),
            compressionSessionOut: &newSession
        )
        guard status == noErr, let newSession else {
            log("VTCompressionSessionCreate FAILED status=\(status) for \(width)x\(height)")
            return
        }
        log("encoder session created for \(width)x\(height)")

        VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Baseline_AutoLevel)
        VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: 60 as CFNumber)
        VTSessionSetProperty(newSession, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: 30 as CFNumber)
        VTCompressionSessionPrepareToEncodeFrames(newSession)

        session = newSession
    }

    private func handleEncodedSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        var isKeyFrame = false
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[CFString: Any]],
           let first = attachments.first {
            isKeyFrame = (first[kCMSampleAttachmentKey_NotSync] as? Bool) != true
        }

        var output = Data()
        if isKeyFrame, let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer) {
            output.append(parameterSetsAsAnnexB(formatDescription))
        }
        output.append(sampleDataAsAnnexB(sampleBuffer))

        if !output.isEmpty {
            if !loggedFirstFrame {
                loggedFirstFrame = true
                log("first H264 frame encoded: \(output.count) bytes, keyframe=\(isKeyFrame)")
            }
            onEncodedFrame?(output, width, height, currentOrientation)
        }
    }

    private func parameterSetsAsAnnexB(_ formatDescription: CMFormatDescription) -> Data {
        var result = Data()
        var count = 0
        CMVideoFormatDescriptionGetH264ParameterSetAtIndex(formatDescription, parameterSetIndex: 0, parameterSetPointerOut: nil, parameterSetSizeOut: nil, parameterSetCountOut: &count, nalUnitHeaderLengthOut: nil)

        for i in 0..<count {
            var pointer: UnsafePointer<UInt8>?
            var size = 0
            CMVideoFormatDescriptionGetH264ParameterSetAtIndex(formatDescription, parameterSetIndex: i, parameterSetPointerOut: &pointer, parameterSetSizeOut: &size, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil)
            guard let pointer else { continue }
            result.append(contentsOf: [0, 0, 0, 1])
            result.append(UnsafeBufferPointer(start: pointer, count: size))
        }
        return result
    }

    /// Converts the AVCC-framed (4-byte length prefixed) NAL units VideoToolbox
    /// produces into Annex-B (start-code prefixed), which is what a plain
    /// ffmpeg pipe on the receiving end expects.
    private func sampleDataAsAnnexB(_ sampleBuffer: CMSampleBuffer) -> Data {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return Data() }

        var length = 0
        var totalLength = 0
        var dataPointer: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(blockBuffer, atOffset: 0, lengthAtOffsetOut: &length, totalLengthOut: &totalLength, dataPointerOut: &dataPointer) == noErr,
              let dataPointer else { return Data() }

        var result = Data()
        var offset = 0
        let lengthHeaderSize = 4
        while offset + lengthHeaderSize <= totalLength {
            var nalLength: UInt32 = 0
            memcpy(&nalLength, dataPointer + offset, lengthHeaderSize)
            nalLength = UInt32(bigEndian: nalLength)
            offset += lengthHeaderSize

            guard offset + Int(nalLength) <= totalLength else { break }
            result.append(contentsOf: [0, 0, 0, 1])
            result.append(Data(bytes: dataPointer + offset, count: Int(nalLength)))
            offset += Int(nalLength)
        }
        return result
    }
}
