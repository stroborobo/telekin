/// The device type the Settings window selects first; nil means General.
/// Prefers a connected configured type, since that is the one in use.
public func initialSelection(of devices: [KnownDeviceType]) -> DeviceType? {
    let pick = devices.first { $0.configured && $0.connected }
        ?? devices.first(where: \.configured)
        ?? devices.first(where: \.detected)
    return pick?.deviceType
}

/// A stretch of the list's vertical axis, top to bottom (the list scrolls vertically only), in whatever unit the view
/// measures, the same for every extent compared.
public struct VerticalExtent: Equatable, Sendable {
    public let top: Double
    public let bottom: Double
    public init(top: Double, bottom: Double) {
        self.top = top
        self.bottom = bottom
    }
}

/// Whether following a row scrolls (`layers.follow` step scroll): only when the row is not fully visible. A row or
/// viewport the view could not measure (a lazy row not built yet) scrolls, so the row is never left unseen. Half a
/// point of rounding is not "cut off".
public func rowNeedsScroll(row: VerticalExtent?, viewport: VerticalExtent?) -> Bool {
    guard let row, let viewport else { return true }
    let slack = 0.5
    return row.top < viewport.top - slack || row.bottom > viewport.bottom + slack
}
