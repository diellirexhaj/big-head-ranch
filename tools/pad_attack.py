"""Give short hit sounds their punch back.

Godot fades every sound in over its first mix block (512 frames = 10.7 ms at 48 kHz). A sound
that IS its first few milliseconds - a footstep on the road, a knock on wood, a UI tick - loses
most of its hit that way (measured in the recorded mix: road footsteps came out 18 dB too quiet).

This tool reads which sound files the sound director and the UI sounds use (the file names in
scripts/sound_director.gd and scripts/ui_juice.gd), works out how much of each one the fade
would swallow, and writes a copy with 24 ms of silence in front to assets/audio/padded/ for
every file that would lose 1 dB or more. `SoundDirector.padded(path)` picks the copy up when
there is one, so nothing else has to change. Loops and long sounds are left alone.

Run again after changing the sound list:   python -I tools/pad_attack.py
(then import once:  godot --headless --path . --import)
`python -I tools/pad_attack.py --list` only prints what it would do.
Needs numpy and soundfile. The copies are the same recordings (same licence as the source,
see assets/audio/CREDITS.txt); only silence is added, plus the gain listed in GAIN_DB."""
import os
import re
import sys

import numpy as np
import soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPTS = ["scripts/sound_director.gd", "scripts/ui_juice.gd", "scripts/fishing.gd"]
OUT = "assets/audio/padded"
MIX_RATE = 48000.0
FADE_FRAMES = 512.0      # one Godot mix block
PAD_MS = 24.0            # covers the fade up to a playback pitch of 2.2
MIN_LOSS_DB = 1.0
MAX_SEC = 6.0
# Recordings that are too quiet to be turned up in the game (a 3D sound cannot go above +3 dB).
GAIN_DB = {"sfx_pig_oink_2": 8.0}


def used_files():
    """res:// paths of every sound file named in the scripts."""
    found = set()
    for script in SCRIPTS:
        with open(os.path.join(ROOT, script), encoding="utf-8") as fh:
            text = fh.read()
        prefix = dict(re.findall(r'const (\w+) := "(res://assets/audio/[^"]*/)"', text))
        for name, pattern, count in re.findall(r'_seq\(\s*(\w+)\s*\+\s*"([^"]+)"\s*,\s*(\d+)\s*\)', text):
            if name in prefix:
                for i in range(int(count)):
                    found.add(prefix[name] + pattern % i)
        for name, rest in re.findall(r'\b(\w+)\s*\+\s*"([^"%]+\.(?:ogg|wav|mp3))"', text):
            if name in prefix:
                found.add(prefix[name] + rest)
        for path in re.findall(r'"(res://assets/audio/[^"%]+\.(?:ogg|wav|mp3))"', text):
            found.add(path)
    return sorted(found)


def twin_name(res_path):
    """Same rule as SoundDirector.padded(): <folder>_<file>.wav"""
    folder = os.path.basename(os.path.dirname(res_path))
    return "%s_%s" % (folder, os.path.splitext(os.path.basename(res_path))[0])


def db(x):
    return 20.0 * np.log10(max(float(x), 1e-9))


def fade_loss(mono, rate):
    """(peak loss, loss of the first 150 ms of energy) in dB when the engine fades the start in."""
    n = int(round(FADE_FRAMES / MIX_RATE * rate))
    gain = np.ones(len(mono))
    m = min(n, len(mono))
    gain[:m] = np.arange(m) / float(n)
    faded = mono * gain
    w = min(len(mono), int(0.15 * rate))
    e0 = float((mono[:w] ** 2).sum()) + 1e-12
    e1 = float((faded[:w] ** 2).sum()) + 1e-12
    return db(np.max(np.abs(mono))) - db(np.max(np.abs(faded))), 10.0 * np.log10(e0 / e1)


def main():
    only_list = "--list" in sys.argv[1:]
    out_dir = os.path.join(ROOT, OUT)
    os.makedirs(out_dir, exist_ok=True)
    keep = set()
    print("%-52s %6s %7s %7s  %s" % ("file", "sec", "peak-", "energy-", "copy"))
    for res in used_files():
        src = os.path.join(ROOT, res[len("res://"):])
        base = os.path.basename(res)
        if not os.path.isfile(src):
            print("%-52s MISSING" % base[-52:])
            continue
        name = twin_name(res)
        if "loop" in base or "/music/" in res or "/padded/" in res:
            continue
        data, rate = sf.read(src, always_2d=True)
        sec = len(data) / float(rate)
        mono = data.mean(axis=1)
        loss_peak, loss_energy = fade_loss(mono, rate)
        gain_db = GAIN_DB.get(name, 0.0)
        need = (max(loss_peak, loss_energy) >= MIN_LOSS_DB and sec <= MAX_SEC) or gain_db != 0.0
        print("%-52s %6.2f %7.1f %7.1f  %s" % (base[-52:], sec, loss_peak, loss_energy, (name + ".wav") if need else "-"))
        if not need:
            continue
        keep.add(name + ".wav")
        if only_list:
            continue
        same = data.shape[1] == 1 or float(np.max(np.abs(data[:, 0] - data[:, 1]))) < 1e-4
        body = mono.reshape(-1, 1) if same else data
        body = body * (10.0 ** (gain_db / 20.0))
        pad = np.zeros((int(round(PAD_MS / 1000.0 * rate)), body.shape[1]))
        out = np.clip(np.concatenate([pad, body]), -0.999, 0.999)
        sf.write(os.path.join(out_dir, name + ".wav"), out, rate, subtype="PCM_16")
    if only_list:
        return
    # copies nobody needs any more
    for old in os.listdir(out_dir):
        if old.endswith(".wav") and old not in keep:
            os.remove(os.path.join(out_dir, old))
            if os.path.isfile(os.path.join(out_dir, old + ".import")):
                os.remove(os.path.join(out_dir, old + ".import"))
            print("removed old copy", old)
    print("%d padded copies in %s" % (len(keep), OUT))


if __name__ == "__main__":
    main()
