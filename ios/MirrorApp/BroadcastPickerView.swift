import SwiftUI
import ReplayKit

/// Wraps RPSystemBroadcastPickerView so SwiftUI can show Apple's
/// broadcast start/stop button, pre-scoped to our own extension.
struct BroadcastPickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: .zero)
        picker.preferredExtension = "com.rickneware.iphonedump.broadcast"
        picker.showsMicrophoneButton = false
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}
