import Foundation

/// A point or a movement on screen, in points; global coordinates have their origin top left.
public struct Point: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
    public static let zero = Point(x: 0, y: 0)
}

/// A display's bounds in global coordinates (origin top left). The left and top edges belong to it, the right and bottom ones don't.
public struct Rect: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
    var minX: Double { x }
    var maxX: Double { x + width }
    var minY: Double { y }
    var maxY: Double { y + height }

    func contains(_ point: Point) -> Bool { point.x >= minX && point.x < maxX && point.y >= minY && point.y < maxY }
}

/// Keeps the cursor on a display: a point off every display is clamped to the
/// display it came from (the first one when it came from none; unchanged `from` with no display at all).
public func keepOnADisplay(_ point: Point, from: Point, displays: [Rect]) -> Point {
    if displays.contains(where: { $0.contains(point) }) { return point }
    guard let home = displays.first(where: { $0.contains(from) }) ?? displays.first else { return from }
    return Point(x: min(max(point.x, home.minX), home.maxX - 1), y: min(max(point.y, home.minY), home.maxY - 1))
}

public enum MouseButton: Equatable, Sendable { case left, right, middle }

/// Which kind of pointer event a movement is: with a button held, macOS
/// expects drag events, or nothing gets dragged.
public enum PointerMode: Equatable, Sendable {
    case moved
    case dragged(MouseButton)
}

/// One event Telekin posts to macOS, as a value; the shell turns it into a
/// `CGEvent` and posts it.
public enum SystemEvent: Equatable, Sendable {
    case key(KeyEvent)
    /// No key types the combo's character on the current keyboard layout: nothing is sent.
    case keyNotTypable(KeyCombo)
    /// `clickCount` counts up for presses close together on the same spot, so double clicks work.
    case mouseButton(MouseButton, down: Bool, clickCount: Int, at: Point)
    /// The whole-point step to move the pointer by; the shell clamps it to the displays.
    case pointerMove(step: Point, mode: PointerMode)
    /// Pixel scroll: `vertical` positive shows content further up, `horizontal` positive further left.
    case scroll(vertical: Int, horizontal: Int)
    case openMissionControl
}

/// What `ActionEventState` asks the system for while it works.
public struct ActionEnvironment {
    public var now: Date
    /// The pointer's position, read only when a mouse button event needs it.
    public var cursor: () -> Point
    public var doubleClickInterval: TimeInterval
    /// What a key types on the current keyboard layout (see `keyStroke(for:character:)`).
    public var character: (Int, KeyLayer) -> String?

    public init(now: Date, cursor: @escaping () -> Point, doubleClickInterval: TimeInterval,
                character: @escaping (Int, KeyLayer) -> String?) {
        self.now = now
        self.cursor = cursor
        self.doubleClickInterval = doubleClickInterval
        self.character = character
    }
}

public struct ActionEventResult: Equatable, Sendable {
    public var events: [SystemEvent] = []
    /// A mouse or scroll stream started: the shell makes sure its timer runs.
    public var startedStream = false
}

/// What turning outputs into events remembers: the streams running, the
/// sub-point movement carried to the next tick, the buttons held and the last click.
public struct ActionEventState: Sendable {
    /// Points per second at full stick deflection: about a screen width a second.
    public static let mouseSpeed = 1600.0
    /// Scroll pixels per second at full stick deflection.
    public static let scrollSpeed = 2400.0

    private struct Click: Sendable {
        var button: MouseButton
        var at: Date
        var location: Point
        var count: Int
    }

    /// Continuous actions streaming now, by mapping.
    private var streams: [UUID: Effect] = [:]
    /// Sub-point movement carried to the next tick.
    private var remainder = Point.zero
    private var scrollRemainder = Point.zero
    private var buttonsDown: Set<MouseButton> = []
    /// The click count each held button was pressed with: its release carries the same one.
    private var pressCounts: [MouseButton: Int] = [:]
    private var lastClick: Click?

    public init() {}

    public var hasStreams: Bool { !streams.isEmpty }

    /// Called when the shell starts its timer: the carried movement belongs to the run before.
    public mutating func resetRemainder() { remainder = .zero }

    public mutating func perform(_ output: Output, env: ActionEnvironment) -> ActionEventResult {
        var result = ActionEventResult()
        switch output {
        case let .actionStarted(row): start(row, env, &result)
        case let .actionEnded(row): end(row, env, &result)
        case let .actionTapped(row):
            start(row, env, &result)
            end(row, env, &result)
        case .openSettings, .showConnectionOverlay, .followRow, .startRecordingTimeout, .stickModeChanged, .setLoginItem,
             .openAccessibilitySettings, .rememberLabels: break
        }
        return result
    }

    private mutating func start(_ row: Mapping, _ env: ActionEnvironment, _ result: inout ActionEventResult) {
        guard let action = row.action else { return }
        switch action.effect {
        case .keyCombo: if let keys = action.keys { key(keys, down: true, env, &result) }
        case .leftClick: mouse(.left, down: true, env, &result)
        case .rightClick: mouse(.right, down: true, env, &result)
        case .middleClick: mouse(.middle, down: true, env, &result)
        case .mouseMove, .scroll:
            streams[row.id] = action.effect
            result.startedStream = true
        case .missionControl: result.events.append(.openMissionControl)
        case .ignore: break  // sends nothing; the row still replaces a general one and its modifiers still count
        }
    }

    private mutating func end(_ row: Mapping, _ env: ActionEnvironment, _ result: inout ActionEventResult) {
        guard let action = row.action else { return }
        switch action.effect {
        case .keyCombo: if let keys = action.keys { key(keys, down: false, env, &result) }
        case .leftClick: mouse(.left, down: false, env, &result)
        case .rightClick: mouse(.right, down: false, env, &result)
        case .middleClick: mouse(.middle, down: false, env, &result)
        case .mouseMove, .scroll: streams[row.id] = nil
        case .missionControl, .ignore: break
        }
    }

    private func key(_ combo: KeyCombo, down: Bool, _ env: ActionEnvironment, _ result: inout ActionEventResult) {
        guard let stroke = keyStroke(for: combo, character: env.character) else {
            result.events.append(.keyNotTypable(combo))
            return
        }
        result.events += stroke.events(down: down).map(SystemEvent.key)
    }

    private mutating func mouse(_ button: MouseButton, down: Bool, _ env: ActionEnvironment, _ result: inout ActionEventResult) {
        let location = env.cursor()
        var clickCount = 1
        if down {
            // Presses close together on the same spot count up, so double clicks work.
            let count: Int = if let last = lastClick, last.button == button,
                env.now.timeIntervalSince(last.at) < env.doubleClickInterval,
                abs(last.location.x - location.x) < 4, abs(last.location.y - location.y) < 4 { last.count + 1 } else { 1 }
            lastClick = Click(button: button, at: env.now, location: location, count: count)
            buttonsDown.insert(button)
            pressCounts[button] = count
            clickCount = count
        } else {
            buttonsDown.remove(button)
            clickCount = pressCounts.removeValue(forKey: button) ?? 1
        }
        result.events.append(.mouseButton(button, down: down, clickCount: clickCount, at: location))
    }

    /// One tick of the streams: `seconds` since the last one, `stick` the stick position of a mapping.
    public mutating func tick(seconds: Double, stick: (UUID) -> StickVector) -> [SystemEvent] {
        var events: [SystemEvent] = []
        for (id, effect) in streams {
            switch effect {
            case .mouseMove:
                let velocity = StickCurve.velocity(stick(id), maxSpeed: Self.mouseSpeed)
                if let event = move(by: Point(x: velocity.x * seconds, y: -velocity.y * seconds)) { events.append(event) }
            case .scroll:
                let scrollVelocity = StickCurve.velocity(stick(id), maxSpeed: Self.scrollSpeed)
                if let event = scroll(by: Point(x: scrollVelocity.x * seconds, y: scrollVelocity.y * seconds)) { events.append(event) }
            default: break
            }
        }
        return events
    }

    private mutating func move(by delta: Point) -> SystemEvent? {
        let total = Point(x: delta.x + remainder.x, y: delta.y + remainder.y)
        let step = Point(x: total.x.rounded(.towardZero), y: total.y.rounded(.towardZero))
        remainder = Point(x: total.x - step.x, y: total.y - step.y)
        guard step != .zero else { return nil }
        let mode: PointerMode =
            if buttonsDown.contains(.left) { .dragged(.left) }
            else if buttonsDown.contains(.right) { .dragged(.right) }
            else if buttonsDown.contains(.middle) { .dragged(.middle) }
            else { .moved }
        return .pointerMove(step: step, mode: mode)
    }

    /// Positive y shows content further up, like the arrow-up key; synthetic
    /// scroll events are not inverted by the natural scrolling setting.
    private mutating func scroll(by delta: Point) -> SystemEvent? {
        let total = Point(x: delta.x + scrollRemainder.x, y: delta.y + scrollRemainder.y)
        let step = Point(x: total.x.rounded(.towardZero), y: total.y.rounded(.towardZero))
        scrollRemainder = Point(x: total.x - step.x, y: total.y - step.y)
        guard step != .zero else { return nil }
        // Stick right shows content further right, so the horizontal wheel goes the other way.
        return .scroll(vertical: Int(step.y), horizontal: Int(-step.x))
    }
}
