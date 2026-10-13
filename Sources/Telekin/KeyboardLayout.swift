import Carbon.HIToolbox
import TelekinCore

/// The keys whose names depend on the keyboard layout: what each physical key
/// types on the current layout (UCKeyTranslate), grouped for the key menu.
enum KeyboardLayout {
    /// Key codes of the main block that are not letters, digits or punctuation
    /// on any layout: Return, Tab, Space (they live in `KeyCatalogue`).
    private static let notLayoutKeys: Set<Int> = [36, 48, 49]

    static var letters: [Key] { keys { $0.isLetter }.sorted { $0.name < $1.name } }
    static var digits: [Key] { keys { $0.isNumber }.sorted { $0.name < $1.name } }
    /// In key code order, so neighbouring keys stay together.
    static var punctuation: [Key] { keys { !$0.isLetter && !$0.isNumber } }

    private static func keys(where belongs: (Character) -> Bool) -> [Key] {
        (0...50).filter { !notLayoutKeys.contains($0) }.compactMap { code in
            guard let character = character(forKeyCode: code), character.count == 1, belongs(Character(character))
            else { return nil }
            return Key(name: character.uppercased(), keyCode: code)
        }
    }

    private static func character(forKeyCode code: Int) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let data = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let layout = unsafeBitCast(data, to: CFData.self)
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = CFDataGetBytePtr(layout).withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) {
            UCKeyTranslate($0, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(CGEventSource(stateID: .hidSystemState)?.keyboardType ?? 0),
                           OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length)
    }
}
