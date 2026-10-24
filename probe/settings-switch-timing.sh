#!/bin/bash
# usage: runsw.sh WORKTREE SETTINGS [seconds]
TELEKIN_PROBE_MODE=switch TELEKIN_PROBE_SETTINGS=/private/tmp/claude-501/probe-settings/$2.json $1/build/Telekin.app/Contents/MacOS/Telekin > out-sw-$$.txt 2>&1 &
pid=$!
sleep ${3:-12}
kill $pid; wait $pid 2>/dev/null
grep "PROBE switch" out-sw-$$.txt | sed 's/.*PROBE switch to //'
rm out-sw-$$.txt
