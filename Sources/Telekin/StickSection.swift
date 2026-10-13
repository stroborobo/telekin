import SwiftUI

/// The dead zone: how far the stick must move before it counts as pressed.
/// The preview shows the dead zone as an inner disc; it deliberately shows no
/// live stick position (the stick may be mapped).
struct StickSection: View {
    let deadZonePercent: Int
    let enabled: Bool
    let setDeadZone: (Int) -> Void

    var body: some View {
        HStack(spacing: 16) {
            Text("Stick").font(.headline)
            Slider(value: Binding(get: { Double(deadZonePercent) }, set: { setDeadZone(Int($0.rounded())) }),
                   in: 0...100, step: 1)
                .frame(maxWidth: 240)
                .disabled(!enabled)
                .accessibilityLabel("Dead zone")
                .accessibilityValue("\(deadZonePercent) percent")
            Text("\(deadZonePercent) %").monospacedDigit().frame(width: 44, alignment: .trailing)
            ZStack {
                Circle().strokeBorder(.secondary.opacity(0.5), lineWidth: 1)
                Circle().fill(.secondary.opacity(0.3)).scaleEffect(Double(deadZonePercent) / 100)
            }
            .frame(width: 36, height: 36)
            .accessibilityHidden(true)
            Spacer()
        }
        .padding()
        .help("How far the stick must move before it counts as pressed. Raise it if the stick drifts.")
    }
}
