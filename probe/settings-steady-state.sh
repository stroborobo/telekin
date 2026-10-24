#!/bin/bash
# runs "none" and "hidden" side by side for 3 minutes, top every 5 s
for m in none hidden; do
  TELEKIN_PROBE_MODE=$m TELEKIN_PROBE_SETTINGS=/private/tmp/claude-501/probe-settings/s12.json wt-p/build/Telekin.app/Contents/MacOS/Telekin > /dev/null 2>&1 &
  echo $! > pid-$m
done
sleep 15   # let the hidden build finish before sampling
for m in none hidden; do
  top -l 36 -s 5 -pid $(cat pid-$m) -stats pid,cpu,rsize,mem,idlew,power,threads > top-$m.txt 2>&1 &
done
wait %3 %4 2>/dev/null
sleep 185
for m in none hidden; do footprint -p $(cat pid-$m) 2>/dev/null | grep -i "phys_footprint:" | head -1 | sed "s/^/$m /" >> top-final.txt; ps -o rss=,time= -p $(cat pid-$m) | sed "s/^/$m ps rss(KB) cputime: /" >> top-final.txt; kill $(cat pid-$m); done
echo finished >> top-final.txt
