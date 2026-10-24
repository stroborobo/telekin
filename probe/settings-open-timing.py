"""Instruments a telekin checkout (path as argument) to time Settings opening.

With TELEKIN_PROBE=1 the app opens Settings, closes it, reopens it, three
times, then quits. Each opening logs "PROBE showSettings <ms>": from the call
until the window has been ordered front and drawn once.
Usage: python3 probe/settings-open-timing.py <checkout>
"""
import sys

path = sys.argv[1] + "/Sources/Telekin/AppDelegate.swift"
s = open(path).read()
s = s.replace("    private func showSettings() {\n", """    private func showSettings() {
        let t0 = CFAbsoluteTimeGetCurrent()
        defer {
            settingsWindow?.displayIfNeeded()
            log(String(format: "PROBE showSettings %.0f ms, title \(settingsWindow?.title ?? "-")", (CFAbsoluteTimeGetCurrent() - t0) * 1000))
        }
""", 1)
s = s.replace("        RunLoop.main.add(permissionTimer, forMode: .common)\n", """        RunLoop.main.add(permissionTimer, forMode: .common)
        if ProcessInfo.processInfo.environment["TELEKIN_PROBE"] != nil {
            for i in 0..<3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1 + Double(i) * 2) { [weak self] in self?.showSettings() }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2 + Double(i) * 2) { [weak self] in self?.settingsWindow?.close() }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { NSApp.terminate(nil) }
        }
""", 1)
open(path, "w").write(s)
