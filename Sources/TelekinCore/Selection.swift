/// The device type the Settings window selects first; nil means General.
/// Prefers a connected configured type, since that is the one in use.
public func initialSelection(of devices: [KnownDeviceType]) -> DeviceType? {
    let pick = devices.first { $0.configured && $0.connected }
        ?? devices.first(where: \.configured)
        ?? devices.first(where: \.detected)
    return pick?.deviceType
}
