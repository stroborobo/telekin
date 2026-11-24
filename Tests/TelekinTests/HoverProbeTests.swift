import AppKit
import SwiftUI
import Testing
import TelekinCore
@testable import Telekin

/// A hover change evaluates no row body: the hover state lives in `HoverTracking`, not in `MappingRowView`
/// (1.5.0 evaluated one row body per change, ~30-40 % CPU while the pointer moved over the rows). AppKit hover can't be
/// driven from a test, so `RowProbe.hover` stands in for the pointer. The window is invisible (alpha 0), never made
/// key and never activates the app. `HOVER_LOOPS=n` repeats the sweep for timing (numbers printed as PROBE lines).
@MainActor
@Test func hoveringRowsEvaluatesNoRowBody() async throws {
    _ = NSApplication.shared
    let store = Store(previewing: Sample.state(Sample.populated, apps: []), runningApps: Sample.running, directory: Sample.directory)
    let host = NSHostingView(rootView: SettingsView(store: store).frame(width: 1000, height: 560))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = host
    window.alphaValue = 0
    window.acceptsMouseMovedEvents = true
    window.orderBack(nil)
    // The main thread's own CPU time: what Activity Monitor adds up while the pointer moves.
    func threadCPU() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }
    func settle() async { RunLoop.current.run(until: Date().addingTimeInterval(0.03)) }
    await settle()
    let ids = Sample.populated.mappings.map(\.id)
    let rows = RowProbe.bodies
    var evaluated = 0
    let start = Date()
    var cpu = 0.0
    var control = 0.0
    // Control: the same loop without a hover change, so the cost of the probe's own layout and drawing is known.
    for _ in 0..<(10 * ids.count * 2) {
        let t = threadCPU()
        await settle()
        control += (threadCPU() - t) / 1000
    }
    for _ in 0..<(Int(ProcessInfo.processInfo.environment["HOVER_LOOPS"] ?? "") ?? 2) {
        for id in ids {
            for on in [true, false] {
                let before = RowProbe.bodies
                let t = threadCPU()
                NotificationCenter.default.post(name: RowProbe.hover, object: id, userInfo: ["on": on])
                await settle()
                cpu += (threadCPU() - t) / 1000
                evaluated += RowProbe.bodies - before
            }
        }
    }
    let changes = 10 * ids.count * 2
    #expect(evaluated == 0, "a hover change must not evaluate a row body")
    print("PROBE hover: \(changes) hover changes, row bodies at start \(rows), evaluated \(evaluated) (\(Double(evaluated) / Double(changes)) per change), process CPU \(Int(cpu * 1000)) ms, control without hover \(Int(control * 1000)) ms, net \(String(format: "%.2f", (cpu - control) * 1000 / Double(changes))) ms per change")
}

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

@MainActor
@Test func hoveringRowsCausesNoLayoutPass() async throws {
    _ = NSApplication.shared
    AppKitCounts.install()
    let store = Store(previewing: Sample.state(Sample.populated, apps: []), runningApps: Sample.running, directory: Sample.directory)
    let host = NSHostingView(rootView: SettingsView(store: store).frame(width: 1000, height: 560))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 560), styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = host
    window.alphaValue = 0
    window.orderBack(nil)
    func settle() { RunLoop.current.run(until: Date().addingTimeInterval(0.1)); host.layoutSubtreeIfNeeded() }
    settle(); settle()
    let ids = Sample.populated.mappings.map(\.id)
    // Control: nothing changes.
    AppKitCounts.reset(); for _ in 0..<10 { settle() }
    let idle = (AppKitCounts.layout, AppKitCounts.hostingLayout, AppKitCounts.trackingUpdates, AppKitCounts.cursorSets)
    AppKitCounts.reset()
    var changes = 0
    for id in ids {
        for on in [true, false] {
            NotificationCenter.default.post(name: RowProbe.hover, object: id, userInfo: ["on": on])
            settle()
            changes += 1
        }
    }
    print("PROBE appkit: idle over 10 settles: layout \(idle.0), hosting layout \(idle.1), tracking updates \(idle.2), cursor sets \(idle.3)")
    print("PROBE appkit classes: \(AppKitCounts.classes)")
    print("PROBE appkit: \(changes) hover changes: layout \(AppKitCounts.layout) (\(Double(AppKitCounts.layout) / Double(changes)) per change), hosting layout \(AppKitCounts.hostingLayout), tracking updates \(AppKitCounts.trackingUpdates), cursor sets \(AppKitCounts.cursorSets)")
    // The state change alone never lays out the hosting view, rebuilds tracking areas or sets the cursor. Only the
    // pointer itself can, and no test can move it (see report).
    #expect(AppKitCounts.hostingLayout == 0 && AppKitCounts.trackingUpdates == 0 && AppKitCounts.cursorSets == 0)
}
