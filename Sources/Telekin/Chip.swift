import SwiftUI
import TelekinCore

/// A rounded capsule with a hairline border, the look of one input in a chain.
/// `dimmed` for modifiers, `dashed` for a place where something can be added.
struct Chip: View {
    let text: String
    var dimmed = false
    var dashed = false
    var symbol: String?

    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(.callout)
        .foregroundStyle(dimmed || dashed ? Color.secondary : Color.primary)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(Capsule().strokeBorder(.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 0.5, dash: dashed ? [3] : [])))
        .contentShape(Capsule())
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
                ForEach(layer.modifiers, id: \.self) { Chip(text: $0.name, dimmed: true) }
                Text("held")
            }
        }
    }
}
