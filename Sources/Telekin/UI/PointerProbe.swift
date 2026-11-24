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
        hook(NSView.self, "layout") { view in
            layout += 1
            classes[String(describing: type(of: view)), default: 0] += 1
            if String(describing: type(of: view)).contains("NSHostingView") { hostingLayout += 1 }
        }
        hook(NSView.self, "updateTrackingAreas") { view in
            trackingUpdates += 1
            updateClasses[String(describing: type(of: view)), default: 0] += 1
        }
        hookArea(NSView.self, "addTrackingArea:") { view in addClasses[String(describing: type(of: view)), default: 0] += 1 }
        hookArea(NSView.self, "removeTrackingArea:") { view in removeClasses[String(describing: type(of: view)), default: 0] += 1 }
        hook(NSCursor.self, "set") { _ in cursorSets += 1 }
    }
    static func reset() { classes = [:]; updateClasses = [:]; addClasses = [:]; removeClasses = [:]; layout = 0; hostingLayout = 0; trackingUpdates = 0; cursorSets = 0 }
}

/// Hypothesis under test: AppKit acts on a synthetic `mouseMoved` only where the pointer location it asks for
/// (`+[NSEvent mouseLocation]`, `-[NSWindow mouseLocationOutsideOfEventStream]`) lies over the view, so the old
/// probe hovered rows only while Bo's real pointer rested over its window. While `screen` is set, both answer with
/// it instead of the real pointer; the real cursor never moves. `real` keeps the true location for the guards.
@MainActor
enum FakePointer {
    nonisolated(unsafe) static var screen: NSPoint?
    nonisolated(unsafe) private static var original: (@convention(c) (AnyObject, Selector) -> NSPoint)?
    nonisolated(unsafe) private static var installed = false

    /// The real pointer, screen coordinates (origin bottom left), whatever `screen` says.
    static var real: NSPoint {
        guard let original else { return NSEvent.mouseLocation }
        return original(NSEvent.self, #selector(getter: NSEvent.mouseLocation))
    }

    static func install() {
        guard !installed else { return }
        installed = true
        typealias Fn = @convention(c) (AnyObject, Selector) -> NSPoint
        let sel = #selector(getter: NSEvent.mouseLocation)
        if let method = class_getClassMethod(NSEvent.self, sel) {
            let previous = unsafeBitCast(method_getImplementation(method), to: Fn.self)
            original = previous
            let block: @convention(block) (AnyObject) -> NSPoint = { cls in screen ?? previous(cls, sel) }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }
        let windowSel = #selector(getter: NSWindow.mouseLocationOutsideOfEventStream)
        if let method = class_getInstanceMethod(NSWindow.self, windowSel) {
            let previous = unsafeBitCast(method_getImplementation(method), to: Fn.self)
            let block: @convention(block) (AnyObject) -> NSPoint = { window in
                guard let screen, let window = window as? NSWindow else { return previous(window, windowSel) }
                return window.convertPoint(fromScreen: screen)
            }
            method_setImplementation(method, imp_implementationWithBlock(block))
        }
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
        let known = ["--pointer-probe", "--visible", "--focus", "--sweeps=", "--driver=", "--profile-go=", "--probe-id=", "--hover-variants=", "--pointer-inside"]
        let unknown = arguments.dropFirst().filter { argument in !known.contains { argument == $0 || ($0.hasSuffix("=") && argument.hasPrefix($0)) } }
        if !unknown.isEmpty {
            print("PROBE pointer: unknown argument(s) \(unknown.joined(separator: " ")); RESULT FAIL")
            fflush(stdout)
            exit(2)
        }
        // Steps separated by `Task.sleep`, so the app's own run loop keeps running between them (no nested loops):
        // launch finishes, activation and events arrive the normal way.
        // Hard cap, from a thread of its own so a stuck main thread cannot hold it up: the probe lives 15 s at most.
        DispatchQueue.global().asyncAfter(deadline: .now() + 15) {
            print("PROBE pointer: DEADLINE of 15 s reached; RESULT FAIL")
            fflush(stdout)
            exit(1)
        }
        Task { @MainActor in
            let passed = await run()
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
        guard let window = guarded, window.frame.contains(FakePointer.real) else { return }
        print("PROBE pointer: the real pointer is inside the probe window; aborted; RESULT FAIL")
        fflush(stdout)
        exit(1)
    }

    private static func pause(_ seconds: Double = 0.04) async {
        abortIfPointerInside()
        try? await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    /// The corner of the screen holding the pointer that is farthest from it, as the window's origin; nil when the
    /// window would still contain the pointer.
    private static func originFarthestFromPointer(size: CGSize) -> NSPoint? {
        let pointer = FakePointer.real
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return nil }
        let area = screen.visibleFrame
        let origins = [NSPoint(x: area.minX, y: area.minY), NSPoint(x: area.maxX - size.width, y: area.minY),
                       NSPoint(x: area.minX, y: area.maxY - size.height), NSPoint(x: area.maxX - size.width, y: area.maxY - size.height)]
        func gap(_ origin: NSPoint) -> Double {
            let frame = NSRect(origin: origin, size: size)
            return hypot(max(frame.minX - pointer.x, 0, pointer.x - frame.maxX), max(frame.minY - pointer.y, 0, pointer.y - frame.maxY))
        }
        return origins.filter { gap($0) > 40 }.max { gap($0) < gap($1) }
    }

    private static func threadCPU() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }

    /// Every tracking area in the view tree: SwiftUI may keep its hover tracking in a subview.
    private static func trackingAreas(in view: NSView) -> [(String, NSTrackingArea)] {
        view.trackingAreas.map { (String(describing: type(of: view)), $0) } + view.subviews.flatMap { trackingAreas(in: $0) }
    }

    /// Sweeps repeated `--sweeps=n` times (default 1): more moves for a profile.
    private static let sweeps = CommandLine.arguments.first { $0.hasPrefix("--sweeps=") }.flatMap { Int($0.dropFirst(9)) } ?? 1

    private static func measure(_ driver: String, window: NSWindow, sweeps times: Int? = nil, points custom: [NSPoint]? = nil, send: (NSPoint, Int) -> Void) async -> Result {
        let points = custom ?? Array(repeating: sweep(in: window.contentLayoutRect.size), count: times ?? sweeps).flatMap { $0 }
        AppKitCounts.reset()
        let hovers = RowProbe.pointerHovers
        let bodies = RowProbe.bodies
        let pointerStart = FakePointer.real
        let start = threadCPU()
        var inSend = 0.0
        for (number, point) in points.enumerated() {
            let t = threadCPU()
            send(point, number)
            inSend += threadCPU() - t
            await pause()
        }
        let cpu = threadCPU() - start
        let end = FakePointer.real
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
        FakePointer.install()
        let store = Store(previewing: Sample.state(Sample.populated, apps: []), runningApps: Sample.running, directory: Sample.directory)
        let host = NSHostingView(rootView: SettingsView(store: store).frame(width: 1000, height: 560))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.acceptsMouseMovedEvents = true
        window.isReleasedWhenClosed = false
        // `--pointer-inside`: the positive control. Bo rests the real pointer in the sidebar (inside the window, off the
        // rows), so the abort guard is off and the window sits at a fixed place: bottom right of the main screen.
        let pointerInside = CommandLine.arguments.contains("--pointer-inside")
        if pointerInside, let area = NSScreen.main?.visibleFrame {
            window.setFrameOrigin(NSPoint(x: area.maxX - window.frame.width, y: area.minY))
        } else {
            guard let origin = originFarthestFromPointer(size: window.frame.size) else {
                print("PROBE pointer: no screen corner is 40 pt or more away from the real pointer; not started")
                return false
            }
            window.setFrameOrigin(origin)
            guarded = window
        }
        // No focus: in front but never key, the app stays an accessory app. Invisible (alpha 0) unless `--visible`.
        let focus = CommandLine.arguments.contains("--focus")
        window.alphaValue = focus || CommandLine.arguments.contains("--visible") ? 1 : 0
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
            // The window appears only now: Bo gets 5 s to rest the pointer in its sidebar.
            print("PROBE pointer: --pointer-inside: window up, waiting 5 s for the pointer in the sidebar")
            fflush(stdout)
            try? await Task.sleep(for: .seconds(5))
            print("PROBE pointer: pointer now \(FakePointer.real)")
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
        let positive = AppKitCounts.addClasses.values.reduce(0, +) > 0 && AppKitCounts.removeClasses.values.reduce(0, +) > 0
            && AppKitCounts.trackingUpdates > 0 && AppKitCounts.layout > 0
            && class_getInstanceMethod(NSCursor.self, Selector("set")) != nil
        print("PROBE pointer: counters positive control: \(positive ? "ok" : "FAILED") (layout \(AppKitCounts.layout), updates \(AppKitCounts.trackingUpdates), adds \(AppKitCounts.addClasses.values.reduce(0, +)), removes \(AppKitCounts.removeClasses.values.reduce(0, +)))")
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
            let local = window.convertPoint(fromScreen: FakePointer.real)
            let rowsLeft = RowProbe.frames.values.map(\.minX).min() ?? 0
            let inSidebar = local.x >= 0 && local.x < rowsLeft && local.y >= 0 && local.y < size.height
            print("PROBE pointer: --pointer-inside: real pointer screen \(FakePointer.real), window-local \(local), rows start at x \(rowsLeft), in the sidebar \(inSidebar)")
            guard inSidebar else {
                print("PROBE pointer: SETUP INVALID: --pointer-inside needs the real pointer in the sidebar (window-local x 0..<\(rowsLeft)); sweep not run")
                return false
            }
        }
        let moves = rowPoints.count * sweeps
        // `--driver=send,fake`: a comma-separated choice; all three without it.
        let only = CommandLine.arguments.first { $0.hasPrefix("--driver=") }.map { $0.dropFirst(9).split(separator: ",").map(String.init) }
        let drivers = [("send", "window.sendEvent(mouseMoved)"), ("post", "NSApp.postEvent(mouseMoved)"),
                       ("fake", "window.sendEvent + fake pointer")].filter { only == nil || only!.contains($0.0) }
        // The positive control skips the fixed sweeps (coordinates are ruled out) to fit its 5 s wait into the cap.
        let fixedMoves = pointerInside ? 0 : fixedSweep(in: size).count
        let sweepMoves = Double(sweep(in: window.contentLayoutRect.size).count + moves * drivers.count + 2 * fixedMoves)
        let wait: Double = pointerInside ? 5.5 : 0
        let expected = sweepMoves * 0.04 + wait
        print("PROBE pointer: plan: rows \(RowProbe.frames.count), drivers \(drivers.map(\.0).joined(separator: "+")), sweeps \(sweeps), moves per driver \(moves), expected \(String(format: "%.1f", expected)) s of 15 s")
        if expected > 12 { print("PROBE pointer: plan does not fit the 15 s cap; RESULT FAIL"); return false }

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
                case "post": NSApp.postEvent(event, atStart: false)
                case "fake": FakePointer.screen = window.convertPoint(toScreen: point); window.sendEvent(event)
                default: window.sendEvent(event)
                }
            }
            FakePointer.screen = nil
            all.append(r)
            report(r, idle: idle)
        }
        if !pointerInside {
            // The first version's fixed sweep (geometry known to cross the rows), with the real pointer and with the fake one.
            let fixed = await measure("window.sendEvent, fixed sweep (control)", window: window, points: fixedSweep(in: size)) { point, n in
                window.sendEvent(moveEvent(at: point, window: window, number: n))
            }
            all.append(fixed)
            report(fixed, idle: idle)
            let fixedFake = await measure("window.sendEvent + fake pointer, fixed sweep (control)", window: window, points: fixedSweep(in: size)) { point, n in
                FakePointer.screen = window.convertPoint(toScreen: point)
                window.sendEvent(moveEvent(at: point, window: window, number: n))
            }
            FakePointer.screen = nil
            all.append(fixedFake)
            report(fixedFake, idle: idle)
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
