---
type: report
description: "Telekin 1.7.1: the highlighted area in a list drag is outlined all round, a drag that ends without a drop leaves no highlight behind, and the drop rule has one tested place."
created: 2026-11-30T16:25:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 507d595aa091f18287dafe407c335d36f43df39a
agent: claude/claude-sonnet-5-5
---

# Result

The four review findings of 1.7.0 are fixed; no spec change.

Follow-up run to `reports/2026-11-30 1620 telekin build - rows drag between an app and All Apps in the list.md`. `make test` passes (531 core tests, 29 shell tests), `make check` holds, `make app` builds (version 1.7.1). Not run: a real drag in the running app, `make probe-ui`.

| Finding | What changed | Evidence |
|---|---|---|
| 1 outline | Confirmed. The outline was a `.background`; in the `device-list-drag` snapshot its left and right edges showed only above and between the opaque full-width cards, and were gone beside them. Now the fill stays in the background and the outline is an `.overlay` with `allowsHitTesting(false)`. | Snapshot before: edges hidden beside the cards. After: the outline runs along both sides beside the cards. The snapshot canvas ends inside the area, so the bottom edge is not in the picture. |
| 2 one rule | `canDrop(_:onto:)` is the one rule; `ListArea.accepts` adds "the All Apps part takes nothing while the app leaves All Apps out" and replaces `takes(row:inScope:)`, which only tests used. `ScopeDrop` takes an `accepts` closure (bar item: `canDrop`; area: `accepts`). `droppedRow(payload:dragged:among:)` is the check of `only_its_own_row`; the delegate hands over the row it captured at drop time. | Tests: `aRowCanBeDroppedOnEveryScopeButItsOwn`, `theAreasAcceptARowByTheSameRuleAndNothingForAllAppsWhileItIsLeftOut`, `aDropActsOnlyOnTheRowThisDragCarriesWhileItStillExists`. |
| 3 `dragged` after a drag without a drop | `DeviceDetail` clears `dragged` and the highlight once the left mouse button is up (`NSEvent.pressedMouseButtons`, polled in a task while a drag is recorded, first after 400 ms). SwiftUI has no drag-end callback for `onDrag`. A drop in progress is not hurt: the delegate captured the row. | Not tried in the running app. |
| 4 two highlight states | One state, `DropHighlight` (bar item or list area); entering one replaces the other; the same end of drag clears it. | Not tried in the running app. |

# Spec proposals

None.

# Questions

None.

# Worth checking

- The end-of-drag detection assumes `NSEvent.pressedMouseButtons` still reports the left button as down while a drag session runs. If it did not, `dragged` would be cleared 400 ms into every drag and the drop would be refused (`validateDrop` needs it). Please try one drag on a row first.
- A drop on a scope bar item or a list area still clears `dragged` itself; the polling only covers drags that end elsewhere.
- Not tried by hand: all drags, Esc during a drag, the highlight after a cancelled drag.
