import AppKit
import SwiftUI
import Testing
import TelekinCore
@testable import Telekin

/// A hover change evaluates no row body: the hover state lives in `HoverTracking`, not in `MappingRowView`
/// (1.5.0 evaluated one row body per change, ~30-40 % CPU while the pointer moved over the rows). AppKit hover can't be
/// driven from a test, so `RowProbe.hover` stands in for the pointer. The window is invisible (alpha 0), never made
/// key and never activates the app. `HOVER_LOOPS=n` repeats the sweep for timing (numbers printed as PROBE lines).
/// One suite, run serially: the tests share the global counters of `RowProbe` and `AppKitCounts`.
@MainActor
@Suite(.serialized)
struct HoverProbes {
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
        window.isReleasedWhenClosed = false
        defer { window.orderOut(nil); window.close() }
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
        window.isReleasedWhenClosed = false
        defer { window.orderOut(nil); window.close() }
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
}

/// The hid driver stops at the first real input: someone moving the mouse, or a key, click or scroll during the run.
struct HIDDriverInterruption {
    @Test func theProbesOwnMoveIsNoInput() {
        #expect(HIDDriver.interruption(cursor: CGPoint(x: 10, y: 10), expected: CGPoint(x: 10.4, y: 10), before: CGPoint(x: 50, y: 50), secondsSinceOtherInput: 300, runSeconds: 5) == nil)
    }
    @Test func aMovedCursorStopsTheRun() {
        guard case .realInput = HIDDriver.interruption(cursor: CGPoint(x: 40, y: 10), expected: CGPoint(x: 10, y: 10), before: CGPoint(x: 90, y: 90), secondsSinceOtherInput: 300, runSeconds: 5) else {
            Issue.record("a cursor away from both the posted and the old point is real input"); return
        }
    }
    @Test func aCursorStillAtTheOldPointIsAPostNotArrived() {
        guard case .notArrived = HIDDriver.interruption(cursor: CGPoint(x: 90.5, y: 90), expected: CGPoint(x: 10, y: 10), before: CGPoint(x: 90, y: 90), secondsSinceOtherInput: 300, runSeconds: 5) else {
            Issue.record("a cursor still at the old point is a post that has not arrived, not real input"); return
        }
    }
    @Test func aKeyDuringTheRunStopsItEvenWithThePostPending() {
        guard case .realInput = HIDDriver.interruption(cursor: CGPoint(x: 90, y: 90), expected: CGPoint(x: 10, y: 10), before: CGPoint(x: 90, y: 90), secondsSinceOtherInput: 1, runSeconds: 5) else {
            Issue.record("a key during the run is real input"); return
        }
    }
    @Test func aKeyBeforeTheRunDoesNot() {
        #expect(HIDDriver.interruption(cursor: .zero, expected: nil, before: nil, secondsSinceOtherInput: 200, runSeconds: 5) == nil)
    }
}

/// `--min-idle=N` lowers the hid driver's idle gate for a run started by hand; anything else is refused.
struct HIDDriverRequiredIdle {
    @Test func withoutTheArgumentItIsAnHour() {
        #expect(HIDDriver.requiredIdle(["--pointer-probe", "--driver=hid"]) == 3600)
    }
    @Test func wholeSecondsSetIt() {
        #expect(HIDDriver.requiredIdle(["--min-idle=5"]) == 5)
    }
    @Test func zeroNegativeTooLongOrNoNumberIsRefused() {
        for bad in ["--min-idle=0", "--min-idle=-3", "--min-idle=3601", "--min-idle=abc", "--min-idle=2.5", "--min-idle="] {
            #expect(HIDDriver.requiredIdle([bad]) == nil, "\(bad)")
        }
    }
}

/// `--live-check`: the cursor cases count only when the shown-cursor reading passes its controls.
struct LiveCheckCursorSource {
    @Test func validWhenTheControlsDiffer() {
        #expect(LiveCheck.cursorSourceProblem(start: "arrow", resizeEdge: "other(hot 16,16 size 32x32)", textArea: "iBeam") == nil)
    }

    @Test func invalidWhenTheRowsAreNotTheArrowAtTheStart() {
        #expect(LiveCheck.cursorSourceProblem(start: "iBeam", resizeEdge: "other", textArea: "iBeam") != nil)
    }

    @Test func invalidWhenAControlReadsAsTheArrow() {
        #expect(LiveCheck.cursorSourceProblem(start: "arrow", resizeEdge: "arrow", textArea: "iBeam") != nil)
        #expect(LiveCheck.cursorSourceProblem(start: "arrow", resizeEdge: "other", textArea: "arrow") != nil)
        #expect(LiveCheck.cursorSourceProblem(start: "arrow", resizeEdge: "other", textArea: "not run") == nil)
        #expect(LiveCheck.cursorSourceProblem(start: "arrow", resizeEdge: "unknown", textArea: "iBeam") != nil)
    }

    @Test func machTicksBecomeMilliseconds() {
        #expect(LiveCheck.milliseconds(ticks: 24_000_000, numer: 125, denom: 3) == 1000)
        #expect(LiveCheck.milliseconds(ticks: 1_000_000, numer: 1, denom: 1) == 1)
    }
}
