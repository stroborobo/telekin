import SwiftUI
import TelekinCore

/// Blocks the window while a chain is recorded.
struct InputRecordingOverlay: View {
    let deviceName: String
    let startedAt: Date
    let dropsFreeStick: Bool
    let cancel: (CancelReason) -> Void

    var body: some View {
        ZStack {
            Rectangle().fill(.black.opacity(0.35))
            VStack(spacing: 12) {
                Image(systemName: "gamecontroller").font(.largeTitle)
                Text("Press the chain on \(deviceName)").font(.headline)
                Text("Hold the modifiers, press the input last, then release everything.\nMove the stick in one direction for that direction, in several for the free stick.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                if dropsFreeStick {
                    Label("The free stick can't be a modifier; it is left out of this chain.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                TimelineView(.periodic(from: startedAt, by: 1)) { context in
                    let left = Int((Config.standard.recordingTimeout - context.date.timeIntervalSince(startedAt)).rounded(.up))
                    Text("\(max(0, left)) s left").monospacedDigit().font(.title3)
                }
                Button("Cancel") { cancel(.button) }
                // Escape cancels too, with its own reason.
                Button("") { cancel(.escape) }
                    .keyboardShortcut(.cancelAction)
                    .frame(width: 0, height: 0)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
