#!/bin/bash
# usage: runfollow.sh WORKTREE SETTINGS  (works on a fresh copy; the probe saves its edits)
cp /private/tmp/claude-501/probe-settings/orig-$2.json /private/tmp/claude-501/probe-settings/run-$$.json
rm -rf follow-$1-$2
TELEKIN_PROBE_MODE=follow TELEKIN_PROBE_PNG=/private/tmp/claude-501/follow-$1-$2 TELEKIN_PROBE_SETTINGS=/private/tmp/claude-501/probe-settings/run-$$.json $1/build/Telekin.app/Contents/MacOS/Telekin > out-f-$1.txt 2>&1 &
pid=$!; sleep 9; kill $pid; wait $pid 2>/dev/null
grep PROBE out-f-$1.txt | cut -c14-140 | sed 's/TelekinCore.Input(name: //g'; rm probe-settings/run-$$.json
