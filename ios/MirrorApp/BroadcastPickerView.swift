import SwiftUI
import ReplayKit

/// Wraps RPSystemBroadcastPickerView so SwiftUI can show Apple's
/// broadcast start/stop button, pre-scoped to our own extension.
/// The system button draws its own broadcast glyph (two concentric circles)
/// that overlaps our "Avvia streaming" label, so we hide that glyph and keep
/// the button only as an invisible tap target filling the blue box.
struct BroadcastPickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 260, height: 64))
        picker.preferredExtension = "com.rickneware.iphonedump.broadcast"
        picker.showsMicrophoneButton = false
        hideSystemGlyph(picker)
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        hideSystemGlyph(uiView)
    }

    // Make the embedded system button fill the frame as the tap target while
    // hiding its glyph, so only the blue box and our own label are visible.
    private func hideSystemGlyph(_ picker: RPSystemBroadcastPickerView) {
        for case let button as UIButton in picker.subviews {
            button.frame = picker.bounds
            button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            button.imageView?.alpha = 0
            button.tintColor = .clear
            button.setImage(UIImage(), for: .normal)
        }
    }
}
