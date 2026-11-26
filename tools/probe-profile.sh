#!/bin/bash
# make probe-ui PROFILE=1: records a Time Profiler trace of the pointer probe's sweep.
# The probe app waits for the "go" file; xctrace attaches first. Hard limits everywhere, and the probe always quits.
# Usage: probe-profile.sh <probe .app> <log file> <trace output> [extra probe args...]
set -u
app=$(cd "$1" && pwd) log=$2 trace=$3
shift 3
go="$(dirname "$trace")/probe-go"
rm -rf "$trace" "$go"
# The id in the arguments tells this run's probe from a stale one (several can run: open -n).
id="probe-id=$$"
quit() { pkill -f -- "--$id" 2>/dev/null || true; }
trap quit EXIT

# PROBE_OPEN from the Makefile: plain `open` for FOCUS=1 (started with -g, the probe stayed inactive and its window never became key).
${PROBE_OPEN:-open -g} -n --env CFFIXED_USER_HOME="$PWD/build/probe-home" --stdout "$log" --stderr "$log" "$app" \
  --args --pointer-probe "--$id" --profile-go="$go" "$@"

# Time budget, worst case: 40 s until the probe waits (up to 30 s of it a --min-idle wait) + 4 s head start + 30 s for
# its result + 10 s to stop xctrace = 84 s, and the watchdog ends everything at 85 s. The probe's own part (idle
# sweep + 5 sweeps of one driver) is ~17 s.
# Wait (40 s) until the app waits for the go file, i.e. its window is up and the setup is checked. The exact line,
# because --min-idle prints a "waiting for" of its own before that.
ready="PROBE pointer: waiting for $go"
for _ in $(seq 1 400); do grep -qF "$ready" "$log" 2>/dev/null && break; sleep 0.1; done
grep -qF "$ready" "$log" || { echo "probe-profile: the probe never reached the go file (setup invalid?)"; cat "$log"; exit 1; }
pid=$(pgrep -f -- "--$id" | head -1)
[ -n "$pid" ] || { echo "probe-profile: probe process not found"; exit 1; }

xctrace record --template 'Time Profiler' --attach "$pid" --time-limit 45s --output "$trace" --no-prompt >build/xctrace.log 2>&1 &
xpid=$!
# A loop of short sleeps, so killing this subshell leaves no orphaned sleep behind.
( for _ in $(seq 1 850); do sleep 0.1; done; kill -9 "$xpid" 2>/dev/null; pkill -f -- "--$id" 2>/dev/null ) &
watchdog=$!
sleep 4          # the recording must run before the sweep starts
touch "$go"
# The probe ends itself after the sweep (RESULT line).
for _ in $(seq 1 300); do grep -q "RESULT" "$log" 2>/dev/null && break; sleep 0.1; done
# SIGINT makes xctrace stop and save the trace; it gets 10 s for that.
kill -INT "$xpid" 2>/dev/null
for _ in $(seq 1 100); do kill -0 "$xpid" 2>/dev/null || break; sleep 0.1; done
kill -9 "$xpid" 2>/dev/null
kill "$watchdog" 2>/dev/null
cat "$log"
echo "trace: $trace (open it in Instruments; xctrace log: build/xctrace.log)"
grep -q "RESULT PASS" "$log"
