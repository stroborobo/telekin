import AppKit
import SwiftUI
import TelekinCore

/// What the overlay shows; replaced in place while it is up.
struct OverlayContent: Equatable {
    let name: String
    let level: Int
    let low: Bool

    var subtitle: String { level == 0 ? "Battery Empty" : low ? "Battery Low" : "Battery" }
    /// The Joy-Con reports five levels (0, 2, 4, 6, 8), so the ring fills in five steps.
    var fill: Double { Double(level) / 8 }
}

/// The Joy-Con pictures from the designer's SVGs (the only source); any other device gets the controller symbol.
/// NSImage drops the SVGs' soft blur shadows, which don't show at this size (DD-21).
private enum DeviceIcon {
    static func image(for name: String) -> NSImage? {
        let file = name == "Joy-Con (L)" ? "JoyConLeft" : name == "Joy-Con (R)" ? "JoyConRight" : nil
        guard let file, let url = resource(file) else { return nil }
        return NSImage(contentsOf: url)
    }

    private static func resource(_ file: String) -> URL? {
        if let url = Bundle.main.url(forResource: file, withExtension: "svg") { return url }
        #if DEBUG
        // Unbundled debug runs (snapshots, probes) read the spec snapshot directly.
        let spec = URL(fileURLWithPath: "spec/files/Telekin - Joy-Con \(file == "JoyConLeft" ? "left" : "right").svg")
        return FileManager.default.fileExists(atPath: spec.path) ? spec : nil
        #else
        return nil
        #endif
    }
}

/// The content of the pill macOS shows when a Bluetooth device connects: device picture, name, status, battery ring.
/// The glass behind it is the panel's (`Glass`); previews put their own backdrop behind this view.
struct ConnectionOverlayView: View {
    let content: OverlayContent
    @Environment(\.colorScheme) private var scheme
    static let darkVeil = 0.47

    var body: some View {
        let colour = Color(nsColor: content.low ? .systemRed : .systemGreen)
        ZStack {
            // Two 16 pt lines of the same font size: the baselines are 16 pt apart (UI.yaml).
            VStack(spacing: 0) {
                Text(content.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(.primary).frame(height: 16)
                Text(content.subtitle).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).frame(height: 16)
            }
            HStack(spacing: 0) {
                icon.frame(height: 30).padding(.leading, 18)
                Spacer(minLength: 0)
                ZStack {
                    Circle().stroke(Color.gray.opacity(0.3), lineWidth: 3.5)
                    Circle().trim(from: 0, to: content.fill)
                        .stroke(colour, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 35 - 3.5, height: 35 - 3.5)
                .frame(width: 35, height: 35)
                .padding(.trailing, 8)
            }
        }
        .frame(width: ConnectionOverlay.size.width, height: ConnectionOverlay.size.height)
        // The light glass is too bright for dark mode; this veil brings it to the system pill's milky mid-grey (UI.yaml).
        .background(scheme == .dark ? Color.black.opacity(Self.darkVeil) : .clear, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(content.name), \(content.subtitle)")
        .accessibilityValue("Battery level \(content.level / 2) of 4")
    }

    @ViewBuilder private var icon: some View {
        if let image = DeviceIcon.image(for: content.name) {
            Image(nsImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: "gamecontroller.fill").resizable().scaledToFit().foregroundStyle(.secondary)
        }
    }
}

/// The pill's glass. macOS 26 has no public API for the system pill's look, so the hidden
/// `NSGlassEffectView` variant that matches it is set through the runtime (DD-20); when the
/// selector is missing the public regular style is used, so a macOS update makes it plainer, never broken.
enum Glass {
    /// The frosted variant closest to the system pill, found with the contact sheet (`--glass-sheet`) and
    /// the backdrop captures (`--overlay-demo … <backdrop> <variant>`); 2, 5, 7, 8, 10 and 16 look the same.
    static let systemPillVariant = 0

    static func view(cornerRadius: CGFloat, variant: Int = systemPillVariant, content: NSView) -> NSView {
        guard #available(macOS 26, *) else {
            let blur = NSVisualEffectView()
            blur.material = .hudWindow
            blur.state = .active
            blur.wantsLayer = true
            blur.layer?.cornerRadius = cornerRadius
            blur.addSubview(content)
            return blur
        }
        let glass = NSGlassEffectView()
        glass.cornerRadius = cornerRadius
        if !setVariant(variant, on: glass) { glass.style = .regular }
        // The glass is drawn in the light appearance: in dark mode the system pill is a milky mid-grey, lifted off the window.
        glass.appearance = NSAppearance(named: .aqua)
        content.appearance = NSApp.effectiveAppearance
        glass.contentView = content
        return glass
    }

    /// The one place that calls the private selector; false when it isn't there.
    private static func setVariant(_ variant: Int, on view: NSView) -> Bool {
        let selector = NSSelectorFromString("set_variant:")
        guard let method = class_getInstanceMethod(object_getClass(view), selector) else { return false }
        typealias Setter = @convention(c) (AnyObject, Selector, Int) -> Void
        unsafeBitCast(method_getImplementation(method), to: Setter.self)(view, selector, variant)
        return true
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
    static let size = CGSize(width: 235, height: 52)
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

    private let variant: Int

    init(anchor: @escaping () -> NSRect? = { nil }, variant: Int = Glass.systemPillVariant) {
        self.anchor = anchor
        self.variant = variant
    }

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
        panel.contentView = Glass.view(cornerRadius: Self.size.height / 2, variant: variant, content: host)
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
