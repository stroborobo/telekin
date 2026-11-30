import Foundation

/// The mappings that share one modifier set: one section in Settings.
public struct Layer: Equatable, Sendable {
    /// In the device type's canonical input order.
    public let modifiers: [Modifier]
    /// In canonical input order of the input; rows without input last. Empty for an extra modifier without a
    /// mapping whose modifier set is exactly that button (`layers.extra_modifier_layer`).
    public let rows: [Mapping]
}

extension DeviceRuntime {
    /// "ZR + R + A": modifiers in canonical order, then the input.
    public func chainDescription(_ row: Mapping) -> String {
        let order = canonicalOrder(of: deviceType)
        let modifiers = row.modifiers.sorted { (order[$0.input] ?? Int.max) < (order[$1.input] ?? Int.max) }
        let names = modifiers.map { label(of: $0.input).name } + [row.input.map { label(of: $0).name } ?? "No Input"]
        return names.joined(separator: " + ")
    }
}

extension DeviceSettings {
    /// The general mappings' layers.
    public var layers: [Layer] { layers(forApp: nil) }

    /// One layer per distinct modifier set of one scope (an app's mappings, or the general ones), fewest modifiers
    /// first, then by the canonical order of the modifiers; an extra modifier of the scope without a layer of its
    /// own alone gets an empty one.
    public func layers(forApp app: String?) -> [Layer] {
        let order = canonicalOrder(of: deviceType)
        let rank = { (modifier: Modifier) in order[modifier.input] ?? Int.max }
        var grouped = Dictionary(grouping: mappings(forApp: app)) { row in row.modifiers.sorted { rank($0) < rank($1) } }
        for extra in extraModifiers(forApp: app) where !extra.isStickInput && grouped[[extra]] == nil { grouped[[extra]] = [] }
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

extension DeviceSettings {
    /// The chips of the Compatibility block for a scope, in canonical input order: in an app's view the general ones
    /// first (shown dimmed, removed under All Apps), then the app's (`extra_modifiers.row.chips`). Not the general ones
    /// while the app leaves them out (`includeGeneral` false).
    public func extraModifierChips(forApp app: String?, includeGeneral: Bool = true) -> [ExtraModifier] {
        let order = canonicalOrder(of: deviceType)
        let sorted = { (scope: String?) in
            extraModifiers.filter { $0.forApp == scope }.sorted { (order[$0.modifier.input] ?? Int.max) < (order[$1.modifier.input] ?? Int.max) }
        }
        return (app == nil || !includeGeneral ? [] : sorted(nil)) + sorted(app)
    }
}

private func canonicalOrder(of type: DeviceType) -> [Input: Int] {
    Dictionary(inputs(of: type).enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
}
