import SwiftUI
import TelekinCore

/// Shown over the dimmed window while the chain is recorded from the
/// controller; everything else in the window waits. Esc cancels (reason
/// escape), Cancel cancels (reason button).
struct InputRecordingSheet: View {
    let deviceName: String
    let chain: [Input]
    let startedAt: Date
    let timeout: TimeInterval
    let dropsFreeStick: Bool
    let canSetManually: Bool
    let cancel: () -> Void
    let setManually: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "gamecontroller").font(.largeTitle).foregroundStyle(.secondary)
            Text("Press the buttons on \(deviceName)").font(.headline)
            HStack(spacing: 6) {
                ForEach(Array(chain.enumerated()), id: \.offset) { index, input in
                    if index > 0 { Text("+").foregroundStyle(.tertiary) }
                    Chip(text: input.name, dimmed: index < chain.count - 1)
                        .transition(.scale.combined(with: .opacity))
                }
                if !chain.isEmpty { Text("+").foregroundStyle(.tertiary) }
                Chip(text: "?", dashed: true)
            }
            .animation(.snappy, value: chain)
            .frame(minHeight: 28)
            Text("Hold the modifiers, press the input last, then release everything.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if dropsFreeStick {
                Label("The free stick can't be a modifier, so it was left out.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            TimelineView(.animation) { context in
                let left = max(0, timeout - context.date.timeIntervalSince(startedAt))
                ProgressView(value: left, total: timeout)
                    .accessibilityLabel("Time left")
                    .accessibilityValue("\(Int(left.rounded(.up))) seconds")
            }
            .frame(width: 260)
            HStack {
                Button("Cancel", action: cancel)
                if canSetManually { Button("Set Manually", action: setManually) }
            }
        }
        .padding(24)
        .frame(minWidth: 380)
    }
}
