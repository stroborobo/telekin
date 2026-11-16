import AppKit
import SwiftUI
import TelekinCore

/// What the overlay shows; replaced in place while it is up.
struct OverlayContent: Equatable {
    /// Picks the Joy-Con picture; the name itself is not shown (the system pill says it).
    let name: String
    let level: Int
    let low: Bool

    /// Percent, 0 to 100 (a Joy-Con gives five steps). At 0 a zero-length stroke is not enough:
    /// its round caps still draw the red dot the spec wants.
    var fill: Double { max(Double(level) / 100, 0.001) }
}

/// The device pictures from the designer's SVGs (the only source): the two Joy-Cons, and for any other device (a
/// gamepad) the generic gamepad.
/// NSImage drops the SVGs' soft blur shadows, which don't show at this size (DD-21).
private enum DeviceIcon {
    static func image(for name: String) -> NSImage? {
        let file = name == "Joy-Con (L)" ? "JoyConLeft" : name == "Joy-Con (R)" ? "JoyConRight" : "Gamepad"
        guard let url = resource(file) else { return nil }
        return NSImage(contentsOf: url)
    }

    private static func resource(_ file: String) -> URL? {
        if let url = Bundle.main.url(forResource: file, withExtension: "svg") { return url }
        #if DEBUG
        // Unbundled debug runs (snapshots, probes) read the spec snapshot directly.
        let names = ["JoyConLeft": "Joy-Con left", "JoyConRight": "Joy-Con right", "Gamepad": "Gamepad"]
        let spec = URL(fileURLWithPath: "spec/files/Telekin - \(names[file]!).svg")
        return FileManager.default.fileExists(atPath: spec.path) ? spec : nil
        #else
        return nil
        #endif
    }
}

/// A small companion to the pill macOS shows when a device connects: the device picture and the battery ring.
/// No text and no accessibility label (DD-22, DD-23). Public glass only (DD-20).
struct ConnectionOverlayView: View {
    let content: OverlayContent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colour = Color(nsColor: content.low ? .systemRed : .systemGreen)
        let capsule = Capsule()
        HStack(spacing: 0) {
            icon.frame(height: 30).frame(width: ConnectionOverlay.size.height)
            ZStack {
                Circle().stroke(Color.gray.opacity(0.3), lineWidth: 3.5)
                Circle().trim(from: 0, to: content.fill)
                    .stroke(colour, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 35 - 3.5, height: 35 - 3.5)
            .frame(width: ConnectionOverlay.size.height, height: ConnectionOverlay.size.height)
        }
        .frame(width: ConnectionOverlay.size.width, height: ConnectionOverlay.size.height)
        .background { glass }
        .overlay { rim }
        .clipShape(capsule)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var glass: some View {
        if #available(macOS 26, *) {
            // A faint white tint per mode matches the system pill's lightness over a busy background (DD-20).
            Color.clear.glassEffect(.clear.tint(.white.opacity(scheme == .dark ? 0.05 : 0.25)), in: .capsule)
        } else {
            Capsule().fill(.regularMaterial)
        }
    }

    /// Three thin layers over the glass, top edge 0 to bottom edge 1 (UI.yaml `connection_overlay.material`):
    /// a bright hairline on the top and bottom edges, a dark one round the ends (dark mode only), a faint glow under the top.
    private var rim: some View {
        func gradient(_ stops: [(Double, Color)]) -> LinearGradient {
            LinearGradient(stops: stops.map { .init(color: $0.1, location: $0.0) }, startPoint: .top, endPoint: .bottom)
        }
        return ZStack {
            Capsule().fill(gradient([(0, .white.opacity(0.06)), (0.25, .white.opacity(0)), (0.75, .white.opacity(0)), (1, .white.opacity(0.02))]))
            Capsule().inset(by: 0.5)
                .strokeBorder(gradient([(0, .white.opacity(0.18)), (0.5, .white.opacity(0)), (1, .white.opacity(0.15))]), lineWidth: 0.5)
            Capsule()
                .strokeBorder(gradient([(0, .white.opacity(0.36)), (0.5, scheme == .dark ? .black.opacity(0.85) : .white.opacity(0)), (1, .white.opacity(0.30))]), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var icon: some View {
        if let image = DeviceIcon.image(for: content.name) {
            Image(nsImage: image).resizable().scaledToFit()
        } else {
            // Only if the SVG can't be read.
            Image(systemName: "gamecontroller.fill").resizable().scaledToFit().foregroundStyle(.secondary)
        }
    }
}

private final class OverlayModel: ObservableObject {
    @Published var content: OverlayContent
    init(_ content: OverlayContent) { self.content = content }
}

private struct OverlayHost: View {
    @ObservedObject var model: OverlayModel
    var body: some View { ConnectionOverlayView(content: model.content) }
}

/// Shows the pill in a panel that never takes focus or a click.
final class ConnectionOverlay {
    static let size = CGSize(width: 104, height: 52)
    /// Measured on the system pill: its top is 10 pt below the menu bar.
    static let gap: CGFloat = 10
    private static let fade = 0.25

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    private var panel: Panel?
    private var model: OverlayModel?
    private var life = OverlayLifecycle()

    /// Telekin's own status item, so the pill sits under it as the system pill sits under its icon.
    private let anchor: () -> NSRect?

    init(anchor: @escaping () -> NSRect? = { nil }) { self.anchor = anchor }

    /// Appears after `delay`; a newer call replaces a pending or showing one and starts the timer again.
    func show(_ content: OverlayContent, delay: TimeInterval = 0, duration: TimeInterval = Config.standard.overlayDuration) {
        let ticket = life.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, life.isCurrent(ticket) else { return }
            present(content)
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in self?.fadeOut(ticket) }
        }
    }

    private func present(_ content: OverlayContent) {
        if let model { model.content = content } else { model = OverlayModel(content) }
        let panel = self.panel ?? makePanel()
        place(panel)
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = Self.fade; panel.animator().alphaValue = 1 }
    }

    /// Does nothing when a newer show() replaced this overlay, before or during the fade.
    private func fadeOut(_ ticket: Int) {
        guard let panel, life.isCurrent(ticket) else { return }
        NSAnimationContext.runAnimationGroup({ $0.duration = Self.fade; panel.animator().alphaValue = 0 }) { [weak self] in
            if self?.life.isCurrent(ticket) == true { panel.orderOut(nil) }
        }
    }

    private func makePanel() -> Panel {
        let panel = Panel(contentRect: CGRect(origin: .zero, size: Self.size),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.alphaValue = 0
        let host = NSHostingView(rootView: OverlayHost(model: model!))
        host.frame = CGRect(origin: .zero, size: Self.size)
        panel.contentView = host
        self.panel = panel
        return panel
    }

    /// Centred under the status item, `gap` below the menu bar, moved in only as far as the screen needs.
    private func place(_ panel: NSPanel) {
        let item = anchor()
        let screen = item.flatMap { frame in NSScreen.screens.first { $0.frame.intersects(frame) } }
            ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }
        Self.origin(size: Self.size, item: item, screen: screen.frame, menuBarBottom: screen.visibleFrame.maxY)
            .map { panel.setFrameOrigin($0) }
    }

    static func origin(size: CGSize, item: NSRect?, screen: NSRect, menuBarBottom: CGFloat) -> CGPoint? {
        let bottom = item?.minY ?? menuBarBottom
        let centre = item?.midX ?? screen.maxX - size.width / 2 - 12
        let x = min(max(centre - size.width / 2, screen.minX), screen.maxX - size.width)
        return CGPoint(x: x, y: bottom - gap - size.height)
    }
}
