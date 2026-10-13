extension KeyCombo {
    /// A recorded key press: the key code, the modifier keys held, and the
    /// characters the key types without modifiers (for the label).
    public static func make(keyCode: Int, modifiers: Set<KeyModifier>, characters: String) -> KeyCombo {
        // macOS sets the fn flag on these keys itself; it only means fn on the rest.
        let modifiers = impliesFn(keyCode) ? modifiers.subtracting([.function]) : modifiers
        let name = keyNames[keyCode] ?? (characters.isEmpty ? "Key \(keyCode)" : characters.uppercased())
        return KeyCombo(keyCode: keyCode, modifiers: modifiers, name: name)
    }

    /// A key chosen from the key menu, with the given modifiers.
    public init(choosing key: Key, modifiers: Set<KeyModifier>) {
        self.init(keyCode: key.keyCode, modifiers: modifiers, name: key.name)
    }

    private init(keyCode: Int, modifiers: Set<KeyModifier>, name: String) {
        let prefix = KeyModifier.allCases.filter(modifiers.contains).map(\.symbol).joined()
        self.init(keyCode: keyCode, modifiers: modifiers, label: prefix + (Self.keyNames[keyCode] ?? name))
    }

    /// The key part of the label: what the caps show after the modifiers.
    var keyName: String { String(label.dropFirst(KeyModifier.allCases.filter(modifiers.contains).map(\.symbol).joined().count)) }

    /// The same key with another key chosen; the modifiers stay.
    public func choosing(_ key: Key) -> KeyCombo { KeyCombo(choosing: key, modifiers: modifiers) }

    /// The same key with one modifier switched on or off.
    public func toggling(_ modifier: KeyModifier) -> KeyCombo {
        var next = modifiers
        if next.contains(modifier) { next.remove(modifier) } else { next.insert(modifier) }
        return KeyCombo(keyCode: keyCode, modifiers: next, name: keyName)
    }

    /// Arrow, navigation and function keys (HIToolbox Events.h).
    static func impliesFn(_ keyCode: Int) -> Bool {
        keyNames.keys.contains(keyCode) && ![36, 48, 49, 51, 53, 76].contains(keyCode)
    }

    /// Keys whose characters don't name them, by virtual key code (HIToolbox
    /// Events.h).
    static let keyNames: [Int: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 76: "⌤", 117: "⌦",
        115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
}

extension KeyCombo {
    /// One keycap per modifier (macOS menu order), then the key.
    public var caps: [String] {
        let modifierCaps = KeyModifier.allCases.filter(modifiers.contains).map(\.symbol)
        return modifierCaps + [keyName]
    }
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
