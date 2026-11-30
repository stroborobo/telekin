import Foundation

/// "In scope" (`for_app = nil or for_app = scope`): a general mapping or extra modifier counts everywhere, an app's
/// only in its own scope. The one place that says so. `generalCounts` is false in an app that leaves the general ones
/// out (`KnownApp.includeGeneral`): then only the scope's own count.
func isInScope(_ forApp: String?, _ scope: String?, generalCounts: Bool = true) -> Bool {
    forApp == nil ? generalCounts : forApp == scope
}

/// What a mapping's chain means for it in one scope.
public struct ChainMeaning: Equatable, Sendable {
    /// An input can fire it now: active, not replaced, general or the scope's.
    public let applies: Bool
    /// The active mappings of the scope that give a general mapping way (same chain); empty for any other.
    public let replacedBy: [Mapping]
    /// The other active mappings with the same chain that are both general or both the same app's: they fire together.
    public let duplicates: [Mapping]
    /// The scope's other mappings with the same chain, active or not: what a move or copy to the scope meets.
    public let conflicts: [Mapping]

    public var isReplaced: Bool { !replacedBy.isEmpty }
}

extension DeviceSettings {
    /// The one function that says what a chain means. `scope` is the app in front (the reducer), the shown
    /// part (the views), or a move's or copy's target (`conflicts`). Computed fresh on every call, with no cache: a
    /// stale answer would fire the wrong key. Two mappings have the same chain when modifiers and input are equal
    /// (a free stick and a direction of the same stick are different inputs).
    public func chainMeaning(of row: Mapping, scope: String?, generalCounts: Bool = true) -> ChainMeaning {
        let sameChain = mappings.filter { $0.modifiers == row.modifiers && $0.input == row.input && $0.id != row.id }
        let replacedBy = row.forApp == nil && scope != nil ? sameChain.filter { $0.isActive && $0.forApp == scope } : []
        return ChainMeaning(
            applies: row.isActive && replacedBy.isEmpty && isInScope(row.forApp, scope, generalCounts: generalCounts),
            replacedBy: replacedBy,
            duplicates: sameChain.filter { $0.isActive && $0.forApp == row.forApp },
            conflicts: sameChain.filter { $0.forApp == scope })
    }
}
