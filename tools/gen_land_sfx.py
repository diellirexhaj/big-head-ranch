"""Procedural tree-felling sounds for the land seat (no samples, no AI): shaped noise + simple tones with numpy.
Writes into assets/audio/sfx/:
  land_crack.wav   the trunk gives way: fibres snapping faster and faster, a groan, one last loud snap
  land_creak.wav   the slow wooden groan while the tree tips over
  land_thump.wav   the tree lands in the snow: a deep whump, a shudder and branches crackling
Run: python -I tools/gen_land_sfx.py"""
import os
import numpy as np
import soundfile as sf

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "sfx")
rng = np.random.default_rng(73101)


def bandpass(x, lo, hi):
    n = len(x)
    s = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / RATE)
    s[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(s, n)


def lowpass(x, hi):
    return bandpass(x, 0, hi)


def norm(x, peak_db=-2.0):
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20.0)


def fade(x, t_in=0.004, t_out=0.05):
    n_in = int(RATE * t_in)
    n_out = int(RATE * t_out)
    x[:n_in] *= np.linspace(0, 1, n_in)
    x[-n_out:] *= np.linspace(1, 0, n_out)
    return x


def click(n, dur, bright):
    """One snapping fibre: a very short noise burst, bright or dull."""
    m = int(RATE * dur)
    b = rng.normal(size=m) * np.exp(-np.linspace(0, 7, m))
    b = bandpass(np.pad(b, (0, 256)), 700 if bright else 250, 7000 if bright else 2600)[:m]
    out = np.zeros(n)
    return b


def write(name, x):
    os.makedirs(OUT, exist_ok=True)
    sf.write(os.path.join(OUT, name), x.astype(np.float32), RATE, subtype="PCM_16")
    print("wrote", name, "%.2f s" % (len(x) / RATE))


def crack():
    dur = 1.15
    n = int(RATE * dur)
    x = np.zeros(n)
    # fibres: clicks that come faster and louder towards the end
    t = 0.02
    while t < 0.82:
        gap = 0.09 * (1.0 - t / 0.9) ** 1.6 + 0.008
        k = int(t * RATE)
        c = click(n, rng.uniform(0.004, 0.012), rng.random() < 0.6) * (0.25 + 0.75 * (t / 0.82) ** 1.5) * rng.uniform(0.6, 1.0)
        x[k:k + len(c)] += c[: max(0, min(len(c), n - k))]
        t += gap * rng.uniform(0.6, 1.4)
    # the last big snap
    k = int(0.84 * RATE)
    snap = rng.normal(size=int(0.09 * RATE)) * np.exp(-np.linspace(0, 6, int(0.09 * RATE)))
    snap = bandpass(np.pad(snap, (0, 512)), 180, 6500)[: len(snap)]
    x[k:k + len(snap)] += snap * 2.2
    # a low groan under it (the trunk bending)
    tt = np.arange(n) / RATE
    f0 = 85 + 25 * np.sin(tt * 7.0) + 30 * tt
    ph = np.cumsum(f0) / RATE * 2 * np.pi
    groan = (np.sin(ph) + 0.5 * np.sin(2 * ph + 0.3) + 0.25 * np.sin(3 * ph)) * np.clip(tt / 0.5, 0, 1) * np.exp(-np.clip(tt - 0.85, 0, None) * 9)
    groan = bandpass(groan * (1 + 0.6 * rng.normal(size=n) * 0.2), 60, 900)
    x += norm(groan, -14)
    return fade(norm(x, -1.5), 0.002, 0.08)


def creak():
    dur = 1.6
    n = int(RATE * dur)
    tt = np.arange(n) / RATE
    # stick-slip: a pulse train whose rate wanders, through a woody band
    rate = 38 + 22 * np.sin(tt * 2.1) + 14 * tt
    ph = np.cumsum(rate) / RATE
    pulses = (np.diff(np.floor(ph), prepend=0) > 0).astype(float)
    pulses = np.convolve(pulses, np.exp(-np.linspace(0, 8, 220)), mode="same")
    body = bandpass(pulses + rng.normal(size=n) * 0.02, 260, 1600)
    env = np.clip(tt / 0.25, 0, 1) * np.clip((dur - tt) / 0.5, 0, 1) * (0.7 + 0.3 * np.sin(tt * 5.3))
    return fade(norm(body * env, -6.0), 0.01, 0.15)


def thump():
    dur = 1.5
    n = int(RATE * dur)
    tt = np.arange(n) / RATE
    # a deep whump with a falling pitch
    f = 62 * np.exp(-tt * 1.4) + 34
    ph = np.cumsum(f) / RATE * 2 * np.pi
    boom = np.sin(ph) * np.exp(-tt * 5.5)
    # the snow: a soft low noise burst
    whump = lowpass(rng.normal(size=n), 420) * np.exp(-tt * 9.0)
    # the trunk bouncing once
    k = int(0.16 * RATE)
    bounce = np.zeros(n)
    bounce[k:] = (np.sin(ph[: n - k] * 1.3) * np.exp(-tt[: n - k] * 9.0)) * 0.45
    # branches crackling and snow sifting down after it
    crackle = np.zeros(n)
    t = 0.03
    while t < 1.1:
        kk = int(t * RATE)
        c = click(n, rng.uniform(0.003, 0.009), True) * 0.35 * np.exp(-t * 2.4) * rng.uniform(0.4, 1.0)
        crackle[kk:kk + len(c)] += c[: max(0, min(len(c), n - kk))]
        t += rng.uniform(0.012, 0.06)
    sift = bandpass(rng.normal(size=n), 1800, 9000) * np.exp(-tt * 2.6) * 0.06
    x = norm(boom, -2) + norm(whump, -5) + bounce * 0.5 + crackle + sift
    return fade(norm(x, -1.0), 0.002, 0.2)


if __name__ == "__main__":
    write("land_crack.wav", crack())
    write("land_creak.wav", creak())
    write("land_thump.wav", thump())
