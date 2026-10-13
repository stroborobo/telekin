---
type: standard
description: What holds where a spec is silent - an order for when rules and results conflict, and defaults such as strict input - so builders decide on their own and ask only real questions.
reviewed: true
tags:
  - meta
generated:
  by: claude/claude-opus-5-5
  at: 2026-10-11T19:53:39+02:00
---

# Spec defaults

Applies to every spec handed over to Autoforge; the handover script puts
this file into each snapshot (`spec/Spec defaults.md`), so a build sees
the version it was built with. A spec may override any of it explicitly.
Background: the first handover (diagram-page, 2026-10-11), where most
questions could have been answered with these rules.

## Binding levels

Levels say what happens when the build deviates, not how well a point
was checked: an event model is thought through, but only on the
abstract process level, so its decisions can land on any level.[^rev-b4]

- **fixed:** the purpose and yardstick, and technical principles Bo
  won't give up. Use it sparingly: a point is fixed only if the purpose
  is missed when it is built differently. Never deviate; if it can't be
  met, or gets much harder, ask back and name the conflict explicitly.
- **decided:** what was settled on purpose, wherever it came from.
  Unmarked points are decided. Deviate only when the order below says
  so, and visibly: in the result *and* as a question to the vault inbox,
  so the spec gets updated.[^rev-b9]
- **open:** what the spec doesn't settle, including mere suggestions.
  Decide and record it in the README under *Entscheidungen*.

In Allium, fixed points are listed by name in a `-- Fixed:` block in the
file header, beside Purpose and Yardstick (which are fixed anyway).
Allium doesn't accept custom annotations such as `@fixed`.[^rev2-b3] `@guidance`
stays what the language defines, non-normative advice, so it counts as
open; anything decided goes into the rule itself (`ensures` where it can
be expressed, otherwise a comment in the rule body before `@guidance`).
Allium's own tools read it that way: `propagate` generates no tests from
`@guidance`, `weed` doesn't check it against the code.[^rev2-b2]

## When rules and results conflict

Every point in a spec is either a **purpose** (the page is readable) or
a **means** to it (system font). A means that visibly breaks its purpose
loses. Order, first wins:

1. **Promises hold:** what the spec promises (correct output, keeping
   what it says it keeps, security) never breaks.
2. The purpose as a user expects it on first use: it looks right and
   does what it says.
3. The spec's decided rules.
4. Principles and advice.
5. Taste and consistency.

It applies to decided and open points; fixed points don't move. If this
order settles a question, decide it, build it and report it in the
result (`kind: result`); a deviation from a decided point also goes to
the vault inbox as a question. Example: diagrams drawn with a
font other than the one they were measured with, so arrows touch labels
→ level 2 beats a font choice; keep the measuring font.

## Choosing between options

When several options pass the order above, first wins:

1. **Don't build it** if nobody needs it now; record it as a non-goal or
   open point.
2. **Smallest scope** that meets the purpose; promise no more than the
   purpose needs.
3. **Reversible over irreversible:** be most careful with published
   formats, stored data and deletions.
4. **Loud over silent:** a failure the user sees beats one they don't.
5. **Checkable over prose** (below).
6. **Simple over clever.**
7. Taste and consistency.

## Checkable over prose

Whatever a tool can check (schema, table, state model, rule) is written in
a form a tool does check. Prose is for purpose, reasons, and what no tool
can check. Each fact lives in one place; everything else refers to it.[^rev4-b7]

## Ask only when

- the order above doesn't settle it (real taste, or two purposes
  against each other),
- the change can't be undone easily (data, published formats,
  deletions), or
- it touches a fixed point.

Ask in one batch, not one question at a time.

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
