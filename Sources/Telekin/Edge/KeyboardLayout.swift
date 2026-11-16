import Carbon.HIToolbox
import TelekinCore

/// What the keys of the current keyboard layout type (UCKeyTranslate). Key
/// combinations store characters, so a shortcut follows the layout.
enum KeyboardLayout {
    /// Key codes of the main block that are not letters, digits or punctuation
    /// on any layout: Return, Tab, Space (they are named keys).
    private static let notLayoutKeys: Set<Int> = [36, 48, 49]

    /// Upper case characters, ready to be used as `KeyCombo.key`.
    static var letters: [String] { characters { $0.isLetter }.sorted() }
    static var digits: [String] { characters { $0.isNumber }.sorted() }
    /// In key code order, so neighbouring keys stay together.
    static var punctuation: [String] { characters { !$0.isLetter && !$0.isNumber } }

    private static func characters(where belongs: (Character) -> Bool) -> [String] {
        var seen = Set<String>()
        return (0...50).filter { !notLayoutKeys.contains($0) }.compactMap { code in
            guard let character = character(forKeyCode: code, layer: .base), character.count == 1,
                  belongs(Character(character)) else { return nil }
            let name = character.uppercased()
            return seen.insert(name).inserted ? name : nil
        }
    }

    /// The character a key types on one layer of the current layout.
    static func character(forKeyCode code: Int, layer: KeyLayer) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let data = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let layout = unsafeBitCast(data, to: CFData.self)
        // UCKeyTranslate takes the modifier keys shifted right by 8 bits.
        let modifiers: UInt32 = switch layer {
        case .base: 0
        case .shift: UInt32(shiftKey >> 8)
        case .option: UInt32(optionKey >> 8)
        }
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = CFDataGetBytePtr(layout).withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) {
            UCKeyTranslate($0, UInt16(code), UInt16(kUCKeyActionDisplay), modifiers,
                           UInt32(CGEventSource(stateID: .hidSystemState)?.keyboardType ?? 0),
                           OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        return String(utf16CodeUnits: characters, count: length)
    }
}
