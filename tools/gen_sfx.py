"""Procedural sound effects for Big Head Ranch (no samples, no AI): shaped noise + sines with numpy.
Writes into assets/audio/sfx/:
  wind_loop.wav        16 s seamless winter wind bed (ambience)
  firework_1/2.wav     boom + crackle tail
  shop_alarm.wav       two-tone store alarm (shoplifting)
  tire_squeal_loop.wav 2 s seamless tyre squeal (asphalt skids / burnouts)
  snow_skid_loop.wav   2 s seamless crunchy snow slide (skids on snow / dirt)
  water_pour.wav       watering can splash with bubbles
  whoosh.wav           short air swish (snowball throw, fishing cast)
  fire_crackle_loop.wav 6 s seamless campfire: soft roar + crackles and pops
  owl_hoot.wav         a far owl in the trees at night ("hoo ... hoo-hoo")
  wolf_howl.wav        one long, far-away wolf howl (night)
  splash.wav           a fish breaking the water (fishing catch)
  reel_click.wav       a short burst of fishing-reel ratchet clicks
  gear_shift.wav       a soft gearbox clunk
Run: python -I tools/gen_sfx.py            (everything; needs numpy + soundfile)
     python -I tools/gen_sfx.py owl wolf   (only the named ones)"""
import os
import numpy as np
import soundfile as sf

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "sfx")
rng = np.random.default_rng(20261109)


def shaped_noise(n, lo, hi, tilt=0.0, seed_rng=rng):
    """Circular (perfectly looping) noise with energy between lo..hi Hz; tilt<0 = darker."""
    spec = seed_rng.normal(size=n // 2 + 1) + 1j * seed_rng.normal(size=n // 2 + 1)
    f = np.fft.rfftfreq(n, 1.0 / RATE)
    band = np.clip((f - lo * 0.7) / (lo * 0.3 + 1e-9), 0, 1) * np.clip((hi * 1.3 - f) / (hi * 0.3), 0, 1)
    with np.errstate(divide="ignore"):
        shape = np.where(f > 0, (f / 1000.0) ** tilt, 0.0)
    x = np.fft.irfft(spec * band * shape, n)
    return x / (np.max(np.abs(x)) + 1e-9)


def bandpass(x, lo, hi):
    n = len(x)
    s = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / RATE)
    s[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(s, n)


def norm(x, peak_db=-3.0):
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20.0)


def write(name, x, rate=RATE):
    path = os.path.normpath(os.path.join(OUT, name))
    sf.write(path, np.asarray(x, dtype=np.float32), rate, subtype="PCM_16")
    print("wrote", path, "%.2fs" % (len(x) / rate))


def periodic_env(n, cycles_amp):
    """Sum of sines with whole cycles per loop -> smooth, perfectly looping envelope."""
    t = np.arange(n) / n
    e = np.zeros(n)
    for cyc, amp, ph in cycles_amp:
        e += amp * np.sin(2 * np.pi * cyc * t + ph)
    return e


def wind():
    n = RATE * 16
    base = shaped_noise(n, 60, 1400, tilt=-1.1)
    hiss = shaped_noise(n, 900, 5000, tilt=-0.6)
    gust = 0.6 + 0.4 * np.tanh(periodic_env(n, [(2, 0.9, 0.3), (3, 0.6, 1.7), (5, 0.35, 2.2), (7, 0.2, 0.4)]))
    # a faint whistle that drifts in pitch with the gusts (seamless: integer phase cycles)
    t = np.arange(n) / RATE
    f_whistle = 520 + 90 * periodic_env(n, [(2, 1.0, 0.3), (3, 0.5, 1.0)])
    ph = 2 * np.pi * np.cumsum(f_whistle) / RATE
    ph *= np.round(ph[-1] / (2 * np.pi)) * 2 * np.pi / ph[-1]
    whistle = np.sin(ph) * (np.clip(gust - 0.75, 0, 1) ** 2) * 0.05
    left = base * gust + hiss * gust ** 2 * 0.25 + whistle
    base2 = np.roll(base, n // 3)
    hiss2 = np.roll(hiss, n // 2)
    right = base2 * gust + hiss2 * gust ** 2 * 0.25 + whistle
    st = np.stack([left, right], axis=1)
    write("wind_loop.wav", norm(st, -6.0))


def firework(seed, name):
    r = np.random.default_rng(seed)
    n = int(RATE * 2.6)
    t = np.arange(n) / RATE
    # boom: dark noise burst + low thump
    boom_noise = bandpass(r.normal(size=n), 30, 900) * np.exp(-t / 0.35) * np.clip(t / 0.004, 0, 1)
    thump = np.sin(2 * np.pi * (48 + 30 * np.exp(-t / 0.08)) * t) * np.exp(-t / 0.25)
    boom = norm(boom_noise, 0) * 0.8 + thump * 0.6
    # crackle: sparse sharp clicks, starting ~0.25 s, thinning out
    crack = np.zeros(n)
    k = 0
    for _ in range(int(r.integers(140, 220))):
        at = 0.22 + r.exponential(0.45)
        if at > 2.3:
            continue
        i = int(at * RATE)
        ln = int(r.integers(30, 160))
        if i + ln >= n:
            continue
        g = r.normal(size=ln) * np.exp(-np.arange(ln) / (ln / 4)) * r.uniform(0.2, 1.0) * np.exp(-(at - 0.22) / 0.9)
        crack[i:i + ln] += g
        k += 1
    crack = bandpass(crack, 1500, 12000)
    x = boom + norm(crack, 0) * 0.45
    # small "valley" echo
    d = int(0.33 * RATE)
    x[d:] += x[:-d] * 0.22
    x *= np.clip((2.6 - t) / 0.3, 0, 1)
    write(name, norm(x, -2.0))


def alarm():
    n = int(RATE * 2.0)
    t = np.arange(n) / RATE
    seg = 0.25
    f = np.where((t // seg) % 2 == 0, 980.0, 760.0)
    ph = 2 * np.pi * np.cumsum(f) / RATE
    x = np.sin(ph) + 0.3 * np.sin(3 * ph) + 0.12 * np.sin(5 * ph)
    # soft edges on every beep, overall fade-out
    local = (t % seg) / seg
    edge = np.clip(local / 0.06, 0, 1) * np.clip((1 - local) / 0.08, 0, 1)
    x *= edge * np.clip((2.0 - t) / 0.4, 0, 1)
    write("shop_alarm.wav", norm(np.tanh(x * 1.2), -4.0))


def squeal():
    n = RATE * 2
    band = shaped_noise(n, 700, 2600, tilt=-0.3)
    t = np.arange(n) / RATE
    f = 1050 + 70 * periodic_env(n, [(3, 1.0, 0.0), (7, 0.5, 1.3), (11, 0.3, 0.2)])
    ph = 2 * np.pi * np.cumsum(f) / RATE
    ph *= np.round(ph[-1] / (2 * np.pi)) * 2 * np.pi / ph[-1]
    tone = np.sin(ph) + 0.4 * np.sin(2 * ph + 0.5) + 0.15 * np.sin(3 * ph)
    am = 0.75 + 0.25 * periodic_env(n, [(9, 1.0, 0.0), (13, 0.6, 0.7)])
    x = (tone * 0.55 + band * 0.6) * am
    write("tire_squeal_loop.wav", norm(np.tanh(x * 1.1), -5.0))


def snow_skid():
    n = RATE * 2
    base = shaped_noise(n, 250, 3500, tilt=-0.7)
    # crunchy grains, placed circularly so the loop is seamless
    grains = np.zeros(n)
    for _ in range(260):
        i = int(rng.integers(0, n))
        ln = int(rng.integers(200, 1400))
        idx = (i + np.arange(ln)) % n
        grains[idx] += rng.normal(size=ln) * np.exp(-np.arange(ln) / (ln / 3)) * rng.uniform(0.3, 1.0)
    grains = bandpass(grains, 400, 6000)
    x = norm(base, 0) * 0.55 + norm(grains, 0) * 0.7
    write("snow_skid_loop.wav", norm(x, -5.0))


def water():
    n = int(RATE * 1.3)
    t = np.arange(n) / RATE
    env = np.clip(t / 0.08, 0, 1) * np.clip((1.3 - t) / 0.35, 0, 1)
    splash = bandpass(rng.normal(size=n), 600, 7000) * env
    bubbles = np.zeros(n)
    for _ in range(70):
        at = rng.uniform(0.03, 1.1)
        i = int(at * RATE)
        ln = int(RATE * rng.uniform(0.02, 0.06))
        if i + ln >= n:
            continue
        tt = np.arange(ln) / RATE
        f0 = rng.uniform(500, 1600)
        bubbles[i:i + ln] += np.sin(2 * np.pi * (f0 * tt + 0.5 * f0 * 12 * tt ** 2)) * np.exp(-tt / 0.015) * rng.uniform(0.3, 1.0)
    x = norm(splash, 0) * 0.5 + norm(bubbles, 0) * 0.6 * env
    write("water_pour.wav", norm(x, -3.0))


def whoosh():
    n = int(RATE * 0.38)
    t = np.arange(n) / RATE
    noise = rng.normal(size=n)
    # moving band: rises then falls (sweep), bell-shaped loudness
    out = np.zeros(n)
    hop = 512
    win = np.hanning(hop * 2)
    for s in range(0, n - hop * 2, hop):
        c = s / n
        lo = 300 + 1600 * np.sin(np.pi * c)
        seg = bandpass(noise[s:s + hop * 2], lo, lo * 2.6) * win
        out[s:s + hop * 2] += seg
    env = np.sin(np.pi * np.clip(t / 0.38, 0, 1)) ** 1.6
    write("whoosh.wav", norm(out * env, -3.0))


def reverb(x, secs, mix, seed, lo=200.0, hi=3500.0):
    """Far-away feel: the sound plus a soft tail (convolved with fading noise)."""
    r = np.random.default_rng(seed)
    m = int(RATE * secs)
    tail = bandpass(r.normal(size=m), lo, hi) * np.exp(-np.arange(m) / (RATE * secs / 6.9))
    tail[: int(RATE * 0.012)] = 0.0
    size = len(x) + m - 1
    wet = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(tail, size), size)
    dry = np.concatenate([x, np.zeros(len(wet) - len(x))])
    return dry * (1.0 - mix) + norm(wet, 0) * np.max(np.abs(x)) * mix


def fire():
    r = np.random.default_rng(301)
    n = RATE * 6
    roar = shaped_noise(n, 70, 900, tilt=-1.0, seed_rng=r)
    roar *= 0.7 + 0.3 * periodic_env(n, [(3, 0.6, 0.4), (5, 0.4, 1.9), (11, 0.25, 0.7)])
    # crackles: many tiny bright ticks, a few bigger ones, placed around the loop
    crack = np.zeros(n)
    for _ in range(95):
        i = int(r.integers(0, n))
        ln = int(r.integers(60, 520))
        idx = (i + np.arange(ln)) % n
        crack[idx] += r.normal(size=ln) * np.exp(-np.arange(ln) / (ln / 4.0)) * r.uniform(0.15, 1.0) ** 3
    crack = bandpass(crack, 1400, 7500)
    # pops: short woody knocks
    pops = np.zeros(n)
    for _ in range(11):
        i = int(r.integers(0, n))
        ln = int(RATE * 0.03)
        tt = np.arange(ln) / RATE
        f0 = r.uniform(280, 700)
        idx = (i + np.arange(ln)) % n
        pops[idx] += np.sin(2 * np.pi * f0 * tt) * np.exp(-tt / 0.006) * r.uniform(0.4, 1.0)
    x = norm(roar, 0) * 0.22 + norm(crack, 0) * 0.75 + norm(pops, 0) * 0.35
    write("fire_crackle_loop.wav", norm(x, -6.0))


def owl():
    r = np.random.default_rng(302)
    n = int(RATE * 1.5)
    t = np.arange(n) / RATE
    x = np.zeros(n)
    for start, dur, f0, amp in [(0.0, 0.34, 372.0, 0.85), (0.56, 0.17, 380.0, 0.7), (0.80, 0.46, 366.0, 1.0)]:
        tt = t - start
        on = (tt >= 0) & (tt < dur)
        u = np.clip(tt / dur, 0, 1)
        f = f0 * (1.0 + 0.03 * np.sin(np.pi * u) - 0.045 * u) * (1.0 + 0.006 * np.sin(2 * np.pi * 5.5 * tt))
        ph = 2 * np.pi * np.cumsum(np.where(on, f, 0.0)) / RATE
        env = np.where(on, np.clip(tt / 0.05, 0, 1) * np.clip((dur - tt) / 0.11, 0, 1), 0.0) ** 1.4
        tone = np.sin(ph) + 0.08 * np.sin(2 * ph) + 0.03 * np.sin(3 * ph)
        breath = bandpass(r.normal(size=n), 250, 900) * 0.6
        x += (tone + norm(breath, 0) * 0.05) * env * amp
    write("owl_hoot.wav", norm(reverb(x, 1.1, 0.3, 312, 200, 1500), -6.0))


def wolf():
    r = np.random.default_rng(303)
    dur = 3.4
    n = int(RATE * dur)
    t = np.arange(n) / RATE
    u = t / dur
    # pitch: a quick rise, a long held note that drifts up a little, a falling end
    f0 = np.interp(u, [0.0, 0.14, 0.3, 0.72, 0.9, 1.0], [285.0, 430.0, 468.0, 492.0, 455.0, 372.0])
    f0 = f0 * (1.0 + 0.007 * np.clip((t - 0.6) / 0.8, 0, 1) * np.sin(2 * np.pi * 5.2 * t))
    wob = np.cumsum(r.normal(size=n)) / RATE
    wob -= np.linspace(wob[0], wob[-1], n)
    f0 = f0 * (1.0 + 0.004 * wob / (np.max(np.abs(wob)) + 1e-9))
    ph = 2 * np.pi * np.cumsum(f0) / RATE
    x = np.zeros(n)
    for k, a in enumerate([1.0, 0.5, 0.3, 0.14, 0.07, 0.03], start=1):
        fk = f0 * k
        formant = 0.35 + np.exp(-((fk - 620.0) / 260.0) ** 2) + 0.45 * np.exp(-((fk - 1250.0) / 380.0) ** 2)
        x += a * formant * np.sin(k * ph + r.uniform(0, 6.28))
    env = np.clip(t / 0.4, 0, 1) ** 1.5 * np.clip((dur - t) / 0.9, 0, 1) ** 1.3
    breath = norm(bandpass(r.normal(size=n), 500, 2500), 0) * 0.03
    x = (norm(x, 0) + breath) * env
    write("wolf_howl.wav", norm(reverb(x, 1.8, 0.4, 313, 250, 2200), -6.0))


def splash():
    r = np.random.default_rng(304)
    n = int(RATE * 0.8)
    t = np.arange(n) / RATE
    env = np.clip(t / 0.006, 0, 1) * np.exp(-t / 0.16)
    hiss = norm(bandpass(r.normal(size=n), 700, 6500), 0) * env
    bloop = np.sin(2 * np.pi * (230 * t - 380 * t ** 2)) * np.exp(-t / 0.05) * (t < 0.2)
    bubbles = np.zeros(n)
    for _ in range(16):
        i = int(r.uniform(0.08, 0.6) * RATE)
        ln = int(RATE * r.uniform(0.02, 0.05))
        tt = np.arange(ln) / RATE
        f0 = r.uniform(450, 1300)
        bubbles[i:i + ln] += np.sin(2 * np.pi * (f0 * tt + 0.5 * f0 * 10 * tt ** 2)) * np.exp(-tt / 0.014) * r.uniform(0.3, 1.0)
    x = hiss * 0.7 + bloop * 0.6 + norm(bubbles, 0) * 0.3 * np.clip((0.8 - t) / 0.4, 0, 1)
    write("splash.wav", norm(x, -4.0))


def reel():
    r = np.random.default_rng(305)
    n = int(RATE * 0.24)
    x = np.zeros(n)
    at = 0.004
    gap = 0.034
    while at < 0.2:
        i = int(at * RATE)
        ln = int(RATE * 0.012)
        tt = np.arange(ln) / RATE
        tick = r.normal(size=ln) * np.exp(-tt / 0.0012) * 0.8 + np.sin(2 * np.pi * r.uniform(1700, 2100) * tt) * np.exp(-tt / 0.003)
        x[i:i + ln] += tick * r.uniform(0.6, 1.0)
        at += gap
        gap *= 0.93
    write("reel_click.wav", norm(bandpass(x, 900, 7000), -8.0))


def gear():
    r = np.random.default_rng(306)
    n = int(RATE * 0.22)
    t = np.arange(n) / RATE
    x = np.zeros(n)
    for at, f0, amp in [(0.0, 150.0, 1.0), (0.055, 115.0, 0.75)]:
        tt = np.clip(t - at, 0, None)
        on = t >= at
        x += on * amp * (np.sin(2 * np.pi * f0 * tt) * np.exp(-tt / 0.022) + 0.3 * np.sin(2 * np.pi * f0 * 3.1 * tt) * np.exp(-tt / 0.008))
        x += on * amp * 0.25 * bandpass(r.normal(size=n), 600, 2600) * np.exp(-tt / 0.006)
    x *= np.clip((0.22 - t) / 0.03, 0, 1)
    write("gear_shift.wav", norm(x, -6.0))


if __name__ == "__main__":
    import sys
    os.makedirs(OUT, exist_ok=True)
    extra = {"fire": fire, "owl": owl, "wolf": wolf, "splash": splash, "reel": reel, "gear": gear}
    if len(sys.argv) > 1:
        for name in sys.argv[1:]:
            extra[name]()
    else:
        # the first eight share one random stream: keep this order so they come out the same
        wind()
        firework(7, "firework_1.wav")
        firework(11, "firework_2.wav")
        alarm()
        squeal()
        snow_skid()
        water()
        whoosh()
        for fn in extra.values():
            fn()
