import AppKit
import CoreGraphics
import TelekinCore

/// Turns the core's outputs into macOS events (CGEvent, posted at the HID
/// level so every app sees them like real input).
final class ActionOutput {
    /// Points per second at full stick deflection: about a screen width a second.
    static let mouseSpeed = 1600.0
    /// Scroll pixels per second at full stick deflection.
    static let scrollSpeed = 2400.0

    private let stick: (UUID) -> StickVector
    /// Continuous actions streaming now, by mapping.
    private var streams: [UUID: Effect] = [:]
    private var timer: Timer?
    private var lastTick = Date()
    /// Sub-point movement carried to the next tick.
    private var remainder = CGPoint.zero
    private var buttonsDown: Set<CGMouseButton> = []
    private var lastClick: (button: CGMouseButton, at: Date, location: CGPoint, count: Int64)?

    /// `stick` gives the current stick position for a mapping's device type.
    init(stick: @escaping (UUID) -> StickVector) {
        self.stick = stick
    }

    func perform(_ output: Output) {
        switch output {
        case let .actionStarted(row): start(row)
        case let .actionEnded(row): end(row)
        case let .actionTapped(row):
            start(row)
            end(row)
        case .openSettings, .showConnectionOverlay: break
        }
    }

    private func start(_ row: Mapping) {
        guard let action = row.action else { return }
        switch action.effect {
        case .keyCombo: action.keys.map { key($0, down: true) }
        case .leftClick: mouse(.left, down: true)
        case .rightClick: mouse(.right, down: true)
        case .middleClick: mouse(.center, down: true)
        case .mouseMove, .scroll: startStream(row.id, action.effect)
        case .missionControl: openMissionControl()
        }
    }

    private func end(_ row: Mapping) {
        guard let action = row.action else { return }
        switch action.effect {
        case .keyCombo: action.keys.map { key($0, down: false) }
        case .leftClick: mouse(.left, down: false)
        case .rightClick: mouse(.right, down: false)
        case .middleClick: mouse(.center, down: false)
        case .mouseMove, .scroll: streams[row.id] = nil
        case .missionControl: break
        }
    }

    // MARK: Keys

    /// Marks every key event Telekin posts, so the key recording never takes
    /// them for the user's own typing.
    static let eventMarker: Int64 = 0x54454C4B  // "TELK"

    private func key(_ combo: KeyCombo, down: Bool) {
        guard let stroke = keyStroke(for: combo, character: KeyboardLayout.character) else {
            return log("no key types \(combo.key) on the current keyboard layout; \(combo.label) not sent")
        }
        let source = CGEventSource(stateID: .hidSystemState)
        for step in stroke.events(down: down) {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(step.keyCode), keyDown: step.down)
            else { return log("could not create key event for \(combo.label)") }
            if step.isModifier { event.type = .flagsChanged }
            event.flags = Self.flags(step.flags)
            event.setIntegerValueField(.eventSourceUserData, value: Self.eventMarker)
            event.post(tap: .cghidEventTap)
        }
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

    private func mouse(_ button: CGMouseButton, down: Bool) {
        let location = cursor()
        let type: CGEventType = switch (button, down) {
        case (.left, true): .leftMouseDown
        case (.left, false): .leftMouseUp
        case (.right, true): .rightMouseDown
        case (.right, false): .rightMouseUp
        case (_, true): .otherMouseDown
        case (_, false): .otherMouseUp
        }
        guard let event = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: type,
                                  mouseCursorPosition: location, mouseButton: button) else { return }
        if down {
            // Presses close together on the same spot count up, so double clicks work.
            let count: Int64 = if let last = lastClick, last.button == button,
                Date().timeIntervalSince(last.at) < NSEvent.doubleClickInterval,
                abs(last.location.x - location.x) < 4, abs(last.location.y - location.y) < 4 { last.count + 1 } else { 1 }
            lastClick = (button, Date(), location, count)
            buttonsDown.insert(button)
        } else {
            buttonsDown.remove(button)
        }
        event.setIntegerValueField(.mouseEventClickState, value: lastClick?.count ?? 1)
        event.post(tap: .cghidEventTap)
    }

    // MARK: Streams

    private func startStream(_ id: UUID, _ effect: Effect) {
        streams[id] = effect
        guard timer == nil else { return }
        lastTick = Date()
        remainder = .zero
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        // Common modes, so the mouse keeps moving while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard !streams.isEmpty else {
            timer?.invalidate()
            timer = nil
            return
        }
        let now = Date()
        let seconds = min(0.1, now.timeIntervalSince(lastTick))
        lastTick = now
        for (id, effect) in streams {
            let velocity = StickCurve.velocity(stick(id), maxSpeed: Self.mouseSpeed)
            switch effect {
            case .mouseMove: move(by: CGPoint(x: velocity.x * seconds, y: -velocity.y * seconds))
            case .scroll:
                let scrollVelocity = StickCurve.velocity(stick(id), maxSpeed: Self.scrollSpeed)
                scroll(by: CGPoint(x: scrollVelocity.x * seconds, y: scrollVelocity.y * seconds))
            default: break
            }
        }
    }

    private func move(by delta: CGPoint) {
        let total = CGPoint(x: delta.x + remainder.x, y: delta.y + remainder.y)
        let step = CGPoint(x: total.x.rounded(.towardZero), y: total.y.rounded(.towardZero))
        remainder = CGPoint(x: total.x - step.x, y: total.y - step.y)
        guard step != .zero else { return }
        let from = cursor()
        let to = Self.clampToDisplays(CGPoint(x: from.x + step.x, y: from.y + step.y), from: from)
        // With a button held, macOS expects drag events, or nothing gets dragged.
        let (type, button): (CGEventType, CGMouseButton) =
            if buttonsDown.contains(.left) { (.leftMouseDragged, .left) }
            else if buttonsDown.contains(.right) { (.rightMouseDragged, .right) }
            else if buttonsDown.contains(.center) { (.otherMouseDragged, .center) }
            else { (.mouseMoved, .left) }
        guard let event = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: type,
                                  mouseCursorPosition: to, mouseButton: button) else { return }
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(to.x - from.x))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(to.y - from.y))
        event.post(tap: .cghidEventTap)
    }

    /// Positive y shows content further up, like the arrow-up key; synthetic
    /// scroll events are not inverted by the natural scrolling setting.
    private var scrollRemainder = CGPoint.zero

    private func scroll(by delta: CGPoint) {
        let total = CGPoint(x: delta.x + scrollRemainder.x, y: delta.y + scrollRemainder.y)
        let step = CGPoint(x: total.x.rounded(.towardZero), y: total.y.rounded(.towardZero))
        scrollRemainder = CGPoint(x: total.x - step.x, y: total.y - step.y)
        guard step != .zero else { return }
        // Stick right shows content further right, so the horizontal wheel goes the other way.
        CGEvent(scrollWheelEvent2Source: CGEventSource(stateID: .hidSystemState), units: .pixel, wheelCount: 2,
                wheel1: Int32(step.y), wheel2: Int32(-step.x), wheel3: 0)?
            .post(tap: .cghidEventTap)
    }

    /// Opens Mission Control directly, independent of its keyboard shortcut.
    private func openMissionControl() {
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { log("Mission Control: \(error.localizedDescription)") }
        }
    }

    private func cursor() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }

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
