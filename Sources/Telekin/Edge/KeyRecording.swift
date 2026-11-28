import AppKit
import CoreGraphics
import TelekinCore

/// Records one key combination while active. An active event tap sees every
/// key press before the system acts on it, so combinations that macOS or other
/// apps use themselves (⌘⇥, ⌥⇥, ⌘Space) can be recorded without switching
/// windows. Needs the Accessibility grant, like sending events does.
final class KeyRecording {
    enum Result {
        case recorded(KeyCombo)
        /// Esc, or a click anywhere.
        case cancelled
    }

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var onResult: ((Result) -> Void)?

    // The tap's callback holds this object unretained: it must be gone before the object is.
    deinit { stop() }

    /// False when the tap can't be created (no Accessibility grant); the
    /// caller then records from the window's own key events.
    func start(onResult: @escaping (Result) -> Void) -> Bool {
        stop()
        self.onResult = onResult
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
            | CGEventMask(1 << CGEventType.leftMouseDown.rawValue)
            | CGEventMask(1 << CGEventType.rightMouseDown.rawValue)
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, context in
                Unmanaged<KeyRecording>.fromOpaque(context!).takeUnretainedValue().handle(type, event)
            }, userInfo: context)
        else { return false }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        self.source = source
        return true
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
        onResult = nil
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        case .keyDown where event.getIntegerValueField(.eventSourceUserData) == ActionOutput.eventMarker:
            return Unmanaged.passUnretained(event)  // Telekin's own output, not the user's typing
        case .keyDown:
            let result = Self.result(for: event)
            let done = onResult
            stop()
            done?(result)
            return nil  // swallowed: the system never sees the recorded key
        default:  // a click: stop, and let the click through
            let done = onResult
            stop()
            done?(.cancelled)
            return Unmanaged.passUnretained(event)
        }
    }

    static func result(for event: CGEvent) -> Result {
        let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
        guard code != 53 else { return .cancelled }  // Esc itself can't be recorded
        // Hotkeys show the unshifted key (⇧⌘], not ⇧⌘}).
        let characters = NSEvent(cgEvent: event)?.characters(byApplyingModifiers: []) ?? ""
        guard let combo = KeyCombo.recorded(keyCode: code, modifiers: modifiers(of: event.flags), characters: characters)
        else { return .cancelled }  // a key that is neither named nor types a character
        return .recorded(combo)
    }

    static func modifiers(of flags: CGEventFlags) -> Set<KeyModifier> {
        var modifiers: Set<KeyModifier> = []
        if flags.contains(.maskSecondaryFn) { modifiers.insert(.function) }
        if flags.contains(.maskControl) { modifiers.insert(.control) }
        if flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskCommand) { modifiers.insert(.command) }
        return modifiers
    }
}
