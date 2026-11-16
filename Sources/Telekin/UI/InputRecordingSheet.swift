import SwiftUI
import TelekinCore

/// Shown over the dimmed window while the chain is recorded from the
/// controller; everything else in the window waits. Esc cancels (reason
/// escape), Cancel cancels (reason button).
struct InputRecordingSheet: View {
    let runtime: DeviceRuntime
    let chain: [Input]
    let startedAt: Date
    let timeout: TimeInterval
    let dropsFreeStick: Bool
    let canSetManually: Bool
    let cancel: () -> Void
    let setManually: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text("Press the buttons on \(runtime.deviceType.name)").font(.headline).padding(.bottom, 14)
            HStack(spacing: 6) {
                ForEach(Array(chain.enumerated()), id: \.offset) { index, input in
                    if index > 0 { Text("+").foregroundStyle(.tertiary) }
                    Chip(input: input, on: runtime, live: true).transition(.scale.combined(with: .opacity))
                }
                if !chain.isEmpty { Text("+").foregroundStyle(.tertiary) }
                Chip(text: "?", dashed: true)
            }
            .animation(.snappy, value: chain)
            .frame(minHeight: 34)
            .padding(.bottom, 14)
            TimelineView(.animation) { context in
                let left = max(0, timeout - context.date.timeIntervalSince(startedAt))
                VStack(spacing: 5) {
                    ProgressView(value: left, total: timeout)
                        .accessibilityLabel("Time left")
                        .accessibilityValue("\(Int(left.rounded(.up))) seconds")
                    HStack {
                        Text("Release all buttons to finish")
                        Spacer()
                        Text("\(Int(left.rounded(.up))) s").monospacedDigit()
                    }
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                }
            }
            .padding(.bottom, 14)
            if dropsFreeStick {
                Label("The free stick can't be a modifier, so it was left out.", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .symbolRenderingMode(.multicolor)
                    .padding(.bottom, 14)
            }
            HStack {
                Spacer()
                if canSetManually { Button("Set Manually", action: setManually) }
                Button(action: cancel) {
                    HStack(spacing: 4) { Text("Cancel"); Text("esc").foregroundStyle(.tertiary) }
                }
            }
        }
        .padding(.init(top: 20, leading: 20, bottom: 16, trailing: 20))
        .frame(width: 400)
    }
}
