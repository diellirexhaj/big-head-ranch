#!/usr/bin/env bash
# Stability run on the PACKAGED game: host + 3 bots that walk, drive, farm, shop, throw snowballs, clear
# wild land and shoot (--bot-work), for S seconds. One bot quits after 200 s and comes back.
# Memory of every instance is written down every 30 s; at the end error lines and the slowest pictures.
# usage: tools/qa_soak.sh [port] [seconds]     logs: logs/qa/soak_*.log, logs/qa/soak_mem.txt
P=${1:-24613}; S=${2:-620}
cd "$(dirname "$0")/.."
EXE="${EXE:-$(pwd)/builds/xmas/BigHeadRanch.exe}"
L="$(pwd -W)/logs/qa"; mkdir -p logs/qa
J=127.0.0.1:$P
MEM=logs/qa/soak_mem.txt; : > $MEM
PIDS=""
NAMES=""
go() { # go LOGNAME engine-args... (the game's own flags after --)
  local n=$1; shift
  "$EXE" --log-file "$L/$n.log" "$@" < /dev/null > "logs/qa/$n.out" 2>&1 &   # the console too: a crash prints there
  local bp=$!
  NAMES="$NAMES $n:$bp"
  sleep 0.5
  local wp; wp=$(cat /proc/$bp/winpid 2>/dev/null)
  if [ -n "$wp" ]; then PIDS="$PIDS,$wp"; echo "pid $wp = $n" >> $MEM; fi
}
sample() {
  powershell -NoProfile -Command "Get-Process -Id ${PIDS#,} -ErrorAction SilentlyContinue | ForEach-Object { '{0} pid {1} working-set {2} MB, committed {3} MB' -f (Get-Date -Format HH:mm:ss), \$_.Id, [int](\$_.WorkingSet64/1MB), [int](\$_.PagedMemorySize64/1MB) }" >> $MEM 2>/dev/null
}
T0=$(date +%s)
go soak_host --resolution 960x540 -- --host --port $P --new --nosave --bot --bot-work --name Host --window 0,40,960,540 --quit-after-sec $((S+25))
sleep 14
go soak_bot1 --resolution 480x270 -- --join $J --bot --bot-work --nosave --name Bot1 --low --window 960,40,480,270 --quit-after-sec $S
go soak_bot2 --resolution 480x270 -- --join $J --bot --bot-work --nosave --name Bot2 --low --window 1440,40,480,270 --quit-after-sec $S
go soak_bot3a --resolution 480x270 -- --join $J --bot --bot-work --nosave --name Bot3 --low --window 960,340,480,270 --quit-after-sec 200
BACK=0
while [ $(( $(date +%s) - T0 )) -lt $((S+45)) ]; do
  sleep 28
  sample
  if [ $BACK -eq 0 ] && [ $(( $(date +%s) - T0 )) -gt 250 ]; then
    BACK=1
    go soak_bot3b --resolution 480x270 -- --join $J --bot --bot-work --nosave --name Bot3 --low --window 960,340,480,270 --quit-after-sec $((S-270))
  fi
done
echo "=== how every copy ended (exit code 0 and a last log line 'quit-after reached' = clean)"
for nb in $NAMES; do
  wait ${nb#*:}; echo "${nb%%:*}: exit code $?, log ends: $(tail -1 logs/qa/${nb%%:*}.log | cut -c1-40), console ends: $(tail -1 logs/qa/${nb%%:*}.out | cut -c1-60)"
done
wait
echo "=== error lines per log"
for f in logs/qa/soak_*.log; do echo "$f: $(grep -cE 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f) errors, $(grep -c 'WARNING' $f) warnings, last line: $(tail -1 $f | cut -c1-60)"; done
echo "=== host: slowest picture per 10 s (ms), sorted, top 8"
grep -o "worst_frame=[0-9.]*" logs/qa/soak_host.log | cut -d= -f2 | sort -rn | head -8 | tr '\n' ' '; echo
echo "=== bots at work"
grep -h "\[botwork\]" logs/qa/soak_*.log | tail -8
