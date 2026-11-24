#!/bin/bash
# make probe-ui PROFILE=1: records a Time Profiler trace of the pointer probe's sweep.
# The probe app waits for the "go" file; xctrace attaches first. Hard limits everywhere, and the probe always quits.
# Usage: probe-profile.sh <probe .app> <log file> <trace output> [extra probe args...]
set -u
app=$(cd "$1" && pwd) log=$2 trace=$3
shift 3
go="$(dirname "$trace")/probe-go"
rm -rf "$trace" "$go"
quit() { pkill -f "$app/Contents/MacOS/Telekin" 2>/dev/null || true; }
trap quit EXIT

open -n --env CFFIXED_USER_HOME="$PWD/build/probe-home" --stdout "$log" --stderr "$log" "$app" \
  --args --pointer-probe --profile-go="$go" "$@"

# Wait (20 s) until the app waits for the go file, i.e. its window is up and the setup is checked.
for _ in $(seq 1 200); do grep -q "waiting for" "$log" 2>/dev/null && break; sleep 0.1; done
grep -q "waiting for" "$log" || { echo "probe-profile: the probe never reached the go file (setup invalid?)"; cat "$log"; exit 1; }
pid=$(pgrep -f "$app/Contents/MacOS/Telekin" | head -1)
[ -n "$pid" ] || { echo "probe-profile: probe process not found"; exit 1; }

# xctrace attaches and stops by itself after its time limit; a watchdog kills it 15 s later if it hangs.
xctrace record --template 'Time Profiler' --attach "$pid" --time-limit 25s --output "$trace" --no-prompt >build/xctrace.log 2>&1 &
xpid=$!
( sleep 45; kill -9 "$xpid" 2>/dev/null ) &
watchdog=$!
sleep 4          # the recording must run before the sweep starts
touch "$go"
# The probe ends itself after the sweep (RESULT line); wait for it at most 60 s.
for _ in $(seq 1 600); do grep -q "RESULT" "$log" 2>/dev/null && break; sleep 0.1; done
wait "$xpid" 2>/dev/null
kill "$watchdog" 2>/dev/null
cat "$log"
echo "trace: $trace (open it in Instruments; xctrace log: build/xctrace.log)"
grep -q "RESULT PASS" "$log"
