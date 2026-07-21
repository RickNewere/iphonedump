import ReplayKit

class SampleHandler: RPBroadcastSampleHandler {
    private let server = FrameServer()
    private let encoder = H264Encoder()
    private var frameCount = 0

    private func log(_ msg: String) {
        NSLog("IPHONEDUMP SampleHandler: \(msg)")
    }

    override func broadcastStarted(withSetupInfo setupInfo: [String : NSObject]?) {
        log("broadcastStarted")
        encoder.onEncodedFrame = { [weak self] data, width, height, orientation in
            self?.server.send(data, width: width, height: height, orientation: orientation)
        }
        server.start()
    }

    override func broadcastPaused() { log("broadcastPaused") }

    override func broadcastResumed() { log("broadcastResumed") }

    override func broadcastFinished() {
        log("broadcastFinished")
        encoder.invalidate()
        server.stop()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        if frameCount == 0 { log("first video sample buffer received from ReplayKit") }
        frameCount += 1

        // ReplayKit keeps the buffer at the portrait panel size and reports the
        // real orientation here (CGImagePropertyOrientation), so the PC can
        // rotate landscape content upright instead of showing it sideways.
        var orientation: UInt32 = 1 // .up
        if let raw = CMGetAttachment(sampleBuffer, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) as? NSNumber {
            orientation = raw.uint32Value
        }
        encoder.encode(sampleBuffer, orientation: orientation)
    }
}
