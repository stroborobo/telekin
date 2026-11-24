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
        hook(NSView.self, "layout") { view in
            layout += 1
            classes[String(describing: type(of: view)), default: 0] += 1
            if String(describing: type(of: view)).contains("NSHostingView") { hostingLayout += 1 }
        }
        hook(NSView.self, "updateTrackingAreas") { _ in trackingUpdates += 1 }
        hook(NSCursor.self, "set") { _ in cursorSets += 1 }
    }
    static func reset() { classes = [:]; layout = 0; hostingLayout = 0; trackingUpdates = 0; cursorSets = 0 }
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
        var reached: Bool { hovers > 0 }
    }

    static func start(_ arguments: [String]) -> Bool {
        guard arguments.contains("--pointer-probe") else { return false }
        // After the launch has finished, so the run loop is live and activation can arrive.
        DispatchQueue.main.async {
            let passed = run()
            print("PROBE pointer: RESULT \(passed ? "PASS" : "FAIL")")
            fflush(stdout)
            NSApp.terminate(nil)
        }
        return true
    }

    /// Points down the rows' column, in window coordinates (origin bottom left), 6 pt apart.
    private static func sweep(in size: CGSize) -> [NSPoint] {
        stride(from: size.height - 110, to: 30, by: -6).map { NSPoint(x: 600, y: $0) }
    }

    private static func moveEvent(at point: NSPoint, window: NSWindow, number: Int) -> NSEvent {
        NSEvent.mouseEvent(with: .mouseMoved, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: window.windowNumber, context: nil, eventNumber: number, clickCount: 0, pressure: 0)!
    }

    /// Pumps AppKit's event queue for a while, not only the run loop: activation, key-window changes and the posted
    /// mouse events reach the app through `nextEvent`/`sendEvent`, which `RunLoop.run(until:)` never calls (inside a
    /// block of the main queue, as here, or in a test process nobody else pumps them).
    private static func settle(_ seconds: Double = 0.04) {
        let deadline = Date().addingTimeInterval(seconds)
        while let event = NSApp.nextEvent(matching: .any, until: deadline, inMode: .default, dequeue: true) {
            NSApp.sendEvent(event)
            if Date() >= deadline { break }
        }
    }

    private static func threadCPU() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }

    /// Every tracking area in the view tree: SwiftUI may keep its hover tracking in a subview.
    private static func trackingAreas(in view: NSView) -> [(String, NSTrackingArea)] {
        view.trackingAreas.map { (String(describing: type(of: view)), $0) } + view.subviews.flatMap { trackingAreas(in: $0) }
    }

    private static func measure(_ driver: String, window: NSWindow, send: (NSPoint, Int) -> Void) -> Result {
        let points = sweep(in: window.contentLayoutRect.size)
        AppKitCounts.reset()
        let hovers = RowProbe.pointerHovers
        let bodies = RowProbe.bodies
        let start = threadCPU()
        for (number, point) in points.enumerated() {
            send(point, number)
            settle()
        }
        let cpu = threadCPU() - start
        return Result(driver: driver, moves: points.count, hovers: RowProbe.pointerHovers - hovers,
                      layout: AppKitCounts.layout, hostingLayout: AppKitCounts.hostingLayout,
                      trackingUpdates: AppKitCounts.trackingUpdates, cursorSets: AppKitCounts.cursorSets,
                      bodies: RowProbe.bodies - bodies, cpuMs: cpu)
    }

    /// True when the setup is valid and at least one driver reached the rows' hover tracking.
    private static func run() -> Bool {
        AppKitCounts.install()
        NSApp.setActivationPolicy(.regular)
        let store = Store(previewing: Sample.state(Sample.populated, apps: []), runningApps: Sample.running, directory: Sample.directory)
        let host = NSHostingView(rootView: SettingsView(store: store).frame(width: 1000, height: 560))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.acceptsMouseMovedEvents = true
        window.isReleasedWhenClosed = false
        if let screen = NSScreen.main {
            window.setFrameOrigin(NSPoint(x: screen.visibleFrame.maxX - 1000, y: screen.visibleFrame.minY))
        }
        window.makeKeyAndOrderFront(nil)
        // Waits for the activation to arrive instead of assuming it; gives up after 3 s and lets the check say what is missing.
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, !(NSApp.isActive && window.isKeyWindow) {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            settle(0.1)
        }
        settle(0.5)
        defer { window.orderOut(nil) }

        print("PROBE pointer: window key \(window.isKeyWindow), visible \(window.isVisible), app active \(NSApp.isActive)")
        let areas = trackingAreas(in: host)
        print("PROBE pointer: tracking areas in the view tree: \(areas.count) \(areas.map { "\($0.0):\($0.1.options.rawValue)" })")
        var problems: [String] = []
        if !NSApp.isActive { problems.append("app not active") }
        if !window.isKeyWindow { problems.append("window not key") }
        if !window.isVisible { problems.append("window not visible") }
        if areas.isEmpty { problems.append("no tracking areas anywhere in the view tree") }
        guard problems.isEmpty else {
            print("PROBE pointer: SETUP INVALID: \(problems.joined(separator: ", ")); sweep not run")
            return false
        }

        // Control: the same number of settles with no events at all.
        let idle = measure("idle (control)", window: window) { _, _ in }
        let a = measure("window.sendEvent(mouseMoved)", window: window) { point, n in
            window.sendEvent(moveEvent(at: point, window: window, number: n))
        }
        let b = measure("NSApp.postEvent(mouseMoved)", window: window) { point, n in
            NSApp.postEvent(moveEvent(at: point, window: window, number: n), atStart: false)
        }
        // Global display coordinates have their origin top left; the window's frame is bottom left.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let c = measure("CGEventPostToPid(self, mouseMoved)", window: window) { point, _ in
            let screenPoint = window.convertPoint(toScreen: point)
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                    mouseCursorPosition: CGPoint(x: screenPoint.x, y: primaryHeight - screenPoint.y), mouseButton: .left)?
                .postToPid(ProcessInfo.processInfo.processIdentifier)
        }
        let all = [idle, a, b, c]
        for r in all {
            let verdict = r.driver.hasPrefix("idle") ? "control" : r.reached ? "REACHED tracking" : "NO EFFECT"
            print("PROBE pointer: \(r.driver): moves \(r.moves), row onHover calls \(r.hovers), layout \(r.layout) (hosting \(r.hostingLayout)), tracking updates \(r.trackingUpdates), cursor sets \(r.cursorSets), row bodies \(r.bodies), main-thread CPU \(Int(r.cpuMs)) ms -> \(verdict)")
        }
        for r in all.dropFirst() where r.reached {
            print("PROBE pointer: \(r.driver): per move: layout \(Double(r.layout) / Double(r.moves)), tracking updates \(Double(r.trackingUpdates) / Double(r.moves)), cursor sets \(Double(r.cursorSets) / Double(r.moves)), CPU \(r.cpuMs / Double(r.moves)) ms (idle \(idle.cpuMs / Double(idle.moves)) ms)")
        }
        let reached = all.dropFirst().contains { $0.reached }
        if !reached { print("PROBE pointer: no in-process driver reached SwiftUI's hover tracking") }
        return reached
    }
}
#endif
