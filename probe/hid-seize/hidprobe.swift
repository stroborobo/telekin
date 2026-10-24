// Probe: what does a non-exclusive HID reader see when another process seizes a Joy-Con?
//   hidprobe reader SECONDS            reader A (as Telekin: IOHIDManager, kIOHIDOptionsTypeNone)
//   hidprobe seizer MODE HOLD [simple] seizer B; MODE = device | manager | kill (device seize, then wait to be killed)
import Foundation
import IOKit.hid

let start = Date()
func log(_ text: String) {
    FileHandle.standardOutput.write(String(format: "%7.3f  %@\n", Date().timeIntervalSince(start), text).data(using: .utf8)!)
}
func code(_ r: IOReturn) -> String { r == kIOReturnSuccess ? "ok" : String(format: "error 0x%08x", UInt32(bitPattern: r)) }

func setReport(_ device: IOHIDDevice, _ subcommand: [UInt8], counter: UInt8) -> IOReturn {
    let report: [UInt8] = [0x01, counter & 0x0F, 0x00, 0x01, 0x40, 0x40, 0x00, 0x01, 0x40, 0x40] + subcommand
    return IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(report[0]), report, report.count)
}

final class Reader {
    let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    var buffer = [UInt8](repeating: 0, count: 64)
    var counts: [UInt8: Int] = [:]
    var lastID: UInt8 = 0
    var counter: UInt8 = 0
    var lastFix = Date.distantPast
    var device: IOHIDDevice?
    var probeOK = true

    func run(seconds: Int) {
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x057E] as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, dev in
            Unmanaged<Reader>.fromOpaque(ctx!).takeUnretainedValue().matched(dev)
        }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, dev in
            log("A: REMOVAL callback")
        }, me)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        log("A: IOHIDManagerOpen \(code(IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))))")
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [self] _ in tick() }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(seconds)) { log("A: end"); exit(0) }
        CFRunLoopRun()
    }

    func matched(_ dev: IOHIDDevice) {
        let pid = IOHIDDeviceGetProperty(dev, kIOHIDProductIDKey as CFString) as? Int ?? 0
        log("A: MATCH callback pid=0x\(String(pid, radix: 16)) (new handle: \(device == nil ? "first" : (device == dev ? "same" : "different")))")
        device = dev
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(dev, &buffer, 64, { ctx, result, _, _, _, report, length in
            let a = Unmanaged<Reader>.fromOpaque(ctx!).takeUnretainedValue()
            if result != kIOReturnSuccess { log("A: report callback result \(code(result))") }
            a.received(report[0], length)
        }, me)
        IOHIDDeviceRegisterRemovalCallback(dev, { ctx, result, _ in log("A: device removal callback \(code(result))") }, me)
        log("A: SetReport full mode \(code(setReport(dev, [0x03, 0x30], counter: next())))")
    }

    func next() -> UInt8 { counter = (counter + 1) & 0x0F; return counter }

    func received(_ id: UInt8, _ length: Int) {
        counts[id, default: 0] += 1
        if id != lastID {
            log("A: first report id 0x\(String(id, radix: 16)) len \(length) (was 0x\(String(lastID, radix: 16)))")
            lastID = id
        }
        // As Telekin does: a report in the wrong mode asks for full mode again (at most once a second).
        if id == 0x3F, let dev = device, Date().timeIntervalSince(lastFix) > 1 {
            lastFix = Date()
            log("A: simple report seen, SetReport full mode \(code(setReport(dev, [0x03, 0x30], counter: next())))")
        }
    }

    func tick() {
        let summary = counts.sorted { $0.key < $1.key }.map { "0x\(String($0.key, radix: 16)):\($0.value)" }.joined(separator: " ")
        log("A: reports/s \(summary.isEmpty ? "none" : summary)")
        counts = [:]
        // Output path probe: a harmless subcommand (0x02, device info) once a second.
        if let dev = device {
            let result = setReport(dev, [0x02], counter: next())
            let ok = result == kIOReturnSuccess
            if !ok || !probeOK { log("A: SetReport probe (info) \(code(result))") }
            // The output path is back after a seize: ask for full mode right away.
            if ok && !probeOK { log("A: output path back, SetReport full mode \(code(setReport(dev, [0x03, 0x30], counter: next())))") }
            probeOK = ok
        }
    }
}

func seize(mode: String, hold: Double, simple: Bool) {
    let option = IOOptionBits(kIOHIDOptionsTypeSeizeDevice)
    let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(mode == "manager" ? kIOHIDOptionsTypeSeizeDevice : kIOHIDOptionsTypeNone))
    IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x057E] as CFDictionary)
    IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
    // Device-level modes leave the manager unopened: a device the manager opened non-seized would make
    // the later seize open a no-op.
    if mode == "manager" {
        log("B: IOHIDManagerOpen(seize) \(code(IOHIDManagerOpen(manager, option)))")
    } else {
        CFRunLoopRunInMode(.defaultMode, 0.3, false)
    }
    guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>, !devices.isEmpty else { log("B: no device"); exit(2) }
    for dev in devices {
        if mode != "manager" { log("B: IOHIDDeviceOpen(seize) \(code(IOHIDDeviceOpen(dev, option)))") }
        if simple { log("B: SetReport simple mode \(code(setReport(dev, [0x03, 0x3F], counter: 1)))") }
    }
    log("B: holding")
    if mode == "kill" { log("B: READY-TO-KILL") }
    CFRunLoopRunInMode(.defaultMode, hold, false)
    for dev in devices where mode != "manager" { log("B: IOHIDDeviceClose \(code(IOHIDDeviceClose(dev, option)))") }
    if mode == "manager" { log("B: IOHIDManagerClose \(code(IOHIDManagerClose(manager, 0)))") }
    log("B: exit")
}

func main() {
    let args = CommandLine.arguments
    switch args.count > 1 ? args[1] : "" {
    case "reader": Reader().run(seconds: Int(args[2]) ?? 30)
    case "seizer": seize(mode: args[2], hold: Double(args[3]) ?? 5, simple: args.count > 4 && args[4] == "simple")
    default: print("usage: hidprobe reader SECONDS | seizer device|manager|kill HOLD [simple]"); exit(1)
    }
}

main()
