#!/usr/bin/env python3
"""How evenly does another player move on my screen?  A small model, no game needed.

    python tools/netsim.py

Sender: frames at some fps, 120 physics ticks a second (at most 8 a frame, like the game), one
position packet every 50 ms of ticks, packets leave at the end of the frame.  Receiver: frames at
some fps, packets are read once at the start of a frame.  The runner moves at a perfectly steady
speed, so every change of speed on the receiving screen is the fault of the replay.

  old  = how the game replayed positions before: stamped with the moment they arrived (1 ms clock),
         moved on physics ticks.
  tick = stamped with the sender's physics tick + the usual delay (Net.SteadyClock): very even, but
         falls apart when the sender's PC cannot keep up (ticks get skipped, its clock runs slow).
  new  = what the game does now: the sender's movement clock never loses time (Player._send_state),
         the receiver stamps with Net.SteadyClock and replays on the frame clock (Player._remote_update).

Printed per case: speed wobble in % (0 = perfectly even), worst single frame, and how often the
replay ran out of positions.  Keep this file in step with those three functions.
"""
import math
import random

V = 5.76          # running speed, m/s
TPS = 120.0       # physics ticks a second
MAX_STEPS = 8     # physics ticks a frame at most
SEND = 0.05       # seconds between position packets
INTERP = 0.12     # Player.INTERP_DELAY


def frames(fps, secs, jit, rng, hitch_every=0.0, hitch_len=0.0):
    t = 0.0
    out = []
    next_hitch = hitch_every
    while t < secs:
        dt = (1.0 / fps) * (1.0 + rng.uniform(-jit, jit))
        if hitch_every > 0.0 and t > next_hitch:
            dt += hitch_len
            next_hitch += hitch_every
        t += dt
        out.append(t)
    return out


def sender(fs, secs, jit, rng, net, net_jit, hitch_every, hitch_len, keep_time):
    """list of (arrival time, time written on the packet, position)"""
    out = []
    acc = 0.0
    pos = 0.0
    send_t = 0.0
    prev = 0.0
    clock = 0.0
    for t in frames(fs, secs, jit, rng, hitch_every, hitch_len):
        acc += t - prev
        prev = t
        n = min(int(acc * TPS), MAX_STEPS)
        acc -= n / TPS
        if acc > MAX_STEPS / TPS:
            acc = 0.0   # the engine drops the time it cannot catch up
        for _ in range(n):
            clock += 1.0 / TPS
            if keep_time and t - clock > (MAX_STEPS + 1.2) / TPS:   # Player._send_state
                clock = t - (MAX_STEPS - 1) / TPS
            pos += V / TPS
            send_t += 1.0 / TPS
            if send_t >= SEND:
                send_t = 0.0
                out.append((t + net + rng.uniform(0.0, net_jit), clock, pos))
    out.sort()
    return out


class SteadyClock:   # Net.SteadyClock
    def __init__(self):
        self.delay = None
        self.odd = -1.0

    def stamp(self, sent, now):
        d = now - sent
        if self.delay is None:
            self.delay = d
        elif abs(d - self.delay) > 0.25:
            if self.odd < 0.0:
                self.odd = now
            elif now - self.odd > 0.35:
                self.delay = d
                self.odd = -1.0
        else:
            self.odd = -1.0
            self.delay += (d - self.delay) * 0.1
        return sent + self.delay


def interp(snaps, rt, cur):
    while len(snaps) > 2 and snaps[1][0] <= rt:
        snaps.pop(0)
    if not snaps:
        return cur
    a = snaps[0]
    if len(snaps) >= 2:
        b = snaps[1]
        t = max(0.0, min((rt - a[0]) / max(b[0] - a[0], 0.001), 1.2))
        return a[1] + (b[1] - a[1]) * t
    return cur + (a[1] - cur) * 0.3


def wobble(pos, dts, skip):
    sp = [(pos[i] - pos[i - 1]) / max(dts[i], 1e-5) for i in range(1, len(pos))][skip:]
    mean = sum(sp) / len(sp)
    e = 0.0
    worst = 0.0
    n = 0
    for i in range(6, len(sp) - 6):
        around = sum(sp[i - 6:i + 7]) / 13.0
        e += (sp[i] - around) ** 2
        worst = max(worst, abs(sp[i] - around))
        n += 1
    return math.sqrt(e / n) / mean * 100.0, worst / mean * 100.0


def replay_old(pk, fts):
    snaps = []
    cur = 0.0
    pos = []
    dts = []
    i = 0
    acc = 0.0
    prev = 0.0
    for t in fts:
        dt = t - prev
        prev = t
        ms = math.floor(t * 1000.0) / 1000.0
        while i < len(pk) and pk[i][0] <= t:
            snaps.append((ms, pk[i][2]))
            i += 1
        acc += dt
        n = min(int(acc * TPS), MAX_STEPS)
        acc -= n / TPS
        for _ in range(n):
            cur = interp(snaps, ms - INTERP, cur)
        pos.append(cur)
        dts.append(dt)
    return pos, dts, 0.0


def replay_new(pk, fts):
    ck = SteadyClock()
    snaps = []
    cur = 0.0
    pos = []
    dts = []
    i = 0
    prev = 0.0
    rt = None
    dry = 0
    for t in fts:
        dt = t - prev
        prev = t
        while i < len(pk) and pk[i][0] <= t:
            snaps.append((ck.stamp(pk[i][1], t), pk[i][2]))
            i += 1
        want = t - INTERP          # Player._remote_update
        rt = want if rt is None else rt + dt
        if abs(want - rt) > 0.1:
            rt = want
        else:
            rt += (want - rt) * min(dt * 2.0, 1.0)
        if snaps and rt > snaps[-1][0]:
            dry += 1
        cur = interp(snaps, rt, cur)
        pos.append(cur)
        dts.append(dt)
    return pos, dts, dry * 100.0 / len(fts)


def run(fs, fr, net=0.002, net_jit=0.001, jit=0.08, secs=20.0, seed=1, hitch_every=0.0, hitch_len=0.0):
    fts = frames(fr, secs, jit, random.Random(seed + 100))
    skip = int(2.0 * fr)
    out = []
    for keep_time, replay in ((False, replay_old), (False, replay_new), (True, replay_new)):
        pk = sender(fs, secs, jit, random.Random(seed), net, net_jit, hitch_every, hitch_len, keep_time)
        pos, dts, dry = replay(pk, fts)
        w = wobble(pos, dts, skip)
        out.append((w[0], w[1], dry))
    return out


CASES = [
    ("same Wi-Fi, 144 fps -> 144 fps", dict(fs=144, fr=144)),
    ("same Wi-Fi, 60 -> 60", dict(fs=60, fr=60)),
    ("same Wi-Fi, 60 -> 144", dict(fs=60, fr=144)),
    ("same Wi-Fi, 144 -> 60", dict(fs=144, fr=60)),
    ("same Wi-Fi, 30 -> 60", dict(fs=30, fr=60)),
    ("same Wi-Fi, 20 -> 52", dict(fs=20, fr=52)),
    ("same Wi-Fi, 15 -> 52", dict(fs=15, fr=52)),
    ("sender too slow, 12 -> 52", dict(fs=12, fr=52)),
    ("sender too slow, 10 -> 52", dict(fs=10, fr=52)),
    ("internet 45-57 ms, 60 -> 60", dict(fs=60, fr=60, net=0.045, net_jit=0.012)),
    ("internet 45-57 ms, 30 -> 90", dict(fs=30, fr=90, net=0.045, net_jit=0.012)),
    ("internet 45-57 ms, 60 -> 30", dict(fs=60, fr=30, net=0.045, net_jit=0.012)),
    ("sender hitches 150 ms every 3 s, 60 -> 60", dict(fs=60, fr=60, hitch_every=3.0, hitch_len=0.15)),
    ("struggling sender (18 fps, 200 ms hitches)", dict(fs=18, fr=52, jit=0.3, hitch_every=2.0, hitch_len=0.2)),
]

if __name__ == "__main__":
    print("%-44s %-22s %-28s %-28s" % ("case", "old", "tick", "new"))
    for label, kw in CASES:
        r = run(**kw)
        print("%-44s %-22s %-28s %-28s" % (
            label,
            "%.1f%% (worst %.0f%%)" % (r[0][0], r[0][1]),
            "%.1f%% (worst %.0f%%, dry %.0f%%)" % r[1],
            "%.1f%% (worst %.0f%%, dry %.0f%%)" % r[2]))
