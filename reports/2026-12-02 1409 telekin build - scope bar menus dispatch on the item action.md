---
type: report
description: "No change a user notices: the scope bar's app context menu and + menu now act on the item's own action, not on a captured app or a position."
created: 2026-12-02T14:09:00+01:00
via: autoforge
project: telekin
operation: implement
spec-commit: 215f25ec23cfd4bf625a114cf1109700ad0330c3
agent: claude/claude-sonnet-5-5
---

# Result

Follow-up to `reports/2026-12-02 1347 telekin build - every menu is a Core value.md`, after its review (R11: a view adds no event of its own). App version 1.8.3 (the spec stays 1.8.2); 564 core and 29 shell tests, `make check` and `make app` pass.

- `ScopeBar` app context menu: the button acts on `item.action` (`.removeApp(id)`), looking the app up by bundle identifier in `apps`; it no longer calls `remove(app)` for a captured app.
- `ScopeBar.addMenu`: no `zip(menu.items, addable)`. Each item's `.add(bundleID)` action names the app; the view looks it up in `addable`, so a sort or filter in the Core cannot mismatch a title and an app.
- Tests (`AppMenuTests`, 2 new): every add item's bundle identifier maps back to the app whose name is its title, for two apps with the same name too; the context menu action carries the app it removes.
- Version `Info.plist`, README and `docs/DECISIONS.md` (review-fix entry, counts) updated. Not looked at on screen.

# Spec proposals

None.

# Questions

None.

# Worth checking

- Version 1.8.3 for the patch: the spec is still 1.8.2, as with 1.7.1/1.7.2 over spec 1.7.0; a later spec 1.8.3 would share the number.
