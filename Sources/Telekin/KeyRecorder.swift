import AppKit
import SwiftUI
import TelekinCore

/// A recorder field: click it, press a key combination, it shows e.g. ⌘⇧F12.
/// Every key is recorded, Escape and ⌘-combinations included; clicking
/// elsewhere stops recording without a change.
struct KeyRecorder: NSViewRepresentable {
    let combo: KeyCombo?
    let onRecord: (KeyCombo) -> Void

    func makeNSView(context: Context) -> RecorderView {
        let view = RecorderView()
        view.onRecord = onRecord
        return view
    }

    func updateNSView(_ view: RecorderView, context: Context) {
        view.onRecord = onRecord
        view.combo = combo
    }
}

final class RecorderView: NSView {
    var onRecord: (KeyCombo) -> Void = { _ in }
    var combo: KeyCombo? { didSet { update() } }
    private var recording = false { didSet { update() } }
    private let label = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.borderWidth = 1
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 110),
            heightAnchor.constraint(equalToConstant: 24),
        ])
        setAccessibilityRole(.button)
        update()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        recording = true
    }

    override func resignFirstResponder() -> Bool {
        recording = false
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard recording else { return super.keyDown(with: event) }
        record(event)
    }

    /// ⌘-combinations arrive here instead of keyDown.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard recording, event.type == .keyDown else { return false }
        record(event)
        return true
    }

    private func record(_ event: NSEvent) {
        var modifiers: Set<KeyModifier> = []
        let flags = event.modifierFlags
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        // Hotkeys show the unshifted key (⇧⌘], not ⇧⌘}); charactersIgnoringModifiers
        // still applies Shift.
        let recorded = KeyCombo.make(keyCode: Int(event.keyCode), modifiers: modifiers,
                                     characters: event.characters(byApplyingModifiers: []) ?? "")
        recording = false
        window?.makeFirstResponder(nil)
        onRecord(recorded)
    }

    private func update() {
        label.stringValue = recording ? "Press keys…" : (combo?.label ?? "Record keys")
        label.textColor = recording || combo == nil ? .secondaryLabelColor : .labelColor
        layer?.borderColor = (recording ? NSColor.controlAccentColor : NSColor.separatorColor).cgColor
        setAccessibilityLabel(recording ? "Recording keys" : "Keys: \(combo?.label ?? "none"). Click to record.")
    }
}
