import SwiftUI
import TelekinCore

/// The settings of the controller itself, not of its mappings: the stick mode
/// and the dead zone. A self-contained block that only reads and writes the
/// device type's own settings, so it can move to its own page later without
/// anything else depending on where it sits (DD-17).
struct ControllerSettings: View {
    let settings: DeviceSettings
    /// Only a configured device type has settings to change.
    let editable: Bool
    let setStickMode: (StickMode) -> Void
    let setDeadZone: (Int) -> Void

    private let config = Config.standard
    private var isJoyCon: Bool { settings.deviceType.family == .joyCon }
    /// A gamepad's sticks always act as in precise mode.
    private var precise: Bool { !isJoyCon || settings.stickMode == .precise }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Stick").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 6)
            VStack(alignment: .leading, spacing: 14) {
                if isJoyCon {
                    modeRow
                    Divider()
                }
                deadZoneRow
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator, lineWidth: 0.5))
        }
        .padding(.vertical, 12)
    }

    private var modeRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Stick Mode")
                Spacer()
                Picker("Stick Mode", selection: Binding(get: { settings.stickMode }, set: setStickMode)) {
                    Text("Precise").tag(StickMode.precise)
                    Text("Simple").tag(StickMode.simple)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 180)
                .disabled(!editable)
            }
            Text(precise
                 ? "Analog stick with dead zone; speed follows how far you push."
                 : "8 directions, fixed speed; lets the controller sleep when unused.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var deadZoneRow: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().strokeBorder(.secondary.opacity(0.5), lineWidth: 1)
                Circle().fill(.secondary.opacity(0.3)).scaleEffect(Double(settings.deadZonePercent) / 100)
            }
            .frame(width: 46, height: 46)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Dead Zone")
                // No `step`: from macOS 26 a stepped slider draws a tick per step. The setter snaps to the step
                // instead, and VoiceOver adjusts by one step through the action below.
                Slider(value: Binding(get: { Double(settings.deadZonePercent) }, set: { setDeadZone(config.snappedDeadZone($0)) }),
                       in: 0...Double(config.maxDeadZonePercent))
                    .accessibilityLabel("Dead zone")
                    .accessibilityValue("\(settings.deadZonePercent) percent")
                    .accessibilityAdjustableAction { direction in
                        setDeadZone(config.steppedDeadZone(settings.deadZonePercent, up: direction == .increment))
                    }
            }
            Text("\(settings.deadZonePercent) %").monospacedDigit().frame(minWidth: 40, alignment: .trailing)
        }
        .disabled(!editable || !precise)
        .opacity(precise ? 1 : 0.5)
        .help("How far the stick must move before it counts as pressed. Raise it if the stick drifts. Only in precise stick mode.")
    }
}
