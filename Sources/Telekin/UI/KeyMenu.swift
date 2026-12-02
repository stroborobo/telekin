import SwiftUI
import TelekinCore

/// The menu behind the key keycap: the Core describes it (`KeyMenu`), this only turns it into controls. Also the way
/// to Esc, F13–F20 and combinations macOS intercepts, which recording can't take.
struct KeyMenuItems: View {
    let combo: KeyCombo?
    let record: () -> Void
    let choose: (String) -> Void

    var body: some View {
        let menu = KeyMenu.make(current: combo, layout: LayoutKeys(letters: KeyboardLayout.letters, digits: KeyboardLayout.digits,
                                                                    punctuation: KeyboardLayout.punctuation))
        Button(menu.recordTitle, action: record)
        Divider()
        Section(menu.sectionTitle) {
            ForEach(menu.groups, id: \.title) { group in
                Menu(group.title) {
                    ForEach(Array(group.parts.enumerated()), id: \.offset) { index, part in
                        if index > 0 { Divider() }
                        ForEach(part, id: \.key) { item in
                            Button {
                                choose(item.key)
                            } label: {
                                if item.selected { Label(item.key, systemImage: "checkmark") } else { Text(item.key) }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// The menu behind a modifier keycap or the dashed "add modifier" keycap; the Core describes it (`ModifierMenu`),
/// this only turns it into controls.
struct ModifierMenuItems: View {
    let current: KeyModifier?
    let taken: Set<KeyModifier>
    let choose: (KeyModifier) -> Void
    /// Only when opened from a modifier keycap.
    let remove: (() -> Void)?

    var body: some View {
        let menu = ModifierMenu.make(current: current, taken: taken, offersRemove: remove != nil)
        Section(menu.sectionTitle) {
            ForEach(menu.items, id: \.modifier) { item in
                Button {
                    choose(item.modifier)
                } label: {
                    if item.selected { Label(item.title, systemImage: "checkmark") } else { Text(item.title) }
                }
            }
        }
        if let remove, let title = menu.removeTitle {
            Divider()
            Button(title, action: remove)
        }
    }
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
