# Telekin working rules

Run rules live in `.claude/rules/autoforge.md`; this file holds the project's own.

- **Probes and experiments never read or write Bo's real settings file**
  (`~/Library/Application Support/Telekin/settings.json`). A probe instance saves
  its edits, and on 2026-10-24 the sidebar probes ran against the real `Store`.
  Every probe gets a copy of the file through `TELEKIN_PROBE_SETTINGS`;
  `probe/settings-first-open.py` makes that variable mandatory and aborts when
  it is missing or points into `~/Library/Application Support/Telekin/`. A new
  probe goes through that script, or carries the same two checks. The shipped
  app has no such override.
