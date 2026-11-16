import AppKit
import SwiftUI
import TelekinCore

/// The accent field "Type Shortcut…" that replaces the keycaps while a key
/// combination is recorded. Any combination is taken, also ones macOS or other
/// apps use (⌘⇥, ⌥⇥), through an event tap (`KeyRecording`). Esc or a click
/// elsewhere ends it without a change. Without the Accessibility grant the tap
/// is unavailable and only keys the window itself receives can be recorded.
struct KeyRecorderField: NSViewRepresentable {
    let onRecord: (KeyCombo) -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> RecorderField {
        let view = RecorderField()
        view.onRecord = onRecord
        view.onCancel = onCancel
        DispatchQueue.main.async { view.begin() }
        return view
    }

    func updateNSView(_ view: RecorderField, context: Context) {
        view.onRecord = onRecord
        view.onCancel = onCancel
    }

    static func dismantleNSView(_ view: RecorderField, coordinator: ()) { view.end() }
}

/// An NSControl, so a table row (SwiftUI List) lets its clicks and key events through.
final class RecorderField: NSControl {
    var onRecord: (KeyCombo) -> Void = { _ in }
    var onCancel: () -> Void = {}
    private var finished = false
    private let keyRecording = KeyRecording()
    private let label = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.borderWidth = 1.5
        layer?.borderColor = NSColor.controlAccentColor.cgColor
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor
        label.textColor = .controlAccentColor
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setAccessibilityRole(.button)
        setAccessibilityLabel("Type a shortcut. Escape cancels.")
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }

    override var intrinsicContentSize: NSSize { NSSize(width: 170, height: 24) }

    func begin() {
        window?.makeFirstResponder(self)
        let tapActive = keyRecording.start { [weak self] result in
            switch result {
            case let .recorded(combo): self?.finish { $0.onRecord(combo) }
            case .cancelled: self?.finish { $0.onCancel() }
            }
        }
        label.stringValue = tapActive ? "Type Shortcut…" : "Type Shortcut… (not ⌘⇥)"
    }

    func end() { keyRecording.stop() }

    override func resignFirstResponder() -> Bool {
        finish { $0.onCancel() }
        return true
    }

    override func keyDown(with event: NSEvent) { local(event) }

    /// ⌘-combinations arrive here instead of keyDown.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        local(event)
        return true
    }

    /// Without the event tap: what the window receives itself.
    private func local(_ event: NSEvent) {
        if event.keyCode == 53 { return finish { $0.onCancel() } }
        // Hotkeys show the unshifted key (⇧⌘], not ⇧⌘}).
        guard let combo = KeyCombo.recorded(keyCode: Int(event.keyCode),
                                            modifiers: KeyRecording.modifiers(of: event.cgEvent?.flags ?? []),
                                            characters: event.characters(byApplyingModifiers: []) ?? "")
        else { return finish { $0.onCancel() } }
        finish { $0.onRecord(combo) }
    }

    private func finish(_ report: (RecorderField) -> Void) {
        guard !finished else { return }
        finished = true
        keyRecording.stop()
        report(self)
    }
}
