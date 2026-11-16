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
        var batteryLevel: Int?
        init(controller: GCController, type: DeviceType) { self.controller = controller; self.type = type }
    }

    private var pads: [ObjectIdentifier: Pad] = [:]
    private let deadZone: (DeviceType) -> Int
    private let onEvent: (JoyConHID.Event) -> Void
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    /// Created when a gamepad without a GameController battery first connects, not before: the prompt for the
    /// Bluetooth permission then never shows to a setup with Joy-Cons only.
    private var bluetooth: BluetoothBattery?

    init(deadZone: @escaping (DeviceType) -> Int, onEvent: @escaping (JoyConHID.Event) -> Void) {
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
        guard controller.extendedGamepad != nil, !controller.productCategory.contains("Joy-Con") else { return nil }
        return DeviceType(name: controller.productCategory, family: .gamepad)
    }

    private func connected(_ controller: GCController) {
        guard pads[ObjectIdentifier(controller)] == nil, let type = type(of: controller),
              let gamepad = controller.extendedGamepad else { return }
        let pad = Pad(controller: controller, type: type)
        pads[ObjectIdentifier(controller)] = pad
        DeviceLabels.shared.register(Self.labels(of: controller))
        gamepad.valueChangedHandler = { [weak self, weak pad] gamepad, _ in
            guard let self, let pad else { return }
            update(pad, from: gamepad)
        }
        log("gamepad connected: \(type.name) (\(controller.vendorName ?? "no name"))")
        onEvent(.connected(type))
        readBattery(pad)
        // A battery GameController doesn't know (the Elite 2 gives level 0 with state unknown) comes through Bluetooth.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self, weak pad] in
            guard let self, let pad, pads[ObjectIdentifier(pad.controller)] === pad, pad.batteryLevel == nil,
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
        for id in pad.state.vectors.keys { onEvent(.stickOf(pad.type, id, .zero)) }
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

        let (state, events) = readGamepad(snapshot, state: pad.state, deadZonePercent: deadZone(pad.type))
        pad.state = state
        for event in events {
            switch event {
            case let .pressed(input): onEvent(.pressed(pad.type, input))
            case let .released(input): onEvent(.released(pad.type, input))
            case let .stickOf(id, vector): onEvent(.stickOf(pad.type, id, vector))
            }
        }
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
        guard pad.batteryLevel != level else { return }
        pad.batteryLevel = level
        onEvent(.batteryRead(pad.type, level: min(100, max(0, level))))
    }
}
