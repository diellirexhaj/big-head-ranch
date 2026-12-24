#!/usr/bin/env bash
# carint seat: a two-PC check with BOTH queue tickets taken at once (host first, the friend right behind it), so the
# friend never waits behind the whole queue while the host idles. Inside its slot the friend waits for the host's
# ready line, then joins.
#   bash tools/carint_duo.sh flow     the standard two-player flow test (full world)  -> logs/flow_host.out, flow_client.out
#   bash tools/carint_duo.sh carint   the cabin check in the yard: the friend joins late, sees the host's hands on
#                                     the turned wheel, rides along with the seat view -> logs/carint_host.log, carint_friend.log
cd "$(dirname "$0")/.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
P=24625
case "$1" in
  flow)
    HOUT=logs/flow_host.out; FOUT=logs/flow_client.out; READY="cars on the lane graph"
    HCMD=("$G" --path . --window 0,0,1280,720 -- --host --port $P --new --nosave --flow-test --name Host --quit-after-sec 900)
    FCMD="'$G' --path . --window 640,0,1280,720 -- --join 127.0.0.1:$P --flow-test --name Flow --nosave --quit-after-sec 480"
    ;;
  carint)
    HOUT=logs/carint_host.log; FOUT=logs/carint_friend.log; READY="[net] hosting"
    HCMD=("$G" --path . --window 0,0,1280,720 -- --host --port $P --new --nosave --yard --name Host --shot ext_carint_host --quit-after-sec 600)
    FCMD="'$G' --path . --window 640,0,1280,720 -- --join 127.0.0.1:$P --nosave --yard --name Friend --shot ext_carint_friend --quit-after-sec 300"
    ;;
  *) echo "usage: carint_duo.sh flow|carint"; exit 1;;
esac
rm -f "$HOUT" "$FOUT"
: > "$HOUT"
bash /e/rg-wt/gslot.sh cars "${HCMD[@]}" < /dev/null > "$HOUT" 2>&1 &
sleep 1
bash /e/rg-wt/gslot.sh cars bash -c "
  for i in \$(seq 1 450); do grep -a -q -F '$READY' '$HOUT' 2>/dev/null && break; sleep 2; done
  sleep 10
  $FCMD < /dev/null > '$FOUT' 2>&1"
echo "friend done $(date +%H:%M:%S)"
if [ "$1" = flow ]; then
  # the host has nothing left to do once the friend is through
  powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { \$_.Name -match 'Godot' -and \$_.CommandLine -match '--host --port $P' -and \$_.CommandLine -match 'flow-test' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force }" > /dev/null 2>&1
fi
wait
for f in "$HOUT" "$FOUT"; do
  echo "$f: $(grep -a -c -E 'SCRIPT ERROR|Parse Error|Failed to load' $f) script errors, $(grep -a -c -E '^ERROR|ERROR:' $f) ERROR lines"
done
grep -a -E "\[flow\] (DONE|FAIL)|\[carint\] (HOST (seated|END)|FRIEND)" "$HOUT" "$FOUT" | tail -12 | cut -c1-260
echo "duo done $(date +%H:%M:%S)"
