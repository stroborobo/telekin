import Foundation
import IOKit.hid
import TelekinCore

/// Reads Joy-Cons through raw HID: opened non-exclusively, needs no Input
/// Monitoring. Holds each one in the report mode its stick mode needs (see
/// ModeMachine) and turns its reports, full (0x30) or simple (0x3F), into
/// pressed/released inputs and stick positions.
final class JoyConHID {
    private final class Device {
        let handle: IOHIDDevice
        let layout: JoyConLayout
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
        /// The Core counts this Joy-Con's output reports and builds them.
        var output = JoyConOutput()
        /// What the Core remembers between reports.
        var state: JoyConDeviceState

        init(handle: IOHIDDevice, layout: JoyConLayout, stickMode: StickMode) {
            self.handle = handle
            self.layout = layout
            state = JoyConDeviceState(stickMode: stickMode, now: Date())
        }

        deinit {
            // The callback writes into `buffer`: it is removed before the memory goes.
            IOHIDDeviceRegisterInputReportCallback(handle, buffer, 64, nil, nil)
            buffer.deallocate()
        }
    }

    private var idleTimer: Timer?
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var devices: [IOHIDDevice: Device] = [:]
    private let deadZone: (DeviceType) -> Int
    private let stickMode: (DeviceType) -> StickMode
    private let onEvent: (DeviceEvent) -> Void
    private let onBattery: (BatteryEntry, DeviceType) -> Void

    /// `onBattery` gets what the battery log notes: a full report's battery state, or a disconnect.
    init(deadZone: @escaping (DeviceType) -> Int, stickMode: @escaping (DeviceType) -> StickMode,
         onBattery: @escaping (BatteryEntry, DeviceType) -> Void, onEvent: @escaping (DeviceEvent) -> Void) {
        self.deadZone = deadZone
        self.stickMode = stickMode
        self.onBattery = onBattery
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
            apply(device.state.machine.tick(now: now, holdingInput: !device.state.pressed.isEmpty), to: device)
        }
    }

    /// A game started or the last one quit (see GameWatcher).
    func gameChanged(_ running: Bool) {
        gameRunning = running
        log("game \(running ? "running: holding full mode" : "quit: usual report modes")")
        let now = Date()
        for device in devices.values { apply(device.state.machine.gameChanged(running, now: now), to: device) }
    }

    /// The stick mode of a device type changed in Settings: switch its
    /// connected Joy-Cons to the report mode that fits.
    func stickModeChanged(for type: DeviceType) {
        for device in devices.values where device.layout.deviceType == type {
            apply(device.state.machine.stickModeChanged(to: stickMode(type), now: Date()), to: device)
            // The request can get lost and the Joy-Con may stay silent: look again soon.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self, weak device] in
                guard let self, let device, devices[device.handle] === device else { return }
                apply(device.state.machine.tick(now: Date(), holdingInput: !device.state.pressed.isEmpty), to: device)
            }
        }
    }

    private func apply(_ commands: [ModeCommand], to device: Device) {
        for command in commands {
            switch command {
            case .requestFull:
                send(.fullMode, to: device, what: "full mode")
            case .requestSimple:
                send(.simpleMode, to: device, what: "simple mode")
            }
            // macOS and other apps switch the Home LED on around mode changes.
            scheduleHomeLightOff(device, after: [0.3])
        }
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
        if gameRunning { apply(device.state.machine.gameChanged(true, now: Date()), to: device) }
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
        send(.fullMode, to: device, what: "full mode")
        // macOS switches the Home LED on (when exactly is unknown, at least
        // around connecting); the app wants it off. Repeated, since a send can get
        // lost and macOS may switch it on again right after connecting.
        scheduleHomeLightOff(device, after: [0.3, 1.0, 5.0])
    }

    private func removed(_ handle: IOHIDDevice) {
        guard let device = devices.removeValue(forKey: handle) else { return }
        log("disconnected: \(device.layout.deviceType.name)")
        onBattery(.disconnected, device.layout.deviceType)
        // As the gamepad does: a stick held at the disconnect would otherwise keep moving the pointer.
        onEvent(.stick(device.layout.deviceType, id: DeviceEvent.joyConStickID, .zero))
        onEvent(.disconnected(device.layout.deviceType))
    }

    private func received(_ report: [UInt8], from handle: IOHIDDevice) {
        guard let device = devices[handle] else { return }
        let type = device.layout.deviceType
        let (state, result) = device.layout.handle(report: report, state: device.state,
                                                   deadZonePercent: deadZone(type), now: Date())
        device.state = state
        result.logs.forEach { log($0) }
        if let battery = result.battery { onBattery(.reading(battery), type) }
        apply(result.modeCommands, to: device)
        if result.requestCalibration { requestCalibration(device) }
        result.events.forEach(onEvent)
    }

    private func requestCalibration(_ device: Device) {
        send(.readCalibration(device.layout.side), to: device, what: "calibration")
    }

    private func switchHomeLightOff(_ device: Device) {
        send(.homeLightOff, to: device, what: "Home LED off")
    }

    /// The Core builds the output report; this writes it.
    private func send(_ subcommand: JoyConSubcommand, to device: Device, what: String) {
        let report = device.output.report(subcommand)
        let result = IOHIDDeviceSetReport(device.handle, kIOHIDReportTypeOutput, CFIndex(report[0]), report, report.count)
        log("\(what) requested for \(device.layout.deviceType.name): \(result == kIOReturnSuccess ? "ok" : String(format: "error 0x%08x", result))")
    }
}
