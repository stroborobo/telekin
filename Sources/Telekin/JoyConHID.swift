import Foundation
import IOKit.hid
import TelekinCore

/// Reads Joy-Cons through raw HID: opened non-exclusively, needs no Input
/// Monitoring. Puts each one into full report mode 0x30 and turns its reports
/// into pressed/released inputs and stick positions.
final class JoyConHID {
    enum Event {
        case connected(DeviceType)
        case disconnected(DeviceType)
        case pressed(DeviceType, Input)
        case released(DeviceType, Input)
        case stick(DeviceType, StickVector)
    }

    private final class Device {
        let handle: IOHIDDevice
        let layout: JoyConLayout
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
        var pressed: Set<Input> = []
        var stick = StickVector.zero
        var packetCounter: UInt8 = 0
        var lastModeRequest = Date.distantPast
        /// Last press, release or stick move beyond the dead zone.
        var lastActivity = Date()
        /// Back in simple mode so macOS can see it idle (see IdlePolicy).
        var asleep = false
        /// First byte of the last report: 0x30 full mode, 0x3F simple mode.
        var lastReportID: UInt8?
        var calibration: StickCalibration?
        var calibrationRequests = 0
        var lastCalibrationRequest = Date.distantPast

        init(handle: IOHIDDevice, layout: JoyConLayout) {
            self.handle = handle
            self.layout = layout
        }

        deinit { buffer.deallocate() }
    }

    private var idleTimer: Timer?
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var devices: [IOHIDDevice: Device] = [:]
    private let deadZone: (DeviceType) -> Int
    private let onEvent: (Event) -> Void

    init(deadZone: @escaping (DeviceType) -> Int, onEvent: @escaping (Event) -> Void) {
        self.deadZone = deadZone
        self.onEvent = onEvent
    }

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

    /// Idle Joy-Cons go back to simple mode: they report only on change, so
    /// macOS counts the idle time and disconnects them as it would without Telekin.
    private func sleepIdleDevices() {
        let now = Date()
        for device in devices.values where IdlePolicy.standard.shouldSleep(
            lastActivity: device.lastActivity, now: now, holdingInput: !device.pressed.isEmpty, asleep: device.asleep) {
            device.asleep = true
            send([0x03, 0x3F], to: device, what: "idle: simple mode")
        }
    }

    private func matched(_ handle: IOHIDDevice) {
        let productID = IOHIDDeviceGetProperty(handle, kIOHIDProductIDKey as CFString) as? Int ?? 0
        guard devices[handle] == nil, let layout = JoyConLayout.forProductID(productID) else { return }
        let device = Device(handle: handle, layout: layout)
        devices[handle] = device
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(handle, device.buffer, 64, { context, _, sender, _, _, report, length in
            guard let sender else { return }
            let hid = Unmanaged<JoyConHID>.fromOpaque(context!).takeUnretainedValue()
            let handle = Unmanaged<IOHIDDevice>.fromOpaque(sender).takeUnretainedValue()
            hid.received(Array(UnsafeBufferPointer(start: report, count: length)), from: handle)
        }, context)
        log("connected: \(layout.deviceType.name)")
        onEvent(.connected(layout.deviceType))
        requestFullMode(device)
        // macOS switches the Home LED on (when exactly is unknown, at least
        // around connecting); Bo wants it off. Repeated, since a send can get
        // lost and macOS may switch it on again right after connecting.
        if layout.side == .right {
            for delay in [0.3, 1.0, 5.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak device] in
                    guard let self, let device, devices[device.handle] === device else { return }
                    switchHomeLightOff(device)
                }
            }
        }
    }

    private func removed(_ handle: IOHIDDevice) {
        guard let device = devices.removeValue(forKey: handle) else { return }
        log("disconnected: \(device.layout.deviceType.name)")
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
        guard let sample = device.layout.decode(report, deadZonePercent: deadZone(type), previous: device.pressed,
                                                calibration: device.calibration ?? .nominal) else {
            // Simple mode 0x3F (or anything else): ask for full mode again, at most once a second.
            // A Joy-Con that went to sleep reports only on input, so this is its wake-up.
            if report.first == 0x3F, device.asleep || Date().timeIntervalSince(device.lastModeRequest) > 1 {
                if device.asleep { log("wake: full mode for \(type.name)") }
                device.asleep = false
                device.lastActivity = Date()
                requestFullMode(device)
            }
            return
        }
        // Subcommands can get lost; retry the calibration read a few times.
        if device.calibration == nil, device.calibrationRequests < 10,
           Date().timeIntervalSince(device.lastCalibrationRequest) > 0.5 {
            requestCalibration(device)
        }
        if sample.pressed != device.pressed || sample.stick != .zero {
            device.lastActivity = Date()
            device.asleep = false
        }
        // Release before press, so a stick moving from up to left never holds both.
        for input in device.layout.inputs where device.pressed.contains(input) && !sample.pressed.contains(input) {
            onEvent(.released(type, input))
        }
        for input in device.layout.inputs where sample.pressed.contains(input) && !device.pressed.contains(input) {
            onEvent(.pressed(type, input))
        }
        device.pressed = sample.pressed
        if sample.stick != device.stick {
            device.stick = sample.stick
            onEvent(.stick(type, sample.stick))
        }
    }

    /// Subcommand 0x03 (set input report mode) with 0x30 (standard full mode).
    private func requestFullMode(_ device: Device) {
        device.lastModeRequest = Date()
        send([0x03, 0x30], to: device, what: "full mode")
    }

    /// Subcommand 0x10 (SPI flash read) of the 9-byte factory stick calibration.
    private func requestCalibration(_ device: Device) {
        device.calibrationRequests += 1
        device.lastCalibrationRequest = Date()
        let address = StickCalibration.address(side: device.layout.side)
        send([0x10, UInt8(address & 0xFF), UInt8(address >> 8), 0x00, 0x00, 0x09], to: device, what: "calibration")
    }

    /// Subcommand 0x38 (Home LED) with brightness 0, as hid-nintendo builds it.
    private func switchHomeLightOff(_ device: Device) {
        send([0x38, 0x01, 0x00, 0x00, 0x11, 0x11], to: device, what: "Home LED off")
    }

    /// Output report 0x01: packet counter, neutral rumble, then the
    /// subcommand, as the Linux hid-nintendo driver builds it.
    private func send(_ subcommand: [UInt8], to device: Device, what: String) {
        let report: [UInt8] = [0x01, device.packetCounter, 0x00, 0x01, 0x40, 0x40, 0x00, 0x01, 0x40, 0x40] + subcommand
        device.packetCounter = (device.packetCounter + 1) & 0x0F
        let result = IOHIDDeviceSetReport(device.handle, kIOHIDReportTypeOutput, CFIndex(report[0]), report, report.count)
        log("\(what) requested for \(device.layout.deviceType.name): \(result == kIOReturnSuccess ? "ok" : String(format: "error 0x%08x", result))")
    }
}
