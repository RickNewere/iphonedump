import ReplayKit

class SampleHandler: RPBroadcastSampleHandler {
    private let server = FrameServer()
    private let encoder = H264Encoder()

    override func broadcastStarted(withSetupInfo setupInfo: [String : NSObject]?) {
        encoder.onEncodedFrame = { [weak self] data, width, height in
            self?.server.send(data, width: width, height: height)
        }
        server.start()
    }

    override func broadcastPaused() {}

    override func broadcastResumed() {}

    override func broadcastFinished() {
        encoder.invalidate()
        server.stop()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }
        encoder.encode(sampleBuffer)
    }
}
