#if DEBUG
import AppKit
import SwiftUI
import TelekinCore

/// `--live-check` (debug builds; `make live-check` starts it from the probe bundle): checks the INSTALLED Telekin from
/// outside, the way the user would by hand. It opens Settings through the status item's menu (Accessibility),
/// finds the rows by their "Enabled" switches, checks the window title and the toolbar's "Add Mapping" button, measures
/// Telekin's CPU while the real cursor sweeps the rows (HID posts), and runs the cursor cases: after each, the cursor
/// shown over the rows must be the arrow. The shown cursor is read with `NSCursor.currentSystem`, which counts only
/// when its positive controls hold: the resize edge and the probe's own text view must NOT read as the arrow.
/// Never clicks (the rows have switches and delete buttons): menus open through Accessibility and close with Escape.
/// Reads only the settings file's date and size, never its content. Lines start with `LIVE <label>:`, the last is
/// `LIVE RESULT PASS` or `LIVE RESULT FAIL`. `--dry` does the checks that need no focus, window or cursor move.
@MainActor
enum LiveCheck {
    static let bundleID = "de.kbct.autoforge.telekin"
    nonisolated(unsafe) private static var label = "check"

    static func start(_ arguments: [String]) -> Bool {
        guard arguments.contains("--live-check") else { return false }
        let known = ["--live-check", "--label=", "--min-idle=", "--dry"]
        let unknown = arguments.dropFirst().filter { argument in !known.contains { argument == $0 || ($0.hasSuffix("=") && argument.hasPrefix($0)) } }
        guard unknown.isEmpty, let idle = HIDDriver.requiredIdle(arguments) else {
            print("LIVE check: unknown argument(s) \(unknown.joined(separator: " ")) or a --min-idle= outside 1 to 3600; LIVE RESULT FAIL")
            exit(2)
        }
        HIDDriver.idleNeeded = idle
        // Every Accessibility call waits 1 s at most (the default is 6 s), so a stalled answer can't eat the run.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
        label = arguments.first { $0.hasPrefix("--label=") }.map { String($0.dropFirst(8)) } ?? "check"
        // Hard limit: the cursor goes back and the probe ends, whatever hangs.
        DispatchQueue.global().asyncAfter(deadline: .now() + 90) {
            HIDDriver.restore()
            print("LIVE \(label): deadline of 90 s reached; LIVE RESULT FAIL")
            exit(1)
        }
        Task { @MainActor in
            let passed = arguments.contains("--dry") ? await dryRun() : await run()
            HIDDriver.restore()
            print("LIVE RESULT \(passed ? "PASS" : "FAIL")")
            exit(passed ? 0 : 1)
        }
        return true
    }

    nonisolated static func log(_ line: String) { print("LIVE \(label): \(line)") }

    // MARK: Pure parts (tested)

    /// The cursor cases count only when the source can tell cursors apart: the arrow over the rows at the start, and
    /// a reading other than the arrow at the resize edge (the positive control). Nil when valid, else why not.
    /// (The text area decides only whether case d2 had an I-beam to recover from; it is reported with d2.)
    nonisolated static func cursorSourceProblem(start: String, resizeEdge: String) -> String? {
        if start != "arrow" { return "the rows did not read as the arrow at the start (\(start))" }
        if ["arrow", "unknown", "not tried"].contains(resizeEdge) { return "the resize edge read as \(resizeEdge)" }
        return nil
    }

    /// `proc_pid_rusage` times are in Mach ticks, not nanoseconds (on Apple silicon one tick is 125/3 ns).
    nonisolated static func milliseconds(ticks: UInt64, numer: UInt32, denom: UInt32) -> Double {
        Double(ticks) * Double(numer) / Double(denom) / 1e6
    }

    // MARK: Readings

    /// User plus system CPU of a process, in milliseconds.
    nonisolated static func cpuMilliseconds(_ pid: pid_t) -> Double? {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
        }
        guard result == 0 else { return nil }
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        return milliseconds(ticks: info.ri_user_time + info.ri_system_time, numer: timebase.numer, denom: timebase.denom)
    }

    /// What identifies a cursor image: hot spot, size and a hash of its pixels.
    struct CursorPrint: Equatable {
        let hotSpot: CGPoint
        let size: CGSize
        let hash: UInt64
        init(_ cursor: NSCursor) {
            hotSpot = cursor.hotSpot
            size = cursor.image.size
            var value: UInt64 = 0xcbf2_9ce4_8422_2325
            for byte in cursor.image.tiffRepresentation ?? Data() { value = (value ^ UInt64(byte)) &* 0x100_0000_01b3 }
            hash = value
        }
    }

    static let arrow = CursorPrint(NSCursor.arrow)
    static let iBeam = CursorPrint(NSCursor.iBeam)

    /// The cursor on screen, whichever app set it.
    static func shownCursor() -> String {
        guard let cursor = NSCursor.currentSystem else { return "unknown" }
        let shown = CursorPrint(cursor)
        if shown == arrow { return "arrow" }
        if shown == iBeam { return "iBeam" }
        return "other(hot \(Int(shown.hotSpot.x)),\(Int(shown.hotSpot.y)) size \(Int(shown.size.width))x\(Int(shown.size.height)))"
    }

    /// Date and size of the user's real settings file (stat only; the content is never read). The probe runs with a
    /// throwaway home (`CFFIXED_USER_HOME`), so the real home comes from the user database.
    static func settingsStamp() -> String {
        guard let home = getpwuid(getuid())?.pointee.pw_dir else { return "unknown home" }
        let path = String(cString: home) + "/Library/Application Support/Telekin/settings.json"
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else { return "missing" }
        let date = (attributes[.modificationDate] as? Date).map { ISO8601DateFormatter().string(from: $0) } ?? "?"
        return "\(date) \(attributes[.size] as? Int ?? -1) bytes"
    }

    static func telekin() -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first { !$0.isTerminated }
    }

    static func describe(_ app: NSRunningApplication) -> String {
        let bundle = app.bundleURL.flatMap(Bundle.init(url:))
        let version = bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let binary = app.executableURL.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as? Date }
        return "pid \(app.processIdentifier), \(app.bundleURL?.path ?? "?"), version \(version), binary of \(binary.map { ISO8601DateFormatter().string(from: $0) } ?? "?")"
    }

    // MARK: Accessibility

    struct AXNode {
        let element: AXUIElement
        init(_ element: AXUIElement) { self.element = element }
        static func app(_ pid: pid_t) -> AXNode {
            let element = AXUIElementCreateApplication(pid)
            // A status item's menu keeps the press call waiting while it is open.
            AXUIElementSetMessagingTimeout(element, 1.5)
            return AXNode(element)
        }
        func value(_ name: String) -> CFTypeRef? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
        }
        func string(_ name: String) -> String { value(name) as? String ?? "" }
        func node(_ name: String) -> AXNode? {
            guard let value = value(name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            return AXNode(value as! AXUIElement)
        }
        var role: String { string(kAXRoleAttribute) }
        var subrole: String { string(kAXSubroleAttribute) }
        var title: String { string(kAXTitleAttribute) }
        var label: String { string(kAXDescriptionAttribute) }
        var named: String { title.isEmpty ? label : title }
        var children: [AXNode] { (value(kAXChildrenAttribute) as? [AXUIElement] ?? []).map(AXNode.init) }
        var windows: [AXNode] { (value(kAXWindowsAttribute) as? [AXUIElement] ?? []).map(AXNode.init) }
        var frame: CGRect? {
            guard let position = value(kAXPositionAttribute), let size = value(kAXSizeAttribute) else { return nil }
            var point = CGPoint.zero
            var extent = CGSize.zero
            guard AXValueGetValue(position as! AXValue, .cgPoint, &point), AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
            return CGRect(origin: point, size: extent)
        }
        @discardableResult func perform(_ action: String) -> AXError { AXUIElementPerformAction(element, action as CFString) }
        @discardableResult func set(_ name: String, _ value: CFTypeRef) -> AXError { AXUIElementSetAttributeValue(element, name as CFString, value) }
        /// Every descendant, depth first, at most `limit` and for at most `budget` seconds (an answer can stall).
        func descendants(limit: Int = 4000, budget: Double = 4) -> [AXNode] {
            var found: [AXNode] = []
            var stack = Array(children.reversed())
            let until = Date().addingTimeInterval(budget)
            while found.count < limit, Date() < until, let next = stack.popLast() {
                found.append(next)
                stack += next.children.reversed()
            }
            return found
        }
    }

    /// What the check needs from the Settings window, found through Accessibility (global coordinates, top left).
    struct Page {
        let frame: CGRect
        let title: String
        let hasAddButton: Bool
        /// One point per visible row, right of its switch.
        let rows: [CGPoint]
        let menuButtons: [AXNode]
        let sidebar: [AXNode]
    }

    nonisolated static func read(_ window: AXNode) -> Page? {
        guard let frame = window.frame else { return nil }
        let nodes = window.descendants()
        let toolbar = nodes.filter { $0.role == kAXToolbarRole }.flatMap { $0.descendants(limit: 200) }
        let switches = nodes.filter { $0.role == kAXCheckBoxRole && $0.named == "Enabled" }.compactMap(\.frame)
            .filter { $0.midY > frame.minY + 60 && $0.midY < frame.maxY - 10 }
            .sorted { $0.midY < $1.midY }
        let rows = switches.map { CGPoint(x: min($0.maxX + 120, frame.maxX - 30), y: $0.midY) }
        let top = (switches.first?.minY ?? 0) - 10
        let bottom = (switches.last?.maxY ?? 0) + 10
        let menus = nodes.filter { node in
            guard [kAXMenuButtonRole, kAXPopUpButtonRole].contains(node.role), let box = node.frame else { return false }
            return box.midY > top && box.midY < bottom && box.minX > (switches.first?.minX ?? frame.maxX) - 5
        }
        let sidebar = nodes.filter { $0.role == kAXOutlineRole || $0.role == kAXTableRole }.first.map { outline in
            outline.children.filter { $0.role == kAXRowRole }
        } ?? []
        return Page(frame: frame, title: window.title, hasAddButton: toolbar.contains { $0.named == "Add Mapping" },
                    rows: rows, menuButtons: menus, sidebar: sidebar)
    }

    nonisolated static func rowText(_ row: AXNode) -> String {
        row.descendants(limit: 30).compactMap { $0.role == kAXStaticTextRole ? $0.value(kAXValueAttribute) as? String : nil }.joined(separator: " ")
    }

    static func settingsWindow(_ app: AXNode) -> AXNode? { app.windows.first { $0.subrole == kAXStandardWindowSubrole } }

    /// Settings through the status item's menu, as the user opens it; an open window is taken as it is.
    static func openSettings(_ app: AXNode) async -> AXNode? {
        if let window = settingsWindow(app) { return window }
        guard let item = app.node(kAXExtrasMenuBarAttribute)?.children.first else {
            log("no status item found through Accessibility")
            return nil
        }
        item.perform(kAXPressAction)
        await pause(0.5)
        guard let entry = item.descendants(limit: 200).first(where: { $0.role == kAXMenuItemRole && $0.title.hasPrefix("Settings") }) else {
            log("the status item's menu has no Settings entry")
            await HIDDriver.keys([(53, true, []), (53, false, [])])
            return nil
        }
        entry.perform(kAXPressAction)
        for _ in 0..<50 {
            if let window = settingsWindow(app) { return window }
            await pause(0.1)
        }
        log("Settings did not open within 5 s")
        return nil
    }

    /// Telekin in front with its Settings window key: what a click on the window does. Telekin has no Dock icon and is
    /// not in the ⌘⇥ switcher, so this is also the way back after ⌘⇥.
    static func front(_ app: NSRunningApplication, _ ax: AXNode, _ window: AXNode) async -> Bool {
        for _ in 0..<30 {
            ax.set(kAXFrontmostAttribute, kCFBooleanTrue)
            window.set(kAXMainAttribute, kCFBooleanTrue)
            window.perform(kAXRaiseAction)
            await pause(0.1)
            let focused = ax.node(kAXFocusedWindowAttribute).map { CFEqual($0.element, window.element) } ?? false
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier && focused { return true }
        }
        log("Telekin did not come to the front with Settings key within 3 s (front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?"))")
        return false
    }

    /// The probe itself in front with its text window key, through Accessibility on its own process (on the main
    /// thread: such a call is answered on the calling thread).
    static func frontSelf(_ window: NSWindow) async -> Bool {
        let pid = getpid()
        for _ in 0..<20 {
            AXNode.app(pid).set(kAXFrontmostAttribute, kCFBooleanTrue)
            window.makeKeyAndOrderFront(nil)
            await pause(0.1)
            if NSApp.isActive && window.isKeyWindow { return true }
        }
        log("the probe did not come to the front within 2 s")
        return false
    }

    // MARK: Moves

    static func pause(_ seconds: Double) async { try? await Task.sleep(for: .milliseconds(Int(seconds * 1000))) }

    /// Moves the real cursor to a global point in `steps` moves 16 ms apart.
    static func glide(to target: CGPoint, steps: Int = 8) async {
        let from = HIDDriver.cursor
        for step in 1...steps {
            let t = CGFloat(step) / CGFloat(steps)
            HIDDriver.move(toGlobal: CGPoint(x: from.x + (target.x - from.x) * t, y: from.y + (target.y - from.y) * t))
            await pause(0.016)
        }
    }

    /// Nil, or why the check must stop (the user's input).
    static func interrupted() async -> String? {
        switch await HIDDriver.check() {
        case .none: return nil
        case let .realInput(why): return "real input: \(why)"
        case let .notArrived(why): return "move not arrived: \(why)"
        }
    }

    /// The cursor over a row after the pointer arrives from just above it.
    static func cursorOnRow(_ page: Page, _ index: Int) async -> String {
        let point = page.rows[min(index, page.rows.count - 1)]
        await glide(to: CGPoint(x: point.x, y: point.y - 8))
        await glide(to: point, steps: 3)
        await pause(0.3)
        return shownCursor()
    }

    // MARK: Run

    struct Outcome {
        var values: [(String, String)] = []
        var failures: [String] = []
        mutating func note(_ key: String, _ value: String) { values.append((key, value)); log("\(key): \(value)") }
        mutating func expect(_ key: String, _ value: String, _ wanted: String) {
            note(key, value)
            if value != wanted { failures.append("\(key) is \(value), not \(wanted)") }
        }
    }

    static func run() async -> Bool {
        guard AXIsProcessTrusted(), CGPreflightPostEventAccess() else {
            log("SETUP INVALID: needs Accessibility for TelekinProbe (Accessibility API \(AXIsProcessTrusted()), may post events \(CGPreflightPostEventAccess()))")
            return false
        }
        guard let idle = HIDDriver.idleSeconds(), idle >= HIDDriver.idleNeeded else {
            log("SETUP INVALID: needs \(Int(HIDDriver.idleNeeded)) s without input (have \(HIDDriver.idleSeconds().map { String(format: "%.0f", $0) } ?? "?"))")
            return false
        }
        guard !HIDDriver.screenLocked() else { log("SETUP INVALID: the screen is locked"); return false }
        guard let app = telekin() else { log("SETUP INVALID: Telekin is not running"); return false }
        log("Telekin \(describe(app))")
        let stampBefore = settingsStamp()
        log("settings file before: \(stampBefore)")
        let frontBefore = NSWorkspace.shared.frontmostApplication
        let ax = AXNode.app(app.processIdentifier)
        let wasOpen = settingsWindow(ax) != nil
        HIDDriver.begin()
        var outcome = Outcome()
        let textWindow = makeTextWindow()
        defer { textWindow.orderOut(nil) }

        func finish(_ reason: String?) async -> Bool {
            textWindow.orderOut(nil)
            if !wasOpen, let window = settingsWindow(ax) { window.node(kAXCloseButtonAttribute)?.perform(kAXPressAction) }
            if let before = frontBefore, before.processIdentifier != getpid() {
                await Task.detached { _ = AXNode.app(before.processIdentifier).set(kAXFrontmostAttribute, kCFBooleanTrue) }.value
            }
            HIDDriver.restore()
            let stampAfter = settingsStamp()
            log("settings file after: \(stampAfter)")
            if stampAfter != stampBefore { outcome.failures.append("the settings file changed (\(stampBefore) → \(stampAfter))") }
            if let reason { outcome.failures.append(reason) }
            let summary = outcome.values.map { "\($0.0)=\($0.1.replacingOccurrences(of: " ", with: "_"))" }.joined(separator: " ")
            log("SUMMARY \(summary) settings_unchanged=\(stampAfter == stampBefore)")
            for failure in outcome.failures { log("FAILED: \(failure)") }
            return outcome.failures.isEmpty
        }

        guard let window = await openSettings(ax) else { return await finish("Settings could not be opened") }
        guard await front(app, ax, window) else { return await finish("Settings did not become key") }
        await pause(0.5)
        guard var page = read(window) else { return await finish("the Settings window has no frame") }
        // SwiftUI builds its accessibility tree on demand: the first answers can be partial. Read until the row
        // count holds still for two reads in a row.
        func settled(_ first: Page) async -> Page {
            var last = first
            for _ in 0..<6 {
                await pause(0.5)
                let again = read(window) ?? last
                defer { last = again }
                if again.rows.count == last.rows.count && again.rows.count >= 2 { break }
            }
            return last
        }
        page = await settled(page)
        if page.rows.count < 2 {
            // Not a device page: the first sidebar entry other than General.
            log("sidebar: \(page.sidebar.map(rowText).joined(separator: " | "))")
            guard let device = page.sidebar.first(where: { !rowText($0).isEmpty && !rowText($0).contains("General") }) else { return await finish("no device page in the sidebar") }
            device.set(kAXSelectedAttribute, kCFBooleanTrue)
            await pause(0.8)
            page = await settled(read(window) ?? page)
        }
        log("window \(page.frame), \(page.rows.count) rows, \(page.menuButtons.count) row menus")
        guard page.rows.count >= 2 else { return await finish("fewer than 2 rows found") }
        outcome.expect("title_set", page.title.isEmpty ? "no" : "yes", "yes")
        outcome.note("title", page.title)
        outcome.expect("add_button", page.hasAddButton ? "yes" : "no", "yes")

        // The arrow over the rows at the start: the first source control.
        let start = await cursorOnRow(page, 1)
        outcome.note("start", start)
        if let why = await interrupted() { return await finish(why) }

        // CPU: 3 s with the cursor away from the window, then 10 s sweeping the rows.
        let away = CGPoint(x: page.frame.midX < (NSScreen.screens.first?.frame.midX ?? 0) ? (NSScreen.screens.first?.frame.maxX ?? 0) - 20 : 20,
                           y: page.frame.midY)
        await glide(to: away)
        await pause(0.5)
        let idleStart = cpuMilliseconds(app.processIdentifier) ?? 0
        await pause(3)
        let idleMs = (cpuMilliseconds(app.processIdentifier) ?? 0) - idleStart
        if let why = await interrupted() { return await finish(why) }
        // The same sweep for every build, in window coordinates: where the first 6 rows of these settings lie in a
        // 1000 × 520 window (measured on the fixed build). Rows can't anchor it: 1.5.0 exposes only 2 of its
        // "Enabled" switches to Accessibility, the last two.
        let top = page.frame.minY + 135
        let bottom = min(top + 180, page.frame.maxY - 20)
        let x = page.frame.minX + 375
        await glide(to: CGPoint(x: x, y: top))
        var moves = 0
        let sweepStart = cpuMilliseconds(app.processIdentifier) ?? 0
        let began = Date()
        while Date().timeIntervalSince(began) < 10 {
            let phase = (Date().timeIntervalSince(began).truncatingRemainder(dividingBy: 2)) / 2
            let t = phase < 0.5 ? phase * 2 : 2 - phase * 2
            HIDDriver.move(toGlobal: CGPoint(x: x, y: top + (bottom - top) * t))
            moves += 1
            await pause(0.016)
            if moves % 20 == 0, let why = await interrupted() { return await finish(why) }
        }
        let sweepSeconds = Date().timeIntervalSince(began)
        let sweepMs = (cpuMilliseconds(app.processIdentifier) ?? 0) - sweepStart
        outcome.note("cpu_idle_ms_per_s", String(format: "%.1f", idleMs / 3))
        outcome.note("cpu_sweep_ms_per_s", String(format: "%.1f", sweepMs / sweepSeconds))
        outcome.note("moves", "\(moves)")
        outcome.note("sweep", "\(Int(bottom - top)) pt from y \(Int(top)) at x \(Int(x))")
        outcome.note("cpu_ms_per_move", String(format: "%.2f", sweepMs / Double(max(moves, 1))))

        // Positive control 1 and case a: the resize edge, then back onto the rows.
        var edge = "not tried"
        for dx in [-1.0, 2.0, 4.0] {
            await glide(to: CGPoint(x: page.frame.maxX + dx, y: page.frame.midY), steps: 6)
            await pause(0.3)
            edge = shownCursor()
            if edge != "arrow" { break }
        }
        outcome.note("resize_edge", edge)
        outcome.expect("a_after_resize_edge", await cursorOnRow(page, 2), "arrow")
        if let why = await interrupted() { return await finish(why) }

        // Case b: a row's menu opened and closed with Escape.
        if let menu = page.menuButtons.first {
            menu.perform(kAXPressAction)
            await pause(0.6)
            let opened = ax.descendants(limit: 3000).contains { $0.role == kAXMenuRole }
            outcome.note("b_menu_opened", opened ? "yes" : "no")
            await HIDDriver.keys([(53, true, []), (53, false, [])])
            await pause(0.4)
            outcome.expect("b_after_menu", await cursorOnRow(page, 0), "arrow")
        } else {
            outcome.note("b_after_menu", "not run: no row menu found")
        }
        if let why = await interrupted() { return await finish(why) }

        // Case c stays manual: the recording sheet opens only for a connected device, and "+" adds a row.
        outcome.note("c_recording_sheet", "manual")

        // Case d: another app's text area. d1 with Settings key; then positive control 2 (the probe in front, its
        // text view must show the I-beam) and d2: Telekin back in front, the pointer straight onto the rows.
        textWindow.orderFrontRegardless()
        let text = globalCentre(of: textWindow)
        await glide(to: text)
        await pause(0.3)
        outcome.note("d1_over_text_settings_key", shownCursor())
        outcome.expect("d1_after_text", await cursorOnRow(page, 1), "arrow")
        if let why = await interrupted() { return await finish(why) }
        var textArea = "not run"
        if await frontSelf(textWindow) {
            textWindow.makeFirstResponder(textWindow.contentView.flatMap { ($0 as? NSScrollView)?.documentView })
            textWindow.invalidateCursorRects(for: textWindow.contentView?.subviews.first ?? textWindow.contentView!)
            await glide(to: CGPoint(x: text.x + 30, y: text.y + 10))
            await glide(to: text, steps: 4)
            await pause(0.3)
            textArea = shownCursor()
            outcome.note("text_area_probe_front", textArea)
            if textArea != "iBeam" {
                // What d2 needs is the screen showing a cursor another app set; if the text view's own cursor rect
                // didn't, the probe (in front) sets the I-beam itself.
                NSCursor.iBeam.set()
                await pause(0.2)
                textArea = shownCursor()
                outcome.note("text_area_ibeam_set_by_probe", textArea)
            }
            if textArea == "arrow" {
                outcome.note("d2_after_text_area", "not meaningful: no other cursor was shown before")
            } else if await front(app, ax, window) {
                outcome.expect("d2_after_text_area", await cursorOnRow(page, 2), "arrow")
            } else {
                outcome.failures.append("d2: Telekin did not come back to the front")
            }
        } else {
            outcome.failures.append("control 2: the probe did not come to the front")
        }
        textWindow.orderOut(nil)
        if let why = await interrupted() { return await finish(why) }

        // Case e and f: ⌘⇥ away (case f: the rows with Telekin not in front, report only), then back.
        _ = await front(app, ax, window)
        await HIDDriver.keys([(55, true, .maskCommand), (48, true, .maskCommand), (48, false, .maskCommand), (55, false, [])])
        await pause(0.8)
        let away2 = NSWorkspace.shared.frontmostApplication
        outcome.note("e_front_after_cmd_tab", away2?.localizedName ?? "?")
        if away2?.processIdentifier == app.processIdentifier { outcome.failures.append("e: ⌘⇥ left Telekin in front") }
        outcome.note("f_rows_telekin_not_front", await cursorOnRow(page, 0))
        if await front(app, ax, window) {
            outcome.expect("e_after_cmd_tab_back", await cursorOnRow(page, 1), "arrow")
        } else {
            outcome.failures.append("e: Telekin did not come back to the front")
        }
        if let why = await interrupted() { return await finish(why) }

        if let problem = cursorSourceProblem(start: start, resizeEdge: edge) {
            outcome.failures.append("CURSOR SOURCE INVALID: \(problem); the cursor cases say nothing")
        }
        return await finish(nil)
    }

    /// A small window of the probe with a text view, for case d; never key until `frontSelf`.
    static func makeTextWindow() -> NSWindow {
        let size = NSSize(width: 360, height: 220)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.title = "Live check text area"
        window.isReleasedWhenClosed = false
        let scroll = NSScrollView(frame: NSRect(origin: .zero, size: size))
        let text = NSTextView(frame: NSRect(origin: .zero, size: size))
        text.string = "The I-beam shows here while this window is key."
        scroll.documentView = text
        window.contentView = scroll
        if let area = NSScreen.screens.first?.visibleFrame {
            // Bottom left of the main screen: Settings opens centred, so they rarely overlap.
            window.setFrameOrigin(NSPoint(x: area.minX + 20, y: area.minY + 20))
        }
        return window
    }

    static func globalCentre(of window: NSWindow) -> CGPoint {
        let height = NSScreen.screens.first?.frame.height ?? 0
        let content = window.convertToScreen(window.contentLayoutRect)
        return CGPoint(x: content.midX, y: height - content.midY)
    }

    // MARK: Dry run

    /// What needs no focus, window or cursor move: grants, Telekin found, its status item and windows through
    /// Accessibility, the settings file's stamp, the CPU reading against getrusage, the cursor reading, and the page
    /// reading on an invisible window of the probe's own (sample data, the same SwiftUI view the app shows).
    static func dryRun() async -> Bool {
        var ok = true
        log("Accessibility API \(AXIsProcessTrusted()), may post events \(CGPreflightPostEventAccess())")
        ok = ok && AXIsProcessTrusted() && CGPreflightPostEventAccess()
        if let app = telekin() {
            log("Telekin \(describe(app))")
            let ax = AXNode.app(app.processIdentifier)
            let items = ax.node(kAXExtrasMenuBarAttribute)?.children ?? []
            log("status items \(items.count) (\(items.map(\.role).joined(separator: ","))), windows \(ax.windows.map { "\($0.subrole) \($0.title)" })")
            ok = ok && !items.isEmpty
            if let cpu = cpuMilliseconds(app.processIdentifier) { log("Telekin CPU so far \(String(format: "%.0f", cpu)) ms") }
        } else {
            log("Telekin is not running")
            ok = false
        }
        log("settings file: \(settingsStamp())")
        // CPU reading against getrusage, on the probe's own process after ~300 ms of work.
        let before = cpuMilliseconds(getpid()) ?? 0
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let selfBefore = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) * 1000 + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1000
        let until = Date().addingTimeInterval(0.3)
        var spin = 0.0
        while Date() < until { spin += sin(spin + 1) }
        getrusage(RUSAGE_SELF, &usage)
        let selfAfter = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) * 1000 + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1000
        let rusageMs = (cpuMilliseconds(getpid()) ?? 0) - before
        let reference = selfAfter - selfBefore
        log(String(format: "CPU control: proc_pid_rusage %.0f ms, getrusage %.0f ms (spin %.0f)", rusageMs, reference, spin.truncatingRemainder(dividingBy: 10)))
        ok = ok && reference > 200 && abs(rusageMs - reference) < reference * 0.2
        log("cursor shown now: \(shownCursor()); arrow \(arrow.size), iBeam \(iBeam.size), different \(arrow != iBeam)")
        // The page reading on the probe's own invisible window.
        let store = Store(previewing: Sample.state(Sample.populated, apps: []), runningApps: Sample.running, directory: Sample.directory)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 520),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.contentView = SettingsCursor.hostingView(SettingsView(store: store))
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderFrontRegardless()
        await pause(1)
        let pid = getpid()
        // On the main thread: an Accessibility call into the own process is answered on the calling thread, and from
        // a background thread SwiftUI then updated its views off the main thread and hung.
        let summary = await ownWindowSummary(pid)
        window.orderOut(nil)
        log("own window: \(summary)")
        ok = ok && summary.contains("add button true") && !summary.contains(" 0 rows") && !summary.contains(" 1 rows")
        return ok
    }
    static func ownWindowSummary(_ pid: pid_t) async -> String {
        let started = Date()
        let windows = AXNode.app(pid).windows
        log(String(format: "own windows %d after %.2f s", windows.count, Date().timeIntervalSince(started)))
        guard let own = windows.first(where: { $0.subrole == kAXStandardWindowSubrole }) else { return "no window found" }
        var page = read(own)
        for _ in 0..<3 where (page?.rows.count ?? 0) < 2 {
            await pause(0.5)
            page = read(own)
        }
        log(String(format: "own window read after %.2f s", Date().timeIntervalSince(started)))
        guard let page else { return "no frame" }
        return "title \"\(page.title)\", add button \(page.hasAddButton), \(page.rows.count) rows, \(page.menuButtons.count) row menus, sidebar \(page.sidebar.map(rowText))"
    }
}
#endif
