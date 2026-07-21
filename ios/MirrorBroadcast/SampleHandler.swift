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
        encoder.onEncodedFrame = { [weak self] data, width, height in
            self?.server.send(data, width: width, height: height)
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
        encoder.encode(sampleBuffer)
    }
}
