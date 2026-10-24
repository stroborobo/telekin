"""Instruments a telekin checkout (path as argument) to log the Settings window title.

The permission prompt would open Settings at launch when the probe build has no
Accessibility grant, which the installed app does not do; the probe leaves that
out so the first opening comes from the probe's own call, like a menu click.
Every showSettings call logs the title at 0, 0.3 and 1 s.
With TELEKIN_PROBE=1: open Settings, log the title 0.5 s later, switch the
page to General from inside (as a sidebar click would), log again, close,
reopen, log again, then quit.
Usage: python3 probe/settings-title.py <checkout>
"""
import sys

root = sys.argv[1] + "/Sources/Telekin/"
s = open(root + "AppDelegate.swift").read()
s = s.replace("    private func showSettings() {\n", """    private func showSettings() {
        for t in [0.0, 0.3, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
                log("PROBE show+\\(t)s title: \\(self?.settingsWindow?.title ?? "-")")
            }
        }
""", 1)
s = s.replace("        RunLoop.main.add(permissionTimer, forMode: .common)\n", """        RunLoop.main.add(permissionTimer, forMode: .common)
        if ProcessInfo.processInfo.environment["TELEKIN_PROBE"] != nil {
            func at(_ t: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + t, execute: f) }
            func title(_ what: String) { log("PROBE title \\(what): \\(settingsWindow?.title ?? "-")") }
            at(1) { [weak self] in self?.showSettings(); title("at open") }
            at(1.5) { title("0.5 s after open") }
            at(3.5) { title("after switch to General") }
            at(4) { [weak self] in self?.settingsWindow?.close() }
            at(5) { [weak self] in self?.showSettings(); title("at reopen") }
            at(5.5) { title("0.5 s after reopen") }
            at(7) { NSApp.terminate(nil) }
        }
""", 1)
s = s.replace("if case .openSettings = action { self?.showSettings() }",
              'if case .openSettings = action, ProcessInfo.processInfo.environment["TELEKIN_PROBE"] == nil { self?.showSettings() }', 1)
open(root + "AppDelegate.swift", "w").write(s)
v = open(root + "SettingsView.swift").read()
v = v.replace("        .onReceive(store.settingsReopened)", """        .onAppear {
            if ProcessInfo.processInfo.environment["TELEKIN_PROBE"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { selection = .general }
            }
        }
        .onReceive(store.settingsReopened)""", 1)
open(root + "SettingsView.swift", "w").write(v)
