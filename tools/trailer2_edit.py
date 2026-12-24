"""Trailer 2 editor: turns the beat map + the edit list into frame numbers, and cuts the recording on them.

  python tools/trailer2_edit.py plan
      data/trailer2_beats.json + data/trailer2_shots.json -> logs/trailer2_plan.json (what scripts/trailer2.gd
      films: every take's length in frames and the frames of the beats inside it). Every cut is the film frame
      nearest to a beat of the music; the film starts on a beat, and a beat is 19.999 frames long at 30 fps,
      so all cuts land within a tenth of a frame of their beat.
  python tools/trailer2_edit.py cut RAW.avi RECORD.log
      finds the slate frame Godot shows before every take (pure magenta), checks the frame counts against the
      log, keeps only each take's clean middle, joins them in order, lays the music under it and writes
      builds/trailer2/BigHeadRanch_Trailer2.mp4 (+ _phone.mp4).
  python tools/trailer2_edit.py check FILM.mp4
      measures where the picture really changes in the finished film and writes
      shots/trailer/cuts_vs_beats.txt (every cut against the nearest beat, in frames).
"""
import json
import math
import os
import re
import subprocess
import sys

import imageio_ffmpeg
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BEATS = os.path.join(ROOT, "data", "trailer2_beats.json")
SHOTS = os.path.join(ROOT, "data", "trailer2_shots.json")
PLAN = os.path.join(ROOT, "logs", "trailer2_plan.json")
MP3 = os.path.join(ROOT, "assets", "audio", "music", "jingle_bells.mp3")
OUT_DIR = os.path.join(ROOT, "builds", "trailer2")
FPS = 30
FF = imageio_ffmpeg.get_ffmpeg_exe()


def load(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def rnd(x: float) -> int:
    return int(math.floor(x + 0.5))


def bar_of(bm, beat):
    best = None
    for b in bm["bars"]:
        if b["beat"] <= beat:
            best = b
    return best


def make_plan():
    bm = load(BEATS)
    ed = load(SHOTS)
    beats = bm["beats"]
    b0 = int(ed["start_beat"])
    t0 = beats[b0]

    def fr(b):
        return rnd((beats[b] - t0) * FPS)

    last_hit = bm["ending_hits"][-1]
    t_end = last_hit["t"] + float(ed["end_hold"])
    film_frames = rnd((t_end - t0) * FPS)
    shots = []
    b = b0
    errors = []
    for i, s in enumerate(ed["shots"]):
        start = fr(b)
        if s["beats"] > 0:
            e = b + int(s["beats"])
            end = fr(e)
        else:
            e = len(beats)
            end = film_frames
        inner = [fr(k) - start for k in range(b, min(e, len(beats))) if fr(k) < end]
        bar = bar_of(bm, b)
        label = bar["label"] if bar else "?"
        on = s.get("on", "")
        ok = label.startswith(on) or (on == "verse" and bar is not None and bar["section"].startswith("verse"))
        if on and not ok:
            errors.append("shot %d %s starts on beat %d = bar %s '%s', the list wants '%s'" % (i + 1, s["name"], b, bar["bar"] if bar else "?", label, s["on"]))
        cap = s.get("caption", "")
        cap_to = 0
        if cap:
            cap_to = min(end, fr(b + int(s.get("cap_beats", 2)))) - start
        shots.append({
            "i": i, "name": s["name"], "beat": b, "bar": bar["bar"] if bar else 0, "label": label,
            "film_start": start, "film_end": end, "frames": end - start,
            "music_t": round(beats[b], 4), "film_t": round((beats[b] - t0), 4),
            "beat_frames": inner,
            "lead": int(s.get("lead", ed["lead"])), "spare": int(s.get("spare", ed["spare"])),
            "caption": cap, "cap_to": cap_to, "cap_pos": s.get("cap_pos", ""),
        })
        b = e
    plan = {
        "fps": FPS, "start_beat": b0, "music_start": round(t0, 4), "music_end": round(t_end, 4),
        "film_frames": film_frames, "fade_in_frames": int(ed["fade_in_frames"]), "fade_out_frames": int(ed["fade_out_frames"]),
        "shots": shots,
    }
    if errors:
        for e in errors:
            print("PLAN ERROR:", e)
        sys.exit(1)
    os.makedirs(os.path.dirname(PLAN), exist_ok=True)
    with open(PLAN, "w", encoding="utf-8", newline="") as f:
        json.dump(plan, f, indent=1)
        f.write("\n")
    print("film: music %.3f s -> %.3f s = %d frames = %.2f s, %d shots, %d cuts" % (
        t0, t_end, film_frames, film_frames / FPS, len(shots), len(shots) - 1))
    print("  #  shot          beat bar  phrase                  film s  frames  caption")
    for s in shots:
        print("%3d  %-12s  %4d %3d  %-22s %7.3f  %5d   %s" % (s["i"] + 1, s["name"], s["beat"], s["bar"], s["label"][:22],
                                                          s["film_start"] / FPS, s["frames"], s["caption"]))
    return plan


def read_frames(path, w=48, h=27):
    """Every frame of a video, tiny, as a numpy array (n, h, w, 3)."""
    cmd = [FF, "-loglevel", "error", "-i", path, "-vf", "scale=%d:%d:flags=area" % (w, h), "-f", "rawvideo",
           "-pix_fmt", "rgb24", "-"]
    raw = subprocess.run(cmd, check=True, stdout=subprocess.PIPE).stdout
    n = len(raw) // (w * h * 3)
    return np.frombuffer(raw, dtype=np.uint8)[: n * w * h * 3].reshape(n, h, w, 3)


def find_slates(frames):
    f = frames.astype(np.float32)
    mean = f.mean(axis=(1, 2))
    sd = f.std(axis=(1, 2)).max(axis=1)
    hit = (mean[:, 0] > 200) & (mean[:, 1] < 60) & (mean[:, 2] > 200) & (sd < 25)
    return [int(i) for i in np.nonzero(hit)[0]]


def cut(raw, log_path):
    plan = load(PLAN)
    takes = []
    with open(log_path, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = re.search(r"\[take\] (\d+) (\S+) lead=(\d+) used=(\d+) spare=(\d+)", line)
            if m:
                takes.append({"i": int(m.group(1)), "name": m.group(2), "lead": int(m.group(3)),
                              "used": int(m.group(4)), "spare": int(m.group(5))})
    if [t["name"] for t in takes] != [s["name"] for s in plan["shots"]]:
        print("CUT ERROR: the recording log does not list the planned takes in order")
        print("  log :", [t["name"] for t in takes])
        return 1
    for t, s in zip(takes, plan["shots"]):
        if t["used"] != s["frames"]:
            print("CUT ERROR: take %s filmed %d frames, the plan wants %d" % (t["name"], t["used"], s["frames"]))
            return 1
    print("reading %s ..." % raw)
    frames = read_frames(raw)
    slates = find_slates(frames)
    print("recording: %d frames, %d slates found (want %d)" % (len(frames), len(slates), len(takes) + 1))
    if len(slates) != len(takes) + 1:
        print("CUT ERROR: slate count")
        print("  slates at", slates)
        return 1
    segs = []
    for k, t in enumerate(takes):
        want = 1 + t["lead"] + t["used"] + t["spare"]
        got = slates[k + 1] - slates[k]
        if got != want:
            print("CUT ERROR: take %s is %d frames long in the file, %d in the log" % (t["name"], got, want))
            return 1
        a = slates[k] + 1 + t["lead"]
        segs.append((a, a + t["used"] - 1))
    total = sum(b - a + 1 for a, b in segs)
    print("all %d takes line up frame for frame; film = %d frames (plan %d)" % (len(takes), total, plan["film_frames"]))
    if total != plan["film_frames"]:
        print("CUT ERROR: total")
        return 1
    with open(os.path.join(ROOT, "logs", "trailer2_segments.json"), "w", encoding="utf-8", newline="") as f:
        json.dump({"raw": raw, "segments": segs}, f)
    os.makedirs(OUT_DIR, exist_ok=True)
    out = os.path.join(OUT_DIR, "BigHeadRanch_Trailer2.mp4")
    phone = os.path.join(OUT_DIR, "BigHeadRanch_Trailer2_phone.mp4")
    sel = "+".join("between(n\\,%d\\,%d)" % (a, b) for a, b in segs)
    dur = total / FPS
    fi = plan["fade_in_frames"] / FPS
    fo = plan["fade_out_frames"] / FPS
    # 2.39:1 picture: the middle 1920x804 of every frame, even black bars of 138 rows above and below
    vf = ("select='%s',setpts=N/(%d*TB),crop=1920:804:0:138,pad=1920:1080:0:138:black,"
          "fade=t=in:st=0:d=%.4f,fade=t=out:st=%.4f:d=%.4f,format=yuv420p" % (sel, FPS, fi, dur - fo, fo))
    af = ("atrim=start=%.4f:duration=%.4f,asetpts=PTS-STARTPTS,afade=t=in:st=0:d=0.012,afade=t=out:st=%.4f:d=%.4f"
          % (plan["music_start"], dur, dur - fo, fo))
    script = os.path.join(ROOT, "logs", "trailer2_filter.txt")
    with open(script, "w", encoding="utf-8", newline="") as f:
        f.write("[0:v]%s[v];[1:a]%s[a]" % (vf, af))
    cmd = [FF, "-y", "-loglevel", "error", "-i", raw, "-i", MP3, "-filter_complex_script", script,
           "-map", "[v]", "-map", "[a]", "-r", str(FPS), "-c:v", "libx264", "-preset", "slow", "-crf", "16",
           "-profile:v", "high", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "256k", "-ar", "44100",
           "-movflags", "+faststart", "-t", "%.4f" % dur, out]
    print("encoding", out)
    subprocess.run(cmd, check=True)
    cmd = [FF, "-y", "-loglevel", "error", "-i", out, "-vf", "scale=1280:720:flags=lanczos", "-c:v", "libx264",
           "-preset", "slow", "-b:v", "3000k", "-maxrate", "3600k", "-bufsize", "6000k", "-pix_fmt", "yuv420p",
           "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", phone]
    subprocess.run(cmd, check=True)
    for p in (out, phone):
        info = subprocess.run([FF, "-i", p], stderr=subprocess.PIPE, text=True).stderr
        for line in info.splitlines():
            if "Duration" in line or "Stream" in line:
                print("  " + line.strip())
        print("  size %.1f MB" % (os.path.getsize(p) / 1e6))
    return 0


def check(film):
    """Where does the picture really change? Compare with the planned cuts and the beat map."""
    plan = load(PLAN)
    bm = load(BEATS)
    frames = read_frames(film, 96, 54).astype(np.float32)
    n = len(frames)
    # change between a frame and the one before it (mean absolute difference, 0..255)
    d = np.zeros(n)
    d[1:] = np.abs(frames[1:] - frames[:-1]).mean(axis=(1, 2, 3))
    planned = [s["film_start"] for s in plan["shots"][1:]]
    t0 = plan["music_start"]
    beats = [b - t0 for b in bm["beats"] if b >= t0 - 0.5]
    lines = []
    lines.append("Trailer 2 - every cut against the beat map (film %s, %d frames, %.2f s)" % (os.path.basename(film), n, n / FPS))
    lines.append("film starts at music %.4f s (beat %d); a beat is %.4f s = %.3f frames" % (t0, plan["start_beat"], bm["beat_period"], bm["beat_period"] * FPS))
    lines.append("planned cut = first frame of the new shot; 'measured' = frame where the picture changes most within +-3 frames")
    lines.append("")
    lines.append("  #  cut frame  film time   nearest beat  beat time   off (frames)  measured  change  shot / phrase")
    worst = 0.0
    worst_meas = 0
    for k, f in enumerate(planned):
        tf = f / FPS
        j = int(np.argmin([abs(b - tf) for b in beats]))
        off = (tf - beats[j]) * FPS
        worst = max(worst, abs(off))
        lo, hi = max(1, f - 3), min(n - 1, f + 3)
        m = lo + int(np.argmax(d[lo:hi + 1]))
        worst_meas = max(worst_meas, abs(m - f))
        s = plan["shots"][k + 1]
        lines.append("%3d  %6d    %7.3f s   beat %3d      %7.3f s   %+6.2f       %6d    %5.1f   %s <- \"%s\" (bar %d)" % (
            k + 1, f, tf, j + plan["start_beat"] - (1 if beats[0] < -0.25 else 0), beats[j], off, m, d[m], s["name"], s["label"], s["bar"]))
    # big picture changes that are not planned cuts (would be a pop or a glitch)
    base = np.median(d[1:])
    extra = []
    for i in range(2, n - 1):
        if d[i] > max(25.0, 6.0 * base) and d[i] >= d[i - 1] and d[i] >= d[i + 1] and all(abs(i - f) > 3 for f in planned):
            if i > plan["fade_in_frames"] and i < n - plan["fade_out_frames"]:
                extra.append((i, d[i]))
    lines.append("")
    lines.append("cuts: %d   worst planned cut-to-beat error: %.2f frames   worst measured-vs-planned: %d frames" % (len(planned), worst, worst_meas))
    lines.append("big picture jumps that are not cuts (pop-in / glitch check, change > %.1f): %s" % (
        max(25.0, 6.0 * base), "none" if not extra else ", ".join("frame %d (%.1f)" % e for e in extra)))
    out = os.path.join(ROOT, "shots", "trailer", "cuts_vs_beats.txt")
    with open(out, "w", encoding="utf-8", newline="") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    return 0


def takes_sheet(raw, log_path, out_prefix, every=4):
    """Quick look at a (partial) recording: the used frames of every take on contact sheets."""
    from PIL import Image, ImageDraw, ImageFont
    import tempfile
    takes = []
    with open(log_path, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = re.search(r"\[take\] (\d+) (\S+) lead=(\d+) used=(\d+) spare=(\d+)", line)
            if m:
                takes.append({"name": m.group(2), "lead": int(m.group(3)), "used": int(m.group(4)), "spare": int(m.group(5))})
    frames = read_frames(raw)
    slates = find_slates(frames)
    print("%d frames, %d slates, %d takes" % (len(frames), len(slates), len(takes)))
    picks = []
    for k, t in enumerate(takes):
        if k >= len(slates):
            break
        if k + 1 < len(slates):
            got = slates[k + 1] - slates[k]
            want = 1 + t["lead"] + t["used"] + t["spare"]
            print("  %-12s slate %5d  length %d (want %d) %s" % (t["name"], slates[k], got, want, "ok" if got == want else "MISMATCH"))
        a = slates[k] + 1 + t["lead"]
        for j in list(range(0, t["used"], every)) + [t["used"] - 1]:
            picks.append((a + j, "%s f%d" % (t["name"], j)))
    tmp = tempfile.mkdtemp(prefix="takes_", dir=os.path.join(ROOT, "logs"))
    sel = "+".join("eq(n\\,%d)" % n for n, _ in picks)
    with open(os.path.join(tmp, "f.txt"), "w", encoding="utf-8") as f:
        f.write("select='%s',scale=400:-2:flags=lanczos" % sel)
    subprocess.run([FF, "-y", "-loglevel", "error", "-i", raw, "-filter_script:v", os.path.join(tmp, "f.txt"),
                    "-fps_mode", "passthrough", os.path.join(tmp, "p_%05d.png")], check=True)
    files = sorted(x for x in os.listdir(tmp) if x.endswith(".png"))
    cols, rows = 6, 7
    try:
        font = ImageFont.truetype("C:/Windows/Fonts/consolab.ttf", 16)
    except OSError:
        font = ImageFont.load_default()
    page = 0
    for p0 in range(0, len(files), cols * rows):
        chunk = files[p0:p0 + cols * rows]
        with Image.open(os.path.join(tmp, chunk[0])) as im0:
            tw, th = im0.size
        sheet = Image.new("RGB", (cols * (tw + 4) + 4, rows * (th + 22) + 4), (24, 24, 28))
        d = ImageDraw.Draw(sheet)
        for i, fn in enumerate(chunk):
            with Image.open(os.path.join(tmp, fn)) as im:
                x = 4 + (i % cols) * (tw + 4)
                y = 4 + (i // cols) * (th + 22)
                sheet.paste(im.convert("RGB"), (x, y + 20))
            d.text((x + 2, y + 2), picks[p0 + i][1], fill=(255, 230, 150), font=font)
        page += 1
        sheet.save("%s_%02d.png" % (out_prefix, page))
        print("wrote %s_%02d.png" % (out_prefix, page))
    for fn in os.listdir(tmp):
        os.remove(os.path.join(tmp, fn))
    os.rmdir(tmp)
    return 0


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    if sys.argv[1] == "plan":
        make_plan()
        return 0
    if sys.argv[1] == "cut":
        return cut(sys.argv[2], sys.argv[3])
    if sys.argv[1] == "check":
        return check(sys.argv[2])
    if sys.argv[1] == "takes":
        return takes_sheet(sys.argv[2], sys.argv[3], sys.argv[4], int(sys.argv[5]) if len(sys.argv) > 5 else 4)
    print(__doc__)
    return 1


if __name__ == "__main__":
    sys.exit(main())
