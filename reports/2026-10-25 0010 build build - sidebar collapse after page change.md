---
type: report
description: "The sidebar no longer collapses when dragged the divider after switching pages; before, it did."
created: 2026-10-25T00:10:00+02:00
via: autoforge
project: telekin
operation: implement
spec-commit: 6d61a1b (vault 8b1e75c)
agent: claude/claude-sonnet-5-5
---

# Result

The sidebar stays 200 pt and visible under a real divider drag, also after switching pages (commit `f20915e`, 172 tests green). Previous report: `2026-10-24 2305 build build - snapshot covers fixed sidebar.md`.

- **Cause:** `SidebarLock` set `canCollapse = false` once when the window appeared; SwiftUI sets it back to `true` at the first page change. Reproduced with a real drag (window-local NSEvents through the split view's tracking loop, `probe/sidebar-drag-probe.swift.txt`): at the start `canCollapse` false and a drag leaves 200 pt; after switching to General and back it is true and the drag hides the sidebar (`940,4(hidden),200(hidden)`). `setPosition(0)` in the earlier probe was not the same path and ran before any page change.
- **Fix:** `SidebarLock` observes `canCollapse` of the sidebar's split view item (KVO) and sets it back to false. After the fix `canCollapse` stays false after the page changes, and a drag left and a drag right leave 200 pt (min and max thickness stay 200 as well; the divider start offset was checked at 1 pt right of the sidebar, middle height; an earlier grid of offsets -4…+2 pt at three heights, before any page change, showed no collapse either).
- Control: the build before the lock (`0349b4c`) collapses under the same synthetic drag, so the method is valid.
- **Not checked:** the resize cursor over the divider (no way to read it headlessly); with min = max = 200 AppKit normally shows none.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Drag the divider once in the installed app, after switching a page and after closing and reopening Settings; also look at the cursor over the divider.
