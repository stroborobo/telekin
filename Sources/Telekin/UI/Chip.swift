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

    var body: some View {
        Text(name)
            .font(.system(size: 9.5, weight: .bold))
            .fixedSize()
            .padding(.horizontal, 4)
            .frame(minWidth: 22, minHeight: 15)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(lineWidth: 1.7))
            .frame(height: 18)
    }

    /// The same drawing as a template image, for a menu item: the menu colours it like its symbols. Menus take images,
    /// not views.
    @MainActor static func image(_ name: String) -> NSImage {
        if let cached = cache[name] { return cached }
        let renderer = ImageRenderer(content: DrawnName(name: name).foregroundStyle(.black))
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage ?? NSImage()
        image.isTemplate = true
        cache[name] = image
        return image
    }

    @MainActor private static var cache: [String: NSImage] = [:]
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
