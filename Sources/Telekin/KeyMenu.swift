import SwiftUI
import TelekinCore

/// The menu behind the keycaps: record, modifiers as checkmarks (once a key is
/// set), then the key in groups. Also the way to Esc, F13–F20 and combinations
/// macOS intercepts, which recording can't take.
struct KeyMenuItems: View {
    let combo: KeyCombo?
    let record: () -> Void
    let choose: (KeyCombo) -> Void

    var body: some View {
        Button("Record Keys…", action: record)
        Divider()
        if let combo {
            Section("Modifiers") {
                ForEach([KeyModifier.command, .option, .control, .shift, .function], id: \.self) { modifier in
                    Button {
                        choose(combo.toggling(modifier))
                    } label: {
                        let title = "\(Self.names[modifier]!) \(modifier.symbol)"
                        if combo.modifiers.contains(modifier) { Label(title, systemImage: "checkmark") } else { Text(title) }
                    }
                }
            }
            Divider()
        }
        Section("Key") {
            Menu("Letters and Digits") {
                group(KeyboardLayout.letters)
                Divider()
                group(KeyboardLayout.digits)
            }
            Menu("Punctuation") { group(KeyboardLayout.punctuation) }
            Menu("Function Keys") { group(KeyCatalogue.functionKeys.map(\.name)) }
            Menu("Special Keys") { group(KeyCatalogue.specialKeys.map(\.name)) }
            Menu("Navigation") { group(KeyCatalogue.navigationKeys.map(\.name)) }
        }
    }

    @ViewBuilder
    private func group(_ keys: [String]) -> some View {
        ForEach(keys, id: \.self) { key in
            Button {
                choose(combo?.choosing(key) ?? KeyCombo(modifiers: [], key: key))
            } label: {
                if combo?.key == key { Label(key, systemImage: "checkmark") } else { Text(key) }
            }
        }
    }

    private static let names: [KeyModifier: String] = [
        .command: "Command", .option: "Option", .control: "Control", .shift: "Shift", .function: "fn",
    ]
}

/// A key combination drawn as small keycaps.
struct Keycaps: View {
    let combo: KeyCombo

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(combo.caps.enumerated()), id: \.offset) { _, cap in
                Text(cap)
                    .font(.system(.callout, design: .rounded).weight(.medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .frame(minWidth: 22)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: .controlBackgroundColor)))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.secondary.opacity(0.4), lineWidth: 0.5))
                    .shadow(color: .secondary.opacity(0.3), radius: 0, y: 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Keys: \(combo.label)")
    }
}
