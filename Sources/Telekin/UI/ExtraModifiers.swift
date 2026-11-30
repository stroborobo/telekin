import SwiftUI
import TelekinCore

/// The Compatibility block (`extra_modifiers`): the buttons that count as modifiers without a mapping, for the shown
/// scope. Under All Apps the last block; in an app's view right below the app's own layers.
struct ExtraModifiers: View {
    let settings: DeviceSettings
    let runtime: DeviceRuntime
    /// The app whose view this is (bundle identifier); nil under All Apps.
    let scope: String?
    /// The app's view shows the general chips only while it includes the general ones.
    var includeGeneral = true
    let add: (Modifier) -> Void
    let remove: (ExtraModifier) -> Void

    @State private var hovered: ExtraModifier?
    @FocusState private var focused: ExtraModifier?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Compatibility").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 6)
            HStack(alignment: .center, spacing: 12) {
                Text("Additional Modifiers")
                Spacer()
                HStack(spacing: 6) {
                    ForEach(chips, id: \.self) { chip($0) }
                    addChip
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator, lineWidth: 0.5))
        }
        .padding(.vertical, 12)
    }

    private var chips: [ExtraModifier] { settings.extraModifierChips(forApp: scope, includeGeneral: includeGeneral) }

    /// A general one in an app's view: dimmed, removed under All Apps only.
    private func isGeneralInApp(_ extra: ExtraModifier) -> Bool { scope != nil && extra.forApp == nil }

    @ViewBuilder
    private func chip(_ extra: ExtraModifier) -> some View {
        if isGeneralInApp(extra) {
            Chip(input: extra.modifier.input, on: runtime, dimmed: true, tooltip: "From All Apps.")
        } else {
            Chip(input: extra.modifier.input, on: runtime, live: focused == extra)
                .overlay(alignment: .topTrailing) {
                    if hovered == extra {
                        Button { remove(extra) } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .background(Circle().fill(Color(nsColor: .controlBackgroundColor)))
                        .offset(x: 5, y: -5)
                        .help("Remove")
                        .accessibilityLabel("Remove \(runtime.label(of: extra.modifier.input).name)")
                    }
                }
                .onHover { inside in hovered = inside ? extra : (hovered == extra ? nil : hovered) }
                .focusable()
                .focused($focused, equals: extra)
                .focusEffectDisabled()
                .onDeleteCommand { remove(extra) }
        }
    }

    private var addChip: some View {
        Menu {
            InputMenuItems(runtime: runtime, current: nil, excluded: Set(chips.map(\.modifier.input)), allowStick: false,
                           record: nil) { input in input.asModifier.map(add) }
        } label: {
            Chip(text: "", dashed: true, symbol: "plus")
        }
        .chipMenu()
        .help("Add a button")
        .accessibilityLabel("Add a modifier")
    }
}
