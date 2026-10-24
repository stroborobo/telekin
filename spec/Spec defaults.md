---
type: standard
description: What holds where a spec handed to Autoforge is silent - the Decision rules plus where decisions and spec updates go, the Allium marking, and defaults such as strict input.
created: 2026-10-11
tags:
  - meta
generated: 2026-10-15T12:10:02+02:00
agent: claude/claude-opus-5-5
---

# Spec defaults

Applies to every spec handed over to Autoforge; the handover script puts
this file and [[Decision rules]] into each snapshot (`spec/`), so a
build sees the versions it was built with. A spec may override any of
it explicitly. Background: the first handover (diagram-page,
2026-10-11), where most questions could have been answered with these
rules; the Decision rules came out of the reviews of this
note.[^rev-b4][^rev-b9][^rev4-b7][^rev5-b3][^rev5-b5]

## Where things go

[[Decision rules]] say when to decide and what to report; here is where:

- **Result:** the report's `# Result`.
- **Required spec update** (deviation from a decided point): in the
  result *and* as a question to the vault inbox.
- **Decisions on open points:** in the project README under
  *Entscheidungen*.
- **Optional spec update:** in the README under *Entscheidungen*,
  marked "could adopt", and in the result.

## Binding levels in Allium

In Allium, fixed points are listed by name in a `-- Fixed:` block in the
file header, beside Purpose and Yardstick (which are fixed anyway).
Allium doesn't accept custom annotations such as `@fixed`.[^rev2-b3] `@guidance`
stays what the language defines, non-normative advice, so it counts as
open; anything decided goes into the rule itself (`ensures` where it can
be expressed, otherwise a comment in the rule body before `@guidance`).
Allium's own tools read it that way: `propagate` generates no tests from
`@guidance`, `weed` doesn't check it against the code.[^rev2-b2]

## Defaults

- **Strict input.** Input that agents write is checked strictly: a fixed list of
  fields, anything unknown or out of place is an **error** with location and,
  where possible, a suggestion ("`acent`: did you mean `accent`?"), not a
  warning. Agents often skip warnings, never an abort; a loud rule can be
  relaxed later, a silent one hardly tightened. Exception: a published format
  that others write (a protocol, a file format, device reports) stays open for
  extension; unknown fields are ignored and kept unless the format says
  otherwise.[^rev4-b12]
- **Invalid stays invalid.** Whatever must not occur is reported as
  broken and not processed further.
- **No half results.** On an error, write nothing rather than a partial
  output.
- **Offline first.** Output works without network unless the spec says
  otherwise.
- **How it's used decides the technique.** If the spec says how the
  result is used and delivered (command, library, Nix package), choose
  the technique after that, not before.


[^rev-b4]: [[2026-10-13 1443 Review Spec defaults Verbindlichkeit#^b4]]
[^rev-b9]: [[2026-10-13 1443 Review Spec defaults Verbindlichkeit#^b9]]
[^rev2-b3]: [[2026-10-13 1452 Review Spec defaults Allium-Markierung#^b3]]
[^rev2-b2]: [[2026-10-13 1452 Review Spec defaults Allium-Markierung#^b2]]
[^rev4-b7]: [[2026-10-13 1550 Review Spec defaults Checkable over prose#^b7]]
[^rev4-b12]: [[2026-10-13 1550 Review Spec defaults Checkable over prose#^b12]]
[^rev5-b3]: [[2026-10-14 1818 Spec Defaults kombinieren und Wertetabelle#^b3]]
[^rev5-b5]: [[2026-10-14 1818 Spec Defaults kombinieren und Wertetabelle#^b5]]
