import AppKit
import SwiftUI
import Testing
import TelekinCore
@testable import Telekin

/// The Settings window skips a cursor update that would only set the arrow again: with a customized pointer each
/// such set re-renders the pointer image (~5 ms). Only while the window is key, so a cursor another
/// window or app left behind is still put right by the next update.
@MainActor
struct SettingsCursorSkip {
    // Without the shared application, NSCursor.arrow and .iBeam are both a null pointer, and so "identical".
    init() { _ = NSApplication.shared }

    @Test func skipsTheArrowWhileKey() {
        #expect(SettingsCursor.skipsUpdate(current: .arrow, windowIsKey: true))
    }

    @Test func passesOnWhenNotKey() {
        #expect(!SettingsCursor.skipsUpdate(current: .arrow, windowIsKey: false))
    }

    @Test func passesOnAnyOtherCursor() {
        #expect(!SettingsCursor.skipsUpdate(current: .iBeam, windowIsKey: true))
        #expect(!SettingsCursor.skipsUpdate(current: .pointingHand, windowIsKey: false))
    }
}

/// The window's own hosting view must still hand the pages' title and the toolbar to the window, as the
/// NSHostingController before it did (positive control: same window, same view, with the controller).
@MainActor
@Suite(.serialized)
struct SettingsWindowBridging {
    private func window(_ attach: (NSWindow, Store) -> Void) async -> NSWindow {
        _ = NSApplication.shared
        let store = Store(previewing: Sample.state(Sample.populated, apps: []), runningApps: Sample.running, directory: Sample.directory)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 520),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        attach(window, store)
        window.contentView?.layoutSubtreeIfNeeded()
        // Never ordered front: nothing appears on screen.
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        return window
    }

    @Test func controllerBridgesTitleAndToolbar() async {
        let window = await window { window, store in window.contentViewController = NSHostingController(rootView: SettingsView(store: store)) }
        defer { window.close() }
        #expect(!window.title.isEmpty)
        #expect(window.toolbar != nil)
    }

    @Test func settingsHostingViewBridgesTitleAndToolbar() async {
        let window = await window { window, store in window.contentView = SettingsCursor.hostingView(SettingsView(store: store)) }
        defer { window.close() }
        #expect(!window.title.isEmpty)
        #expect(window.toolbar != nil)
        #expect(window.contentView is SettingsHostingView<SettingsView>)
    }
}

/// `SettingsHostingView.cursorUpdate` itself: skipped for the arrow while the window is key, handed to `super`
/// otherwise.
@MainActor
struct SettingsHostingViewCursorUpdate {
    // Before any cursor is read: without the shared application NSCursor.arrow is a null pointer.
    init() { _ = NSApplication.shared }

    private final class Probe: SettingsHostingView<Text> {
        var key = false
        var cursor = NSCursor.arrow
        var passedOn = 0
        override var windowIsKey: Bool { key }
        override var currentCursor: NSCursor { cursor }
        override func passCursorUpdateOn(_ event: NSEvent) { passedOn += 1 }
    }

    private func run(key: Bool, cursor: NSCursor) -> Int {
        let view = Probe(rootView: Text(""))
        view.key = key
        view.cursor = cursor
        let event = NSEvent.enterExitEvent(with: .cursorUpdate, location: .zero, modifierFlags: [], timestamp: 0,
                                           windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
        view.cursorUpdate(with: event)
        return view.passedOn
    }

    @Test func skipsTheArrowWhileTheWindowIsKey() { #expect(run(key: true, cursor: .arrow) == 0) }
    @Test func passesTheArrowOnWhenTheWindowIsNotKey() { #expect(run(key: false, cursor: .arrow) == 1) }
    @Test func passesAnotherCursorOnWhileKey() { #expect(run(key: true, cursor: .iBeam) == 1) }
}
