import AppKit
import CoreGraphics
import TelekinCore

/// Turns the core's outputs into macOS events (CGEvent, posted at the HID
/// level so every app sees them like real input).
final class ActionOutput {
    private let stick: (UUID) -> StickVector
    /// What the Core remembers: the streams, the carried movement, the buttons held, the last click.
    private var state = ActionEventState()
    private var timer: Timer?
    private var lastTick = Date()

    /// `stick` gives the current stick position for a mapping's device type.
    init(stick: @escaping (UUID) -> StickVector) {
        self.stick = stick
    }

    func perform(_ output: Output) {
        let environment = ActionEnvironment(now: Date(), cursor: { [self] in cursor() },
                                            doubleClickInterval: NSEvent.doubleClickInterval,
                                            character: KeyboardLayout.character)
        let result = state.perform(output, env: environment)
        result.events.forEach(post)
        if result.startedStream { startTimer() }
    }

    private func post(_ event: SystemEvent) {
        switch event {
        case let .key(step): key(step)
        case let .keyNotTypable(combo):
            log("no key types \(combo.key) on the current keyboard layout; \(combo.label) not sent")
        case let .mouseButton(button, down, clickCount, location): mouse(button, down: down, clickCount: clickCount, at: location)
        case let .pointerMove(step, mode): move(by: step, mode: mode)
        case let .scroll(vertical, horizontal): scroll(vertical: vertical, horizontal: horizontal)
        case .openMissionControl: openMissionControl()
        }
    }

    // MARK: Keys

    /// Marks every key event Telekin posts, so the key recording never takes
    /// them for the user's own typing.
    static let eventMarker: Int64 = 0x54454C4B  // "TELK"

    private func key(_ step: KeyEvent) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(step.keyCode), keyDown: step.down)
        else { return log("could not create key event for key code \(step.keyCode)") }
        if step.isModifier { event.type = .flagsChanged }
        event.flags = Self.flags(step.flags)
        event.setIntegerValueField(.eventSourceUserData, value: Self.eventMarker)
        event.post(tap: .cghidEventTap)
    }

    static func flags(_ modifiers: Set<KeyModifier>) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.function) { flags.insert(.maskSecondaryFn) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        return flags
    }

    // MARK: Mouse buttons

    private func mouse(_ button: MouseButton, down: Bool, clickCount: Int, at location: Point) {
        let (cgButton, type): (CGMouseButton, CGEventType) = switch (button, down) {
        case (.left, true): (.left, .leftMouseDown)
        case (.left, false): (.left, .leftMouseUp)
        case (.right, true): (.right, .rightMouseDown)
        case (.right, false): (.right, .rightMouseUp)
        case (.middle, true): (.center, .otherMouseDown)
        case (.middle, false): (.center, .otherMouseUp)
        }
        guard let event = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: type,
                                  mouseCursorPosition: CGPoint(x: location.x, y: location.y), mouseButton: cgButton) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: Int64(clickCount))
        event.post(tap: .cghidEventTap)
    }

    // MARK: Streams

    private func startTimer() {
        guard timer == nil else { return }
        lastTick = Date()
        state.resetRemainder()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        // Common modes, so the mouse keeps moving while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard state.hasStreams else {
            timer?.invalidate()
            timer = nil
            return
        }
        let now = Date()
        let seconds = min(0.1, now.timeIntervalSince(lastTick))
        lastTick = now
        state.tick(seconds: seconds, stick: stick).forEach(post)
    }

    private func move(by step: Point, mode: PointerMode) {
        let from = cursor()
        let to = Self.clampToDisplays(CGPoint(x: from.x + step.x, y: from.y + step.y), from: CGPoint(x: from.x, y: from.y))
        // With a button held, macOS expects drag events, or nothing gets dragged.
        let (type, button): (CGEventType, CGMouseButton) = switch mode {
        case .dragged(.left): (.leftMouseDragged, .left)
        case .dragged(.right): (.rightMouseDragged, .right)
        case .dragged(.middle): (.otherMouseDragged, .center)
        case .moved: (.mouseMoved, .left)
        }
        guard let event = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: type,
                                  mouseCursorPosition: to, mouseButton: button) else { return }
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(to.x - from.x))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(to.y - from.y))
        event.post(tap: .cghidEventTap)
    }

    private func scroll(vertical: Int, horizontal: Int) {
        CGEvent(scrollWheelEvent2Source: CGEventSource(stateID: .hidSystemState), units: .pixel, wheelCount: 2,
                wheel1: Int32(vertical), wheel2: Int32(horizontal), wheel3: 0)?
            .post(tap: .cghidEventTap)
    }

    /// Opens Mission Control directly, independent of its keyboard shortcut.
    private func openMissionControl() {
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { log("Mission Control: \(error.localizedDescription)") }
        }
    }

    private func cursor() -> Point {
        let location = CGEvent(source: nil)?.location ?? .zero
        return Point(x: location.x, y: location.y)
    }

    /// Keeps the cursor on a display: a point off every display is clamped to
    /// the display it came from (global coordinates, origin top left).
    static func clampToDisplays(_ point: CGPoint, from: CGPoint) -> CGPoint {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &displays, &count)
        let bounds = displays.map(CGDisplayBounds)
        if bounds.contains(where: { $0.contains(point) }) { return point }
        guard let home = bounds.first(where: { $0.contains(from) }) ?? bounds.first else { return from }
        return CGPoint(x: min(max(point.x, home.minX), home.maxX - 1), y: min(max(point.y, home.minY), home.maxY - 1))
    }
}
