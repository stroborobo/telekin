---
type: report
description: "The Settings sidebar can no longer be collapsed: no toggle in the toolbar, the divider stops at 180 pt, and the toggle action does nothing."
created: 2026-10-24T22:45:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: eb56171 (vault a72cb6b)
agent: claude/claude-sonnet-5-5
---

# Result

The Settings sidebar is always visible (UI.yaml `window.sidebar.collapsible: false`). Previous report: `2026-10-24 2210 build build - first scroll to the stick block.md`. Commit `be0a1eb` on main; 172 tests green.

Checked in the real window (app bundle, invisible probe window, `probe/sidebar-probe.swift.txt`), before and after:

| | before | after |
|---|---|---|
| Toolbar toggle | present (`toggleSidebar`) | gone; two toolbar items, the same on every page |
| Divider to 0 (`setPosition(0)`) | sidebar hidden | stays 180 pt |
| `toggleSidebar` action (what ⌃⌘S sends) | not handled | not handled, no change |
| Initial width | 200 pt | 200 pt |

- `NavigationSplitView(columnVisibility: .constant(.all))` plus `.toolbar(removing: .sidebarToggle)` was **not enough**: the divider still collapsed the sidebar (`canCollapse` stayed true on the split view item). SwiftUI has no API for that, so `SidebarLock` (small `NSViewRepresentable` in `SettingsView.swift`) sets `canCollapse = false` on the split view item one run loop pass after the view enters the window.
- `.navigationSplitViewColumnWidth` must stay the outermost modifier on the sidebar; placed before `.toolbar`/`.background` the sidebar came out 140 pt wide.
- The app is LSUIElement and has no View menu, so there is no menu command; ⌃⌘S reaches nothing.
- README says vault commit `a72cb6b` and has a decision line for this.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Not tried with a real mouse drag, only `setPosition(0)` on the divider (the same code path the drag uses); worth one real drag.
- `SidebarLock` relies on SwiftUI's `NavigationSplitView` being an `NSSplitViewController` on macOS 26; if a later macOS changes that, the divider may collapse the sidebar again (the probe shows it).
- No unit test: it is window chrome; the probe is the check.
