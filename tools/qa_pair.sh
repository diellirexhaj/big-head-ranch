#!/usr/bin/env bash
# Host + one friend (+ an optional late friend) on the PACKAGED game, each with its own test mode.
# usage: tools/qa_pair.sh PORT TAG HOST_SECONDS "host args" "friend args" ["late friend args" LATE_DELAY]
#   e.g. tools/qa_pair.sh 24614 flow 290 "--flow-test" "--flow-test"
#        tools/qa_pair.sh 24613 guns 200 "--shot ext_combat_guns_duo" "--shot ext_combat_guns_duo"
# logs: logs/qa/TAG_host.log, TAG_friend.log, TAG_late.log     EXE=path overrides the packaged game.
P=$1; TAG=$2; S=$3; HA=$4; FA=$5; LA=${6:-}; LD=${7:-60}
cd "$(dirname "$0")/.."
EXE="${EXE:-$(pwd)/builds/xmas/BigHeadRanch.exe}"
L="$(pwd -W)/logs/qa"; mkdir -p logs/qa
RES=${RES:-960x540}
"$EXE" --log-file "$L/${TAG}_host.log" --resolution $RES -- --host --port $P --new --nosave --name Host --window 0,40,${RES/x/,} --quit-after-sec $S $HA < /dev/null > /dev/null 2>&1 &
sleep 12
"$EXE" --log-file "$L/${TAG}_friend.log" --resolution $RES -- --join 127.0.0.1:$P --nosave --name Pal --window 960,40,${RES/x/,} --quit-after-sec $((S-10)) $FA < /dev/null > /dev/null 2>&1 &
if [ -n "$LA" ]; then
  sleep $LD
  "$EXE" --log-file "$L/${TAG}_late.log" --resolution $RES -- --join 127.0.0.1:$P --nosave --name Late --window 480,560,${RES/x/,} --quit-after-sec $((S-LD-20)) $LA < /dev/null > /dev/null 2>&1 &
fi
wait
for f in logs/qa/${TAG}_*.log; do echo "$f: $(grep -cE 'SCRIPT ERROR|ERROR|Parse Error|Failed to load' $f) errors, $(grep -c 'WARNING' $f) warnings"; done
