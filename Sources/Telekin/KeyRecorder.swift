import AppKit
import SwiftUI
import TelekinCore

/// A recorder field: click it, press a key combination, it shows e.g. ⌘⇧F12.
/// Any combination is recorded, also ones macOS or other apps use (⌘⇥, ⌥⇥),
/// through an event tap (`KeyRecording`). Esc or a click elsewhere stops
/// recording without a change. Without the Accessibility grant the tap is
/// unavailable and only keys the window itself receives can be recorded.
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
    private var tapActive = false
    private let keyRecording = KeyRecording()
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
        tapActive = keyRecording.start { [weak self] result in
            guard let self else { return }
            recording = false
            window?.makeFirstResponder(nil)
            if case let .recorded(combo) = result { onRecord(combo) }
        }
        recording = true
    }

    override func resignFirstResponder() -> Bool {
        keyRecording.stop()
        recording = false
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard recording else { return super.keyDown(with: event) }
        if event.keyCode == 53 { return stopWithoutChange() }
        record(event)
    }

    /// ⌘-combinations arrive here instead of keyDown.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard recording, event.type == .keyDown else { return false }
        if event.keyCode == 53 { stopWithoutChange() } else { record(event) }
        return true
    }

    private func stopWithoutChange() {
        recording = false
        window?.makeFirstResponder(nil)
    }

    private func record(_ event: NSEvent) {
        // Hotkeys show the unshifted key (⇧⌘], not ⇧⌘}); charactersIgnoringModifiers
        // still applies Shift.
        let recorded = KeyCombo.make(keyCode: Int(event.keyCode),
                                     modifiers: KeyRecording.modifiers(of: event.cgEvent?.flags ?? []),
                                     characters: event.characters(byApplyingModifiers: []) ?? "")
        recording = false
        window?.makeFirstResponder(nil)
        onRecord(recorded)
    }

    private func update() {
        label.stringValue = recording ? (tapActive ? "Press keys…" : "Press keys… (no ⌘⇥)") : (combo?.label ?? "Record keys")
        label.textColor = recording || combo == nil ? .secondaryLabelColor : .labelColor
        layer?.borderColor = (recording ? NSColor.controlAccentColor : NSColor.separatorColor).cgColor
        setAccessibilityLabel(recording ? "Recording keys" : "Keys: \(combo?.label ?? "none"). Click to record.")
    }
}
