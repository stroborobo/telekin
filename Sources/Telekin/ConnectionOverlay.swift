import AppKit
import SwiftUI
import TelekinCore

/// What the overlay shows; replaced in place while it is up.
struct OverlayContent: Equatable {
    let name: String
    let level: Int
    let low: Bool

    var subtitle: String { low ? "Battery Low" : "Connected" }
    /// The Joy-Con reports five levels (0, 2, 4, 6, 8), so the ring fills in five steps.
    var fill: Double { Double(level) / 8 }
}

/// The pill macOS 26 shows when AirPods connect: controller symbol, name, status, battery ring.
struct ConnectionOverlayView: View {
    let content: OverlayContent

    var body: some View {
        let colour: Color = content.low ? .red : .green
        HStack(spacing: 12) {
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 26))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(content.name).font(.headline)
                Text(content.subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 16)
            ZStack {
                Circle().stroke(colour.opacity(0.25), lineWidth: 5)
                Circle().trim(from: 0, to: content.fill)
                    .stroke(colour, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 32, height: 32)
        }
        .padding(.horizontal, 18)
        .frame(width: ConnectionOverlay.size.width, height: ConnectionOverlay.size.height)
        .background(.regularMaterial, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(content.name), \(content.subtitle)")
        .accessibilityValue("Battery level \(content.level / 2) of 4")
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
    static let size = CGSize(width: 290, height: 64)
    private static let fade = 0.25

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    private var panel: Panel?
    private var model: OverlayModel?
    private var closing: DispatchWorkItem?

    /// A new call while the pill is up swaps the content and starts the timer again.
    func show(_ content: OverlayContent, duration: TimeInterval = Config.standard.overlayDuration) {
        closing?.cancel()
        if let model { model.content = content } else { model = OverlayModel(content) }
        let panel = self.panel ?? makePanel()
        place(panel)
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = Self.fade; panel.animator().alphaValue = 1 }
        let item = DispatchWorkItem { [weak self] in self?.fadeOut() }
        closing = item
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
    }

    private func fadeOut() {
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup({ $0.duration = Self.fade; panel.animator().alphaValue = 0 }) { [weak self] in
            // A show() during the fade has cancelled this and keeps the panel.
            if self?.closing?.isCancelled == false { panel.orderOut(nil) }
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
        panel.contentView = NSHostingView(rootView: OverlayHost(model: model!))
        self.panel = panel
        return panel
    }

    /// Just below the menu bar, at the right under the status items.
    private func place(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        panel.setFrameOrigin(CGPoint(x: screen.visibleFrame.maxX - Self.size.width - 12,
                                     y: screen.visibleFrame.maxY - Self.size.height - 6))
    }
}
