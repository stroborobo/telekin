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

    var body: some View {
        HStack(spacing: 4) {
            if let name = symbol ?? Self.symbol(for: text) ?? DeviceLabels.shared.symbol(forDisplayName: text) { Image(systemName: name).font(.caption) }
            if !text.isEmpty { Text(text) }
        }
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

    /// The stick inputs carry a small symbol, like in the mockup.
    private static func symbol(for name: String) -> String? {
        switch name {
        case "Stick": "arrow.up.and.down.and.arrow.left.and.right"
        case "Stick Press": "circle.circle"
        default: nil
        }
    }
}

extension Layer: Identifiable {
    public var id: String { modifiers.map(\.name).joined(separator: "+") }
}

/// The title of a layer: "No Modifier", or the modifier chips and "held".
struct LayerTitle: View {
    let layer: Layer

    var body: some View {
        if layer.modifiers.isEmpty {
            Text("No Modifier")
        } else {
            HStack(spacing: 4) {
                ForEach(layer.modifiers, id: \.self) { Chip(text: $0.displayName) }
                Text("held")
            }
        }
    }
}
