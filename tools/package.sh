#!/usr/bin/env bash
# Export the Windows build and package BigHeadRanch_Full.zip, then smoke-test it from a clean folder.
# usage: tools/package.sh      (SMOKE_PORT=24613 tools/package.sh to smoke-test on another port)
set -e
cd "$(dirname "$0")/.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
OUT=builds/full
STAGE=builds/BigHeadRanch_Full
rm -rf "$OUT" "$STAGE" builds/BigHeadRanch_Full.zip
mkdir -p "$OUT" logs
"$G" --headless --path . --export-release "Windows Desktop" "$OUT/BigHeadRanch.exe" > logs/export.log 2>&1
if grep -qE "SCRIPT ERROR|Parse Error" logs/export.log; then echo "EXPORT HAD SCRIPT ERRORS"; exit 1; fi
mkdir -p "$STAGE"
cp "$OUT"/BigHeadRanch.exe "$OUT"/BigHeadRanch.pck "$OUT"/*.dll "$STAGE"/
echo 480 > "$STAGE/steam_appid.txt"
cp tools/HOW_TO_PLAY.txt "$STAGE/HOW_TO_PLAY.txt"
cp assets/audio/CREDITS.txt "$STAGE/CREDITS_AUDIO.txt"
# extras: hosting guide + the cinema film converter (the .bat writes into ../movies next to the game)
if [ -f docs/HOW_TO_HOST.md ]; then cp docs/HOW_TO_HOST.md "$STAGE/HOW_TO_HOST.txt"; fi
mkdir -p "$STAGE/tools" "$STAGE/docs" "$STAGE/movies"
if [ -f tools/convert_movie.bat ]; then cp tools/convert_movie.bat "$STAGE/tools/convert_movie.bat"; fi
if [ -f docs/MOVIES.md ]; then cp docs/MOVIES.md "$STAGE/docs/MOVIES.md"; fi
echo "Put your .ogv films for the cinema in this folder. Help: docs/MOVIES.md" > "$STAGE/movies/PUT_FILMS_HERE.txt"
(cd builds && powershell -NoProfile -Command "Compress-Archive -Path 'BigHeadRanch_Full' -DestinationPath 'BigHeadRanch_Full.zip' -Force")
ls -la builds/BigHeadRanch_Full.zip
# clean-folder smoke test: unzip to a fresh temp dir and run host for 15s
TEST=$(mktemp -d)
powershell -NoProfile -Command "Expand-Archive -Path 'builds/BigHeadRanch_Full.zip' -DestinationPath '$(cygpath -w "$TEST")' -Force"
LOG="$(pwd -W)/logs/zip_smoke.log"
# SMOKE_PORT=N: host the smoke test on another port (when other tests on this PC use the normal one)
PORTARG=""; if [ -n "$SMOKE_PORT" ]; then PORTARG="--port $SMOKE_PORT"; fi
(cd "$TEST/BigHeadRanch_Full" && timeout 150 ./BigHeadRanch.exe --log-file "$LOG" -- --host $PORTARG --new --nosave --quit-after-sec 70 > /dev/null 2>&1) || true
echo "smoke test: $(grep -cE 'SCRIPT ERROR|ERROR' logs/zip_smoke.log) errors; $(grep -c 'spawned player' logs/zip_smoke.log) player spawn(s)"
rm -rf "$TEST"
