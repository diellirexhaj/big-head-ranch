#!/usr/bin/env bash
# One evening with friends, played by bots on this PC, on the PACKAGED game (builds/xmas):
# host starts a ranch (throwaway save folder), two friends join, one joins late, one quits and comes
# back, a friend with an older zip is turned away, the host quits (saves), hosts again (loads), a friend
# joins the loaded ranch. Then greps every log.
# usage: tools/qa_session.sh [port] [save-folder-name] [seconds]     logs: logs/qa/sA_*.log
P=${1:-24613}; SD=${2:-qafin1}; LEN=${3:-300}
cd "$(dirname "$0")/.."
EXE="$(pwd)/builds/xmas/BigHeadRanch.exe"
L="$(pwd -W)/logs/qa"; mkdir -p logs/qa
J=127.0.0.1:$P
go() { # go LOGNAME args-after-the-two-dashes...
  local n=$1; shift
  "$EXE" --log-file "$L/$n.log" --resolution 480x270 -- "$@" < /dev/null > /dev/null 2>&1 &
}
# ---- evening 1
go sA_host --host --port $P --bot --save-dir $SD --name Host --window 0,40,480,270 --quit-after-sec $((LEN+40))
sleep 14
go sA_bot1 --join $J --bot --nosave --name Bot1 --low --window 480,40,480,270 --quit-after-sec $((LEN))
go sA_bot2 --join $J --bot --nosave --name Bot2 --low --window 960,40,480,270 --quit-after-sec $((LEN))
sleep 6
go sA_quit1 --join $J --bot --nosave --name Quitter --low --window 1440,40,480,270 --quit-after-sec 45
sleep 50
go sA_late --join $J --bot --nosave --name Late --low --window 0,340,480,270 --quit-after-sec $((LEN-60))
sleep 20
go sA_quit2 --join $J --bot --nosave --name Quitter --low --window 1440,40,480,270 --quit-after-sec $((LEN-85))
sleep 10
go sA_oldzip --join $J --nosave --name OldZip --proto-mismatch-test --window 480,340,480,270 --quit-after-sec 25
wait
# ---- evening 2: the same ranch again
go sA_host2 --host --port $P --bot --save-dir $SD --name Host --window 0,40,480,270 --quit-after-sec 75
sleep 14
go sA_back --join $J --bot --nosave --name Bot1 --low --window 480,40,480,270 --quit-after-sec 50
wait
echo "=== error lines per log"
for f in logs/qa/sA_*.log; do echo "$f: $(grep -cE 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f) errors, $(grep -c 'WARNING' $f) warnings, $(grep -c 'spawned player' $f) spawns"; done
