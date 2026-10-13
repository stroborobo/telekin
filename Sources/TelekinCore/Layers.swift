import Foundation

/// The mappings that share one modifier set: one section in Settings.
public struct Layer: Equatable, Sendable {
    /// In the device type's canonical input order.
    public let modifiers: [Input]
    /// In canonical input order of the input; rows without input last.
    public let rows: [Mapping]
}

extension KnownDeviceType {
    /// Derived, never stored: an input that is a modifier in an active mapping
    /// fires its own mapping only on a short press (rule InputReleased).
    public func tapOnly(_ row: Mapping) -> Bool {
        row.input.map(modifierInputs.contains) ?? false
    }

    /// One layer per distinct modifier set, fewest modifiers first, then by the
    /// canonical order of the modifiers.
    public var layers: [Layer] {
        let order = canonicalOrder
        let rank = { (input: Input) in order[input] ?? Int.max }
        let grouped = Dictionary(grouping: mappings) { row in row.modifiers.sorted { rank($0) < rank($1) } }
        return grouped
            .map { modifiers, rows in
                Layer(modifiers: modifiers, rows: rows.sorted { a, b in
                    (a.input.map(rank) ?? Int.max) < (b.input.map(rank) ?? Int.max)
                })
            }
            .sorted { a, b in
                if a.modifiers.count != b.modifiers.count { return a.modifiers.count < b.modifiers.count }
                return a.modifiers.map(rank).lexicographicallyPrecedes(b.modifiers.map(rank))
            }
    }

    private var canonicalOrder: [Input: Int] {
        let inputs = JoyConLayout.forDeviceType(deviceType)?.inputs ?? []
        return Dictionary(inputs.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
