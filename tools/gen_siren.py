"""Procedural police siren (wail) for Big Head Ranch: sine sweep with a few harmonics.
Writes assets/audio/sfx/siren_wail.wav (loopable, 22.05 kHz mono 16-bit). No samples used."""
import math, struct, wave, os

RATE = 22050
DUR = 4.0              # two full up/down sweeps
LOW, HIGH = 620.0, 1320.0
n = int(RATE * DUR)
# frequency curve: smooth rise/fall, two cycles
freqs = [LOW + (HIGH - LOW) * (0.5 - 0.5 * math.cos(2 * math.pi * 2 * i / n)) for i in range(n)]
cycles = sum(freqs) / RATE
scale = round(cycles) / cycles      # make the phase end on a whole cycle -> seamless loop
phase = 0.0
out = bytearray()
for i in range(n):
    f = freqs[i] * scale
    phase += 2 * math.pi * f / RATE
    s = math.sin(phase) + 0.35 * math.sin(2 * phase) + 0.18 * math.sin(3 * phase) + 0.08 * math.sin(5 * phase)
    s = math.tanh(s * 1.4) * 0.55   # a little grit, like a loudspeaker horn
    out += struct.pack('<h', int(max(-1.0, min(1.0, s)) * 32767))
path = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio', 'sfx', 'siren_wail.wav')
with wave.open(path, 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE); w.writeframes(bytes(out))
print('wrote', os.path.normpath(path), n, 'samples')
