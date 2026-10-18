// Raw HID probe, copied from experiments/joycon-f12 (see README.md).
// GameController drops R, ZR and the stick click of a single Joy-Con. This reads
// the Joy-Con's input reports through IOKit instead, without opening it
// exclusively, and logs every change of the button bytes.
// Pressing ZR toggles the Home LED with one subcommand. Nothing else is ever sent.

import Foundation
import IOKit.hid

let nintendoVendorID = 0x057E

/// Button bits of the standard full input report 0x30 (byte offset in the
/// report including its ID, bit mask), from community reverse engineering
/// (dekuNukem/Nintendo_Switch_Reverse_Engineering), not from Nintendo.
let fullReportButtons: [(name: String, byte: Int, mask: UInt8)] = [
    ("Y", 3, 0x01), ("X", 3, 0x02), ("B", 3, 0x04), ("A", 3, 0x08),
    ("SR", 3, 0x10), ("SL", 3, 0x20), ("R", 3, 0x40), ("ZR", 3, 0x80),
    ("Minus", 4, 0x01), ("Plus", 4, 0x02), ("R stick", 4, 0x04), ("L stick", 4, 0x08),
    ("Home", 4, 0x10), ("Capture", 4, 0x20),
    ("Down", 5, 0x01), ("Up", 5, 0x02), ("Right", 5, 0x04), ("Left", 5, 0x08),
    ("SR (L)", 5, 0x10), ("SL (L)", 5, 0x20), ("L", 5, 0x40), ("ZL", 5, 0x80),
]

let clock: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm:ss.SSS"
    return formatter
}()

func log(_ message: String) {
    print("\(clock.string(from: Date()))  \(message)")
}

func hex(_ bytes: ArraySlice<UInt8>) -> String {
    bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
}

/// Bytes that hold buttons (and the hat in simple mode), per report ID.
func buttonBytes(reportID: UInt32, _ report: [UInt8]) -> ArraySlice<UInt8> {
    switch reportID {
    case 0x30, 0x21: report.dropFirst(3).prefix(3)  // full report: bytes 3–5
    case 0x3F: report.dropFirst(1).prefix(3)        // simple HID mode: buttons + hat
    default: report.prefix(0)
    }
}

/// Output report 0x01 with neutral rumble data and subcommand 0x38 (set Home
/// LED) at a brightness of 0–15, byte for byte as the Linux kernel's
/// hid-nintendo driver builds it. Byte 1 is the packet counter.
func homeLightReport(brightness: UInt8, counter: UInt8) -> [UInt8] {
    [
        0x01, counter,
        0x00, 0x01, 0x40, 0x40, 0x00, 0x01, 0x40, 0x40,
        0x38, 0x01, brightness << 4, brightness << 4 | brightness, 0x11, 0x11,
    ]
}

var joyCon: IOHIDDevice?
var packetCounter: UInt8 = 0
/// Assumed on at start, since it was on whenever Bo looked.
var homeLightOn = true

func toggleHomeLight() {
    guard let device = joyCon else { return log("no Joy-Con to send to") }
    let report = homeLightReport(brightness: homeLightOn ? 0 : 15, counter: packetCounter)
    packetCounter = (packetCounter + 1) & 0x0F
    let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(report[0]), report, report.count)
    homeLightOn.toggle()
    log("Home LED \(homeLightOn ? "on" : "off") sent: \(result == kIOReturnSuccess ? "ok" : String(format: "error 0x%08x", result))")
}

var seenReportIDs = Set<UInt32>()
var reportCount = 0
var lastButtons: [UInt32: ArraySlice<UInt8>] = [:]

func main() {
    setvbuf(stdout, nil, _IOLBF, 0)

    let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: nintendoVendorID] as CFDictionary)

    IOHIDManagerRegisterDeviceMatchingCallback(manager, { _, _, _, device in
        let product = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "?"
        let productID = IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int ?? 0
        log("matched: \(product), product id 0x\(String(productID, radix: 16))")
        joyCon = device
    }, nil)

    IOHIDManagerRegisterInputReportCallback(manager, { _, _, _, _, reportID, report, length in
        reportCount += 1
        let bytes = Array(UnsafeBufferPointer(start: report, count: length))
        if seenReportIDs.insert(reportID).inserted {
            log("first report 0x\(String(reportID, radix: 16)), \(length) bytes: \(hex(bytes.prefix(16)))")
        }
        if reportID == 0x21 && !seenReportIDs.isEmpty && length > 14 {
            log(String(format: "subcommand reply: ack 0x%02x for subcommand 0x%02x", bytes[13], bytes[14]))
        }
        let buttons = buttonBytes(reportID: reportID, bytes)
        guard !buttons.isEmpty, buttons != lastButtons[reportID] else { return }
        // Slices keep the report's indices, so byte 3 is the same byte in both.
        let zrBefore = lastButtons[reportID].map { $0[3] & 0x80 != 0 } ?? false
        lastButtons[reportID] = buttons
        var line = "report 0x\(String(reportID, radix: 16)) buttons: \(hex(buttons))"
        if reportID == 0x30 || reportID == 0x21 {
            let pressed = fullReportButtons.filter { bytes[$0.byte] & $0.mask != 0 }.map(\.name)
            line += "  pressed: \(pressed.isEmpty ? "-" : pressed.joined(separator: ", "))"
        }
        log(line)
        if reportID == 0x30 && bytes[3] & 0x80 != 0 && !zrBefore {
            toggleHomeLight()
        }
    }, nil)

    IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)

    log("self-check: open: \(openResult == kIOReturnSuccess ? "ok" : String(format: "error 0x%08x", openResult)), "
        + "devices: \((IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.count ?? 0), "
        + "input monitoring: \(access == kIOHIDAccessTypeGranted ? "granted" : access == kIOHIDAccessTypeDenied ? "denied" : "unknown")")

    let statsInterval = 10.0
    Timer.scheduledTimer(withTimeInterval: statsInterval, repeats: true) { _ in
        log(String(format: "stats: %.1f reports/s", Double(reportCount) / statsInterval))
        reportCount = 0
    }

    RunLoop.main.run()
}

main()
