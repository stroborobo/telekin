---
type: standard
description: What holds where a spec is silent - an order for when rules and results conflict, and defaults such as strict input - so builders decide on their own and ask only real questions.
reviewed: false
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

- **required:** everything observable (input, output, errors, acceptance).
  Don't deviate; ask back if unclear.
- **open:** the how (technique, structure, libraries, values the spec
  doesn't give). Decide and record it in the README under
  *Entscheidungen*.
- **suggested:** marked suggestions. Deviate with a short reason in the README.

## When rules and results conflict

Every point in a spec is either a **purpose** (the page is readable) or
a **means** to it (system font). A means that visibly breaks its purpose
loses. Order, first wins:

1. Nothing breaks or gets lost: correct output, no data lost.
2. The purpose as a user expects it on first use: it looks right and
   does what it says.
3. The spec's fixed rules.
4. Principles and advice.
5. Taste and consistency.

If this order settles a question, decide it, build it and report it in
the result (`kind: result`); don't ask. Example: diagrams drawn with a
font other than the one they were measured with, so arrows touch labels
→ level 2 beats a font choice; keep the measuring font.

## Ask only when

- the order above doesn't settle it (real taste, or two purposes
  against each other),
- the change can't be undone easily (data, published formats,
  deletions), or
- it changes observable behaviour the spec describes.

Ask in one batch, not one question at a time.

## Defaults

- **Strict input.** Input that agents write is checked strictly: a fixed
  list of fields, anything unknown or out of place is an **error** with
  location and, where possible, a suggestion ("`acent`: did you mean
  `accent`?"), not a warning. Agents often skip warnings, never an
  abort; a loud rule can be relaxed later, a silent one hardly
  tightened.
- **No half results.** On an error, write nothing rather than a partial
  output.
- **Never scale beyond the natural size** of generated graphics; shrink
  to fit, scroll if needed.
- **Offline first.** Output works without network unless the spec says
  otherwise.
- **How it's used decides the technique.** If the spec says how the
  result is used and delivered (command, library, Nix package), choose
  the technique after that, not before.
