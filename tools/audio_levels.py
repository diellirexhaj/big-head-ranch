"""Sound levels by numbers, so the mix can be balanced without ears.

1) Files:   python tools/audio_levels.py assets/audio/sfx assets/audio/music [more files/folders]
   Per file: peak (dBFS), RMS of the loud part, loudness (BS.1770 K-weighted: loudest 0.4 s and
   whole file), length, number of clipped samples, how much of the energy is bass / harsh
   2-6 kHz / hiss, the first and last sample (a click when a sound starts or stops) and the
   jump at the loop seam (for loops: should be about 1 or less).

2) The real mix:   python tools/audio_levels.py --mix shots/mix.avi logs/mix.log
   Takes a movie recorded by the sound lab (see tools/sound_lab.gd, `--shot soundmix` with
   `--write-movie shots/mix.avi --fixed-fps 30`), cuts it into the lab's time slots
   (`[labmix] frame=N dur=S label=X` lines in the log) and prints how loud every sound really
   is at the speakers: after its volume, distance, bus and the master limiter.

Needs numpy, scipy, soundfile; --mix also needs ffmpeg (the imageio-ffmpeg package is enough).
Set MEASURE_JSON=out.json to also save the numbers."""
import json
import os
import re
import subprocess
import sys

import numpy as np
import soundfile as sf
from scipy import signal


def kweight(x, rate):
    """ITU-R BS.1770 K-weighting, coefficients recomputed for the sample rate."""
    f0, gain, q = 1681.974450955533, 3.999843853973347, 0.7071752369554196
    k = np.tan(np.pi * f0 / rate)
    vh = 10 ** (gain / 20.0)
    vb = vh ** 0.4996667741545416
    a0 = 1.0 + k / q + k * k
    b = np.array([(vh + vb * k / q + k * k) / a0, 2.0 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0])
    a = np.array([1.0, 2.0 * (k * k - 1.0) / a0, (1.0 - k / q + k * k) / a0])
    y = signal.lfilter(b, a, x, axis=0)
    f0, q = 38.13547087602444, 0.5003270373238773
    k = np.tan(np.pi * f0 / rate)
    a0 = 1.0 + k / q + k * k
    b = np.array([1.0, -2.0, 1.0])
    a = np.array([1.0, 2.0 * (k * k - 1.0) / a0, (1.0 - k / q + k * k) / a0])
    return signal.lfilter(b, a, y, axis=0)


def db(x):
    return 20 * np.log10(max(float(x), 1e-9))


def lufs(power):
    return -0.691 + 10 * np.log10(max(float(power), 1e-12))


def loudness(data, rate):
    """(loudest 0.4 s, whole clip with the usual gates) in LUFS. Mono counts as both speakers."""
    n, ch = data.shape
    if n == 0:
        return -99.0, -99.0
    kw = kweight(data, rate)
    p = (kw ** 2).sum(axis=1)
    if ch == 1:
        p = p * 2.0
    w = int(0.4 * rate)
    if n <= w:
        v = lufs(p.mean())
        return v, v
    c = np.cumsum(np.concatenate([[0.0], p]))
    mom = (c[w:] - c[:-w]) / w
    m_max = lufs(mom.max())
    blocks = mom[:: w // 4]
    lb = -0.691 + 10 * np.log10(np.maximum(blocks, 1e-12))
    g = blocks[lb > -70]
    if not g.size:
        return m_max, -99.0
    rel = lufs(g.mean()) - 10
    g2 = g[(-0.691 + 10 * np.log10(np.maximum(g, 1e-12))) > rel]
    return m_max, (lufs(g2.mean()) if g2.size else -99.0)


def measure(path):
    data, rate = sf.read(path, always_2d=True)
    ch = data.shape[1]
    mono = data.mean(axis=1)
    n = len(mono)
    out = {"sec": n / rate, "rate": rate, "ch": ch}
    out["peak"] = db(np.max(np.abs(data))) if n else -99
    out["clip"] = int(np.sum(np.abs(data) >= 0.999))
    win = max(1, rate // 50)
    frames = mono[: n // win * win].reshape(-1, win) if n >= win else mono.reshape(1, -1)
    rms_f = np.sqrt((frames ** 2).mean(axis=1))
    loud = rms_f[rms_f > 0.01]   # only the part above -40 dBFS, so short sounds are not under-rated
    out["rms"] = db(np.sqrt((loud ** 2).mean())) if loud.size else db(np.sqrt((mono ** 2).mean()))
    out["lufs_m"], out["lufs_i"] = loudness(data, rate)
    if n > 256:
        f, pxx = signal.welch(mono, rate, nperseg=min(4096, n))
        tot = pxx.sum() + 1e-20
        out["lo"] = float(pxx[f < 200].sum() / tot)
        out["harsh"] = float(pxx[(f >= 2000) & (f < 6000)].sum() / tot)
        out["hi"] = float(pxx[f >= 6000].sum() / tot)
    else:
        out["lo"] = out["harsh"] = out["hi"] = 0.0
    out["start"] = float(abs(mono[0])) if n else 0.0
    out["end"] = float(abs(mono[-1])) if n else 0.0
    out["seam_rel"] = 0.0
    if n > 8:
        typ = float(np.percentile(np.abs(np.diff(mono)), 99.5)) + 1e-9
        out["seam_rel"] = float(abs(mono[0] - mono[-1])) / typ
    return out


def files_mode(args):
    files = []
    for a in args:
        if os.path.isdir(a):
            for root, _, names in os.walk(a):
                files += [os.path.join(root, nm) for nm in sorted(names) if nm.lower().endswith((".ogg", ".wav", ".mp3", ".flac"))]
        else:
            files.append(a)
    res = {}
    print("%-44s %6s %6s %6s %6s %6s %5s %5s %5s %5s %6s %6s %7s" % (
        "file", "peak", "rms", "LUFSm", "LUFSi", "sec", "clip", "lo%", "2-6k", ">6k", "start", "end", "seamrel"))
    for f in files:
        try:
            m = measure(f)
            res[f.replace("\\", "/")] = m
            print("%-44s %6.1f %6.1f %6.1f %6.1f %6.2f %5d %5.0f %5.0f %5.0f %6.3f %6.3f %7.1f" % (
                os.path.basename(f)[-44:], m["peak"], m["rms"], m["lufs_m"], m["lufs_i"], m["sec"], m["clip"],
                m["lo"] * 100, m["harsh"] * 100, m["hi"] * 100, m["start"], m["end"], m["seam_rel"]))
        except Exception as e:  # noqa: BLE001
            print("%-44s ERROR %s" % (os.path.basename(f)[-44:], e))
    return res


def ffmpeg_exe():
    try:
        import imageio_ffmpeg
        return imageio_ffmpeg.get_ffmpeg_exe()
    except Exception:  # noqa: BLE001
        return "ffmpeg"


def mix_mode(movie, log, fps=30.0):
    wav = os.path.splitext(movie)[0] + "_audio.wav"
    subprocess.run([ffmpeg_exe(), "-y", "-loglevel", "error", "-i", movie, "-vn", "-acodec", "pcm_s16le", wav], check=True)
    data, rate = sf.read(wav, always_2d=True)
    slots = []
    first = None
    with open(log, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            m = re.match(r"\[labmix\] frame=(\d+) dur=([\d.]+) label=(\S+)", line)
            if m:
                slots.append((int(m.group(1)), float(m.group(2)), m.group(3)))
            m = re.match(r"\[labmix\] first_frame=(\d+)", line)
            if m:
                first = int(m.group(1))
    if first is None:
        first = 0
    res = {}
    total = len(data) / rate
    print("movie sound: %.1f s, %d Hz, peak %.1f dBFS, samples at full scale: %d" % (
        total, rate, db(np.max(np.abs(data))), int(np.sum(np.abs(data) >= 0.999))))
    print("%-34s %7s %6s %6s %6s %6s" % ("what", "at s", "peak", "rms", "LUFSm", "LUFSi"))
    for frame, dur, label in slots:
        t0 = (frame - first) / fps
        a = int(t0 * rate)
        b = min(len(data), int((t0 + dur) * rate))
        if a >= len(data) or b <= a:
            print("%-34s %7.1f  (after the end of the movie)" % (label, t0))
            continue
        seg = data[a:b]
        mono = seg.mean(axis=1)
        win = max(1, rate // 50)
        fr = mono[: len(mono) // win * win].reshape(-1, win)
        rms_f = np.sqrt((fr ** 2).mean(axis=1))
        loud = rms_f[rms_f > 0.003]
        rms = db(np.sqrt((loud ** 2).mean())) if loud.size else db(np.sqrt((mono ** 2).mean()))
        m_max, integ = loudness(seg, rate)
        res[label] = {"t": t0, "peak": db(np.max(np.abs(seg))), "rms": rms, "lufs_m": m_max, "lufs_i": integ}
        print("%-34s %7.1f %6.1f %6.1f %6.1f %6.1f" % (label, t0, res[label]["peak"], rms, m_max, integ))
    return res


def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        return
    if args[0] == "--mix":
        res = mix_mode(args[1], args[2], float(args[3]) if len(args) > 3 else 30.0)
    else:
        res = files_mode(args)
    if os.environ.get("MEASURE_JSON"):
        with open(os.environ["MEASURE_JSON"], "w", encoding="utf-8") as fh:
            json.dump(res, fh, indent=1)


if __name__ == "__main__":
    main()
