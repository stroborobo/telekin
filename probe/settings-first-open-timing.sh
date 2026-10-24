#!/bin/bash
# usage: runmode.sh MODE SETTINGS [seconds]
TELEKIN_PROBE_MODE=$1 TELEKIN_PROBE_SETTINGS=/private/tmp/claude-501/probe-settings/$2.json wt-p/build/Telekin.app/Contents/MacOS/Telekin > out-$1-$2-$$.txt 2>&1 &
pid=$!
sleep ${3:-6}
kill $pid; wait $pid 2>/dev/null
grep PROBE out-$1-$2-$$.txt | awk "{printf \"%s %s %s | \", \$4, \$5, \$6} END {print \"\"}"
rm out-$1-$2-$$.txt
