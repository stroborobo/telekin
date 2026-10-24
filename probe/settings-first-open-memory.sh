#!/bin/bash
# usage: memmode.sh MODE SETTINGS -> rss MB, footprint, idle cpu%
TELEKIN_PROBE_MODE=$1 TELEKIN_PROBE_SETTINGS=/private/tmp/claude-501/probe-settings/$2.json wt-p/build/Telekin.app/Contents/MacOS/Telekin > /dev/null 2>&1 &
pid=$!
sleep 10
rss=$(ps -o rss= -p $pid | awk '{printf "%.0f", $1/1024}')
fp=$(footprint -p $pid 2>/dev/null | grep -i "phys_footprint:" | head -1 | awk '{print $2 $3}')
cpu=$(top -l 3 -s 2 -pid $pid -stats cpu 2>/dev/null | grep -E "^[0-9]" | tail -1)
kill $pid; wait $pid 2>/dev/null
echo "$1 $2: rss ${rss} MB, footprint $fp, idle cpu ${cpu}%"
