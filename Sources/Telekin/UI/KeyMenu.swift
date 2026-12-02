import SwiftUI
import TelekinCore

/// The menu behind the key keycap: record, then the key in groups. Also the way
/// to Esc, F13–F20 and combinations macOS intercepts, which recording can't take.
struct KeyMenuItems: View {
    let combo: KeyCombo?
    let record: () -> Void
    let choose: (String) -> Void

    var body: some View {
        Button("Record Keyboard…", action: record)
        Divider()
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
                choose(key)
            } label: {
                if combo?.key == key { Label(key, systemImage: "checkmark") } else { Text(key) }
            }
        }
    }
}

/// The menu behind a modifier keycap or the dashed "add modifier" keycap:
/// change the modifier (those already in the combination are left out), or
/// remove it.
struct ModifierMenuItems: View {
    let current: KeyModifier?
    let taken: Set<KeyModifier>
    let choose: (KeyModifier) -> Void
    /// Only when opened from a modifier keycap.
    let remove: (() -> Void)?

    var body: some View {
        Section("Modifier") {
            ForEach([KeyModifier.command, .option, .control, .shift, .function], id: \.self) { modifier in
                if modifier == current || !taken.contains(modifier) {
                    Button {
                        choose(modifier)
                    } label: {
                        let title = "\(Self.names[modifier]!) \(modifier.symbol)"
                        if modifier == current { Label(title, systemImage: "checkmark") } else { Text(title) }
                    }
                }
            }
        }
        if let remove {
            Divider()
            Button("Remove", action: remove)
        }
    }

    private static let names: [KeyModifier: String] = [
        .command: "Command", .option: "Option", .control: "Control", .shift: "Shift", .function: "fn",
    ]
}

/// One small keycap; dashed for the place where a key or modifier can be added.
struct Keycap: View {
    let text: String
    var dashed = false

    var body: some View {
        Text(text)
            .font(.system(.callout, design: .rounded).weight(.medium))
            .foregroundStyle(dashed ? Color.secondary : Color.primary)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .frame(minWidth: 22)
            .background(RoundedRectangle(cornerRadius: 5).fill(dashed ? Color.clear : Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.secondary.opacity(dashed ? 0.6 : 0.4),
                                                                      style: StrokeStyle(lineWidth: 0.5, dash: dashed ? [3] : [])))
            .shadow(color: dashed ? .clear : .secondary.opacity(0.3), radius: 0, y: 1)
            .contentShape(RoundedRectangle(cornerRadius: 5))
    }
}
