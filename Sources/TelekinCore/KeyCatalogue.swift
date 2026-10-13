/// A key as the key menu offers it: a physical key (virtual key code) and the
/// name macOS shows for it.
public struct Key: Hashable, Sendable {
    public let name: String
    public let keyCode: Int
    public init(name: String, keyCode: Int) {
        self.name = name
        self.keyCode = keyCode
    }
}

/// The keys that look the same on every keyboard layout, in the groups of the
/// key menu. Letters, digits and punctuation depend on the layout and are
/// built by the app shell.
public enum KeyCatalogue {
    /// Virtual key codes from HIToolbox Events.h.
    public static let functionKeys: [Key] = [
        ("F1", 122), ("F2", 120), ("F3", 99), ("F4", 118), ("F5", 96), ("F6", 97), ("F7", 98), ("F8", 100),
        ("F9", 101), ("F10", 109), ("F11", 103), ("F12", 111), ("F13", 105), ("F14", 107), ("F15", 113),
        ("F16", 106), ("F17", 64), ("F18", 79), ("F19", 80), ("F20", 90),
    ].map(Key.init)

    public static let specialKeys: [Key] = [
        ("Esc", 53), ("Return", 36), ("Tab", 48), ("Space", 49), ("Delete", 51), ("Forward Delete", 117),
    ].map(Key.init)

    public static let navigationKeys: [Key] = [
        ("Up", 126), ("Down", 125), ("Left", 123), ("Right", 124),
        ("Home", 115), ("End", 119), ("Page Up", 116), ("Page Down", 121),
    ].map(Key.init)
}
