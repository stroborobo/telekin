import Foundation

/// What a Joy-Con report means for the rest of the app, in the order the
/// shell sends it on.
public enum JoyConReportEvent: Equatable, Sendable {
    case pressed(Input)
    case released(Input)
    case stick(StickVector)
    case batteryRead(level: Int)
}

/// What the shell remembers of one connected Joy-Con between reports.
public struct JoyConDeviceState: Sendable {
    public var pressed: Set<Input> = []
    public var stick = StickVector.zero
    public var machine: ModeMachine
    /// First byte of the last report: 0x30 full mode, 0x3F simple mode.
    public var lastReportID: UInt8?
    public var calibration: StickCalibration?
    public var calibrationRequests = 0
    public var lastCalibrationRequest = Date.distantPast

    public init(stickMode: StickMode, now: Date) {
        machine = ModeMachine(stickMode: stickMode, now: now)
    }
}

/// What the shell has to do after one report. `events` and `modeCommands` go
/// out in order; `battery` is the full report's battery state for the log.
public struct JoyConReportResult: Equatable, Sendable {
    public var events: [JoyConReportEvent] = []
    public var modeCommands: [ModeCommand] = []
    public var battery: BatteryReading?
    /// Send the SPI read of the stick calibration (the counter and time are already in the state).
    public var requestCalibration = false
    public var logs: [String] = []
}

extension JoyConLayout {
    /// Turns one input report (0x30 full, 0x3F simple, 0x21 reply) and the
    /// device's last state into the next state and what to do about it.
    /// `deadZonePercent` is what the dead zone is right now.
    public func handle(report: [UInt8], state: JoyConDeviceState, deadZonePercent: Int,
                       now: Date) -> (JoyConDeviceState, JoyConReportResult) {
        var device = state
        var result = JoyConReportResult()
        let type = deviceType
        // 0x21 is the reply to a subcommand; only the input modes matter here.
        if let id = report.first, id == 0x30 || id == 0x3F, id != device.lastReportID {
            device.lastReportID = id
            result.logs.append(String(format: "report mode of %@ is now 0x%02X", type.name, id))
        }
        if device.calibration == nil, let calibration = StickCalibration.parse(spiReply: report, side: side) {
            device.calibration = calibration
            result.logs.append("stick calibration for \(type.name): \(calibration)")
        }
        switch report.first {
        case 0x30:
            guard let sample = decode(report, deadZonePercent: deadZonePercent, previous: device.pressed,
                                      calibration: device.calibration ?? .nominal) else { return (device, result) }
            if let battery = decodeBattery(report) {
                result.battery = battery
                // Not the first full report after a connect: it still carries the old level.
                if device.machine.readsBattery() {
                    result.events.append(.batteryRead(level: battery.percent))
                    // Simple stick mode held the full mode just for this read.
                    result.modeCommands += device.machine.batteryRead(now: now)
                }
            }
            // Subcommands can get lost; retry the calibration read a few times.
            if device.calibration == nil, device.calibrationRequests < 10,
               now.timeIntervalSince(device.lastCalibrationRequest) > 0.5 {
                device.calibrationRequests += 1
                device.lastCalibrationRequest = now
                result.requestCalibration = true
            }
            let (source, commands) = device.machine.receivedFull(now: now)
            result.modeCommands += commands
            if source == .analog {
                publish(sample.pressed, sample.stick, &device, &result, now: now)
            } else if source == .analogAsHat {
                // Held in full mode for a game: the stick acts as in the simple mode.
                let stick = simpleStick(hat: hat(fromStick: sample.stick), previous: device.pressed)
                publish(sample.pressed.filter { $0.stick == .none }.union(stick.pressed), stick.vector, &device, &result, now: now)
            } else {
                // Full reports while the stick mode is simple: buttons only.
                publish(sample.pressed.filter { $0.stick == .none }, .zero, &device, &result, now: now)
            }
        case 0x3F:
            guard let simple = decodeSimple(report) else { return (device, result) }
            let (source, commands) = device.machine.receivedSimple(now: now)
            if device.machine.stickMode == .precise, !commands.isEmpty { result.logs.append("wake: full mode for \(type.name)") }
            result.modeCommands += commands
            if source == .hat {
                let stick = simpleStick(hat: simple.hat, previous: device.pressed)
                publish(simple.pressed.union(stick.pressed), stick.vector, &device, &result, now: now)
            } else {
                publish(simple.pressed, .zero, &device, &result, now: now)
            }
        default:
            break
        }
        return (device, result)
    }

    /// Turns the pressed inputs and the stick into events.
    private func publish(_ pressed: Set<Input>, _ stick: StickVector, _ device: inout JoyConDeviceState,
                         _ result: inout JoyConReportResult, now: Date) {
        if pressed != device.pressed || stick != .zero { device.machine.activity(now: now) }
        // Release before press, so a stick moving from up to left never holds both.
        for input in inputs where device.pressed.contains(input) && !pressed.contains(input) {
            result.events.append(.released(input))
        }
        for input in inputs where pressed.contains(input) && !device.pressed.contains(input) {
            result.events.append(.pressed(input))
        }
        device.pressed = pressed
        if stick != device.stick {
            device.stick = stick
            result.events.append(.stick(stick))
        }
    }
}
