import AppKit
import SwiftUI
import TelekinCore

/// Where the list's rows and its scroll view are on screen, asked at the moment it matters (a follow, a click): not
/// observed, so a scroll never re-evaluates a view. The lazy rows register their anchors while they are built.
@MainActor
final class ListFrames {
    private struct Weak { weak var view: NSView? }
    private var rows: [UUID: Weak] = [:]
    private weak var viewport: NSView?

    func register(row id: UUID, _ view: NSView) { rows[id] = Weak(view: view) }
    func register(viewport view: NSView) { viewport = view }
    func unregister(row id: UUID, _ view: NSView) { if rows[id]?.view === view { rows[id] = nil } }

    /// The row's and the scroll view's vertical extents in one space, nil for what is not built or not in a window.
    func extents(of id: UUID) -> (row: VerticalExtent?, viewport: VerticalExtent?) {
        (rows[id]?.view.flatMap(Self.extent), viewport.flatMap(Self.extent))
    }

    /// Whether the window point lies in the scroll view: a row cut off by the toolbar is not clicked there.
    func viewportContains(_ point: NSPoint) -> Bool {
        guard let viewport, viewport.window != nil else { return false }
        return viewport.convert(viewport.bounds, to: nil).contains(point)
    }

    private static func extent(_ view: NSView) -> VerticalExtent? {
        guard view.window != nil else { return nil }
        let frame = view.convert(view.bounds, to: nil)
        // The window's y grows upward: negated, top comes first.
        return VerticalExtent(top: -frame.maxY, bottom: -frame.minY)
    }
}

/// An invisible AppKit view behind a row (or the scroll view): it tells `ListFrames` where it is and, for a row,
/// selects it on a mouse-down. The selection comes from AppKit's event, not from SwiftUI's tap gesture: after one of
/// the row's menus had been open the tap did not always arrive (`row.select`).
struct RowAnchor: NSViewRepresentable {
    let frames: ListFrames
    /// Nil for the scroll view.
    var row: UUID?
    var mouseDown: (() -> Void)?

    func makeNSView(context: Context) -> AnchorView { AnchorView() }

    func updateNSView(_ view: AnchorView, context: Context) {
        view.frames = frames
        view.mouseDown = mouseDown
        view.setRow(row)
    }

    static func dismantleNSView(_ view: AnchorView, coordinator: ()) { view.leave() }

    final class AnchorView: NSView {
        var frames: ListFrames?
        var mouseDown: (() -> Void)?
        private var row: UUID?
        private var monitor: Any?

        // Never takes a click itself: the row's controls and SwiftUI's gestures work as before.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        func setRow(_ id: UUID?) {
            if row != id { leave() }
            row = id
            register()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil { removeMonitor() } else { register() }
        }

        private func register() {
            guard let frames else { return }
            if let row { frames.register(row: row, self) } else { frames.register(viewport: self) }
            if row != nil, monitor == nil, window != nil { installMonitor() }
        }

        func leave() {
            removeMonitor()
            if let row, let frames { frames.unregister(row: row, self) }
        }

        private func installMonitor() {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                MainActor.assumeIsolated {
                    // Only a plain click in this row: a control-click opens the context menu, and the controls
                    // inside the row still take their clicks (the event goes on).
                    if let self, event.window === self.window, !event.modifierFlags.contains(.control),
                       self.frames?.viewportContains(event.locationInWindow) == true,
                       self.convert(self.bounds, to: nil).contains(event.locationInWindow) {
                        self.mouseDown?()
                    }
                }
                return event
            }
        }

        private func removeMonitor() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}
