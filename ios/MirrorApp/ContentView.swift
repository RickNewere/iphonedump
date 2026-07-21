import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 24) {
            Text("IphoneDump")
                .font(.largeTitle.bold())

            Text("Collega il cavo, poi tocca il pulsante blu qui sotto e scegli \"IphoneDump Mirror\" per avviare lo streaming verso il PC.")
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .foregroundStyle(.secondary)

            // The blue box is the tap target. The system broadcast button fills
            // it, so tapping anywhere on the blue area opens Apple's start sheet.
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.blue)
                Text("Avvia streaming")
                    .font(.headline)
                    .foregroundColor(.white)
                BroadcastPickerView()
            }
            .frame(width: 260, height: 64)

            Text("Se non parte, apri Centro di Controllo, tieni premuto Registrazione schermo e scegli IphoneDump Mirror.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .foregroundStyle(.tertiary)
        }
        .padding()
    }
}
