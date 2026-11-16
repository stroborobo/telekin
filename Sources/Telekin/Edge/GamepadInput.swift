import Foundation
import GameController
import TelekinCore

/// Reads the extended gamepads macOS's GameController framework knows (Xbox,
/// PlayStation and others), also while another app is in front. It never
/// seizes a gamepad: a game gets the same input. A Joy-Con that
/// GameController also lists is skipped here, JoyConHID reads it as raw HID.
final class GamepadInput {
    private final class Pad {
        let controller: GCController
        let type: DeviceType
        /// What the Core remembers between samples.
        var state = GamepadState()
        init(controller: GCController, type: DeviceType) { self.controller = controller; self.type = type }
    }

    private var pads: [ObjectIdentifier: Pad] = [:]
    private let deadZone: (DeviceType) -> Int
    private let onEvent: (DeviceEvent) -> Void
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    /// Created when a gamepad without a GameController battery first connects, not before: the prompt for the
    /// Bluetooth permission then never shows to a setup with Joy-Cons only.
    private var bluetooth: BluetoothBattery?

    init(deadZone: @escaping (DeviceType) -> Int, onEvent: @escaping (DeviceEvent) -> Void) {
        self.deadZone = deadZone
        self.onEvent = onEvent
    }

    func start() {
        GCController.shouldMonitorBackgroundEvents = true
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
            if let controller = note.object as? GCController { self?.connected(controller) }
        })
        observers.append(center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] note in
            if let controller = note.object as? GCController { self?.disconnected(controller) }
        })
        GCController.controllers().forEach(connected)
        // How GameController's battery changes arrive is open in the spec: read on the regular tick.
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in self?.readBatteries() }
    }

    /// The gamepad's type, or nil for what Telekin doesn't read here.
    private func type(of controller: GCController) -> DeviceType? {
        guard controller.extendedGamepad != nil else { return nil }
        return DeviceType.gamepad(productCategory: controller.productCategory)
    }

    private func connected(_ controller: GCController) {
        guard pads[ObjectIdentifier(controller)] == nil, let type = type(of: controller),
              let gamepad = controller.extendedGamepad else { return }
        let pad = Pad(controller: controller, type: type)
        pads[ObjectIdentifier(controller)] = pad
        gamepad.valueChangedHandler = { [weak self, weak pad] gamepad, _ in
            guard let self, let pad else { return }
            update(pad, from: gamepad)
        }
        log("gamepad connected: \(type.name) (\(controller.vendorName ?? "no name"))")
        onEvent(.connected(type))
        onEvent(.described(type, InputLabels(Self.labels(of: controller))))
        readBattery(pad)
        // A battery GameController doesn't know (the Elite 2 gives level 0 with state unknown) comes through Bluetooth.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self, weak pad] in
            guard let self, let pad, pads[ObjectIdentifier(pad.controller)] === pad, pad.state.batteryLevel == nil,
                  let name = pad.controller.vendorName else { return }
            if bluetooth == nil {
                bluetooth = BluetoothBattery { [weak self] name, level in self?.bluetoothLevel(name, level) }
            }
            bluetooth?.want(name: name)
        }
    }

    private func disconnected(_ controller: GCController) {
        guard let pad = pads.removeValue(forKey: ObjectIdentifier(controller)) else { return }
        // A disconnect drops what is held and releases nothing: turning held inputs into releases would let a
        // modifier pressed shortly before it fire its tap (spec DeviceDisconnects).
        for id in pad.state.vectors.keys { onEvent(.stick(pad.type, id: id, .zero)) }
        if let name = controller.vendorName { bluetooth?.forget(name: name) }
        log("gamepad disconnected: \(pad.type.name)")
        onEvent(.disconnected(pad.type))
    }

    // MARK: input

    private func update(_ pad: Pad, from gamepad: GCExtendedGamepad) {
        var snapshot = GamepadSnapshot()
        snapshot.leftShoulder = gamepad.leftShoulder.isPressed
        snapshot.rightShoulder = gamepad.rightShoulder.isPressed
        snapshot.leftTrigger = gamepad.leftTrigger.isPressed
        snapshot.rightTrigger = gamepad.rightTrigger.isPressed
        snapshot.buttonA = gamepad.buttonA.isPressed
        snapshot.buttonB = gamepad.buttonB.isPressed
        snapshot.buttonX = gamepad.buttonX.isPressed
        snapshot.buttonY = gamepad.buttonY.isPressed
        snapshot.dpadUp = gamepad.dpad.up.isPressed
        snapshot.dpadLeft = gamepad.dpad.left.isPressed
        snapshot.dpadRight = gamepad.dpad.right.isPressed
        snapshot.dpadDown = gamepad.dpad.down.isPressed
        snapshot.buttonMenu = gamepad.buttonMenu.isPressed
        snapshot.buttonOptions = gamepad.buttonOptions?.isPressed ?? false
        snapshot.buttonHome = gamepad.buttonHome?.isPressed ?? false
        snapshot.leftThumbstickButton = gamepad.leftThumbstickButton?.isPressed ?? false
        snapshot.rightThumbstickButton = gamepad.rightThumbstickButton?.isPressed ?? false
        snapshot.leftStick = StickVector(x: Double(gamepad.leftThumbstick.xAxis.value), y: Double(gamepad.leftThumbstick.yAxis.value))
        snapshot.rightStick = StickVector(x: Double(gamepad.rightThumbstick.xAxis.value), y: Double(gamepad.rightThumbstick.yAxis.value))

        let (state, events) = readGamepad(snapshot, type: pad.type, state: pad.state, deadZonePercent: deadZone(pad.type))
        pad.state = state
        events.forEach(onEvent)
    }

    /// What GameController's generic extended gamepad (a software controller, not listed among the connected ones)
    /// calls its inputs: shown by a gamepad type that isn't connected and has no remembered description.
    static func genericLabels() -> InputLabels {
        InputLabels(labels(of: GCController.withExtendedGamepad()))
    }

    /// What the device calls its inputs: GameController's names and SF Symbols, by element key.
    private static func labels(of controller: GCController) -> [String: InputLabel] {
        var labels: [String: InputLabel] = [:]
        let profile = controller.physicalInputProfile
        for (key, button) in profile.buttons {
            labels[key] = InputLabel(name: button.localizedName ?? key, symbol: button.sfSymbolsName)
        }
        for (key, pad) in profile.dpads {
            for (suffix, button) in [("Up", pad.up), ("Down", pad.down), ("Left", pad.left), ("Right", pad.right)] {
                labels["\(key) \(suffix)"] = InputLabel(name: button.localizedName ?? "\(pad.localizedName ?? key) (\(suffix))",
                                                        symbol: button.sfSymbolsName)
            }
        }
        return labels
    }

    // MARK: battery

    private func readBatteries() { pads.values.forEach(readBattery) }

    private func readBattery(_ pad: Pad) {
        guard let battery = pad.controller.battery, battery.batteryState != .unknown else { return }
        report(Int((battery.batteryLevel * 100).rounded()), for: pad)
    }

    private func bluetoothLevel(_ name: String, _ level: Int) {
        guard let pad = pads.values.first(where: { $0.controller.vendorName == name }) else { return }
        report(level, for: pad)
    }

    private func report(_ level: Int, for pad: Pad) {
        guard let event = pad.state.readBattery(level, type: pad.type) else { return }
        onEvent(event)
    }
}
