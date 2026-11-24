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
        // Steps separated by `Task.sleep`, so the app's own run loop keeps running between them (no nested loops):
        // launch finishes, activation and events arrive the normal way.
        Task { @MainActor in
            let passed = await run()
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

    private static func pause(_ seconds: Double = 0.04) async {
        try? await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    private static func threadCPU() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }

    /// Every tracking area in the view tree: SwiftUI may keep its hover tracking in a subview.
    private static func trackingAreas(in view: NSView) -> [(String, NSTrackingArea)] {
        view.trackingAreas.map { (String(describing: type(of: view)), $0) } + view.subviews.flatMap { trackingAreas(in: $0) }
    }

    /// Sweeps repeated `--sweeps=n` times (default 1): more moves for a profile.
    private static let sweeps = CommandLine.arguments.first { $0.hasPrefix("--sweeps=") }.flatMap { Int($0.dropFirst(9)) } ?? 1

    private static func measure(_ driver: String, window: NSWindow, send: (NSPoint, Int) -> Void) async -> Result {
        let points = Array(repeating: sweep(in: window.contentLayoutRect.size), count: sweeps).flatMap { $0 }
        AppKitCounts.reset()
        let hovers = RowProbe.pointerHovers
        let bodies = RowProbe.bodies
        let start = threadCPU()
        var inSend = 0.0
        for (number, point) in points.enumerated() {
            let t = threadCPU()
            send(point, number)
            inSend += threadCPU() - t
            await pause()
        }
        let cpu = threadCPU() - start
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
    private static func waitForProfiler() async {
        guard let go = CommandLine.arguments.first(where: { $0.hasPrefix("--profile-go=") }).map({ String($0.dropFirst(13)) }) else { return }
        print("PROBE pointer: waiting for \(go)")
        fflush(stdout)
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline, !FileManager.default.fileExists(atPath: go) { await pause(0.1) }
    }

    /// True when the setup is valid and at least one driver reached the rows' hover tracking.
    private static func run() async -> Bool {
        AppKitCounts.install()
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
        // Lets the launch finish and activation arrive on the app's own run loop; gives up after 3 s and lets the
        // check say what is missing.
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, !(NSApp.isActive && window.isKeyWindow) {
            NSApp.activate()
            NSRunningApplication.current.activate(options: [.activateAllWindows])
            window.makeKeyAndOrderFront(nil)
            await pause(0.1)
        }
        await pause(0.5)
        defer { window.orderOut(nil) }

        print("PROBE pointer: window key \(window.isKeyWindow), visible \(window.isVisible), app active \(NSApp.isActive), NSApp.isRunning \(NSApp.isRunning), NSRunningApplication.current.isActive \(NSRunningApplication.current.isActive), activation policy \(NSApp.activationPolicy().rawValue) (0 regular)")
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

        await waitForProfiler()
        // Control: the same number of settles with no events at all.
        let idle = await measure("idle (control)", window: window) { _, _ in }
        let a = await measure("window.sendEvent(mouseMoved)", window: window) { point, n in
            window.sendEvent(moveEvent(at: point, window: window, number: n))
        }
        let b = await measure("NSApp.postEvent(mouseMoved)", window: window) { point, n in
            NSApp.postEvent(moveEvent(at: point, window: window, number: n), atStart: false)
        }
        // Global display coordinates have their origin top left; the window's frame is bottom left.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let c = await measure("CGEventPostToPid(self, mouseMoved)", window: window) { point, _ in
            let screenPoint = window.convertPoint(toScreen: point)
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                    mouseCursorPosition: CGPoint(x: screenPoint.x, y: primaryHeight - screenPoint.y), mouseButton: .left)?
                .postToPid(ProcessInfo.processInfo.processIdentifier)
        }
        let all = [idle, a, b, c]
        for r in all {
            let verdict = r.driver.hasPrefix("idle") ? "control" : r.reached ? "REACHED tracking" : "NO EFFECT"
            print("PROBE pointer: \(r.driver): moves \(r.moves), row onHover calls \(r.hovers), layout \(r.layout) (hosting \(r.hostingLayout)), tracking updates \(r.trackingUpdates), cursor sets \(r.cursorSets), row bodies \(r.bodies), main-thread CPU \(Int(r.cpuMs)) ms -> \(verdict)")
            if r.reached {
                print("PROBE pointer: \(r.driver): CPU per move \(String(format: "%.2f", r.cpuMs / Double(r.moves))) ms, of it in the send call \(String(format: "%.2f", r.cpuSendMs / Double(r.moves))) ms, in the display cycle after it \(String(format: "%.2f", (r.cpuMs - r.cpuSendMs) / Double(r.moves))) ms")
                print("PROBE pointer: \(r.driver): per move, updateTrackingAreas by class: \(top(r.updateClasses, moves: r.moves)); added: \(top(r.addClasses, moves: r.moves)); removed: \(top(r.removeClasses, moves: r.moves)); layout by class: \(top(r.layoutClasses, moves: r.moves))")
            }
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
