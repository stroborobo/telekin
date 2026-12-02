import SwiftUI
import TelekinCore

/// A rounded capsule with a hairline border, the look of one input in a chain.
/// `dimmed` for modifiers, `dashed` for a place where something can be added.
struct Chip: View {
    let text: String
    var dimmed = false
    var dashed = false
    /// An accent outline, for what the controller just reported.
    var live = false
    var symbol: String?
    /// The input's name when only its symbol shows: tooltip and accessibility label.
    var name: String?
    /// An input without a symbol: its short name drawn like a symbol (thin rounded outline, small bold letters).
    var outlined = false
    /// Instead of the name as tooltip.
    var tooltip: String?

    /// An input as its symbol alone; one without a symbol as its name in a symbol-like outline.
    init(input: Input, on runtime: DeviceRuntime, dimmed: Bool = false, live: Bool = false, tooltip: String? = nil) {
        let label = runtime.label(of: input)
        self.init(text: label.symbol == nil ? label.name : "", dimmed: dimmed, live: live, symbol: label.symbol,
                  name: label.name)
        outlined = label.symbol == nil
        self.tooltip = tooltip
    }

    init(text: String, dimmed: Bool = false, dashed: Bool = false, live: Bool = false, symbol: String? = nil, name: String? = nil) {
        self.text = text
        self.dimmed = dimmed
        self.dashed = dashed
        self.live = live
        self.symbol = symbol
        self.name = name
    }

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                if name != nil {
                    // An input's symbol is the whole chip: it fills the height (18 pt of 22), so letters inside it read.
                    Image(systemName: symbol).resizable().scaledToFit().frame(height: 18)
                } else {
                    Image(systemName: symbol)
                }
            }
            if outlined {
                DrawnName(name: name ?? "")
            } else if !text.isEmpty {
                Text(text)
            }
        }
        .help(tooltip ?? name ?? "")
        .accessibilityLabel(name ?? text)
        .font(.callout.weight(.medium))
        .foregroundStyle(dimmed || dashed ? Color.secondary : Color.primary)
        .padding(.horizontal, text.isEmpty ? 6 : 9)
        .frame(height: 22)
        .background {
            let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
            ZStack {
                shape.fill(dimmed || dashed ? Color.clear : Color.primary.opacity(0.06))
                shape.inset(by: 0.5).stroke(live ? Color.accentColor : Color.secondary.opacity(dashed ? 0.6 : 0.35),
                                            style: StrokeStyle(lineWidth: live ? 1 : 0.5, dash: dashed ? [3] : []))
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

/// An input's short name drawn like a symbol: thin rounded outline, small bold letters, the size and line of the
/// letters and frame in the symbols (zl.rectangle.roundedtop at 18 pt). The chip and the input menus draw it.
struct DrawnName: View {
    let name: String
    /// 1 on a chip; in a menu the symbols are smaller and the drawing shrinks with them.
    var scale: CGFloat = 1

    var body: some View {
        Text(name)
            .font(.system(size: 9.5 * scale, weight: .bold))
            .fixedSize()
            .padding(.horizontal, 4 * scale)
            .frame(minWidth: 22 * scale, minHeight: 15 * scale)
            .overlay(RoundedRectangle(cornerRadius: 4 * scale).strokeBorder(lineWidth: 1.7 * scale))
            .frame(height: 18 * scale)
    }

    /// The outline's height on a chip, where ZR's symbol is 18 pt high.
    private static let chipOutline: CGFloat = 15
    private static let zr = "zr.rectangle.roundedtop"

    /// The same drawing as a template image, for a menu item: the menu colours it like its symbols. Menus take images,
    /// not views.
    @MainActor static func image(_ name: String) -> NSImage { render(name, scale: 1, cache: &chipImages) }

    /// The drawing for a menu: scaled so its outline is as tall as the outline of ZR's symbol in the menu, and its
    /// letters as big as the letters inside that symbol (`menus.input_menu.menu`).
    @MainActor static func menuImage(_ name: String) -> NSImage {
        render(name, scale: inkHeight(of: menuSymbol(zr)) / chipOutline, cache: &menuImages)
    }

    /// An SF Symbol the way a menu shows it: the menu font's size, medium scale (what a `Label` gets).
    static func menuSymbol(_ name: String) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: NSFont.menuFont(ofSize: 0).pointSize, weight: .regular, scale: .medium)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) ?? NSImage()
    }

    /// The height of what is drawn in the image (pixels that are not transparent), in points.
    static func inkHeight(of image: NSImage) -> CGFloat {
        let scale: CGFloat = 4
        let width = Int(image.size.width * scale) + 8, height = Int(image.size.height * scale) + 8
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return 0 }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 4, y: 4, width: image.size.width * scale, height: image.size.height * scale))
        NSGraphicsContext.restoreGraphicsState()
        let rows = (0..<height).filter { y in (0..<width).contains { (rep.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.3 } }
        guard let first = rows.first, let last = rows.last else { return 0 }
        return CGFloat(last - first + 1) / scale
    }

    @MainActor private static func render(_ name: String, scale: CGFloat, cache: inout [String: NSImage]) -> NSImage {
        if let cached = cache[name] { return cached }
        let renderer = ImageRenderer(content: DrawnName(name: name, scale: scale).foregroundStyle(.black))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage ?? NSImage()
        image.isTemplate = true
        cache[name] = image
        return image
    }

    @MainActor private static var chipImages: [String: NSImage] = [:]
    @MainActor private static var menuImages: [String: NSImage] = [:]
}

extension Layer: Identifiable {
    public var id: String { modifiers.map(\.input.name).joined(separator: "+") }
    /// The same layer among the general rows of an app's view.
    var generalID: String { "general:" + id }
}

/// The title of a layer: "No Modifier", or the modifier chips and "held".
struct LayerTitle: View {
    let layer: Layer
    let runtime: DeviceRuntime

    var body: some View {
        if layer.modifiers.isEmpty {
            Text("No Modifier")
        } else {
            HStack(spacing: 4) {
                ForEach(layer.modifiers, id: \.self) { Chip(input: $0.input, on: runtime) }
                Text("held")
            }
        }
    }
}
