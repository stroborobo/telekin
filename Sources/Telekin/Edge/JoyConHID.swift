import Foundation
import IOKit.hid
import TelekinCore

private let batteryTime: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return formatter
}()

/// Reads Joy-Cons through raw HID: opened non-exclusively, needs no Input
/// Monitoring. Holds each one in the report mode its stick mode needs (see
/// ModeMachine) and turns its reports, full (0x30) or simple (0x3F), into
/// pressed/released inputs and stick positions.
final class JoyConHID {
    enum Event {
        case connected(DeviceType)
        case disconnected(DeviceType)
        case pressed(DeviceType, Input)
        case released(DeviceType, Input)
        case stick(DeviceType, StickVector)
        /// A gamepad stick, by its key ("Left Thumbstick").
        case stickOf(DeviceType, String, StickVector)
        case batteryRead(DeviceType, level: Int)
    }

    private final class Device {
        let handle: IOHIDDevice
        let layout: JoyConLayout
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
        var pressed: Set<Input> = []
        var stick = StickVector.zero
        var packetCounter: UInt8 = 0
        var lastModeRequest = Date.distantPast
        var machine: ModeMachine
        /// First byte of the last report: 0x30 full mode, 0x3F simple mode.
        var lastReportID: UInt8?
        var calibration: StickCalibration?
        var calibrationRequests = 0
        var lastCalibrationRequest = Date.distantPast

        init(handle: IOHIDDevice, layout: JoyConLayout, stickMode: StickMode) {
            self.handle = handle
            self.layout = layout
            machine = ModeMachine(stickMode: stickMode, now: Date())
        }

        deinit { buffer.deallocate() }
    }

    private var idleTimer: Timer?
    private var batteryLog = BatteryLog()
    private let batteryLogURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Telekin/battery.log")
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var devices: [IOHIDDevice: Device] = [:]
    private let deadZone: (DeviceType) -> Int
    private let stickMode: (DeviceType) -> StickMode
    private let onEvent: (Event) -> Void

    init(deadZone: @escaping (DeviceType) -> Int, stickMode: @escaping (DeviceType) -> StickMode,
         onEvent: @escaping (Event) -> Void) {
        self.deadZone = deadZone
        self.stickMode = stickMode
        self.onEvent = onEvent
    }

    private var gameRunning = false

    func start() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x057E] as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, handle in
            Unmanaged<JoyConHID>.fromOpaque(context!).takeUnretainedValue().matched(handle)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, handle in
            Unmanaged<JoyConHID>.fromOpaque(context!).takeUnretainedValue().removed(handle)
        }, context)
        // Common modes: input keeps arriving while a menu or dropdown of this
        // app is open (those run the loop in event tracking mode).
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        log("HID open: \(result == kIOReturnSuccess ? "ok" : String(format: "error 0x%08x", result))")
        idleTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in self?.sleepIdleDevices() }
    }

    /// Joy-Cons nobody uses go back to simple mode (see ModeMachine).
    private func sleepIdleDevices() {
        let now = Date()
        for device in devices.values {
            apply(device.machine.tick(now: now, holdingInput: !device.pressed.isEmpty), to: device)
        }
    }

    /// A game started or the last one quit (see GameWatcher).
    func gameChanged(_ running: Bool) {
        gameRunning = running
        log("game \(running ? "running: holding full mode" : "quit: usual report modes")")
        let now = Date()
        for device in devices.values { apply(device.machine.gameChanged(running, now: now), to: device) }
    }

    /// The stick mode of a device type changed in Settings: switch its
    /// connected Joy-Cons to the report mode that fits.
    func stickModeChanged(for type: DeviceType) {
        for device in devices.values where device.layout.deviceType == type {
            apply(device.machine.stickModeChanged(to: stickMode(type), now: Date()), to: device)
            // The request can get lost and the Joy-Con may stay silent: look again soon.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self, weak device] in
                guard let self, let device, devices[device.handle] === device else { return }
                apply(device.machine.tick(now: Date(), holdingInput: !device.pressed.isEmpty), to: device)
            }
        }
    }

    private func apply(_ commands: [ModeCommand], to device: Device) {
        for command in commands {
            switch command {
            case .requestFull:
                requestMode(0x30, device, what: "full mode")
            case .requestSimple:
                requestMode(0x3F, device, what: "simple mode")
            }
            // macOS and other apps switch the Home LED on around mode changes.
            scheduleHomeLightOff(device, after: [0.3])
        }
    }

    private func requestMode(_ mode: UInt8, _ device: Device, what: String) {
        device.lastModeRequest = Date()
        send([0x03, mode], to: device, what: what)
    }

    /// Repeated by the caller's delays, since a send can get lost.
    private func scheduleHomeLightOff(_ device: Device, after delays: [Double]) {
        guard device.layout.side == .right else { return }
        for delay in delays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak device] in
                guard let self, let device, devices[device.handle] === device else { return }
                switchHomeLightOff(device)
            }
        }
    }

    private func matched(_ handle: IOHIDDevice) {
        let productID = IOHIDDeviceGetProperty(handle, kIOHIDProductIDKey as CFString) as? Int ?? 0
        guard devices[handle] == nil, let layout = JoyConLayout.forProductID(productID) else { return }
        let device = Device(handle: handle, layout: layout, stickMode: stickMode(layout.deviceType))
        devices[handle] = device
        if gameRunning { apply(device.machine.gameChanged(true, now: Date()), to: device) }
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(handle, device.buffer, 64, { context, _, sender, _, _, report, length in
            guard let sender else { return }
            let hid = Unmanaged<JoyConHID>.fromOpaque(context!).takeUnretainedValue()
            let handle = Unmanaged<IOHIDDevice>.fromOpaque(sender).takeUnretainedValue()
            hid.received(Array(UnsafeBufferPointer(start: report, count: length)), from: handle)
        }, context)
        log("connected: \(layout.deviceType.name)")
        onEvent(.connected(layout.deviceType))
        // Full mode first, in simple stick mode too: the battery level comes only with full
        // reports (the machine goes back to simple mode after one read). macOS may set its
        // own mode around now, so the first reports can still correct it.
        requestMode(0x30, device, what: "full mode")
        // macOS switches the Home LED on (when exactly is unknown, at least
        // around connecting); Bo wants it off. Repeated, since a send can get
        // lost and macOS may switch it on again right after connecting.
        scheduleHomeLightOff(device, after: [0.3, 1.0, 5.0])
    }

    private func removed(_ handle: IOHIDDevice) {
        guard let device = devices.removeValue(forKey: handle) else { return }
        log("disconnected: \(device.layout.deviceType.name)")
        logBattery(.disconnected, of: device.layout.deviceType)
        onEvent(.disconnected(device.layout.deviceType))
    }

    private func received(_ report: [UInt8], from handle: IOHIDDevice) {
        guard let device = devices[handle] else { return }
        let type = device.layout.deviceType
        // 0x21 is the reply to a subcommand; only the input modes matter here.
        if let id = report.first, id == 0x30 || id == 0x3F, id != device.lastReportID {
            device.lastReportID = id
            log(String(format: "report mode of %@ is now 0x%02X", type.name, id))
        }
        if device.calibration == nil, let calibration = StickCalibration.parse(spiReply: report, side: device.layout.side) {
            device.calibration = calibration
            log("stick calibration for \(type.name): \(calibration)")
        }
        let now = Date()
        switch report.first {
        case 0x30:
            guard let sample = device.layout.decode(report, deadZonePercent: deadZone(type), previous: device.pressed,
                                                    calibration: device.calibration ?? .nominal) else { return }
            if let battery = device.layout.decodeBattery(report) {
                logBattery(.reading(battery), of: type)
                // Not the first full report after a connect: it still carries the old level.
                if device.machine.readsBattery() {
                    onEvent(.batteryRead(type, level: battery.percent))
                    // Simple stick mode held the full mode just for this read.
                    apply(device.machine.batteryRead(now: now), to: device)
                }
            }
            // Subcommands can get lost; retry the calibration read a few times.
            if device.calibration == nil, device.calibrationRequests < 10,
               now.timeIntervalSince(device.lastCalibrationRequest) > 0.5 {
                requestCalibration(device)
            }
            let (source, commands) = device.machine.receivedFull(now: now)
            apply(commands, to: device)
            if source == .analog {
                publish(sample.pressed, sample.stick, device)
            } else if source == .analogAsHat {
                // Held in full mode for a game: the stick acts as in the simple mode.
                let stick = simpleStick(hat: hat(fromStick: sample.stick), previous: device.pressed)
                publish(sample.pressed.filter { $0.stick == .none }.union(stick.pressed), stick.vector, device)
            } else {
                // Full reports while the stick mode is simple: buttons only.
                publish(sample.pressed.filter { $0.stick == .none }, .zero, device)
            }
        case 0x3F:
            guard let simple = device.layout.decodeSimple(report) else { return }
            let (source, commands) = device.machine.receivedSimple(now: now)
            if device.machine.stickMode == .precise, !commands.isEmpty { log("wake: full mode for \(type.name)") }
            apply(commands, to: device)
            if source == .hat {
                let stick = simpleStick(hat: simple.hat, previous: device.pressed)
                publish(simple.pressed.union(stick.pressed), stick.vector, device)
            } else {
                publish(simple.pressed, .zero, device)
            }
        default:
            return
        }
    }

    /// Diagnostics only: a failed write is logged and never stops input handling.
    private func logBattery(_ entry: BatteryEntry, of type: DeviceType) {
        guard let line = batteryLog.record(entry, for: type, at: batteryTime.string(from: Date())) else { return }
        do { try appendLine(line, to: batteryLogURL) } catch { log("battery log not written: \(error.localizedDescription)") }
    }

    /// Turns the pressed inputs and the stick into events.
    private func publish(_ pressed: Set<Input>, _ stick: StickVector, _ device: Device) {
        let type = device.layout.deviceType
        if pressed != device.pressed || stick != .zero { device.machine.activity(now: Date()) }
        // Release before press, so a stick moving from up to left never holds both.
        for input in device.layout.inputs where device.pressed.contains(input) && !pressed.contains(input) {
            onEvent(.released(type, input))
        }
        for input in device.layout.inputs where pressed.contains(input) && !device.pressed.contains(input) {
            onEvent(.pressed(type, input))
        }
        device.pressed = pressed
        if stick != device.stick {
            device.stick = stick
            onEvent(.stick(type, stick))
        }
    }

    /// Subcommand 0x10 (SPI flash read) of the 9-byte factory stick calibration.
    private func requestCalibration(_ device: Device) {
        device.calibrationRequests += 1
        device.lastCalibrationRequest = Date()
        let address = StickCalibration.address(side: device.layout.side)
        send([0x10, UInt8(address & 0xFF), UInt8(address >> 8), 0x00, 0x00, 0x09], to: device, what: "calibration")
    }

    /// Subcommand 0x38 (Home LED) with brightness 0, as dekuNukem's protocol notes describe it.
    private func switchHomeLightOff(_ device: Device) {
        send([0x38, 0x01, 0x00, 0x00, 0x11, 0x11], to: device, what: "Home LED off")
    }

    /// Output report 0x01: packet counter, neutral rumble (00 01 40 40, per
    /// side), then the subcommand, as dekuNukem's protocol notes describe it.
    private func send(_ subcommand: [UInt8], to device: Device, what: String) {
        let report: [UInt8] = [0x01, device.packetCounter, 0x00, 0x01, 0x40, 0x40, 0x00, 0x01, 0x40, 0x40] + subcommand
        device.packetCounter = (device.packetCounter + 1) & 0x0F
        let result = IOHIDDeviceSetReport(device.handle, kIOHIDReportTypeOutput, CFIndex(report[0]), report, report.count)
        log("\(what) requested for \(device.layout.deviceType.name): \(result == kIOReturnSuccess ? "ok" : String(format: "error 0x%08x", result))")
    }
}
