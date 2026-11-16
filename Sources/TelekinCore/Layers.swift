import Foundation

/// The mappings that share one modifier set: one section in Settings.
public struct Layer: Equatable, Sendable {
    /// In the device type's canonical input order.
    public let modifiers: [Modifier]
    /// In canonical input order of the input; rows without input last.
    public let rows: [Mapping]
}

/// What the Settings page says about a mapping, from the mappings that apply now (`AppState.activeMappings(of:)`).
extension Collection where Element == Mapping {
    /// Derived, never stored: an input that is a modifier in an active mapping
    /// fires its own mapping only on a short press (rule InputReleased).
    public func tapOnly(_ row: Mapping) -> Bool {
        guard let input = row.input else { return false }
        return contains { $0.modifierInputs.contains(input) }
    }

    /// The mappings in which `input` is held as a modifier.
    public func chainsUsingAsModifier(_ input: Input) -> [Mapping] {
        filter { $0.modifierInputs.contains(input) }
    }
}

extension DeviceRuntime {
    /// "ZR + R + A": modifiers in canonical order, then the input.
    public func chainDescription(_ row: Mapping) -> String {
        let order = canonicalOrder(of: deviceType)
        let modifiers = row.modifiers.sorted { (order[$0.input] ?? Int.max) < (order[$1.input] ?? Int.max) }
        let names = modifiers.map { label(of: $0.input).name } + [row.input.map { label(of: $0).name } ?? "No Input"]
        return names.count == 1 && row.input == nil ? "No Input" : names.joined(separator: " + ")
    }
}

extension DeviceSettings {
    /// One layer per distinct modifier set, fewest modifiers first, then by the
    /// canonical order of the modifiers.
    public var layers: [Layer] {
        let order = canonicalOrder(of: deviceType)
        let rank = { (modifier: Modifier) in order[modifier.input] ?? Int.max }
        let grouped = Dictionary(grouping: mappings) { row in row.modifiers.sorted { rank($0) < rank($1) } }
        return grouped
            .map { modifiers, rows in
                Layer(modifiers: modifiers, rows: rows.sorted { a, b in
                    (a.input.flatMap { order[$0] } ?? Int.max) < (b.input.flatMap { order[$0] } ?? Int.max)
                })
            }
            .sorted { a, b in
                if a.modifiers.count != b.modifiers.count { return a.modifiers.count < b.modifiers.count }
                return a.modifiers.map(rank).lexicographicallyPrecedes(b.modifiers.map(rank))
            }
    }
}

private func canonicalOrder(of type: DeviceType) -> [Input: Int] {
    Dictionary(inputs(of: type).enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
}
