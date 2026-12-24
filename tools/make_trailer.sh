#!/usr/bin/env bash
# Record the Steam trailer with Godot's Movie Maker (scripted camera tour: scripts/trailer.gd),
# then mix in the music and encode an H.264 MP4 (ffmpeg from the imageio-ffmpeg Python package).
# usage: tools/make_trailer.sh            -> builds/trailer/BigHeadRanch_Trailer.mp4
set -e
cd "$(dirname "$0")/.."
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
FF=$(python -c "import imageio_ffmpeg;print(imageio_ffmpeg.get_ffmpeg_exe())")
OUT=builds/trailer
mkdir -p "$OUT" logs
rm -f "$OUT/raw.avi"
"$G" --path . --write-movie "$PWD/$OUT/raw.avi" --fixed-fps 30 --log-file "$PWD/logs/trailer.log" -- --host --new --shot trailer --nosave --window 0,0,1920,1080 < /dev/null > /dev/null 2>&1 || true
grep -E "SCRIPT ERROR" logs/trailer.log && echo "trailer script errors (see logs/trailer.log)"
DUR=$("$FF" -i "$OUT/raw.avi" 2>&1 | sed -n 's/.*Duration: \([0-9:.]*\).*/\1/p' | awk -F: '{print $1*3600+$2*60+$3}')
FADE=$(python -c "print(max(0.0, $DUR - 4.2))")
# the film starts on the trailer's first black frame (before it the game is still loading in);
# found with blackdetect, 2.05 s if that finds nothing
START=$("$FF" -i "$OUT/raw.avi" -t 6 -vf blackdetect=d=0.1:pix_th=0.10 -an -f null - 2>&1 | sed -n 's/.*black_start:\([0-9.]*\).*/\1/p' | head -1)
START=${START:-2.05}
echo "film starts at $START s"
"$FF" -y -loglevel error -ss "$START" -i "$OUT/raw.avi" -i assets/audio/music/jingle_bells.mp3 \
  -filter_complex "[0:a]volume=0.5[g];[1:a]volume=0.85,afade=t=in:d=0.8,afade=t=out:st=$FADE:d=2.5[m];[g][m]amix=inputs=2:duration=first:normalize=0[a]" \
  -map 0:v -map "[a]" -vf "scale=1920:1080:flags=lanczos,format=yuv420p" -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -r 30 -c:a aac -b:a 192k -movflags +faststart \
  "$OUT/BigHeadRanch_Trailer.mp4"
"$FF" -i "$OUT/BigHeadRanch_Trailer.mp4" 2>&1 | grep -E "Duration|Stream" || true
ls -la "$OUT/BigHeadRanch_Trailer.mp4"
