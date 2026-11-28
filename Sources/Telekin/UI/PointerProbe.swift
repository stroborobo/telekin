#if DEBUG
import AppKit
import SwiftUI
import TelekinCore

/// Counts what a hover change makes AppKit do: layout passes, tracking-area rebuilds and cursor sets
/// (the live profile of 1.5.0 showed a layout pass, a tracking-area update and a cursor set on every display cycle
/// while the pointer was over the rows). Swizzles in the test process only.
@MainActor
enum AppKitCounts {
    nonisolated(unsafe) static var classes: [String: Int] = [:]
    nonisolated(unsafe) static var layout = 0, hostingLayout = 0, trackingUpdates = 0, cursorSets = 0, installed = false
    /// Which views rebuild their tracking areas: calls of `updateTrackingAreas` (when a subclass calls super) and the
    /// areas added to and removed from views, by view class.
    nonisolated(unsafe) static var updateClasses: [String: Int] = [:], addClasses: [String: Int] = [:], removeClasses: [String: Int] = [:]
    /// Per event, for the per-move log: each cursor set (which cursor, whether it already was the current one, and
    /// the chain of `cursorUpdate:` calls it came from) and each layout pass (view class, duration, SwiftUI host).
    nonisolated(unsafe) static var cursorLog: [String] = [], layoutLog: [String] = []
    nonisolated(unsafe) private static var cursorUpdates: [String] = []

    /// A standard cursor's name, or its description.
    static func name(of cursor: NSCursor) -> String {
        let known: [(String, NSCursor)] = [("arrow", .arrow), ("pointingHand", .pointingHand), ("iBeam", .iBeam),
                                           ("resizeLeftRight", .resizeLeftRight), ("openHand", .openHand), ("closedHand", .closedHand)]
        return known.first { $0.1 === cursor }?.0 ?? "custom \(Unmanaged.passUnretained(cursor).toOpaque())"
    }

    /// The class of a view's nearest SwiftUI hosting view, shortened to its outer type and first generic argument.
    static func host(of view: NSView) -> String {
        var current: NSView? = view.superview
        while let v = current {
            let name = String(describing: type(of: v))
            if name.contains("HostingView") { return String(name.prefix(70)) }
            current = v.superview
        }
        return "no host"
    }

    static func install() {
        guard !installed else { return }
        installed = true
        func hook(_ cls: AnyClass, _ name: String, _ count: @escaping (AnyObject) -> Void) {
            let sel = Selector(name)
            guard let method = class_getInstanceMethod(cls, sel) else { return }
            typealias Fn = @convention(c) (AnyObject, Selector) -> Void
            let original = unsafeBitCast(method_getImplementation(method), to: Fn.self)
            let block: @convention(block) (AnyObject) -> Void = { object in count(object); original(object, sel) }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }
        func hookArea(_ cls: AnyClass, _ name: String, _ count: @escaping (AnyObject) -> Void) {
            let sel = Selector(name)
            guard let method = class_getInstanceMethod(cls, sel) else { return }
            typealias Fn = @convention(c) (AnyObject, Selector, NSTrackingArea) -> Void
            let original = unsafeBitCast(method_getImplementation(method), to: Fn.self)
            let block: @convention(block) (AnyObject, NSTrackingArea) -> Void = { object, area in count(object); original(object, sel, area) }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }
        // Layout, timed: count, then the original, then the pass's duration for the per-move log.
        if let method = class_getInstanceMethod(NSView.self, Selector("layout")) {
            let sel = Selector("layout")
            typealias Fn = @convention(c) (AnyObject, Selector) -> Void
            let original = unsafeBitCast(method_getImplementation(method), to: Fn.self)
            let block: @convention(block) (AnyObject) -> Void = { object in
                let name = String(describing: type(of: object))
                layout += 1
                classes[name, default: 0] += 1
                if name.contains("NSHostingView") { hostingLayout += 1 }
                let started = DispatchTime.now().uptimeNanoseconds
                original(object, sel)
                let ms = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e6
                if let view = object as? NSView {
                    layoutLog.append("\(name) \(String(format: "%.2f", ms)) ms \(Int(view.frame.width))x\(Int(view.frame.height)) in \(host(of: view))")
                }
            }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }
        // cursorUpdate: as it reaches NSView's implementation (subclasses call super), so a cursor set can name the
        // chain it came from.
        for cls in [NSView.self, NSSplitView.self] as [AnyClass] {
            let sel = Selector("cursorUpdate:")
            guard let method = class_getInstanceMethod(cls, sel), cls == NSView.self || method != class_getInstanceMethod(NSView.self, sel) else { continue }
            typealias Fn = @convention(c) (AnyObject, Selector, NSEvent) -> Void
            let original = unsafeBitCast(method_getImplementation(method), to: Fn.self)
            let block: @convention(block) (AnyObject, NSEvent) -> Void = { object, event in
                cursorUpdates.append(String(String(describing: type(of: object)).prefix(40)))
                original(object, sel, event)
                cursorUpdates.removeLast()
            }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }
        hook(NSView.self, "updateTrackingAreas") { view in
            trackingUpdates += 1
            updateClasses[String(describing: type(of: view)), default: 0] += 1
        }
        hookArea(NSView.self, "addTrackingArea:") { view in addClasses[String(describing: type(of: view)), default: 0] += 1 }
        hookArea(NSView.self, "removeTrackingArea:") { view in removeClasses[String(describing: type(of: view)), default: 0] += 1 }
        hook(NSCursor.self, "set") { object in
            cursorSets += 1
            guard let cursor = object as? NSCursor else { return }
            let same = cursor === NSCursor.current
            cursorLog.append("\(name(of: cursor))\(same ? " (already current)" : " (changes)") via \(cursorUpdates.isEmpty ? "no cursorUpdate" : cursorUpdates.joined(separator: ">"))")
        }
    }
    static func reset() { classes = [:]; updateClasses = [:]; addClasses = [:]; removeClasses = [:]; layout = 0; hostingLayout = 0; trackingUpdates = 0; cursorSets = 0; cursorLog = []; layoutLog = [] }
}
/// `--driver=hid`: moves the real cursor through the window server, the path Telekin's own output takes
/// (`ActionOutput` posts at the HID tap), so the background probe window gets its moves the way a Joy-Con's reach it.
/// Acts only while nobody uses the Mac: it starts at 120 s or more of HID idle time, stops at the first real input
/// (the cursor away from the last posted point, or any key, click or scroll since the run began), and puts the cursor
/// back on every exit path it controls (end, abort, deadline; not a crash).
@MainActor
enum HIDDriver {
    /// Tags the probe's own events (`eventSourceUserData`), as `ActionOutput` tags Telekin's.
    static let marker: Int64 = 0x7E1E_0B0B
    /// An hour without input: the user is away, not just reading.
    /// `--min-idle=N` lowers it for a run the user starts by hand and keeps their hands off for.
    nonisolated(unsafe) static var idleNeeded = 3600.0

    /// The idle time the run needs: `--min-idle=N` (whole seconds, 1 to 3600) or an hour; nil when N is invalid.
    nonisolated static func requiredIdle(_ arguments: [String]) -> Double? {
        guard let value = arguments.last(where: { $0.hasPrefix("--min-idle=") })?.dropFirst(11) else { return 3600 }
        guard let seconds = Int(value), (1...3600).contains(seconds) else { return nil }
        return Double(seconds)
    }

    /// True when the login session's screen is locked (`CGSSessionScreenIsLocked`); moves would measure nothing then.
    static func screenLocked() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
    /// The cursor before the run, global coordinates (origin top left).
    nonisolated(unsafe) static var saved: CGPoint?
    nonisolated(unsafe) private static var lastPosted: CGPoint?
    /// Where the cursor was before the last post: still there means the post has not arrived (yet).
    nonisolated(unsafe) private static var beforePost: CGPoint?
    nonisolated(unsafe) private static var since: Date?

    /// Seconds since the last input of any kind in the HID system state (`kCGAnyInputEventType`): the idle time
    /// that IOHIDSystem's `HIDIdleTime` also reports, read through CoreGraphics because the UI module may not import
    /// IOKit. Events the probe posts count too, so it is read only before the first post.
    nonisolated static func idleSeconds() -> Double? {
        guard let any = CGEventType(rawValue: ~0) else { return nil }
        return CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: any)
    }

    static var cursor: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    /// Why a run stops: the user's own input, or the probe's posted move not (yet) under the cursor.
    enum Stop: Equatable {
        case realInput(String)
        case notArrived(String)
    }

    /// Why the run must stop, or nil. A key, click or scroll after the run began is real input (the probe posts none
    /// of those). The cursor at the posted point is fine; still where it was before the post means the post has not
    /// arrived; anywhere else means someone moved the mouse.
    nonisolated static func interruption(cursor: CGPoint, expected: CGPoint?, before: CGPoint?, secondsSinceOtherInput: Double, runSeconds: Double) -> Stop? {
        if secondsSinceOtherInput < runSeconds {
            return .realInput("a key, click or scroll \(String(format: "%.1f", secondsSinceOtherInput)) s ago, inside the run's \(String(format: "%.1f", runSeconds)) s")
        }
        func near(_ a: CGPoint, _ b: CGPoint) -> Bool { hypot(a.x - b.x, a.y - b.y) <= 1 }
        guard let expected, !near(cursor, expected) else { return nil }
        if let before, near(cursor, before) {
            return .notArrived("the posted move to \(expected) did not arrive; the cursor is still at \(cursor)")
        }
        return .realInput("the cursor is at \(cursor), not at the probe's \(expected)")
    }

    /// Starts watching: remembers the cursor and the time; from now on every key, click or scroll is real input.
    static func begin() {
        saved = cursor
        since = Date()
    }

    /// Checks after a pause. A post reaches the window server asynchronously, so a cursor still at its old place gets
    /// up to 100 ms to catch up; real input (a key, a click, the cursor somewhere else) stops at once.
    static func check() async -> Stop? {
        guard let since else { return nil }
        let types: [CGEventType] = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        let waitUntil = Date().addingTimeInterval(0.1)
        while true {
            let other = types.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? .infinity
            let stop = interruption(cursor: cursor, expected: lastPosted, before: beforePost, secondsSinceOtherInput: other, runSeconds: Date().timeIntervalSince(since))
            guard case .notArrived = stop, Date() < waitUntil else { return stop }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    /// One mouse move to a window point, posted at the HID tap.
    static func post(_ point: NSPoint, in window: NSWindow) {
        let screen = window.convertPoint(toScreen: point)
        move(toGlobal: CGPoint(x: screen.x, y: (NSScreen.screens.first?.frame.height ?? 0) - screen.y))
    }

    /// One mouse move to a global point (origin top left, as Accessibility frames are), posted at the HID tap.
    static func move(toGlobal global: CGPoint) {
        guard let event = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: .mouseMoved,
                                  mouseCursorPosition: global, mouseButton: .left) else { return }
        event.setIntegerValueField(.eventSourceUserData, value: marker)
        beforePost = lastPosted ?? saved
        event.post(tap: .cghidEventTap)
        lastPosted = global
    }

    /// Key events (`--live-check`: Escape; ⌘⇥ as ⌘ down, ⇥ down, ⇥ up, ⌘ up), posted at the HID tap 20 ms apart.
    /// Keys count as real input in `check()`, so the watch restarts 0.3 s after the last one: only a key, click or
    /// scroll after that is the user's.
    static func keys(_ steps: [(code: CGKeyCode, down: Bool, flags: CGEventFlags)]) async {
        let source = CGEventSource(stateID: .hidSystemState)
        for step in steps {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: step.code, keyDown: step.down) else { continue }
            event.flags = step.flags
            event.setIntegerValueField(.eventSourceUserData, value: marker)
            event.post(tap: .cghidEventTap)
            since = Date().addingTimeInterval(0.3)
            try? await Task.sleep(for: .milliseconds(20))
        }
        since = Date().addingTimeInterval(0.3)
    }

    /// Moves the cursor out of the window before the idle control, so the user need not park it: to the main screen's
    /// corner diagonally opposite the window's centre, 20 pt in. Counts as the probe's own position from then on, so
    /// a real mouse move during the idle control aborts the run as usual.
    static func park(awayFrom window: NSWindow) {
        guard let screen = NSScreen.screens.first else { return }
        let area = screen.frame.insetBy(dx: 20, dy: 20)
        let x = window.frame.midX < area.midX ? area.maxX : area.minX
        let y = window.frame.midY < area.midY ? area.maxY : area.minY
        let global = CGPoint(x: x, y: screen.frame.height - y)
        CGWarpMouseCursorPosition(global)
        lastPosted = global
        beforePost = global
        print("PROBE pointer: --driver=hid: cursor parked at \(global) (global, top-left), outside the window")
    }

    /// Puts the cursor back where it was before the run; stops watching. Safe from any thread (the deadline's).
    nonisolated static func restore() {
        if let saved { CGWarpMouseCursorPosition(saved) }
        saved = nil
    }
}

/// `--pointer-probe` (started by `make probe-ui` in a small bundle of the debug build, so a real run loop and a real
/// activation): hosts the Settings rows in a key window, sends the same mouse-move sweep through three drivers
/// and prints what AppKit and SwiftUI do per move (`PROBE pointer:` lines, the last one `RESULT PASS` or
/// `RESULT FAIL`). A driver counts as having reached tracking only if the rows' own `onHover` ran. The setup is
/// checked before the sweep (`SETUP INVALID`, kept apart from `NO EFFECT`). Opens no real file: previewing Store.
@MainActor
enum PointerProbe {
    struct Result {
        let driver: String
        let moves: Int
        let hovers: Int
        let layout: Int
        let hostingLayout: Int
        let trackingUpdates: Int
        let cursorSets: Int
        let bodies: Int
        let cpuMs: Double
        /// Main-thread CPU spent inside the send call itself (the synchronous part), apart from the display cycle after it.
        let cpuSendMs: Double
        let layoutClasses: [String: Int]
        let updateClasses: [String: Int]
        let addClasses: [String: Int]
        let removeClasses: [String: Int]
        var reached: Bool { hovers > 0 }
    }

    static func start(_ arguments: [String]) -> Bool {
        guard arguments.contains("--pointer-probe") else { return false }
        let known = ["--pointer-probe", "--visible", "--focus", "--sweeps=", "--driver=", "--profile-go=", "--probe-id=", "--pointer-inside", "--wait-idle", "--request-access", "--min-idle=", "--no-hit-log"]
        let unknown = arguments.dropFirst().filter { argument in !known.contains { argument == $0 || ($0.hasSuffix("=") && argument.hasPrefix($0)) } }
        if !unknown.isEmpty {
            print("PROBE pointer: unknown argument(s) \(unknown.joined(separator: " ")); RESULT FAIL")
            fflush(stdout)
            exit(2)
        }
        guard let idle = HIDDriver.requiredIdle(arguments) else {
            print("PROBE pointer: --min-idle= takes whole seconds from 1 to 3600; RESULT FAIL")
            fflush(stdout)
            exit(2)
        }
        HIDDriver.idleNeeded = idle
        // Steps separated by `Task.sleep`, so the app's own run loop keeps running between them (no nested loops):
        // launch finishes, activation and events arrive the normal way.
        // `--request-access`: asks macOS once for the right to post events (its own dialog, which also lists TelekinProbe
        // under Accessibility), then ends; run only while the user is at the Mac.
        if arguments.contains("--request-access") {
            let granted = CGPreflightPostEventAccess() || CGRequestPostEventAccess()
            print("PROBE pointer: --request-access: \(granted ? "granted" : "grant needed: allow TelekinProbe in the dialog or under Accessibility, then rerun"); RESULT \(granted ? "PASS" : "FAIL")")
            fflush(stdout)
            exit(granted ? 0 : 1)
        }
        Task { @MainActor in
            // `--wait-idle`: waits (no window yet) until nobody has used the Mac for an hour, at most until 08:00, then
            // runs once. Without the right to post events it fails at once instead of waiting all night.
            // `--min-idle=N` alone waits the same way, but 30 s at most: the user has just said "hands off".
            let quick = !arguments.contains("--wait-idle") && arguments.contains { $0.hasPrefix("--min-idle=") }
            if arguments.contains("--wait-idle") || quick {
                let failure: String? = !CGPreflightPostEventAccess() ? "no right to post events (run --request-access first)"
                    : await waitForIdle(within: quick ? 30 : nil)
                if let failure {
                    print("PROBE pointer: --wait-idle: \(failure); not run; RESULT FAIL")
                    fflush(stdout)
                    NSApp.terminate(nil)
                    return
                }
            }
            // Hard cap, from a thread of its own so a stuck main thread cannot hold it up.
            DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(cap)) {
                HIDDriver.restore()
                print("PROBE pointer: DEADLINE of \(cap) s reached; RESULT FAIL")
                fflush(stdout)
                exit(1)
            }
            let passed = await run()
            HIDDriver.restore()
            print("PROBE pointer: RESULT \(passed ? "PASS" : "FAIL")")
            fflush(stdout)
            NSApp.terminate(nil)
        }
        return true
    }

    /// Points through the rows' centres, found from their frames (window coordinates, origin bottom left), 6 pt apart.
    private static func sweep(in size: CGSize) -> [NSPoint] {
        let rows = RowProbe.frames.values.sorted { $0.minY < $1.minY }.filter { $0.height > 0 && $0.maxY <= size.height }
        guard let first = rows.first, let last = rows.last else { return [] }
        let x = first.minX + 200
        return stride(from: first.midY, through: last.midY, by: 6).map { NSPoint(x: x, y: size.height - $0) }
    }

    /// The first version's sweep, known to have reached the rows: a fixed column, every 6 pt, bottom left origin.
    private static func fixedSweep(in size: CGSize) -> [NSPoint] {
        stride(from: size.height - 110, to: 30, by: -6).map { NSPoint(x: 600, y: $0) }
    }

    private static func moveEvent(at point: NSPoint, window: NSWindow, number: Int) -> NSEvent {
        NSEvent.mouseEvent(with: .mouseMoved, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: window.windowNumber, context: nil, eventNumber: number, clickCount: 0, pressure: 0)!
    }

    nonisolated(unsafe) private static var guarded: NSWindow?

    /// The real pointer inside the probe's window would hover its rows for real and could catch a click: stop at once.
    private static func abortIfPointerInside() {
        guard let window = guarded, window.frame.contains(NSEvent.mouseLocation) else { return }
        print("PROBE pointer: the real pointer is inside the probe window; aborted; RESULT FAIL")
        fflush(stdout)
        exit(1)
    }

    private static func pause(_ seconds: Double = 0.04) async {
        abortIfPointerInside()
        try? await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
        // After the sleep, so the last posted move has had time to reach the window server.
        let stop = await HIDDriver.check() ?? (HIDDriver.saved != nil && HIDDriver.screenLocked() ? .realInput("the screen locked") : nil)
        guard let stop else { return }
        HIDDriver.restore()
        switch stop {
        case .realInput(let reason): print("PROBE pointer: real input: \(reason); aborted, cursor put back; RESULT FAIL")
        case .notArrived(let reason): print("PROBE pointer: probe failure: \(reason) within 100 ms; aborted, cursor put back; RESULT FAIL")
        }
        fflush(stdout)
        exit(1)
    }

    /// Polls the idle time until it reaches `idleNeeded`; nil then, else why not. Gives up after `within` seconds, or
    /// without it at the next 08:00 local time, and when the screen is locked at that moment (the run would measure
    /// nothing). Polls every 30 s, faster for a short idle time.
    private static func waitForIdle(within: Double? = nil) async -> String? {
        let calendar = Calendar.current
        let until = within.map { Date().addingTimeInterval($0) }
            ?? calendar.nextDate(after: Date(), matching: DateComponents(hour: 8, minute: 0), matchingPolicy: .nextTime) ?? Date()
        let poll = min(30, max(0.25, HIDDriver.idleNeeded / 4))
        print("PROBE pointer: --wait-idle: waiting for \(Int(HIDDriver.idleNeeded)) s of idle time, until \(until.formatted(date: .abbreviated, time: .shortened)) at most")
        fflush(stdout)
        while Date() < until {
            if let idle = HIDDriver.idleSeconds(), idle >= HIDDriver.idleNeeded {
                let now = Date().formatted(date: .abbreviated, time: .standard)
                if HIDDriver.screenLocked() { return "idle \(Int(idle)) s at \(now), but the screen is locked" }
                print("PROBE pointer: --wait-idle: idle \(Int(idle)) s at \(now), screen not locked")
                return nil
            }
            try? await Task.sleep(for: .milliseconds(Int(poll * 1000)))
        }
        return "no \(Int(HIDDriver.idleNeeded)) s of idle time before \(until.formatted(date: .omitted, time: .shortened))"
    }

    /// The corner of the screen holding the pointer that is farthest from it, as the window's origin; nil when the
    /// window would still contain the pointer.
    private static func originFarthestFromPointer(size: CGSize, minGap: Double = 40) -> NSPoint? {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return nil }
        let area = screen.visibleFrame
        let origins = [NSPoint(x: area.minX, y: area.minY), NSPoint(x: area.maxX - size.width, y: area.minY),
                       NSPoint(x: area.minX, y: area.maxY - size.height), NSPoint(x: area.maxX - size.width, y: area.maxY - size.height)]
        func gap(_ origin: NSPoint) -> Double {
            let frame = NSRect(origin: origin, size: size)
            return hypot(max(frame.minX - pointer.x, 0, pointer.x - frame.maxX), max(frame.minY - pointer.y, 0, pointer.y - frame.maxY))
        }
        return origins.filter { gap($0) > minGap }.max { gap($0) < gap($1) }
    }

    private static func threadCPU() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }

    /// Every tracking area in the view tree: SwiftUI may keep its hover tracking in a subview.
    private static func trackingAreas(in view: NSView) -> [(String, NSTrackingArea)] {
        view.trackingAreas.map { (String(describing: type(of: view)), $0) } + view.subviews.flatMap { trackingAreas(in: $0) }
    }

    /// The run lives 15 s at most, plus up to 30 s waiting for the profiler's go file (`waitForProfiler`), which
    /// posts nothing; the profile script gives the go after 4 s.
    nonisolated private static let cap = CommandLine.arguments.contains { $0.hasPrefix("--profile-go=") } ? 45 : 15
    /// `--no-hit-log`: skips the per-move hit test of the log, which costs ~1.5 ms per move of its own.
    private static let hitLog = !CommandLine.arguments.contains("--no-hit-log")
    /// Sweeps repeated `--sweeps=n` times (default 1): more moves for a profile.
    private static let sweeps = CommandLine.arguments.first { $0.hasPrefix("--sweeps=") }.flatMap { Int($0.dropFirst(9)) } ?? 1

    private static func measure(_ driver: String, window: NSWindow, sweeps times: Int? = nil, points custom: [NSPoint]? = nil, send: (NSPoint, Int) -> Void) async -> Result {
        let points = custom ?? Array(repeating: sweep(in: window.contentLayoutRect.size), count: times ?? sweeps).flatMap { $0 }
        AppKitCounts.reset()
        let hovers = RowProbe.pointerHovers
        let bodies = RowProbe.bodies
        let pointerStart = NSEvent.mouseLocation
        let start = threadCPU()
        var inSend = 0.0
        let logStart = RowProbe.hoverLog.count
        for (number, point) in points.enumerated() {
            let t = threadCPU()
            let logged = RowProbe.hoverLog.count
            let cursorsLogged = AppKitCounts.cursorLog.count, layoutsLogged = AppKitCounts.layoutLog.count
            send(point, number)
            inSend += threadCPU() - t
            await pause()
            // Per move: what the hit test finds at the point after the display cycle, and each row's enters (+) and
            // exits (-). Flicker shows as a row entering and leaving on consecutive moves without leaving its frame.
            let changes = RowProbe.hoverLog[logged...].map { "\($0.on ? "+" : "-")\($0.row.uuidString.prefix(4))" }
            let hit = hitLog ? window.contentView.flatMap { host in host.superview.map { host.hitTest($0.convert(point, from: nil)) } } ?? nil : nil
            let cursors = AppKitCounts.cursorLog[cursorsLogged...], layouts = AppKitCounts.layoutLog[layoutsLogged...]
            print("PROBE pointer: \(driver): move \(number) at \(point): hit \(hitLog ? hit.map { String(describing: type(of: $0)) } ?? "none" : "not logged"); hover \(changes.isEmpty ? "-" : changes.joined(separator: " "))"
                  + (cursors.isEmpty ? "" : "; cursor " + cursors.joined(separator: ", "))
                  + (layouts.isEmpty ? "" : "; layout " + layouts.joined(separator: ", ")))
        }
        let log = RowProbe.hoverLog[logStart...]
        let perRow = Dictionary(grouping: log, by: \.row).mapValues { $0.count }
        print("PROBE pointer: \(driver): onHover per row \(perRow.sorted { $0.key.uuidString < $1.key.uuidString }.map { "\($0.key.uuidString.prefix(4)) \($0.value)" }.joined(separator: ", ")); enters \(log.filter(\.on).count), exits \(log.filter { !$0.on }.count); one clean pass is 1 enter and 1 exit per row")
        let cpu = threadCPU() - start
        let end = NSEvent.mouseLocation
        print("PROBE pointer: \(driver): real pointer \(pointerStart) -> \(end), inside the window \(window.frame.contains(pointerStart)) -> \(window.frame.contains(end))\(pointerStart == end ? "" : ", MOVED")")
        return Result(driver: driver, moves: points.count, hovers: RowProbe.pointerHovers - hovers,
                      layout: AppKitCounts.layout, hostingLayout: AppKitCounts.hostingLayout,
                      trackingUpdates: AppKitCounts.trackingUpdates, cursorSets: AppKitCounts.cursorSets,
                      bodies: RowProbe.bodies - bodies, cpuMs: cpu, cpuSendMs: inSend,
                      layoutClasses: AppKitCounts.classes, updateClasses: AppKitCounts.updateClasses, addClasses: AppKitCounts.addClasses,
                      removeClasses: AppKitCounts.removeClasses)
    }

    /// The biggest entries of a histogram, per move.
    private static func top(_ histogram: [String: Int], moves: Int) -> String {
        let entries = histogram.sorted { $0.value > $1.value }.prefix(4)
        return entries.isEmpty ? "none" : entries.map { "\($0.key) \(String(format: "%.2f", Double($0.value) / Double(moves)))" }.joined(separator: ", ")
    }

    /// With `--profile-go=<file>`: waits (at most 30 s) until the file exists, so `make probe-ui PROFILE=1` can
    /// attach xctrace to this process first and start the sweep when the recording runs.
    private static func waitForProfiler() async -> Bool {
        guard let go = CommandLine.arguments.first(where: { $0.hasPrefix("--profile-go=") }).map({ String($0.dropFirst(13)) }) else { return true }
        print("PROBE pointer: waiting for \(go)")
        fflush(stdout)
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline, !FileManager.default.fileExists(atPath: go) { await pause(0.1) }
        let seen = FileManager.default.fileExists(atPath: go)
        print("PROBE pointer: go file \(seen ? "seen" : "NOT seen within 30 s")")
        return seen
    }

    /// True when the setup is valid and at least one driver reached the rows' hover tracking.
    private static func run() async -> Bool {
        AppKitCounts.install()
        let store = Store(previewing: Sample.state(Sample.populated, apps: []), runningApps: Sample.running, directory: Sample.directory)
        // The Settings window's own root view, so the probe measures its cursor handling.
        let host = SettingsCursor.hostingView(SettingsView(store: store).frame(width: 1000, height: 560))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.acceptsMouseMovedEvents = true
        window.isReleasedWhenClosed = false
        // `--pointer-inside`: the positive control. the user rests the real pointer in the sidebar (inside the window, off the
        // rows), so the abort guard is off and the window sits at a fixed place: bottom right of the main screen.
        let pointerInside = CommandLine.arguments.contains("--pointer-inside")
        // `--driver=send,post,hid`: a comma-separated choice; send and post without it (hid moves the real cursor).
        let only = CommandLine.arguments.first { $0.hasPrefix("--driver=") }.map { $0.dropFirst(9).split(separator: ",").map(String.init) }
        let hid = only?.contains("hid") ?? false
        if hid {
            // Moves the real cursor: only while nobody uses the Mac, and only with the right to post events.
            let idle = HIDDriver.idleSeconds()
            print("PROBE pointer: --driver=hid: HID idle \(idle.map { String(format: "%.0f", $0) } ?? "unknown") s (needs \(Int(HIDDriver.idleNeeded))), may post events \(CGPreflightPostEventAccess())")
            guard let idle, idle >= HIDDriver.idleNeeded else {
                print("PROBE pointer: SETUP INVALID: --driver=hid needs \(Int(HIDDriver.idleNeeded)) s of idle time; not started")
                return false
            }
            guard !HIDDriver.screenLocked() else {
                print("PROBE pointer: SETUP INVALID: locked: the screen is locked; not started")
                return false
            }
            guard CGPreflightPostEventAccess() else {
                print("PROBE pointer: SETUP INVALID: --driver=hid needs Accessibility for TelekinProbe (System Settings, Privacy & Security, Accessibility); not started")
                return false
            }
            print("PROBE pointer: --driver=hid: main display asleep \(CGDisplayIsAsleep(CGMainDisplayID()) != 0)")
            HIDDriver.begin()
        }
        if pointerInside, let area = NSScreen.main?.visibleFrame {
            window.setFrameOrigin(NSPoint(x: area.maxX - window.frame.width, y: area.minY))
        } else {
            // The hid driver needs no gap: real input aborts it anyway, and its first move takes the cursor away. A
            // pointer resting on a row still fails the idle control (rows hovered with no event).
            guard let origin = originFarthestFromPointer(size: window.frame.size, minGap: hid ? -1 : 40) else {
                print("PROBE pointer: no screen corner is 40 pt or more away from the real pointer; not started")
                return false
            }
            window.setFrameOrigin(origin)
            // The hid driver moves the real cursor into the window on purpose.
            if !hid { guarded = window }
        }
        // No focus: in front but never key, the app stays an accessory app. Invisible (alpha 0) unless `--visible`.
        let focus = CommandLine.arguments.contains("--focus")
        window.alphaValue = focus || hid || CommandLine.arguments.contains("--visible") ? 1 : 0
        abortIfPointerInside()
        if focus {
            // Opt-in: the setup of the first PASS run, takes focus. Waits for activation and key, at most 3 s.
            window.makeKeyAndOrderFront(nil)
            let until = Date().addingTimeInterval(3)
            while Date() < until, !(NSApp.isActive && window.isKeyWindow) {
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
                await pause(0.1)
            }
        } else {
            window.orderFrontRegardless()
        }
        await pause(0.5)
        if pointerInside {
            // The window appears only now: the user gets 5 s to rest the pointer in its sidebar.
            print("PROBE pointer: --pointer-inside: window up, waiting 5 s for the pointer in the sidebar")
            fflush(stdout)
            try? await Task.sleep(for: .seconds(5))
            print("PROBE pointer: pointer now \(NSEvent.mouseLocation)")
        }
        defer { window.orderOut(nil) }

        print("PROBE pointer: window key \(window.isKeyWindow), visible \(window.isVisible), app active \(NSApp.isActive), NSApp.isRunning \(NSApp.isRunning), NSRunningApplication.current.isActive \(NSRunningApplication.current.isActive), activation policy \(NSApp.activationPolicy().rawValue) (0 regular)")
        let areas = trackingAreas(in: host)
        print("PROBE pointer: tracking areas in the view tree: \(areas.count) \(areas.map { "\($0.0):\($0.1.options.rawValue)" })")
        var problems: [String] = []
        if !window.isVisible { problems.append("window not visible") }
        if focus, !(NSApp.isActive && window.isKeyWindow) { problems.append("--focus: app not active or window not key") }
        if areas.isEmpty { problems.append("no tracking areas anywhere in the view tree") }
        guard problems.isEmpty else {
            print("PROBE pointer: SETUP INVALID: \(problems.joined(separator: ", ")); sweep not run")
            return false
        }

        guard await waitForProfiler() else { return false }

        // Self-checks before any number counts.
        guard !RowProbe.frames.isEmpty else {
            print("PROBE pointer: SETUP INVALID: no row reported a frame; sweep not run")
            return false
        }
        let scratch = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        host.addSubview(scratch)
        AppKitCounts.reset()
        let area = NSTrackingArea(rect: scratch.bounds, options: [.mouseMoved, .activeAlways], owner: scratch)
        scratch.addTrackingArea(area)
        scratch.removeTrackingArea(area)
        scratch.updateTrackingAreas()
        scratch.needsLayout = true
        scratch.layoutSubtreeIfNeeded()
        scratch.removeFromSuperview()
        // Setting the current cursor again changes nothing on screen, but runs the cursor hook and its log.
        NSCursor.current.set()
        let positive = AppKitCounts.addClasses.values.reduce(0, +) > 0 && AppKitCounts.removeClasses.values.reduce(0, +) > 0
            && AppKitCounts.trackingUpdates > 0 && AppKitCounts.layout > 0
            && AppKitCounts.cursorSets > 0 && !AppKitCounts.cursorLog.isEmpty && !AppKitCounts.layoutLog.isEmpty
        print("PROBE pointer: counters positive control: \(positive ? "ok" : "FAILED") (layout \(AppKitCounts.layout), updates \(AppKitCounts.trackingUpdates), adds \(AppKitCounts.addClasses.values.reduce(0, +)), removes \(AppKitCounts.removeClasses.values.reduce(0, +)), cursor sets \(AppKitCounts.cursorSets); cursor log \(AppKitCounts.cursorLog.last ?? "none"); layout log \(AppKitCounts.layoutLog.last ?? "none"))")
        guard positive else { return false }

        let size = window.contentLayoutRect.size
        let rowPoints = sweep(in: size)
        print("PROBE pointer: geometry: window frame \(window.frame), content layout rect \(window.contentLayoutRect), host frame \(host.frame), host flipped \(host.isFlipped)")
        for (id, frame) in RowProbe.frames.sorted(by: { $0.value.minY < $1.value.minY }) {
            print("PROBE pointer: row \(id.uuidString.prefix(4)) frame (global, top-left) \(frame)")
        }
        print("PROBE pointer: row sweep \(rowPoints.count) points, first \(rowPoints.first.map { "\($0)" } ?? "none"), last \(rowPoints.last.map { "\($0)" } ?? "none"); fixed sweep first \(fixedSweep(in: size).first.map { "\($0)" } ?? "none")")
        if pointerInside {
            // The pointer must rest inside the content, left of every row (the sidebar), or the control means nothing.
            let local = window.convertPoint(fromScreen: NSEvent.mouseLocation)
            let rowsLeft = RowProbe.frames.values.map(\.minX).min() ?? 0
            let inSidebar = local.x >= 0 && local.x < rowsLeft && local.y >= 0 && local.y < size.height
            print("PROBE pointer: --pointer-inside: real pointer screen \(NSEvent.mouseLocation), window-local \(local), rows start at x \(rowsLeft), in the sidebar \(inSidebar)")
            guard inSidebar else {
                print("PROBE pointer: SETUP INVALID: --pointer-inside needs the real pointer in the sidebar (window-local x 0..<\(rowsLeft)); sweep not run")
                return false
            }
        }
        let moves = rowPoints.count * sweeps
        let drivers = [("send", "window.sendEvent(mouseMoved)"), ("post", "NSApp.postEvent(mouseMoved)"), ("hid", "CGEvent.post(cghidEventTap)")]
            .filter { only?.contains($0.0) ?? ($0.0 != "hid") }
        // The positive control skips the fixed sweeps (coordinates are ruled out) to fit its 5 s wait into the cap.
        let fixedMoves = pointerInside || hid ? 0 : fixedSweep(in: size).count
        let sweepMoves = Double(sweep(in: window.contentLayoutRect.size).count + moves * drivers.count + fixedMoves)
        let wait: Double = pointerInside ? 5.5 : 0
        let expected = sweepMoves * 0.04 + wait
        print("PROBE pointer: plan: rows \(RowProbe.frames.count), drivers \(drivers.map(\.0).joined(separator: "+")), sweeps \(sweeps), moves per driver \(moves), expected \(String(format: "%.1f", expected)) s of \(cap) s")
        if expected > Double(cap - 3) { print("PROBE pointer: plan does not fit the \(cap) s cap; RESULT FAIL"); return false }

        if hid {
            HIDDriver.park(awayFrom: window)
            // A warp briefly suppresses mouse events; let it pass and the hover state settle.
            await pause(0.3)
        }
        // Control: one sweep with no events at all; nothing may hover.
        let idle = await measure("idle (control)", window: window, sweeps: 1) { _, _ in }
        report(idle, idle: idle)
        guard idle.hovers == 0 else {
            print("PROBE pointer: SETUP INVALID: rows hovered with no event sent (the real pointer?); RESULT FAIL")
            return false
        }
        // One move at the centre of the first row must reach its onHover before a sweep means anything.
        if let first = sweep(in: window.contentLayoutRect.size).first {
            let before = RowProbe.pointerHovers
            window.sendEvent(moveEvent(at: first, window: window, number: 0))
            await pause(0.1)
            let reach = RowProbe.pointerHovers - before
            print("PROBE pointer: reach check at the first row's centre: \(reach) onHover call(s)")
        }
        var all = [idle]
        for (key, name) in drivers {
            let r = await measure(name, window: window) { point, n in
                let event = moveEvent(at: point, window: window, number: n)
                switch key {
                case "hid": HIDDriver.post(point, in: window)
                case "post": NSApp.postEvent(event, atStart: false)
                default: window.sendEvent(event)
                }
            }
            all.append(r)
            report(r, idle: idle)
        }
        if !pointerInside && !hid {
            // Known-good control: the first version's fixed sweep through the same send path.
            let fixed = await measure("window.sendEvent, fixed sweep (control)", window: window, points: fixedSweep(in: size)) { point, n in
                window.sendEvent(moveEvent(at: point, window: window, number: n))
            }
            all.append(fixed)
            report(fixed, idle: idle)
        }
        let reached = all.dropFirst().contains { $0.reached }
        if !reached { print("PROBE pointer: no in-process driver reached SwiftUI's hover tracking") }
        return reached
    }

    /// One result, printed as soon as its driver ends: a readable line, the detail lines, and one `SUMMARY` line
    /// (key=value, CPU as ms per move and as percent of one core at 100 moves per second).
    private static func report(_ r: Result, idle: Result) {
        let perMove = r.cpuMs / Double(r.moves)
        let verdict = r.driver.hasPrefix("idle") ? "control" : r.reached ? "REACHED tracking" : "NO EFFECT"
        print("PROBE pointer: \(r.driver): moves \(r.moves), row onHover calls \(r.hovers), layout \(r.layout) (hosting \(r.hostingLayout)), tracking updates \(r.trackingUpdates), cursor sets \(r.cursorSets), row bodies \(r.bodies), main-thread CPU \(Int(r.cpuMs)) ms -> \(verdict)")
        if r.reached {
            print("PROBE pointer: \(r.driver): CPU per move \(String(format: "%.2f", perMove)) ms (idle \(String(format: "%.2f", idle.cpuMs / Double(idle.moves))) ms), in the send call \(String(format: "%.2f", r.cpuSendMs / Double(r.moves))) ms, in the display cycle after it \(String(format: "%.2f", (r.cpuMs - r.cpuSendMs) / Double(r.moves))) ms")
            print("PROBE pointer: \(r.driver): per move, updateTrackingAreas by class: \(top(r.updateClasses, moves: r.moves)); added: \(top(r.addClasses, moves: r.moves)); removed: \(top(r.removeClasses, moves: r.moves)); layout by class: \(top(r.layoutClasses, moves: r.moves))")
        }
        let m = Double(r.moves)
        print("PROBE pointer: SUMMARY driver=\(r.driver.split(separator: "(")[0]) verdict=\(verdict.split(separator: " ")[0]) moves=\(r.moves) hovers=\(r.hovers) cpu_ms_per_move=\(String(format: "%.2f", perMove)) cpu_percent_at_100_moves_per_s=\(String(format: "%.1f", perMove * 10)) layout_per_move=\(String(format: "%.2f", Double(r.layout) / m)) tracking_updates_per_move=\(String(format: "%.2f", Double(r.trackingUpdates) / m)) cursor_sets_per_move=\(String(format: "%.2f", Double(r.cursorSets) / m))")
        fflush(stdout)
    }
}
#endif
