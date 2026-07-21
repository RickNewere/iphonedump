import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 24) {
            Text("IphoneDump")
                .font(.largeTitle.bold())

            Text("Connect the Lightning cable, then tap the button below and choose \"IphoneDump Mirror\" to start streaming this screen to the Windows app.")
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .foregroundStyle(.secondary)

            BroadcastPickerView()
                .frame(width: 64, height: 64)
        }
        .padding()
    }
}
