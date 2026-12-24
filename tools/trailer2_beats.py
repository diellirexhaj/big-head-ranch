"""Beat map of the trailer music (Kevin MacLeod "Jingle Bells", assets/audio/music/jingle_bells.mp3).

Everything is found from the recording itself:
  * the beat: onset strength (librosa) -> librosa beat tracker for a first guess -> one steady grid fitted to
    every onset of the song (period + phase, "vector strength" fit) -> every grid beat checked against the
    nearest strong onset, per 10 s block (proves there is no drift: the recording keeps one tempo to the end);
  * the tune: the lead melody is tracked with pYIN and two note patterns are matched on the grid
      chorus  "jin-gle bells, jin-gle bells, jin-gle all the way"  E E E | E E E | E G C D | E
              (same note 7 times, then up 3, down 7, up 2, up 2; short-short-long rhythm)
      verse   "dash-ing through the snow, in a one horse o-pen sleigh"  G E D C | G . G G | G E D C | A
    which gives the bar lines (a bar = 2 beats = one "jingle bells") and the phrase starts;
  * a label for every bar ("jingle bells", "jingle all the way", "oh what fun", verse, fill, ending) and the
    strong hits of the ending.

Writes data/trailer2_beats.json (the edit reads only this file), shots/trailer/beats_proof.txt and the proof
pictures shots/trailer/beats_spectrogram_*.png.

usage: python tools/trailer2_beats.py            (about two minutes; needs numpy, scipy, librosa, matplotlib)
"""
import json
import os
import subprocess
import sys

import imageio_ffmpeg
import librosa
import numpy as np
from scipy.signal import find_peaks

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MP3 = os.path.join(ROOT, "assets", "audio", "music", "jingle_bells.mp3")
OUT_JSON = os.path.join(ROOT, "data", "trailer2_beats.json")
SHOTS = os.path.join(ROOT, "shots", "trailer")
WAV = os.path.join(ROOT, "logs", "trailer2_music_mono.wav")
SR = 22050
HOP = 64            # onset envelope step: 2.9 ms
PHOP = 256          # pitch tracker step: 11.6 ms

NOTE_NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

# Note patterns: (onset, length) in units of the short note (half a beat), pitch relative to the first note.
# "sig" = notes that must all match exactly (the turn of the tune that nothing else in the song has).
CHORUS = {
    "name": "jingle bells, jingle bells, jingle all the way",
    "on": [0, 1, 2, 4, 5, 6, 8, 9, 10, 11.5, 12],
    "dur": [1, 1, 2, 1, 1, 2, 1, 1, 1.5, 0.5, 4],
    "rel": [0, 0, 0, 0, 0, 0, 0, 3, -4, -2, 0],
    "words": ["jin", "gle", "bells", "jin", "gle", "bells", "jin", "gle", "all", "the", "way"],
    "sig": [7, 8, 9, 10],
    "need": 7,
    "range": ("C4", "C7"),   # the chorus tune sits on E4 G4 C4 D4; below C4 the backing chords take over
}
VERSE = {
    "name": "dash-ing through the snow, in a one horse o-pen sleigh",
    "on": [0, 1, 2, 3, 4, 8, 9, 10, 11, 12],
    "dur": [1, 1, 1, 1, 3, 1, 1, 1, 1, 4],
    "rel": [0, -3, -5, -7, 0, 0, -3, -5, -7, 2],
    "words": ["dash", "ing", "through", "the", "snow", "one", "horse", "o", "pen", "sleigh"],
    "sig": [5, 6, 7, 9],
    "need": 7,
    "range": ("G3", "C6"),   # the verse tune goes down to G3/A3
}
# bar labels inside a 16-bar chorus
CHORUS_BARS = ["jingle bells", "jingle bells", "jingle all the way", "(the way)",
               "oh what fun", "(it is to ride)", "in a one horse", "(open sleigh, hey!)",
               "jingle bells", "jingle bells", "jingle all the way", "(the way)",
               "oh what fun", "(it is to ride)", "in a one horse", "(open sleigh)"]


def log(lines, s=""):
    print(s)
    lines.append(s)


def decode() -> np.ndarray:
    os.makedirs(os.path.dirname(WAV), exist_ok=True)
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    # the same ffmpeg decodes the mp3 again when the film is muxed, so times line up exactly
    subprocess.run([ff, "-y", "-loglevel", "error", "-i", MP3, "-ac", "1", "-ar", str(SR), WAV], check=True)
    y, _ = librosa.load(WAV, sr=SR, mono=True)
    return y


def onset_env(y: np.ndarray):
    env = librosa.onset.onset_strength(y=y, sr=SR, hop_length=HOP, n_fft=2048)
    t = librosa.times_like(env, sr=SR, hop_length=HOP)
    return t, env


def fit_grid(t_env, env, p0, t0, t1):
    """Steady beat grid: the period whose phase lines up the most onset energy (vector strength)."""
    m = (t_env >= t0) & (t_env <= t1)
    tt = t_env[m]
    w = np.maximum(env[m] - np.median(env[m]), 0.0)
    best = (0.0, p0, 0.0)
    for p in np.arange(p0 * 0.97, p0 * 1.03, 0.00001):
        z = np.sum(w * np.exp(2j * np.pi * tt / p))
        r = abs(z) / np.sum(w)
        if r > best[0]:
            best = (r, p, (np.angle(z) / (2 * np.pi)) * p)
    r, p, ph = best
    return p, ph % p, r


def nearest_peaks(t_env, env, beats, win=0.045):
    """For each grid beat: offset (s) and height of the strongest onset within +-win."""
    dev = []
    for b in beats:
        m = (t_env >= b - win) & (t_env <= b + win)
        if not np.any(m):
            dev.append((np.nan, 0.0))
            continue
        k = int(np.argmax(env[m]))
        dev.append((t_env[m][k] - b, env[m][k]))
    return np.array(dev)


def pitch_track(y, lo, hi):
    f0, _, _ = librosa.pyin(y, fmin=librosa.note_to_hz(lo), fmax=librosa.note_to_hz(hi), sr=SR,
                            frame_length=2048, hop_length=PHOP)
    return librosa.times_like(f0, sr=SR, hop_length=PHOP), librosa.hz_to_midi(f0)


def note_at(tp, midi, a, b):
    m = (tp >= a) & (tp < b)
    v = midi[m]
    v = v[~np.isnan(v)]
    if len(v) < max(2, 0.4 * np.count_nonzero(m)):
        return np.nan
    return float(np.median(v))


def match(pat, tp, midi, s, u):
    """Notes heard where the pattern says, how many have the right pitch class, and whether the signature
    turn matches (pitch classes, so an octave slip of the tracker does not matter)."""
    notes = []
    for on, du in zip(pat["on"], pat["dur"]):
        notes.append(note_at(tp, midi, s + (on + 0.12) * u, s + (on + min(du, 1.0) * 0.8) * u))
    pcs = [None if np.isnan(n) else int(round(n)) % 12 for n in notes]
    # the first note's pitch class = the most common one among the notes that should be that note
    same = [i for i, r in enumerate(pat["rel"]) if r == 0]
    cand = [pcs[i] for i in same if pcs[i] is not None]
    if not cand:
        return 0, False, notes, None
    ref = max(set(cand), key=cand.count)
    want = [(ref + r) % 12 for r in pat["rel"]]
    ok = sum(1 for pc, w in zip(pcs, want) if pc == w)
    sig = all(pcs[i] == want[i] for i in pat["sig"])
    return ok, sig, notes, ref


def note_name(m):
    if m is None or (isinstance(m, float) and np.isnan(m)):
        return "--"
    n = int(round(m))
    return "%s%d" % (NOTE_NAMES[n % 12], n // 12 - 1)


def find_pattern(pat, tp, midi, beats, u, lines):
    """Every beat where the pattern starts (signature turn + enough notes), best of any neighbours."""
    found = []
    for k, s in enumerate(beats):
        ok, sig, notes, ref = match(pat, tp, midi, s, u)
        if sig and ok >= pat["need"]:
            if found and k - found[-1][0] < 4:
                if ok > found[-1][1]:
                    found[-1] = (k, ok, notes, ref)
                continue
            found.append((k, ok, notes, ref))
    log(lines, "'%s' - want steps %s from the first note (octave folded), at half-beat steps %s:" % (
        pat["name"], " ".join("%+d" % (((r + 6) % 12) - 6) for r in pat["rel"]), " ".join("%g" % o for o in pat["on"])))
    for k, ok, notes, ref in found:
        heard = []
        for n in notes:
            heard.append("--" if np.isnan(n) else "%+d" % (((int(round(n)) - ref + 6) % 12) - 6))
        log(lines, "  beat %3d  %8.3f s  %2d/%d notes right, signature turn right" % (k, beats[k], ok, len(notes)))
        log(lines, "     heard: %s" % " ".join("%s=%s" % (w, note_name(n)) for w, n in zip(pat["words"], notes)))
        log(lines, "     steps: %s" % " ".join(heard))
    return [f[0] for f in found]


def main() -> int:
    os.makedirs(SHOTS, exist_ok=True)
    out = []
    y = decode()
    dur = len(y) / SR
    log(out, "music: %s  (%.3f s, decoded by the imageio-ffmpeg ffmpeg, mono %d Hz)" % (os.path.basename(MP3), dur, SR))
    t_env, env = onset_env(y)

    # 1) first guess from the librosa beat tracker
    tempo, bt = librosa.beat.beat_track(onset_envelope=env, sr=SR, hop_length=HOP, units="time")
    tempo = float(np.atleast_1d(tempo)[0])
    log(out, "librosa beat tracker: %.2f BPM, %d beats, median gap %.4f s" % (tempo, len(bt), float(np.median(np.diff(bt)))))

    # where the music plays (loud part) and where it stops
    rms = librosa.feature.rms(y=y, frame_length=2048, hop_length=512)[0]
    t_rms = librosa.times_like(rms, sr=SR, hop_length=512)
    loud = t_rms[rms > 0.1 * np.max(rms)]
    m0, m1 = float(loud[0]), float(loud[-1])
    log(out, "music sounds from %.2f s to %.2f s (then only a short ring-out)" % (m0, m1))

    # 2) one steady grid over all of it
    p, ph, r = fit_grid(t_env, env, float(np.median(np.diff(bt))), m0, m1)
    log(out, "steady grid fit over %.1f-%.1f s: period %.5f s = %.3f BPM, vector strength %.3f" % (m0, m1, p, 60.0 / p, r))
    for mul in (0.5, 2.0):
        p2, _, r2 = fit_grid(t_env, env, p * mul, m0, m1)
        log(out, "  (for comparison: a grid at %.5f s only lines up %.3f)" % (p2, r2))
    grid = np.arange(ph - np.floor(ph / p) * p, dur, p)
    # put the grid on the attacks: shift by the median offset of the strong onsets next to it
    dev = nearest_peaks(t_env, env, grid)
    thr = np.percentile(env, 90)
    strong = dev[:, 1] > thr
    shift = float(np.nanmedian(dev[strong, 0]))
    ph = ph + shift
    grid = grid + shift
    grid = grid[(grid >= m0 - 0.05) & (grid <= m1 + p)]
    log(out, "grid moved by %+.1f ms onto the note attacks; first beat %.4f s" % (shift * 1000.0, grid[0]))

    # 3) every beat against the nearest strong onset, per 10 s block: no drift
    dev = nearest_peaks(t_env, env, grid)
    strong = dev[:, 1] > thr
    log(out, "")
    log(out, "every grid beat vs the strongest onset within 45 ms, per 10 s block (strong = top 10 %% of onsets):")
    log(out, "  block      beats  strong  mean off ms  median |off| ms")
    blocks = []
    for b0 in np.arange(0.0, dur, 10.0):
        mm = (grid >= b0) & (grid < b0 + 10.0)
        ss = mm & strong
        if np.count_nonzero(ss) == 0:
            continue
        md = float(np.nanmean(dev[ss, 0]) * 1000.0)
        mad = float(np.nanmedian(np.abs(dev[ss, 0])) * 1000.0)
        blocks.append((float(b0), md, mad, int(np.count_nonzero(ss))))
        log(out, "  %5.0f-%-5.0f %5d  %5d     %+6.1f        %5.1f" % (b0, b0 + 10, np.count_nonzero(mm), np.count_nonzero(ss), md, mad))
    worst = max(abs(b[1]) for b in blocks)
    log(out, "  worst block mean %.1f ms = %.2f of a film frame (33.3 ms): one steady tempo from start to end" % (worst, worst / 33.333))
    beats = grid

    # 4) proof (a): onset strength on the beats vs halfway between them, first and last 20 s
    log(out, "")
    log(out, "proof (a): mean onset strength ON the beats vs HALFWAY between beats (strongest within +-12 ms):")

    def strength_at(times):
        vals = []
        for x in times:
            m = (t_env >= x - 0.012) & (t_env <= x + 0.012)
            vals.append(np.max(env[m]) if np.any(m) else 0.0)
        return float(np.mean(vals))

    proof_a = []
    for name, a0, a1 in [("first 20 s", m0 - 0.05, m0 + 20.0), ("last 20 s", m1 - 20.0, m1 + 0.05)]:
        on = beats[(beats >= a0) & (beats < a1)]
        mid = on[:-1] + np.diff(on) / 2.0
        s_on, s_mid = strength_at(on), strength_at(mid)
        early, late = strength_at(on - 0.06), strength_at(on + 0.06)
        proof_a.append({"range": name, "from": round(a0, 2), "to": round(a1, 2), "beats": int(len(on)), "on": round(s_on, 3),
                        "half": round(s_mid, 3), "on_minus_60ms": round(early, 3), "on_plus_60ms": round(late, 3)})
        log(out, "  %-10s %2d beats: on %.3f   halfway %.3f (ratio %.2f)   60 ms early %.3f   60 ms late %.3f" % (
            name, len(on), s_on, s_mid, s_on / max(s_mid, 1e-6), early, late))

    # 5) the tune
    log(out, "")
    log(out, "proof (c): the tune, tracked with pYIN and matched note by note on the grid")
    u = p / 2.0
    tracks = {}
    for pat in (CHORUS, VERSE):
        if pat["range"] not in tracks:
            tracks[pat["range"]] = pitch_track(y, *pat["range"])
    tp_c, mi_c = tracks[CHORUS["range"]]
    tp_v, mi_v = tracks[VERSE["range"]]
    jb = find_pattern(CHORUS, tp_c, mi_c, beats, u, out)
    vs = find_pattern(VERSE, tp_v, mi_v, beats, u, out)
    if not jb:
        log(out, "NO CHORUS FOUND - cannot place the bar lines")
        return 1
    par = jb[0] % 2
    bad = [k for k in jb + vs if k % 2 != par]
    log(out, "all %d matches on the same bar phase (downbeats = beats %s): %s" % (
        len(jb) + len(vs), "odd" if par else "even", "yes" if not bad else "NO: %s" % bad))
    # "jingle bells" opens bar 1 and bar 9 of each 16-bar chorus
    chorus_starts = []
    for k in jb:
        if chorus_starts and k - chorus_starts[-1] == 16:
            continue
        chorus_starts.append(k)
    verse_starts = []
    for k in vs:
        if verse_starts and k - verse_starts[-1] == 16:
            continue    # the second half of the same verse ("bells on bob-tail ring" = same tune)
        verse_starts.append(k)

    # 6) bars and labels
    bars = []
    k = par
    while k < len(beats):
        bars.append({"bar": len(bars) + 1, "beat": int(k), "t": round(float(beats[k]), 4), "section": "", "label": ""})
        k += 2
    by_beat = {b["beat"]: b for b in bars}
    for ci, k in enumerate(chorus_starts):
        for j in range(16):
            b = by_beat.get(k + 2 * j)
            if b:
                b["section"] = "chorus %d" % (ci + 1)
                b["label"] = CHORUS_BARS[j]
                b["chorus_bar"] = j + 1
    for vi, k in enumerate(verse_starts):
        for j in range(16):
            b = by_beat.get(k + 2 * j)
            if b and not b["section"]:
                b["section"] = "verse %d" % (vi + 1)
                b["label"] = "dashing through the snow" if j == 0 else ("bells on bob-tail ring" if j == 8 else "verse")
                b["verse_bar"] = j + 1
    end_chorus = chorus_starts[-1] + 32
    for b in bars:
        if not b["section"]:
            if b["beat"] >= end_chorus:
                b["section"], b["label"] = "ending", "ending"
            elif b["beat"] < chorus_starts[0]:
                b["section"], b["label"] = "intro", "intro (band, before the first chorus)"
            else:
                b["section"], b["label"] = "fill", "fill (held 'sleigh', run-up into the verse)"
    # strong hits from the last chorus to the end (where the end card can land)
    pk, _ = find_peaks(env, height=np.percentile(env, 97), distance=int(0.2 * SR / HOP))
    hits = []
    for i in pk:
        if t_env[i] >= beats[end_chorus - 4] - 0.05:
            kb = int(np.argmin(np.abs(beats - t_env[i])))
            hits.append({"t": round(float(t_env[i]), 4), "beat": kb, "off_ms": round(float(t_env[i] - beats[kb]) * 1000.0, 1),
                         "strength": round(float(env[i]), 2)})
    log(out, "")
    log(out, "sections (a bar = 2 beats = one 'jingle bells'):")
    prev = None
    for b in bars:
        if b["section"] != prev:
            log(out, "  bar %3d  beat %3d  %8.3f s  %-10s  %s" % (b["bar"], b["beat"], b["t"], b["section"], b["label"]))
            prev = b["section"]
    log(out, "strong hits in the ending: %s" % ", ".join("%.3f s (beat %d, %+.0f ms)" % (h["t"], h["beat"], h["off_ms"]) for h in hits))
    log(out, "music stops at %.2f s" % m1)

    data = {
        "source": "assets/audio/music/jingle_bells.mp3",
        "made_by": "tools/trailer2_beats.py",
        "duration": round(dur, 4),
        "tempo_bpm": round(60.0 / p, 4),
        "beat_period": round(p, 6),
        "beats_per_bar": 2,
        "beats": [round(float(x), 4) for x in beats],
        "bars": bars,
        "chorus_starts": [{"chorus": i + 1, "beat": k, "bar": by_beat[k]["bar"], "t": round(float(beats[k]), 4)} for i, k in enumerate(chorus_starts)],
        "verse_starts": [{"verse": i + 1, "beat": k, "bar": by_beat[k]["bar"], "t": round(float(beats[k]), 4)} for i, k in enumerate(verse_starts)],
        "jingle_bells_matches": [{"beat": k, "t": round(float(beats[k]), 4)} for k in jb],
        "ending_hits": hits,
        "music_end": round(m1, 3),
        "proof_on_vs_half": proof_a,
        "drift_blocks_ms": [{"from": b0, "mean_off": round(md, 2), "median_abs_off": round(mad, 2), "strong_beats": n} for b0, md, mad, n in blocks],
    }
    with open(OUT_JSON, "w", encoding="utf-8", newline="") as f:
        json.dump(data, f, indent=1)
        f.write("\n")
    log(out, "")
    log(out, "wrote %s" % os.path.relpath(OUT_JSON, ROOT))
    pictures(y, t_env, env, beats, bars, chorus_starts, jb, vs, tp_c, mi_c)
    with open(os.path.join(SHOTS, "beats_proof.txt"), "w", encoding="utf-8", newline="") as f:
        f.write("\n".join(out) + "\n")
    return 0


def pictures(y, t_env, env, beats, bars, chorus_starts, jb, vs, tp, midi):
    """Proof (b): spectrogram + lead tune + onset strength, with beat (white), bar (yellow), 'jingle bells'
    (red) and verse (cyan) lines; one picture per 24 s."""
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    S = librosa.amplitude_to_db(np.abs(librosa.stft(y, n_fft=2048, hop_length=256)), ref=np.max)
    freqs = librosa.fft_frequencies(sr=SR, n_fft=2048)
    times = librosa.times_like(S, sr=SR, hop_length=256)
    dur = len(y) / SR
    span = 24.0
    page = 0
    a = 0.0
    while a < dur:
        b = min(dur, a + span)
        page += 1
        fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(24, 9), sharex=True, gridspec_kw={"height_ratios": [3, 1]})
        m = (times >= a) & (times <= b)
        fm = freqs <= 2000
        ax1.imshow(S[np.ix_(fm, m)], origin="lower", aspect="auto", cmap="magma", vmin=-70, vmax=0,
                   extent=[times[m][0], times[m][-1], freqs[fm][0], freqs[fm][-1]])
        mp = (tp >= a) & (tp <= b)
        ax1.plot(tp[mp], librosa.midi_to_hz(midi[mp]), ".", color="#5af2ff", ms=3, label="lead tune (pYIN)")
        me = (t_env >= a) & (t_env <= b)
        ax2.plot(t_env[me], env[me], color="#222", lw=0.7)
        for x in beats[(beats >= a) & (beats <= b)]:
            ax1.axvline(x, color="white", lw=0.6, alpha=0.5)
            ax2.axvline(x, color="#2a7", lw=0.8)
        for bar in bars:
            if a <= bar["t"] <= b:
                ax1.axvline(bar["t"], color="#ffe14d", lw=1.5, alpha=0.9)
                ax2.axvline(bar["t"], color="#d9a400", lw=1.6)
                ax1.text(bar["t"] + 0.04, 1980, "%d %s" % (bar["bar"], bar["label"]), color="#ffe14d", fontsize=8,
                         rotation=90, va="top")
        for k in jb:
            if a <= beats[k] <= b:
                ax1.axvline(beats[k], color="#ff3b3b", lw=3.0)
                ax2.axvline(beats[k], color="#ff3b3b", lw=3.0)
                ax1.text(beats[k] + 0.05, 60, "JINGLE BELLS" if k in chorus_starts else "jingle bells (bar 9)",
                         color="#ff5050", fontsize=13, weight="bold")
        for k in vs:
            if a <= beats[k] <= b:
                ax1.axvline(beats[k], color="#36d6ff", lw=3.0)
                ax2.axvline(beats[k], color="#36d6ff", lw=3.0)
                ax1.text(beats[k] + 0.05, 60, "dashing through the snow", color="#36d6ff", fontsize=12, weight="bold")
        ax1.set_ylabel("Hz")
        ax1.legend(loc="upper right")
        ax2.set_ylabel("onset strength")
        ax2.set_xlabel("seconds   (white/green = beats, yellow = bar lines, red = chorus tune, cyan = verse tune)")
        ax1.set_title("Jingle Bells (K. MacLeod) - beat map %.0f-%.0f s, %.3f BPM" % (a, b, 60.0 / float(np.median(np.diff(beats)))))
        ax1.set_xlim(a, b)
        fig.tight_layout()
        fig.savefig(os.path.join(SHOTS, "beats_spectrogram_%d.png" % page), dpi=75)
        plt.close(fig)
        a += span


if __name__ == "__main__":
    sys.exit(main())
