/// A key combination: any set of modifier keys plus one other key. A character
/// key (letters, digits, punctuation) is its character, upper case, because
/// shortcuts in macOS follow the character: when sent, the key that types it on
/// the current keyboard layout is used. A named key (F1–F20, Esc, Return, Tab,
/// Space, Delete, Forward Delete, arrows, navigation) is that key.
public struct KeyCombo: Hashable, Codable, Sendable {
    public var modifiers: Set<KeyModifier>
    public var key: String

    public init(modifiers: Set<KeyModifier>, key: String) {
        self.modifiers = modifiers
        self.key = key
    }

    private enum CodingKeys: String, CodingKey { case modifiers, key }

    /// The modifier set is written in the menu order, so the same combination is always the same bytes.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(KeyModifier.allCases.filter(modifiers.contains), forKey: .modifiers)
        try c.encode(key, forKey: .key)
    }

    /// A key chosen from the key menu: a character or a named key's name.
    public func choosing(_ key: String) -> KeyCombo { KeyCombo(modifiers: modifiers, key: key) }

    /// The same key with one modifier switched on or off.
    public func toggling(_ modifier: KeyModifier) -> KeyCombo {
        var next = modifiers
        if next.contains(modifier) { next.remove(modifier) } else { next.insert(modifier) }
        return KeyCombo(modifiers: next, key: key)
    }

    /// What the keycap of the key shows: the symbol of a named key, else its character.
    public var keyCap: String { Self.symbols[key] ?? key }

    /// One keycap per modifier (macOS menu order), then the key.
    public var caps: [String] { KeyModifier.allCases.filter(modifiers.contains).map(\.symbol) + [keyCap] }

    /// E.g. "⇧⌘]", for tooltips and accessibility.
    public var label: String { caps.joined() }

    /// A recorded key press: the key code, the modifier keys held, and the
    /// character the key types without modifiers. nil when the key is neither
    /// a named key nor types a character.
    public static func recorded(keyCode: Int, modifiers: Set<KeyModifier>, characters: String) -> KeyCombo? {
        if let named = KeyCatalogue.named(keyCode: keyCode) {
            // macOS sets the fn flag on these keys itself; it only means fn on the rest.
            let kept = impliesFn(named.name) ? modifiers.subtracting([.function]) : modifiers
            return KeyCombo(modifiers: kept, key: named.name)
        }
        guard let character = characters.first, !character.isWhitespace, !character.isNewline else { return nil }
        return KeyCombo(modifiers: modifiers, key: String(character).uppercased())
    }

    /// Arrow, navigation and function keys.
    static func impliesFn(_ name: String) -> Bool {
        !["Esc", "Return", "Tab", "Space", "Delete"].contains(name)
    }

    /// Keycaps of the named keys that are not their own name.
    static let symbols: [String: String] = [
        "Return": "↩", "Tab": "⇥", "Delete": "⌫", "Esc": "⎋", "Forward Delete": "⌦",
        "Up": "↑", "Down": "↓", "Left": "←", "Right": "→",
        "Home": "↖", "End": "↘", "Page Up": "⇞", "Page Down": "⇟",
    ]
}

extension KeyModifier {
    public var symbol: String {
        switch self {
        case .function: "fn"
        case .control: "⌃"
        case .option: "⌥"
        case .shift: "⇧"
        case .command: "⌘"
        }
    }
}

/// Which character of a physical key is asked for.
public enum KeyLayer: Sendable { case base, shift, option }

/// The physical key to press and the modifiers to hold for it.
public struct KeyStroke: Equatable, Sendable {
    public let keyCode: Int
    public let modifiers: Set<KeyModifier>
}

/// One key event of a stroke. `flags` are the modifiers in effect after it.
public struct KeyEvent: Equatable, Sendable {
    public let keyCode: Int
    public let down: Bool
    public let isModifier: Bool
    public let flags: Set<KeyModifier>
}

extension KeyStroke {
    /// Modifiers go out as their own key events, like a keyboard sends them:
    /// pressed in the order fn, control, option, shift, command, then the key;
    /// released as the key, then the modifiers in reverse. An app that waits
    /// for the modifier's release (a switcher) so stays open while the input is held.
    public func events(down: Bool) -> [KeyEvent] {
        let order: [(KeyModifier, Int)] = [(.function, 63), (.control, 59), (.option, 58), (.shift, 56), (.command, 55)]
        let held = order.filter { modifiers.contains($0.0) }
        // Like a keyboard, an arrow, navigation or function key carries fn by itself;
        // system shortcuts on these keys match only with it. No fn key event goes out.
        let impliesFn = KeyCatalogue.named(keyCode: keyCode).map { KeyCombo.impliesFn($0.name) } ?? false
        let keyEvent = KeyEvent(keyCode: keyCode, down: down, isModifier: false,
                                flags: impliesFn ? modifiers.union([.function]) : modifiers)
        func modifierEvent(_ index: Int) -> KeyEvent {
            // Pressing: the flags include this modifier; releasing: they no longer do.
            let upTo = down ? index + 1 : index
            return KeyEvent(keyCode: held[index].1, down: down, isModifier: true, flags: Set(held[..<upTo].map(\.0)))
        }
        let modifierEvents = held.indices.map(modifierEvent)
        return down ? modifierEvents + [keyEvent] : [keyEvent] + modifierEvents.reversed()
    }
}

/// The key that sends `combo` on the current keyboard layout. A named key is
/// itself. A character is looked up in the layout (`character(keyCode, layer)`
/// is what the key types): on the base layer first, then with Shift, then with
/// Option, which are added to the modifiers. nil when no layer types it.
public func keyStroke(for combo: KeyCombo, character: (Int, KeyLayer) -> String?) -> KeyStroke? {
    if let named = KeyCatalogue.named(combo.key) { return KeyStroke(keyCode: named.keyCode, modifiers: combo.modifiers) }
    let named = Set(KeyCatalogue.all.map(\.keyCode))
    let candidates = (0...50).filter { !named.contains($0) }
    let layers: [(KeyLayer, KeyModifier?)] = [(.base, nil), (.shift, .shift), (.option, .option)]
    for (layer, extra) in layers {
        if let code = candidates.first(where: { character($0, layer)?.uppercased() == combo.key }) {
            return KeyStroke(keyCode: code, modifiers: combo.modifiers.union(extra.map { [$0] } ?? []))
        }
    }
    return nil
}

extension KeyCombo {
    /// A key combination as written before characters were stored: a key code,
    /// and a label like "⇧⌘]" or "F12" whose end is the key.
    static func migrated(keyCode: Int, modifiers: Set<KeyModifier>, label: String) -> KeyCombo {
        if let named = KeyCatalogue.named(keyCode: keyCode) { return KeyCombo(modifiers: modifiers, key: named.name) }
        let prefix = Set(KeyModifier.allCases.map(\.symbol))
        var rest = Substring(label)
        while let next = prefix.first(where: { rest.hasPrefix($0) }) { rest = rest.dropFirst(next.count) }
        return KeyCombo(modifiers: modifiers, key: rest.uppercased())
    }
}
