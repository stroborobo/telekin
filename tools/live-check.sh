#!/bin/bash
# make live-check: runs the probe bundle's --live-check (Sources/Telekin/UI/LiveCheck.swift) against the INSTALLED
# Telekin. INSTALL=1: once before, then `make install`, then once after, each with its own log.
# Usage: live-check.sh <probe .app> <log dir> [probe args...]
set -u
app=$(cd "$1" && pwd) dir=$2
shift 2

check() {
  local label=$1 log="$dir/live-check-$1.log"
  shift
  rm -f "$log"
  open -g -W -n --env CFFIXED_USER_HOME="$PWD/build/probe-home" --stdout "$log" --stderr "$log" "$app" \
    --args --live-check "--label=$label" "$@"
  cat "$log"
  grep -q "LIVE RESULT PASS" "$log"
}

if [ "${INSTALL:-}" != 1 ]; then
  check check "$@"
  exit
fi

# Built before the first check, so the install only copies. (`make -q` can't tell: swift build doesn't relink when
# only debug-build code changed, so the binary stays older than the sources.)
make app >/dev/null || { echo "live-check: make app failed; nothing checked or installed"; exit 1; }
check before "$@"
before=$?
# Stop before installing when the first check could not run as meant (the user's input, no grant, Telekin not running).
if grep -qE "SETUP INVALID|real input|deadline" "$dir/live-check-before.log"; then
  echo "live-check: the check before the install did not run through; not installed"
  exit 1
fi
# The build that was installed stays restorable: ditto it back to /Applications.
rm -rf "$dir/Telekin-before-install.app"
ditto /Applications/Telekin.app "$dir/Telekin-before-install.app" || { echo "live-check: could not keep a copy of the installed app; not installed"; exit 1; }
make install || { echo "live-check: make install failed"; exit 1; }
for _ in $(seq 1 50); do pgrep -f /Applications/Telekin.app/Contents/MacOS/Telekin >/dev/null && break; sleep 0.1; done
# The status item exists only once launching is done, and the check's own posts count as input to the idle gate.
sleep 8
check after "$@"
after=$?
echo "live-check: before $([ $before = 0 ] && echo PASS || echo FAIL), after $([ $after = 0 ] && echo PASS || echo FAIL)"
exit $after
