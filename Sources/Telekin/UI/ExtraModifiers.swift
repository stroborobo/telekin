import SwiftUI
import TelekinCore

/// The Modifiers block (`extra_modifiers`): the buttons that count as modifiers without a mapping, for the shown
/// scope. The last block of the page in every scope.
struct ExtraModifiers: View {
    let settings: DeviceSettings
    let runtime: DeviceRuntime
    /// The app whose view this is (bundle identifier); nil under All Apps.
    let scope: String?
    let appName: String?
    let add: (Modifier) -> Void
    let remove: (ExtraModifier) -> Void

    @State private var hovered: ExtraModifier?
    @FocusState private var focused: ExtraModifier?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Modifiers").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 6)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 12) {
                    Text(appName.map { "Also Modifiers in \($0)" } ?? "Also Modifiers")
                    Spacer()
                    HStack(spacing: 6) {
                        ForEach(chips, id: \.self) { chip($0) }
                        addChip
                    }
                }
                Divider()
                Text("While one of these is held, only mappings that name it fire.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator, lineWidth: 0.5))
        }
        .padding(.vertical, 12)
    }

    private var chips: [ExtraModifier] { settings.extraModifierChips(forApp: scope) }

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
            InputMenuItems(runtime: runtime, current: nil, excluded: Set(chips.map(\.modifier.input)), allowFree: false,
                           record: nil) { input in input.asModifier.map(add) }
        } label: {
            Chip(text: "", dashed: true, symbol: "plus")
        }
        .chipMenu()
        .help("Add a button")
        .accessibilityLabel("Add a modifier")
    }
}
