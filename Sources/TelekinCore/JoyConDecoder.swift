/// Stick position after the dead zone: each axis in -1...1, 0 inside the dead
/// zone, growing to 1 at full deflection. y is positive upwards.
public struct StickVector: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
    public static let zero = StickVector(x: 0, y: 0)
}

/// What one full input report says: which inputs are down, and the stick.
public struct JoyConSample: Equatable, Sendable {
    public var pressed: Set<Input>
    public var stick: StickVector
}

/// The battery state a full report carries: level 0, 2, 4, 6 or 8 (empty to
/// full) and whether it charges. `percent` is what the rest of Telekin uses.
public struct BatteryReading: Equatable, Sendable {
    public var level: Int
    public var charging: Bool
    public init(level: Int, charging: Bool) { self.level = level; self.charging = charging }
    /// 8, 6, 4, 2, 0 read as 100, 75, 50, 25, 0 %.
    public var percent: Int { level * 100 / 8 }
}

/// One Joy-Con model: where its buttons and stick sit in the full input report
/// 0x30. Offsets count the report ID as byte 0. Bit layout from community
/// reverse engineering (dekuNukem/Nintendo_Switch_Reverse_Engineering), right
/// side verified in experiments/joycon-f12; left side unverified.
public struct JoyConLayout: Equatable, Sendable {
    public let productID: Int
    public let deviceType: DeviceType
    public let side: JoyConSide
    let buttons: [(input: Input, byte: Int, mask: UInt8)]
    let stickOffset: Int

    public static func == (a: JoyConLayout, b: JoyConLayout) -> Bool { a.productID == b.productID }

    public static let right = JoyConLayout(
        productID: 0x2007,
        deviceType: DeviceType(name: "Joy-Con (R)"),
        side: .right,
        // Display order, not bit order.
        buttons: [
            (.button("ZR"), 3, 0x80), (.button("R"), 3, 0x40), (.button("SL"), 3, 0x20), (.button("SR"), 3, 0x10),
            // Face buttons by position, held upright: top, left, right, bottom.
            (.button("X"), 3, 0x02), (.button("Y"), 3, 0x01), (.button("A"), 3, 0x08), (.button("B"), 3, 0x04),
            (.button("+"), 4, 0x02), (.button("Home"), 4, 0x10), (.button("Stick press"), 4, 0x04),
        ],
        stickOffset: 9
    )

    public static let left = JoyConLayout(
        productID: 0x2006,
        deviceType: DeviceType(name: "Joy-Con (L)"),
        side: .left,
        // Display order, not bit order.
        buttons: [
            (.button("ZL"), 5, 0x80), (.button("L"), 5, 0x40), (.button("SL"), 5, 0x20), (.button("SR"), 5, 0x10),
            // Same positions as on the right: top, left, right, bottom.
            (.button("Up"), 5, 0x02), (.button("Left"), 5, 0x08), (.button("Right"), 5, 0x04), (.button("Down"), 5, 0x01),
            (.button("−"), 4, 0x01), (.button("Capture"), 4, 0x20), (.button("Stick press"), 4, 0x08),
        ],
        stickOffset: 6
    )

    public static let all = [right, left]

    public static func forProductID(_ id: Int) -> JoyConLayout? { all.first { $0.productID == id } }

    public static func forDeviceType(_ type: DeviceType) -> JoyConLayout? { all.first { $0.deviceType == type } }

    /// Every input this model offers, in display order.
    public var inputs: [Input] {
        buttons.map(\.input) + StickDirection.allCases.map(Input.stick) + [.freeStick]
    }

    /// Decodes a full input report; nil for any other report. `previous` is what
    /// the last report pressed: a pressed stick is released only a bit inside
    /// the dead zone, and keeps its direction near the diagonal, so it doesn't
    /// flicker at either boundary.
    public func decode(_ report: [UInt8], deadZonePercent: Int, previous: Set<Input> = [],
                       calibration: StickCalibration = .nominal) -> JoyConSample? {
        guard report.count > stickOffset + 2, report[0] == 0x30 else { return nil }
        var pressed = Set(buttons.filter { report[$0.byte] & $0.mask != 0 }.map(\.input))

        let b = report[stickOffset...].prefix(3).map(Int.init)
        let (x, y) = calibration.normalise(rawX: b[0] | ((b[1] & 0x0F) << 8), rawY: (b[1] >> 4) | (b[2] << 4))
        let magnitude = min(1, (x * x + y * y).squareRoot())
        let deadZone = Double(deadZonePercent) / 100
        let wasPressed = previous.contains(.freeStick)
        let threshold = wasPressed ? max(0, deadZone - Self.releaseBand) : deadZone

        guard magnitude > threshold, magnitude > 0 else {
            return JoyConSample(pressed: pressed, stick: .zero)
        }
        pressed.insert(.stick(direction(x: x, y: y, previous: previous)))
        pressed.insert(.freeStick)
        guard magnitude > deadZone, deadZone < 1 else { return JoyConSample(pressed: pressed, stick: .zero) }
        let scale = (magnitude - deadZone) / (1 - deadZone) / magnitude
        return JoyConSample(pressed: pressed, stick: StickVector(x: x * scale, y: y * scale))
    }

    /// The battery byte (byte 2: level in the high nibble, bit 0x10 charging, per
    /// dekuNukem's notes) of a full report; nil for any other report, since the
    /// simple mode carries no battery.
    public func decodeBattery(_ report: [UInt8]) -> BatteryReading? {
        guard report.count > 2, report[0] == 0x30 else { return nil }
        return BatteryReading(level: Int(report[2] >> 5) * 2, charging: report[2] & 0x10 != 0)
    }

    /// How far inside the dead zone a pressed stick still counts as pressed.
    static let releaseBand = Double(Config.standard.stickReleaseBandPercent) / 100
    /// How much stronger the other axis must be before the direction switches.
    static let switchRatio = 1 + Double(Config.standard.stickSwitchPercent) / 100

    private func direction(x: Double, y: Double, previous: Set<Input>) -> StickDirection {
        func along(_ direction: StickDirection) -> Double {
            switch direction {
            case .up: y
            case .down: -y
            case .right: x
            case .left: -x
            }
        }
        let stronger: StickDirection = abs(y) >= abs(x) ? (y > 0 ? .up : .down) : (x > 0 ? .right : .left)
        guard let held = StickDirection.allCases.first(where: { previous.contains(.stick($0)) }),
              held != stronger, along(held) > 0 else { return stronger }
        return along(stronger) > along(held) * Self.switchRatio ? stronger : held
    }
}

public enum JoyConSide: Sendable { case left, right }

/// A stick's factory calibration: raw centre, and how far it reaches below and
/// above the centre on each axis.
public struct StickCalibration: Equatable, Sendable {
    public var centreX, centreY, belowX, belowY, aboveX, aboveY: Int

    public init(centreX: Int, centreY: Int, belowX: Int, belowY: Int, aboveX: Int, aboveY: Int) {
        (self.centreX, self.centreY, self.belowX, self.belowY, self.aboveX, self.aboveY)
            = (centreX, centreY, belowX, belowY, aboveX, aboveY)
    }

    /// Used until the Joy-Con's own calibration has been read.
    public static let nominal = StickCalibration(centreX: 2048, centreY: 2048, belowX: 1400, belowY: 1400,
                                                 aboveX: 1400, aboveY: 1400)

    func normalise(rawX: Int, rawY: Int) -> (Double, Double) {
        func axis(_ raw: Int, _ centre: Int, _ below: Int, _ above: Int) -> Double {
            let offset = Double(raw - centre)
            return max(-1, min(1, offset / Double(max(1, offset >= 0 ? above : below))))
        }
        return (axis(rawX, centreX, belowX, aboveX), axis(rawY, centreY, belowY, aboveY))
    }

    /// SPI flash address of the factory stick calibration (9 bytes).
    public static func address(side: JoyConSide) -> Int { side == .left ? 0x603D : 0x6046 }

    /// Reads the calibration from the reply 0x21 to an SPI read (subcommand
    /// 0x10) of `address(side:)`; nil for any other reply. Layout from
    /// dekuNukem's notes: left stores above, centre, below; right centre,
    /// below, above; each as two 12-bit values in 3 bytes.
    public static func parse(spiReply reply: [UInt8], side: JoyConSide) -> StickCalibration? {
        let address = address(side: side)
        guard reply.count >= 29, reply[0] == 0x21, reply[14] == 0x10,
              Int(reply[15]) | Int(reply[16]) << 8 == address, reply[19] == 9 else { return nil }
        func pair(_ at: Int) -> (Int, Int) {
            let b = reply[(20 + at)...].prefix(3).map(Int.init)
            return (b[0] | ((b[1] & 0x0F) << 8), (b[1] >> 4) | (b[2] << 4))
        }
        let (centre, below, above) = side == .left ? (pair(3), pair(6), pair(0)) : (pair(0), pair(3), pair(6))
        return StickCalibration(centreX: centre.0, centreY: centre.1, belowX: below.0, belowY: below.1,
                                aboveX: above.0, aboveY: above.1)
    }
}
