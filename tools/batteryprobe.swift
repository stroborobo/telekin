// Battery probe: logs the battery byte of a Joy-Con's full reports (0x30/0x21)
// whenever it changes. macOS doesn't expose the Joy-Con's battery (no
// BatteryPercent in the IORegistry, unlike Apple's keyboard and trackpad).
// Byte 2, high nibble, per dekuNukem/Nintendo_Switch_Reverse_Engineering:
// 8 full, 6 medium, 4 low, 2 critical, 0 empty; bit 0x10 = charging.
// Simple mode 0x3F carries no battery. Sends nothing, opens the device
// non-exclusively, so it runs beside Telekin. Runs for `seconds` (arg 1, default 15).
import Foundation
import IOKit.hid

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "15") ?? 15
let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x057E] as CFDictionary)
IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))

var last: [String: String] = [:]
var buffers: [UnsafeMutablePointer<UInt8>] = []

let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
if devices.isEmpty { print("no Joy-Con connected"); exit(1) }
for device in devices {
    let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "?"
    print("found \(name)")
    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    buffers.append(buffer)
    let context = Unmanaged.passRetained(name as NSString).toOpaque()
    IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, { context, _, _, _, reportID, report, length in
        let name = Unmanaged<NSString>.fromOpaque(context!).takeUnretainedValue() as String
        let line: String
        switch reportID {
        case 0x30, 0x21:
            // IOKit may or may not include the report ID as byte 0; the timer byte follows it.
            let offset = report[0] == UInt8(reportID) ? 2 : 1
            let byte = report[offset]
            line = String(format: "report %02x len %d  id-included %@  battery byte %02x -> level %d, charging %@",
                          reportID, length, offset == 2 ? "yes" : "no", byte, Int(byte >> 5) * 2,
                          byte & 0x10 != 0 ? "yes" : "no")
        default:
            line = String(format: "report %02x len %d (no battery in this mode)", reportID, length)
        }
        if last[name] != line { last[name] = line; print("\(name): \(line)") }
    }, context)
}
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
RunLoop.main.run(until: Date().addingTimeInterval(seconds))
print("done")
