import AppKit
import SwiftUI
import Testing
import TelekinCore
@testable import Telekin

/// A window that is never shown, with a viewport and one row anchor inside it.
@MainActor
private func hosted(row: UUID, clicks: @escaping () -> Void) -> (window: NSWindow, frames: ListFrames) {
    let frames = ListFrames()
    let content = VStack(spacing: 0) {
        Color.clear.frame(width: 400, height: 40)
        Color.clear.frame(width: 400, height: 36).background(RowAnchor(frames: frames, row: row, mouseDown: clicks))
        Color.clear.frame(width: 400, height: 40)
    }
    .background(RowAnchor(frames: frames))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 116), styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = NSHostingView(rootView: content)
    window.contentView?.layoutSubtreeIfNeeded()
    return (window, frames)
}

@MainActor
private func click(_ window: NSWindow, atTop y: CGFloat, flags: NSEvent.ModifierFlags = []) {
    let point = NSPoint(x: 200, y: window.contentView!.bounds.height - y)
    let event = NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: flags, timestamp: 0,
                                   windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    NSApp.sendEvent(event)
}

@MainActor
@Test func aRowAnchorReportsTheRowsAndTheViewportsExtent() {
    let id = UUID()
    let (window, frames) = hosted(row: id) {}
    let seen = frames.extents(of: id)
    #expect(seen.row.map { $0.bottom - $0.top } == 36)
    #expect(seen.viewport.map { $0.bottom - $0.top } == 116)
    #expect(!rowNeedsScroll(row: seen.row, viewport: seen.viewport))
    #expect(frames.extents(of: UUID()).row == nil, "a row that was never built")
    withExtendedLifetime(window) {}
}

@MainActor
@Test func aMouseDownInTheRowSelectsItWhateverSwiftUIsTapGestureSaw() {
    var clicks = 0
    let (window, _) = hosted(row: UUID()) { clicks += 1 }
    click(window, atTop: 58)
    #expect(clicks == 1)
    click(window, atTop: 58)
    #expect(clicks == 2, "again, as after a menu")
    click(window, atTop: 20)
    #expect(clicks == 2, "outside the row")
    click(window, atTop: 58, flags: .control)
    #expect(clicks == 2, "a control-click opens the context menu")
}

@MainActor
@Test func aDrawnNameIsATemplateImage() {
    let image = DrawnName.image("SL")
    #expect(image.isTemplate)
    #expect(image.size.height == 18)
    #expect(image.size.width >= 22)
    #expect(DrawnName.image("SL") === image, "drawn once")
}

// UI.yaml menus.input_menu.menu: in a menu the drawn name is scaled to the symbols there: its outline as tall as the
// outline of ZR's symbol beside it, its letters the size of the letters inside that symbol.
@MainActor
@Test func inAMenuTheDrawnNameIsAsTallAsTheOutlineOfZRsSymbol() {
    let zr = DrawnName.menuSymbol("zr.rectangle.roundedtop")
    let drawn = DrawnName.menuImage("SL")
    #expect(drawn.isTemplate)
    #expect(abs(DrawnName.inkHeight(of: drawn) - DrawnName.inkHeight(of: zr)) <= 0.75)
    #expect(DrawnName.inkHeight(of: zr) < 15, "smaller than on a chip, where the outline is 15 pt")
    #expect(DrawnName.menuImage("SL") === drawn, "drawn once")
    #expect(DrawnName.menuImage("SR") !== drawn)
}
