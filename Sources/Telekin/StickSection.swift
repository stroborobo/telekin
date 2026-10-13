import SwiftUI

/// The dead zone: how far the stick must move before it counts as pressed.
/// The preview shows the dead zone as an inner disc; it deliberately shows no
/// live stick position (the stick may be mapped).
struct StickSection: View {
    let deadZonePercent: Int
    let enabled: Bool
    let setDeadZone: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Stick").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 6)
            HStack(spacing: 16) {
                ZStack {
                    Circle().strokeBorder(.secondary.opacity(0.5), lineWidth: 1)
                    Circle().fill(.secondary.opacity(0.3)).scaleEffect(Double(deadZonePercent) / 100)
                }
                .frame(width: 46, height: 46)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Dead Zone")
                    Slider(value: Binding(get: { Double(deadZonePercent) }, set: { setDeadZone(Int($0.rounded())) }),
                           in: 0...100, step: 1)
                        .disabled(!enabled)
                        .accessibilityLabel("Dead zone")
                        .accessibilityValue("\(deadZonePercent) percent")
                }
                Text("\(deadZonePercent) %").monospacedDigit().frame(minWidth: 40, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator, lineWidth: 0.5))
            .help("How far the stick must move before it counts as pressed. Raise it if the stick drifts.")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
}
