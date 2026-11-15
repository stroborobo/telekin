import CoreBluetooth
import Foundation

/// The battery of a Bluetooth LE gamepad that GameController doesn't know, from
/// the standard Battery Service (0x180F, Battery Level 0x2A19), where macOS's
/// own Bluetooth menu has it. Only gamepads macOS already connected: no scan.
/// The connection to the peripheral stays macOS's. Needs the Bluetooth
/// permission, which the first use asks for.
final class BluetoothBattery: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private static let service = CBUUID(string: "180F")
    private static let level = CBUUID(string: "2A19")

    private let onLevel: (_ name: String, _ percent: Int) -> Void
    private var central: CBCentralManager!
    private var wanted: Set<String> = []
    private var peripherals: [UUID: CBPeripheral] = [:]

    init(onLevel: @escaping (String, Int) -> Void) {
        self.onLevel = onLevel
        super.init()
        // The manager's creation is what asks for the permission.
        central = CBCentralManager(delegate: self, queue: .main)
    }

    /// The gamepad is matched to its peripheral by name: GameController's vendorName.
    func want(name: String) {
        wanted.insert(name)
        look()
    }

    func forget(name: String) {
        wanted.remove(name)
        for (id, peripheral) in peripherals where peripheral.name == name {
            central.cancelPeripheralConnection(peripheral)
            peripherals[id] = nil
        }
    }

    private func look() {
        guard central.state == .poweredOn else { return }
        for peripheral in central.retrieveConnectedPeripherals(withServices: [Self.service])
        where peripherals[peripheral.identifier] == nil && wanted.contains(peripheral.name ?? "") {
            peripherals[peripheral.identifier] = peripheral
            peripheral.delegate = self
            central.connect(peripheral)
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        log("bluetooth state \(central.state.rawValue), authorization \(CBCentralManager.authorization.rawValue)")
        look()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([Self.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        peripherals[peripheral.identifier] = nil
        log("bluetooth battery: connect failed: \(error?.localizedDescription ?? "no reason")")
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for service in peripheral.services ?? [] { peripheral.discoverCharacteristics([Self.level], for: service) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for characteristic in service.characteristics ?? [] where characteristic.uuid == Self.level {
            peripheral.readValue(for: characteristic)
            peripheral.setNotifyValue(true, for: characteristic)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == Self.level, let byte = characteristic.value?.first, let name = peripheral.name else { return }
        onLevel(name, Int(byte))
    }
}
