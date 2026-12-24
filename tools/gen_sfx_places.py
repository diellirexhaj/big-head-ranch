"""Sounds for the new places of Big Head Ranch, made in code (no samples, no AI): numpy only.
Writes into assets/audio/places/:
  arcade   arc_coin, arc_jump, arc_hit, arc_over, arc_high, arc_blip       (old game-machine bleeps)
  casino   slot_spin_loop, slot_stop, slot_win, wheel_tick, card_flip, card_shuffle, chip
  rink     skate, skate_stop, mug_clink
  rooms    murmur_loop (cosy crowd), jazz_loop (20 s mellow bar trio)
  outside  river_loop, city_night_loop
  races    race_beep, race_go, crowd_cheer
  fights   tumble, bear_growl, bear_roar
  garage   air_wrench, spray, spray_shake
  guide    nav_arrived, nav_set
Every one-shot starts with 24 ms of silence: the game engine fades each sound in over its
first 10 ms, which would swallow the hit (see tools/pad_attack.py).
Run: python -I tools/gen_sfx_places.py            (everything; needs numpy + soundfile)
     python -I tools/gen_sfx_places.py jazz river  (only the named groups)"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_sfx as g  # noqa: E402  (helpers only; nothing runs on import)

R = g.RATE
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "places")
TAU = 2 * np.pi


def save(name, x, peak_db=-6.0, lead=True, rate=R):
    x = g.norm(np.asarray(x, dtype=np.float64), peak_db)
    if lead:
        x = np.concatenate([np.zeros(int(0.024 * rate)), x])
    import soundfile as sf
    path = os.path.normpath(os.path.join(OUT, name + ".wav"))
    sf.write(path, x.astype(np.float32), rate, subtype="PCM_16")
    print("wrote %-22s %5.2f s" % (name + ".wav", len(x) / rate))


def tt(sec, rate=R):
    return np.arange(int(sec * rate)) / rate


def ph(freq, rate=R):
    """Phase of a tone whose pitch follows `freq` (array, Hz)."""
    return TAU * np.cumsum(freq) / rate


def ad(t, attack, decay):
    """Quick rise, exponential fall."""
    return np.minimum(1.0, t / max(attack, 1e-5)) * np.exp(-np.clip(t - attack, 0, None) / decay)


def ends(x, a=0.003, r=0.01):
    """Short fades at both ends so nothing clicks."""
    n = len(x)
    t = np.arange(n) / R
    return x * np.minimum(1.0, t / a) * np.minimum(1.0, (n / R - t) / r)


def put(buf, x, at, wrap=False, rate=R):
    """Add x into buf at `at` seconds (wrap=True: around the loop point)."""
    i = int(at * rate)
    if wrap:
        idx = (i + np.arange(len(x))) % len(buf)
        np.add.at(buf, idx, x)
    else:
        m = min(len(x), len(buf) - i)
        if m > 0:
            buf[i:i + m] += x[:m]


def noise(n, lo, hi, seed, tilt=0.0):
    return g.shaped_noise(n, lo, hi, tilt, np.random.default_rng(seed))


def click(seed, lo, hi, decay, sec=None):
    sec = sec or decay * 8
    t = tt(sec)
    return g.bandpass(np.random.default_rng(seed).normal(size=len(t)), lo, hi) * np.exp(-t / decay)


def bell(f, sec, decay, partials=((1.0, 1.0), (2.76, 0.35), (5.4, 0.12))):
    t = tt(sec)
    x = np.zeros(len(t))
    for mul, amp in partials:
        x += amp * np.sin(TAU * f * mul * t) * np.exp(-t / (decay / mul ** 0.7))
    return x * np.minimum(1.0, t / 0.002)


def formants(x, peaks):
    """Shape a buzz or a noise like a throat: peaks = [(centre Hz, width Hz, gain)]."""
    s = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / R)
    shape = np.zeros(len(f))
    for fc, bw, gain in peaks:
        shape += gain / (1.0 + ((f - fc) / bw) ** 2)
    return np.fft.irfft(s * shape, len(x))


def loop_reverb(x, secs, mix, seed, lo=200.0, hi=3000.0):
    """Room tail that wraps around the loop point (so the loop stays seamless)."""
    n = len(x)
    m = int(R * secs)
    tail = np.zeros(n)
    tail[:m] = g.bandpass(np.random.default_rng(seed).normal(size=m), lo, hi) * np.exp(-np.arange(m) / (R * secs / 6.9))
    wet = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(tail), n)
    return x * (1.0 - mix) + g.norm(wet, 0) * np.max(np.abs(x)) * mix


# ------------------------------------------------------------------------------ arcade
def chiptune(notes, lowpass=6000.0):
    """notes = [(Hz or (Hz from, Hz to), seconds, fade seconds or 0)] as soft square waves."""
    parts = []
    for f, dur, decay in notes:
        t = tt(dur)
        fr = np.linspace(f[0], f[1], len(t)) if isinstance(f, tuple) else np.full(len(t), float(f))
        x = np.sign(np.sin(ph(fr))) if f else np.zeros(len(t))
        if decay:
            x = x * np.exp(-t / decay)
        parts.append(ends(x, 0.002, 0.006))
    return g.bandpass(np.concatenate(parts), 40, lowpass)


def arcade():
    save("arc_coin", chiptune([(988, 0.07, 0), (1319, 0.42, 0.14)]), -10)
    save("arc_jump", chiptune([((260, 780), 0.19, 0.25)]), -10)
    hit = chiptune([((420, 70), 0.17, 0.09)])
    hit[: int(0.06 * R)] += 0.6 * click(3, 800, 5000, 0.012, 0.06)
    save("arc_hit", hit, -10)
    save("arc_over", chiptune([(392, 0.2, 0), (330, 0.2, 0), (262, 0.2, 0), ((196, 150), 0.6, 0.3)]), -10)
    up = [(523, 0.09, 0), (659, 0.09, 0), (784, 0.09, 0), (1047, 0.09, 0), (1319, 0.09, 0), (1568, 0.14, 0)]
    trill = [(1568, 0.05, 0), (2093, 0.05, 0)] * 3 + [(2093, 0.5, 0.2)]
    save("arc_high", chiptune(up + trill), -10)
    save("arc_blip", chiptune([(660, 0.045, 0), (880, 0.06, 0.05)]), -12)


# ------------------------------------------------------------------------------ casino
def casino():
    # reels turning: 24 ticks in 1.2 s (whole number -> seamless) over a soft whirr
    n = int(1.2 * R)
    x = noise(n, 120, 700, 11, -0.8) * (0.2 + 0.05 * g.periodic_env(n, [(6, 1.0, 0.0)]))
    for i in range(24):
        put(x, 0.5 * click(100 + i, 1500, 5200, 0.005, 0.04), i * 0.05 + 0.004, wrap=True)
    save("slot_spin_loop", x, -9, lead=False)
    # one reel stops: thunk, click and a tiny ping
    t = tt(0.4)
    thunk = np.sin(ph(np.linspace(260, 140, len(t)))) * ad(t, 0.002, 0.05)
    put(thunk, 0.8 * click(5, 2000, 6000, 0.005, 0.05), 0.0)
    put(thunk, 0.22 * bell(1850, 0.35, 0.12), 0.01)
    save("slot_stop", thunk, -6)
    # a win: a little bell run up and a shower of coins
    x = np.zeros(int(1.9 * R))
    for i, f in enumerate([1047, 1319, 1568, 2093]):
        put(x, 0.5 * bell(f, 0.9, 0.35), 0.09 * i)
    r = np.random.default_rng(21)
    for i in range(26):
        f = r.uniform(3000, 4600)
        coin = bell(f, 0.25, 0.05, ((1.0, 1.0), (1.47, 0.7), (1.93, 0.4)))
        put(x, r.uniform(0.12, 0.3) * coin, 0.3 + 1.3 * (i / 26.0) ** 0.8 + r.uniform(0, 0.03))
    save("slot_win", ends(x, 0.002, 0.15), -7)
    # wheel of fortune: one wooden tick (the caller plays one per peg)
    t = tt(0.09)
    tick = np.sin(ph(np.linspace(950, 700, len(t)))) * ad(t, 0.001, 0.014)
    put(tick, 0.7 * click(6, 2000, 5500, 0.003, 0.03), 0.0)
    save("wheel_tick", tick, -8)
    # cards
    t = tt(0.11)
    flip = noise(len(t), 2200, 9000, 31, -0.2) * np.sin(np.pi * np.clip(t / 0.08, 0, 1)) ** 2 * 0.5
    put(flip, click(7, 1000, 6000, 0.004, 0.03), 0.075)
    save("card_flip", flip, -9)
    x = noise(int(0.85 * R), 2500, 8000, 32, -0.3) * 0.05
    at = 0.01
    r = np.random.default_rng(33)
    for i in range(32):
        put(x, r.uniform(0.5, 1.0) * click(200 + i, 1800, 8000, 0.004, 0.03), at)
        at += 0.04 - 0.026 * min(1.0, i / 22.0)
    save("card_shuffle", ends(x, 0.002, 0.05), -9)
    x = np.zeros(int(0.3 * R))
    for at, mul in [(0.0, 1.0), (0.07, 1.06)]:
        clack = bell(2900 * mul, 0.12, 0.016, ((1.0, 1.0), (1.48, 0.6), (2.1, 0.35)))
        put(x, clack, at)
        put(x, 0.5 * click(8, 2500, 8000, 0.002, 0.02), at)
    save("chip", x, -9)


# ------------------------------------------------------------------------------ ice rink
def rink():
    t = tt(0.55)
    stroke = noise(len(t), 2600, 9500, 41, 0.2) * (np.sin(np.pi * np.clip(t / 0.5, 0, 1)) ** 1.5) * np.exp(-t / 0.5)
    stroke += 0.25 * noise(len(t), 350, 900, 42, -0.5) * np.sin(np.pi * np.clip(t / 0.5, 0, 1)) ** 2
    save("skate", ends(stroke, 0.01, 0.05), -9)
    t = tt(0.7)
    grit = 0.6 + 0.4 * np.abs(noise(len(t), 30, 90, 43))
    stop = noise(len(t), 1500, 10000, 44, 0.0) * ad(t, 0.02, 0.2) * grit
    stop += 0.3 * noise(len(t), 250, 800, 45, -0.5) * ad(t, 0.02, 0.12)
    save("skate_stop", ends(stop, 0.004, 0.08), -7)
    x = np.zeros(int(0.5 * R))
    put(x, bell(2150, 0.4, 0.11, ((1.0, 1.0), (1.53, 0.6), (2.4, 0.3))), 0.0)
    put(x, 0.8 * bell(2380, 0.4, 0.13, ((1.0, 1.0), (1.53, 0.6), (2.4, 0.3))), 0.085)
    save("mug_clink", x, -10)


# ------------------------------------------------------------------------------ rooms
def murmur():
    """A cosy room full of people talking softly: 14 buzzing 'voices' that open and close like
    syllables, each with its own vowel colour, plus a little breath; 8 s, seamless."""
    n = 8 * R
    r = np.random.default_rng(51)
    x = np.zeros(n)
    for v in range(14):
        f0 = r.uniform(95, 215)
        drift = 1.0 + 0.09 * g.periodic_env(n, [(r.integers(2, 6), 1.0, r.uniform(0, TAU)), (r.integers(7, 13), 0.5, r.uniform(0, TAU))])
        p = np.cumsum(f0 * drift) / R
        p *= np.round(p[-1]) / p[-1]                      # whole number of cycles -> seamless
        buzz = 2.0 * (p % 1.0) - 1.0
        syll = g.periodic_env(n, [(r.integers(26, 42), 1.0, r.uniform(0, TAU)), (r.integers(3, 7), 0.9, r.uniform(0, TAU)), (1, 0.6, r.uniform(0, TAU))])
        amp = np.clip(syll - 0.3, 0, None) ** 1.3
        f1, f2 = r.uniform(380, 760), r.uniform(1000, 1900)
        voice = formants(buzz * amp, [(f1, 90, 1.0), (f2, 130, 0.45), (2600, 300, 0.08)])
        x += voice / (np.max(np.abs(voice)) + 1e-9) * r.uniform(0.5, 1.0)
    breath = noise(n, 400, 3500, 52, -1.0) * (0.6 + 0.4 * g.periodic_env(n, [(9, 0.6, 0.3), (17, 0.4, 1.1)]))
    x = x / np.max(np.abs(x)) + 0.12 * breath
    x = g.bandpass(loop_reverb(x, 0.7, 0.45, 53), 90, 3800)
    save("murmur_loop", x, -9, lead=False)


def jazz():
    """20 s of mellow bar jazz (8 bars, 96 beats a minute, swung): walking bass, soft electric
    piano chords, a vibraphone line, brushes. Written note by note below; seamless."""
    sr = 32000
    beat = 60.0 / 96.0
    n = int(round(32 * beat * sr))
    r = np.random.default_rng(61)

    def hz(m):
        return 440.0 * 2 ** ((m - 69) / 12.0)

    def lay(buf, x, beats):
        put(buf, x, beats * beat, wrap=True, rate=sr)

    def bp(x, lo, hi):
        s = np.fft.rfft(x)
        f = np.fft.rfftfreq(len(x), 1.0 / sr)
        s[(f < lo) | (f > hi)] = 0
        return np.fft.irfft(s, len(x))

    swing = 2.0 / 3.0   # the off-beat comes late
    # walking bass, four to the bar
    bass = np.zeros(n)
    line = [38, 41, 45, 48, 43, 47, 50, 49, 48, 52, 55, 52, 45, 49, 52, 51,
            50, 48, 45, 41, 43, 45, 47, 49, 48, 47, 45, 43, 40, 45, 43, 39]
    for i, m in enumerate(line):
        t = tt(beat * 1.05, sr)
        f = hz(m)
        note = (np.sin(TAU * f * t) + 0.7 * np.sin(TAU * 2 * f * t) * np.exp(-t / 0.3) + 0.3 * np.sin(TAU * 3 * f * t) * np.exp(-t / 0.12))   # overtones: heard on small speakers too
        note *= np.minimum(1.0, t / 0.006) * np.exp(-t / 0.42) * np.minimum(1.0, (t[-1] - t) / 0.03)
        lay(bass, note * r.uniform(0.85, 1.0), i + r.uniform(-0.01, 0.01))
    # electric piano: one chord on beat 1 and one on the swung "and" of 2, every bar
    keys = np.zeros(n)
    chords = [[53, 57, 60, 64], [53, 57, 59, 64], [52, 55, 59, 62], [55, 58, 61, 64],
              [53, 57, 60, 64], [53, 57, 59, 64], [52, 55, 59, 62], [52, 57, 59, 62]]

    def ep(m, sec, vel):
        t = tt(sec, sr)
        f = hz(m)
        tine = np.sin(TAU * f * t + 0.9 * vel * np.exp(-t / 0.25) * np.sin(TAU * f * t))
        ting = 0.12 * np.sin(TAU * f * 7.0 * t) * np.exp(-t / 0.03)
        trem = 1.0 + 0.08 * np.sin(TAU * 4.6 * t)
        return (tine + ting) * trem * np.minimum(1.0, t / 0.004) * np.exp(-t / 0.75) * np.minimum(1.0, (t[-1] - t) / 0.05) * vel

    for bar, ch in enumerate(chords):
        for at, sec, vel in [(0.0, 1.5 * beat, 0.8), (1.0 + swing, 2.0 * beat, 0.65)]:
            for k, m in enumerate(ch):
                lay(keys, ep(m, sec, vel * r.uniform(0.85, 1.0)), bar * 4 + at + 0.004 * k)
    # vibraphone line (bar, beat, note, beats long)
    vib = np.zeros(n)
    tune = [(0, 1 + swing, 69, 1), (0, 2 + swing, 72, 0.6), (0, 3, 76, 1.6),
            (1, 1 + swing, 74, 1), (1, 2 + swing, 71, 1.2),
            (2, 0, 67, 2.4), (2, 3 + swing, 64, 0.8),
            (3, 1 + swing, 67, 1), (3, 2 + swing, 70, 1), (3, 3 + swing, 73, 1.4),
            (4, 0, 74, 2.6), (4, 3 + swing, 77, 0.8),
            (5, 0, 76, 1.4), (5, 2 + swing, 74, 1), (5, 3 + swing, 71, 1.2),
            (6, 0, 72, 3.4),
            (7, 3 + swing, 69, 0.8)]
    for bar, b, m, length in tune:
        t = tt(length * beat + 0.9, sr)
        f = hz(m)
        note = (np.sin(TAU * f * t) + 0.3 * np.sin(TAU * 4 * f * t) * np.exp(-t / 0.08)) * (1.0 + 0.18 * np.sin(TAU * 5.2 * t))
        note *= np.minimum(1.0, t / 0.003) * np.exp(-t / 0.7) * np.minimum(1.0, (t[-1] - t) / 0.1)
        lay(vib, note * r.uniform(0.8, 1.0), bar * 4 + b + r.uniform(0.0, 0.015))
    # brushes: ride "ding, ding-a-ding", a soft chick on 2 and 4, a swirl underneath
    drums = np.zeros(n)
    white = r.normal(size=int(0.5 * sr))
    t5 = tt(0.5, sr)
    ride = bp(white, 4500, 11000) * np.exp(-t5 / 0.11)
    chick = bp(white, 6000, 12000) * np.exp(-t5 / 0.018)
    for bar in range(8):
        for b, vel in [(0, 1.0), (1, 0.8), (1 + swing, 0.55), (2, 1.0), (3, 0.8), (3 + swing, 0.55)]:
            lay(drums, ride * vel * r.uniform(0.8, 1.0) * 0.5, bar * 4 + b + r.uniform(0, 0.008))
        for b in (1, 3):
            lay(drums, chick * 0.45, bar * 4 + b)
    spec = r.normal(size=n // 2 + 1) + 1j * r.normal(size=n // 2 + 1)
    f = np.fft.rfftfreq(n, 1.0 / sr)
    spec[(f < 1800) | (f > 6000)] = 0
    swirl = np.fft.irfft(spec, n)
    swirl = swirl / np.max(np.abs(swirl)) * (0.55 + 0.45 * np.sin(TAU * (np.arange(n) / sr) / beat - 1.2))
    mix = 0.55 * g.norm(bass, 0) + 0.6 * g.norm(keys, 0) + 0.45 * g.norm(vib, 0) + 0.3 * g.norm(drums, 0) + 0.04 * swirl
    # a small room around the band (wraps around the loop point)
    m = int(0.9 * sr)
    tail = np.zeros(n)
    tail[:m] = bp(r.normal(size=m), 250, 5000) * np.exp(-np.arange(m) / (sr * 0.9 / 6.9))
    wet = np.fft.irfft(np.fft.rfft(mix) * np.fft.rfft(tail), n)
    mix = mix + 0.16 * wet / np.max(np.abs(wet)) * np.max(np.abs(mix))
    save("jazz_loop", bp(mix, 35, 12000), -4, lead=False, rate=sr)


# ------------------------------------------------------------------------------ outside
def river():
    n = 8 * R
    x = noise(n, 260, 7000, 71, -0.9) * (0.8 + 0.2 * g.periodic_env(n, [(3, 0.6, 0.2), (7, 0.4, 1.3)]))
    x += 0.35 * noise(n, 60, 260, 72, -1.0)
    r = np.random.default_rng(73)
    for _ in range(150):
        sec = r.uniform(0.025, 0.07)
        t = tt(sec)
        f0 = r.uniform(450, 1700)
        blub = np.sin(ph(np.linspace(f0, f0 * r.uniform(1.2, 1.5), len(t)))) * np.sin(np.pi * t / sec) ** 2
        put(x, blub * r.uniform(0.05, 0.22), r.uniform(0, 8.0), wrap=True)
    save("river_loop", x, -9, lead=False)


def city():
    n = 12 * R
    t = np.arange(n) / R
    x = 0.8 * noise(n, 35, 220, 81, -1.2)
    x += noise(n, 200, 1800, 82, -1.0) * (0.45 + 0.3 * np.tanh(g.periodic_env(n, [(1, 0.8, 0.4), (2, 0.5, 2.0), (3, 0.4, 4.1)])))
    for at, seed in [(3.0, 83), (8.6, 84)]:      # two far cars passing somewhere
        d = (t - at + 6.0) % 12.0 - 6.0
        x += 0.4 * noise(n, 250, 1300, seed, -0.8) * np.exp(-0.5 * (d / 1.3) ** 2)
    x += 0.03 * np.sin(TAU * 100 * t) + 0.015 * np.sin(TAU * 200 * t)   # a far air conditioner
    save("city_night_loop", x, -10, lead=False)


# ------------------------------------------------------------------------------ races
def races():
    for name, f, sec in [("race_beep", 440.0, 0.3), ("race_go", 880.0, 0.85)]:
        t = tt(sec)
        x = np.sin(TAU * f * t) + 0.3 * np.sin(TAU * 2 * f * t) + 0.12 * np.sin(TAU * 3 * f * t)
        save(name, x * np.minimum(1.0, t / 0.005) * np.minimum(1.0, (sec - t) / 0.04), -9)
    # a small crowd cheering: a swell of voices, some "wooo"s, clapping
    n = int(3.4 * R)
    t = np.arange(n) / R
    swell = np.minimum(1.0, t / 0.35) * np.exp(-np.clip(t - 1.5, 0, None) / 0.8)
    x = formants(np.random.default_rng(91).normal(size=n), [(650, 250, 1.0), (1400, 400, 0.7), (2800, 700, 0.3)])
    x = x / np.max(np.abs(x)) * swell * 0.55
    r = np.random.default_rng(92)
    for _ in range(16):
        sec = r.uniform(0.5, 1.2)
        tv = tt(sec)
        f0 = r.uniform(420, 820)
        glide = f0 * (1.0 + 0.35 * np.sin(np.pi * tv / sec) ** 0.7) * (1.0 + 0.02 * np.sin(TAU * 6 * tv))
        p = ph(glide)
        woo = (np.sin(p) + 0.5 * np.sin(2 * p) + 0.25 * np.sin(3 * p)) * np.sin(np.pi * tv / sec) ** 1.5
        put(x, woo * r.uniform(0.05, 0.13), r.uniform(0.0, 1.5))
    for _ in range(90):
        put(x, click(int(r.integers(1000, 9000)), 900, 4200, 0.006, 0.05) * r.uniform(0.08, 0.2) , r.uniform(0.2, 2.9) )
    x *= np.minimum(1.0, (t[-1] - t) / 0.5)
    save("crowd_cheer", g.reverb(x, 0.6, 0.25, 93), -6)


# ------------------------------------------------------------------------------ fights
def thud(sec, f0, f1, seed, cloth=0.35):
    t = tt(sec)
    x = np.sin(ph(np.linspace(f0, f1, len(t)))) * ad(t, 0.004, sec / 3.5)
    return x + cloth * g.bandpass(np.random.default_rng(seed).normal(size=len(t)), 250, 1600) * ad(t, 0.002, 0.02)


def growl_voice(f0, seed, jitter, peaks, breath, rough_hz, rough):
    n = len(f0)
    r = np.random.default_rng(seed)
    wob = np.interp(np.arange(n), np.linspace(0, n, n // 500 + 2), r.normal(size=n // 500 + 2))
    p = np.cumsum(f0 * (1.0 + jitter * wob)) / R
    buzz = 2.0 * (p % 1.0) - 1.0
    t = np.arange(n) / R
    am = 1.0 + rough * np.sin(TAU * rough_hz * t + 2.0 * np.sin(TAU * 3.1 * t))
    x = formants(buzz * am + breath * r.normal(size=n) * am, peaks)
    return x / np.max(np.abs(x))


def fights():
    x = np.zeros(int(0.95 * R))
    for at, amp, f0 in [(0.0, 1.0, 200), (0.17, 0.75, 175), (0.37, 0.55, 160), (0.62, 0.35, 150)]:
        put(x, amp * thud(0.22, f0, f0 * 0.5, int(at * 100) + 3, 0.7), at)
    save("tumble", x, -6)
    n = int(1.5 * R)
    t = np.arange(n) / R
    f0 = np.interp(t, [0, 0.4, 1.0, 1.5], [60, 70, 62, 52])
    grr = growl_voice(f0, 101, 0.06, [(320, 120, 1.0), (800, 200, 0.5), (2200, 500, 0.1)], 0.3, 27.0, 0.45)
    grr *= np.minimum(1.0, t / 0.15) * np.minimum(1.0, (t[-1] - t) / 0.35)
    save("bear_growl", g.bandpass(grr, 45, 5000), -6)
    n = int(2.3 * R)
    t = np.arange(n) / R
    f0 = np.interp(t, [0, 0.3, 1.2, 2.3], [95, 138, 122, 78])
    roar = growl_voice(f0, 102, 0.08, [(450, 160, 1.0), (1050, 260, 0.7), (2500, 600, 0.25)], 0.5, 32.0, 0.5)
    roar = np.tanh(2.2 * roar * np.minimum(1.0, t / 0.12) * np.minimum(1.0, (t[-1] - t) / 0.7))
    save("bear_roar", g.reverb(g.bandpass(roar, 50, 6500), 0.8, 0.2, 103, 150.0, 3000.0), -4)


# ------------------------------------------------------------------------------ garage
def garage():
    # air wrench: the motor spins up, hammers about 28 times a second, lets go with a puff of air
    n = int(1.0 * R)
    t = np.arange(n) / R
    on = np.minimum(1.0, t / 0.03) * np.clip((0.78 - t) / 0.1, 0, 1)
    motor = 2.0 * ((np.cumsum(np.interp(t, [0, 0.12, 0.7, 1.0], [260, 520, 560, 200])) / R) % 1.0) - 1.0
    x = 0.3 * g.bandpass(motor, 200, 4000) * on
    for i in range(22):
        put(x, 0.8 * click(300 + i, 1400, 6500, 0.007, 0.03), 0.04 + i * (1.0 / 28.0))
    x += 0.35 * noise(n, 2500, 11000, 111) * np.exp(-0.5 * ((t - 0.86) / 0.05) ** 2)
    save("air_wrench", x, -7)
    # spray can: a steady hiss; and the ball rattling when you shake it
    n = int(0.9 * R)
    t = np.arange(n) / R
    hiss = noise(n, 3200, 13000, 112, 0.3) * np.minimum(1.0, t / 0.02) * np.clip((0.86 - t) / 0.06, 0, 1)
    hiss *= 0.9 + 0.1 * np.sin(TAU * 31 * t)
    save("spray", hiss, -12)
    x = np.zeros(int(0.6 * R))
    for at, amp in [(0.0, 1.0), (0.13, 0.8), (0.24, 0.9), (0.38, 0.7)]:
        put(x, amp * bell(2300, 0.08, 0.012, ((1.0, 1.0), (1.71, 0.5), (2.9, 0.3))), at)
        put(x, 0.3 * amp * click(int(at * 100) + 9, 1500, 7000, 0.003, 0.02), at)
    save("spray_shake", x, -10)


# ------------------------------------------------------------------------------ guide arrow
def guide():
    x = np.zeros(int(1.5 * R))
    for i, f in enumerate([659.3, 987.8, 1318.5]):
        put(x, (0.7 + 0.15 * i) * bell(f, 1.2, 0.5, ((1.0, 1.0), (2.0, 0.3), (3.0, 0.08))), 0.13 * i)
    save("nav_arrived", g.reverb(ends(x, 0.002, 0.2), 0.5, 0.15, 121, 400.0, 5000.0), -8)
    x = np.zeros(int(0.45 * R))
    for i, f in enumerate([987.8, 1318.5]):
        put(x, bell(f, 0.3, 0.12, ((1.0, 1.0), (2.0, 0.25))), 0.08 * i)
    save("nav_set", ends(x, 0.002, 0.05), -12)


GROUPS = {"arcade": arcade, "casino": casino, "rink": rink, "murmur": murmur, "jazz": jazz, "river": river,
          "city": city, "races": races, "fights": fights, "garage": garage, "guide": guide}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name in (sys.argv[1:] or GROUPS.keys()):
        GROUPS[name]()
