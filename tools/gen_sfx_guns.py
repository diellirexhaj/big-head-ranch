"""Gun sounds for Big Head Ranch (combat seat): made from shaped noise and sine waves with numpy.
No samples, no recordings, no AI. Cartoon-leaning but punchy: a sharp crack, a body thump and a rolling
tail for every shot, each gun with its own weight; plus the mechanics (lever, pump, bolt, reloads, empty
click), ricochets, the range's steel ding and glass bottles.
Writes into assets/audio/guns/.
Run: python -I tools/gen_sfx_guns.py"""
import os
import numpy as np
import soundfile as sf

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "guns")
rng = np.random.default_rng(20261110)


def t_of(sec):
    return np.arange(int(sec * RATE)) / RATE


def noise(n):
    return rng.normal(size=n)


def lowpass(x, hz):
    s = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / RATE)
    s *= 1.0 / (1.0 + (f / hz) ** 4)
    return np.fft.irfft(s, len(x))


def highpass(x, hz):
    s = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / RATE)
    s *= 1.0 - 1.0 / (1.0 + (f / max(hz, 1.0)) ** 4)
    return np.fft.irfft(s, len(x))


def bandpass(x, lo, hi):
    return highpass(lowpass(x, hi), lo)


def env(t, attack, decay):
    a = np.clip(t / max(attack, 1e-5), 0, 1)
    return a * np.exp(-np.maximum(t - attack, 0) / decay)


def tail(x, delays, gains, damp=2500.0):
    """A cheap rolling echo: a few later, darker copies (a shot heard across snowy hills)."""
    y = x.copy()
    for d, g in zip(delays, gains):
        k = int(d * RATE)
        if k >= len(x):
            continue
        y[k:] += lowpass(x, damp)[: len(x) - k] * g
    return y


def norm(x, peak_db=-1.5):
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20.0)


def fade_out(x, sec=0.03):
    n = min(len(x), int(sec * RATE))
    x[-n:] *= np.linspace(1, 0, n)
    return x


def pad(x, lead=0.004):
    """A little silence in front: Godot fades in the first 10 ms (see SoundDirector.padded)."""
    return np.concatenate([np.zeros(int(lead * RATE)), x])


def write(name, x):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.normpath(os.path.join(OUT, name))
    sf.write(path, np.asarray(fade_out(pad(x)), dtype=np.float32), RATE, subtype="PCM_16")
    print("wrote", path, "%.2fs" % (len(x) / RATE))


def bang(length, crack_hz, crack_dec, body_hz, body_dec, thump_hz, thump_dec, thump_gain, tail_len, tail_gain, noise_dark=4000.0):
    t = t_of(length)
    n = len(t)
    crack = highpass(noise(n), crack_hz) * env(t, 0.0004, crack_dec)
    body = lowpass(noise(n), body_hz) * env(t, 0.001, body_dec)
    sweep = thump_hz * (1.0 + 1.5 * np.exp(-t / 0.02))
    thump = np.sin(2 * np.pi * np.cumsum(sweep) / RATE) * env(t, 0.001, thump_dec) * thump_gain
    rumble = lowpass(noise(n), noise_dark) * env(t, 0.02, tail_len) * tail_gain
    x = crack * 0.9 + body * 1.2 + thump + rumble
    x = tail(x, [0.11, 0.23, 0.41], [0.32, 0.18, 0.09], damp=noise_dark * 0.6)
    return norm(x)


def click(length=0.03, hz=3500.0, dec=0.004, gain=1.0):
    t = t_of(length)
    x = bandpass(noise(len(t)), hz * 0.5, hz * 1.6) * env(t, 0.0003, dec)
    x += np.sin(2 * np.pi * hz * 0.6 * t) * env(t, 0.0003, dec * 0.7) * 0.4
    return x * gain


def place(total, parts):
    """parts: [(seconds, signal, gain)] mixed into one track of `total` seconds."""
    y = np.zeros(int(total * RATE))
    for at, s, g in parts:
        k = int(at * RATE)
        m = min(len(s), len(y) - k)
        if m > 0:
            y[k:k + m] += s[:m] * g
    return y


def metal_ring(length, freqs, dec):
    t = t_of(length)
    x = np.zeros(len(t))
    for i, f in enumerate(freqs):
        x += np.sin(2 * np.pi * f * t + i) * np.exp(-t / (dec * (1.0 - 0.15 * i)))
    return x / len(freqs)


def main():
    # ---- shots
    write("shot_pistol.wav", bang(0.55, 2500, 0.012, 1800, 0.03, 140, 0.05, 0.6, 0.18, 0.35))
    write("shot_revolver.wav", bang(0.85, 1800, 0.016, 1300, 0.05, 95, 0.08, 0.95, 0.3, 0.5, 3000))
    write("shot_rifle.wav", bang(1.2, 3000, 0.01, 2200, 0.04, 110, 0.07, 0.7, 0.45, 0.55, 3500))
    write("shot_shotgun.wav", bang(1.1, 1200, 0.022, 900, 0.09, 70, 0.12, 1.2, 0.4, 0.7, 2200))
    write("shot_pump.wav", bang(1.0, 1300, 0.02, 1000, 0.08, 78, 0.11, 1.1, 0.36, 0.65, 2400))
    write("shot_sniper.wav", bang(1.7, 3500, 0.008, 2600, 0.05, 90, 0.09, 0.85, 0.7, 0.6, 3000))
    # flare: a hollow pop and a fizz as it climbs
    t = t_of(0.9)
    pop = np.sin(2 * np.pi * np.cumsum(260 * np.exp(-t / 0.05) + 90) / RATE) * env(t, 0.001, 0.05)
    fizz = bandpass(noise(len(t)), 2500, 7000) * env(t, 0.03, 0.4) * 0.35
    write("shot_flare.wav", norm(pop + fizz + highpass(noise(len(t)), 2000) * env(t, 0.0005, 0.008) * 0.6))
    # potato cannon: a deep hollow "THOOMP" from a pipe, then a whistle of air
    t = t_of(0.8)
    whoomp = np.sin(2 * np.pi * np.cumsum(55 + 160 * np.exp(-t / 0.04)) / RATE) * env(t, 0.003, 0.12)
    pipe = bandpass(noise(len(t)), 180, 520) * env(t, 0.002, 0.07) * 0.9
    air = bandpass(noise(len(t)), 900, 2600) * env(t, 0.02, 0.18) * 0.25
    write("shot_spud.wav", norm(whoomp * 1.2 + pipe + air))
    # firework launcher: a soft thump and a rushing whoosh with crackle
    t = t_of(1.1)
    thump = np.sin(2 * np.pi * np.cumsum(70 + 90 * np.exp(-t / 0.03)) / RATE) * env(t, 0.002, 0.08)
    rush = bandpass(noise(len(t)), 600, 5000) * env(t, 0.06, 0.5) * 0.7
    crk = (rng.random(len(t)) > 0.9985).astype(float) * rng.normal(size=len(t)) * env(t, 0.1, 0.5) * 3.0
    write("shot_rocket.wav", norm(thump + rush + highpass(crk, 1500)))
    # ---- mechanics
    write("cyc_lever.wav", norm(place(0.42, [(0.0, click(0.04, 2600, 0.006), 1.0), (0.04, click(0.05, 900, 0.012), 0.6), (0.22, click(0.04, 3000, 0.005), 0.9), (0.25, click(0.05, 1100, 0.01), 0.7)]), -4.0))
    slide = bandpass(noise(int(0.09 * RATE)), 1500, 5000) * np.linspace(0.3, 1.0, int(0.09 * RATE)) * 0.3
    write("cyc_pump.wav", norm(place(0.5, [(0.0, slide, 1.0), (0.09, click(0.05, 1200, 0.012), 1.0), (0.2, slide[::-1], 1.0), (0.29, click(0.05, 1600, 0.01), 1.0)]), -3.0))
    write("cyc_bolt.wav", norm(place(0.65, [(0.0, click(0.03, 2200, 0.006), 0.8), (0.12, slide, 0.8), (0.21, click(0.04, 3200, 0.006), 0.9), (0.36, slide[::-1], 0.8), (0.45, click(0.04, 1800, 0.008), 1.0), (0.55, click(0.03, 2400, 0.005), 0.7)]), -4.0))
    write("rl_mag.wav", norm(place(0.55, [(0.0, click(0.04, 1500, 0.01), 0.9), (0.3, click(0.05, 1100, 0.014), 1.0), (0.33, click(0.03, 2800, 0.005), 0.7)]), -4.0))
    write("rl_shell.wav", norm(place(0.22, [(0.0, click(0.03, 2400, 0.006), 0.6), (0.06, click(0.06, 700, 0.02), 1.0)]), -5.0))
    write("rl_cyl.wav", norm(place(0.7, [(0.0, click(0.05, 1300, 0.012), 0.9), (0.08, metal_ring(0.3, [2400, 3900], 0.05) * 0.4, 1.0), (0.48, click(0.05, 1600, 0.012), 1.0), (0.52, click(0.03, 3400, 0.004), 0.6)]), -4.0))
    write("rl_break.wav", norm(place(0.6, [(0.0, click(0.06, 800, 0.02), 1.0), (0.05, metal_ring(0.25, [1800, 2900], 0.04) * 0.4, 1.0)]), -4.0))
    write("empty.wav", norm(click(0.06, 3200, 0.006) + click(0.06, 1400, 0.01) * 0.5, -6.0))
    # ---- impacts
    for i, (f0, f1) in enumerate([(3200, 900), (2600, 1100)]):
        t = t_of(0.45)
        sweep = f0 + (f1 - f0) * np.clip(t / 0.4, 0, 1)
        whine = np.sin(2 * np.pi * np.cumsum(sweep) / RATE) * env(t, 0.004, 0.16) * 0.6
        hit = highpass(noise(len(t)), 2500) * env(t, 0.0003, 0.006)
        write("ping_%d.wav" % (i + 1), norm(whine + hit, -4.0))
    t = t_of(1.0)
    ding = metal_ring(1.0, [1250, 1980, 3100, 4420], 0.35) + highpass(noise(len(t)), 3000) * env(t, 0.0003, 0.004) * 0.6
    write("tgt_ding.wav", norm(ding, -3.0))
    t = t_of(0.7)
    shards = np.zeros(len(t))
    for k in range(18):
        at = int(rng.uniform(0.0, 0.25) * RATE)
        f = rng.uniform(2500, 7000)
        tt = t_of(0.12)
        g = np.sin(2 * np.pi * f * tt) * np.exp(-tt / 0.03) * rng.uniform(0.3, 1.0)
        m = min(len(g), len(shards) - at)
        shards[at:at + m] += g[:m]
    crash = highpass(noise(len(t)), 2000) * env(t, 0.0005, 0.06)
    write("bottle.wav", norm(shards * 0.6 + crash, -3.0))
    # a straw / wooden target: a dull thock
    t = t_of(0.25)
    thock = np.sin(2 * np.pi * np.cumsum(420 * np.exp(-t / 0.03) + 180) / RATE) * env(t, 0.001, 0.04) + bandpass(noise(len(t)), 400, 1800) * env(t, 0.0005, 0.02) * 0.6
    write("tgt_thock.wav", norm(thock, -4.0))
    # ---- the range: a start horn and a finish bell
    t = t_of(0.9)
    horn = (np.sign(np.sin(2 * np.pi * 330 * t)) * 0.4 + np.sin(2 * np.pi * 660 * t) * 0.3) * env(t, 0.02, 0.6)
    write("range_start.wav", norm(lowpass(horn, 2500), -6.0))
    t = t_of(1.6)
    write("range_end.wav", norm(metal_ring(1.6, [880, 1320, 2210], 0.5), -5.0))


if __name__ == "__main__":
    main()
