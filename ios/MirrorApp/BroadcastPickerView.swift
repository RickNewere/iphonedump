import SwiftUI
import ReplayKit

/// Wraps RPSystemBroadcastPickerView so SwiftUI can show Apple's
/// broadcast start/stop button, pre-scoped to our own extension.
/// The system button's glyph is often invisible against the background,
/// so we force a visible tint and let the whole framed area be the tap target.
struct BroadcastPickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 260, height: 64))
        picker.preferredExtension = "com.rickneware.iphonedump.broadcast"
        picker.showsMicrophoneButton = false
        // Make the embedded system button fill the frame and be clearly visible.
        for case let button as UIButton in picker.subviews {
            button.frame = picker.bounds
            button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            button.imageView?.tintColor = .white
            button.tintColor = .white
        }
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}
