#!/usr/bin/env bash
# Trailer 2 - the beat-cut trailer - in one command, from a clean checkout:
#   tools/make_trailer2.sh            -> builds/trailer2/BigHeadRanch_Trailer2.mp4 (+ _phone.mp4),
#                                        shots/trailer/cuts_vs_beats.txt, shots/trailer/final_sheet_NN.png
#   tools/make_trailer2.sh --beats    -> first works the beat map out again from the mp3
#                                        (tools/trailer2_beats.py, needs: pip install librosa matplotlib)
#   PORT=24565 tools/make_trailer2.sh -> another network port for the hidden host game
# Steps: beat map (data/trailer2_beats.json, committed) + edit list (data/trailer2_shots.json) -> frame plan
# (tools/trailer2_edit.py plan) -> Godot Movie Maker films every take at a fixed 30 pictures a second, true
# 1920x1080 on the High preset (scripts/trailer2.gd, --shot trailer2) -> the editor finds the slate before every
# take, keeps the clean middle of each, cuts on the beat frames and lays the music under it -> checks.
# Needs python with numpy + pillow + imageio-ffmpeg (the ffmpeg it brings is used for everything).
# Movie Maker is not real time: about 10-20 minutes on a busy PC. Nothing here touches the real saves.
set -e
cd "$(dirname "$0")/.."
G=${G:-/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe}
PORT=${PORT:-24614}
OUT=builds/trailer2
mkdir -p "$OUT" logs shots/trailer
if [ "$1" = "--beats" ]; then
  python tools/trailer2_beats.py
fi
python tools/trailer2_edit.py plan
# Movie Maker records the size of the main viewport: render it at exactly 1920x1080 for this run only
# (a small window shows it scaled down; the project's own settings are not changed).
if [ -e override.cfg ]; then echo "override.cfg already exists - remove it first"; exit 1; fi
printf '[display]\n\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\nwindow/stretch/mode="viewport"\n\n[editor]\n\nmovie_writer/mjpeg_quality=0.92\n' > override.cfg
trap 'rm -f override.cfg' EXIT
rm -f "$OUT/raw.avi"
echo "recording (Movie Maker, this takes a while)..."
"$G" --path . --resolution 960x540 --write-movie "$PWD/$OUT/raw.avi" --fixed-fps 30 --log-file "$PWD/logs/trailer2.log" \
  -- --host --port "$PORT" --new --nosave --high --shot trailer2 < /dev/null > logs/trailer2.out 2>&1 || true
rm -f override.cfg
if grep -E "SCRIPT ERROR|ERROR|Parse Error|Failed to load" logs/trailer2.log; then
  echo "^^^ error lines in logs/trailer2.log"
fi
grep -E "Movie Maker|recording movie" logs/trailer2.log | head -2 || true
python tools/trailer2_edit.py cut "$OUT/raw.avi" logs/trailer2.log
python tools/trailer2_edit.py check "$OUT/BigHeadRanch_Trailer2.mp4"
python tools/trailer2_sheets.py "$OUT/BigHeadRanch_Trailer2.mp4" "$PWD/shots/trailer/final_sheet" --every 5 --cols 5 --rows 6 --width 384 --cuts logs/trailer2_plan.json
ls -la "$OUT"/BigHeadRanch_Trailer2*.mp4
