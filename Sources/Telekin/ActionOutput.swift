import AppKit
import CoreGraphics
import TelekinCore

/// Turns the core's outputs into macOS events (CGEvent, posted at the HID
/// level so every app sees them like real input).
final class ActionOutput {
    func perform(_ output: Output) {
        switch output {
        case let .actionStarted(row): start(row)
        case let .actionEnded(row): end(row)
        case let .actionTapped(row):
            start(row)
            end(row)
        case .openSettings: break
        }
    }

    private func start(_ row: Mapping) {
        guard let action = row.action else { return }
        switch action.effect {
        case .keyCombo: action.keys.map { key($0, down: true) }
        default: log("not built yet: \(action.effect)")
        }
    }

    private func end(_ row: Mapping) {
        guard let action = row.action else { return }
        switch action.effect {
        case .keyCombo: action.keys.map { key($0, down: false) }
        default: break
        }
    }

    private func key(_ combo: KeyCombo, down: Bool) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(combo.keyCode), keyDown: down)
        else { return log("could not create key event for \(combo.label)") }
        event.flags = Self.flags(combo.modifiers)
        event.post(tap: .cghidEventTap)
    }

    static func flags(_ modifiers: Set<KeyModifier>) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        return flags
    }
}
