---
type: report
description: "Telekin 1.7.0: in an app's view a row can be dragged between the app's part of the list and the All Apps part, with the scope bar's rules and the area highlighted."
created: 2026-11-30T16:20:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 507d595aa091f18287dafe407c335d36f43df39a
agent: claude/claude-sonnet-5-5
---

# Result

In an app's view, a dimmed general row can be dragged onto the app's part of the list (copy) and one of the app's own rows onto the All Apps part (move).

Spec 1.7.0 (UI `row.drag.list_targets`, DD-32). `make test` passes (529 core tests, 29 shell tests), `make check` holds, `make app` builds (version 1.7.0). The preview `device: list drag` and snapshot `device-list-drag` render offscreen: the All Apps area is outlined, the app's item in the scope bar is not. Not run: the drop itself in the running app, `make probe-ui`.

| Part | What changed | Where |
|---|---|---|
| Areas | `ListArea` (app part, All Apps part): the scope each stands for, which rows it takes (the other part's), and that the All Apps part takes nothing while the app leaves All Apps out. Tested, with the drop defaults matching `dropCopies`. | `Model.swift`, `AppMappingTests` |
| Drop | `ScopeDrop` is the one drop delegate for scope bar items and areas (highlight binding, `enabled`); `DeviceDetail.dropRow` is the shared handler (only the dragged row, same events, conflict alert, ⌥/⌘). | `ScopeBar.swift`, `DevicePage.swift` |
| List | The app's hint and layers, and the All Apps header with the general rows, are two nested lazy stacks with the drop and the accent outline over the whole area; the Compatibility block lies between them and takes nothing. Nothing under All Apps' own view. | `LayerList.swift` |
| Preview | `list_drag` | `Previews.swift`, `Snapshots.swift` |
| Docs | `Info.plist` 1.7.0, README spec commit, DECISIONS entry. | |

# Spec proposals

None.

# Questions

None.

# Worth checking

- The highlight is its own state (`ListArea`), not a `ScopeTarget`: with the app's item as the target, the bar item would light up together with its area.
- The outline includes the top padding above the "All Apps" header, so it starts a little above the heading.
- Not tried by hand (Bo's test list): dropping a general row on the app's part, an own row on the All Apps part, the conflict alert, ⌥ and ⌘ during the drag (unverified in the spec too), the area with the switch off (takes nothing), and whether nested lazy stacks as drop targets behave on a long list.
