import AppKit
import SwiftUI
import Testing
import TelekinCore
@testable import Telekin

/// Opt-in UI harness (`make probe-ui`, env `TELEKIN_UI_PROBE=1`): drives the pointer through the Settings rows
/// without moving the real cursor and counts what AppKit and SwiftUI do per move. It opens a visible, key window,
/// so `make test` skips it. Rules for when to run it: CLAUDE.md, "UI performance".
///
/// Each driver sends the same sweep of mouse moves; a driver "reached" tracking when the rows' own `onHover` ran
/// (`RowProbe.pointerHovers`). A driver without that proves nothing about cost: its counts are not a measurement.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["TELEKIN_UI_PROBE"] == "1"))
struct PointerHarness {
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

    /// Points down the rows' column, in window coordinates (origin bottom left), 6 pt apart.
    private func sweep(in size: CGSize) -> [NSPoint] {
        stride(from: size.height - 110, to: 30, by: -6).map { NSPoint(x: 600, y: $0) }
    }

    private func moveEvent(_ type: NSEvent.EventType, at point: NSPoint, window: NSWindow, number: Int) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: window.windowNumber, context: nil, eventNumber: number, clickCount: 0, pressure: 0)!
    }

    private func settle(_ seconds: Double = 0.04) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func threadCPU() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e6 }

    /// A window with the rows, visible and key, in the bottom right corner of the main screen.
    private func makeWindow() -> (NSWindow, NSHostingView<some View>) {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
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
        NSApp.activate(ignoringOtherApps: true)
        settle(0.3)
        return (window, host)
    }

    private func measure(_ driver: String, window: NSWindow, host: NSView, send: (NSPoint, Int) -> Void) -> Result {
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

    @Test func driversReachTracking() throws {
        AppKitCounts.install()
        let (window, host) = makeWindow()
        defer { window.orderOut(nil) }
        print("PROBE pointer: window key \(window.isKeyWindow), visible \(window.isVisible), app active \(NSApp.isActive)")
        print("PROBE pointer: tracking areas of the hosting view: \(host.trackingAreas.map { "\($0.options.rawValue)" })")

        // Control: the same number of settles with no events at all.
        let idle = measure("idle (control)", window: window, host: host) { _, _ in }

        let a = measure("window.sendEvent(mouseMoved)", window: window, host: host) { point, n in
            window.sendEvent(moveEvent(.mouseMoved, at: point, window: window, number: n))
        }
        let b = measure("NSApp.postEvent(mouseMoved)", window: window, host: host) { point, n in
            NSApp.postEvent(moveEvent(.mouseMoved, at: point, window: window, number: n), atStart: false)
        }
        // Global display coordinates have their origin top left; the window's frame is bottom left.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let c = measure("CGEventPostToPid(self, mouseMoved)", window: window, host: host) { point, _ in
            let screenPoint = window.convertPoint(toScreen: point)
            let location = CGPoint(x: screenPoint.x, y: primaryHeight - screenPoint.y)
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: location, mouseButton: .left)?
                .postToPid(ProcessInfo.processInfo.processIdentifier)
        }

        let all = [idle, a, b, c]
        for r in all {
            print("PROBE pointer: \(r.driver): moves \(r.moves), row onHover calls \(r.hovers), layout \(r.layout) (hosting \(r.hostingLayout)), tracking updates \(r.trackingUpdates), cursor sets \(r.cursorSets), row bodies \(r.bodies), main-thread CPU \(Int(r.cpuMs)) ms -> \(r.driver.hasPrefix("idle") ? "control" : r.reached ? "REACHED tracking" : "NO EFFECT")")
        }
        // Loud when no driver gets through: then the question of in-process driving stays open, not "cheap".
        #expect(all.dropFirst().contains { $0.reached }, "no in-process driver reached SwiftUI's hover tracking")
        // The cost under hover, once reached: per move, and against the idle control.
        for r in all.dropFirst() where r.reached {
            print("PROBE pointer: \(r.driver): per move: layout \(Double(r.layout) / Double(r.moves)), tracking updates \(Double(r.trackingUpdates) / Double(r.moves)), cursor sets \(Double(r.cursorSets) / Double(r.moves)), CPU \(r.cpuMs / Double(r.moves)) ms (idle \(idle.cpuMs / Double(idle.moves)) ms)")
        }
    }
}
