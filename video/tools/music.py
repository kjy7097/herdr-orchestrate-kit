"""Soundtrack: a 96 BPM bed (Am-F-C-G) plus effects on the film's visible actions. numpy → WAV → ffmpeg loudnorm.

Run: <python with numpy> tools/music.py   (from the project root). Effect times match tools/gen.py.
"""
import os
import subprocess
import wave

import numpy as np

SR, DUR, BPM = 48000, 85.8, 96
BEAT = 60.0 / BPM
N = int(SR * DUR)
rng = np.random.default_rng(7)  # seeded: the same file every run
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def t_axis(n):
    return np.arange(n) / SR


def env_adsr(n, a, d, s, r):
    e = np.ones(n) * s
    na, nd, nr = int(a * SR), int(d * SR), int(r * SR)
    na, nd, nr = min(na, n), min(nd, max(n - na, 0)), min(nr, n)
    e[:na] = np.linspace(0, 1, na, endpoint=False)
    e[na:na + nd] = np.linspace(1, s, nd, endpoint=False)
    if nr:
        e[-nr:] *= np.linspace(1, 0, nr)
    return e


def lowpass(x, cutoff):
    # one-pole low-pass, enough to soften the pad
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y


def note(f):
    return 440.0 * 2 ** ((f - 69) / 12)


def place(buf, sig, start):
    i = int(start * SR)
    j = min(len(buf), i + len(sig))
    if i < len(buf):
        buf[i:j] += sig[: j - i]


music = np.zeros(N)
# chords per bar (4 beats): Am F C G, midi notes
CHORDS = [[57, 60, 64], [53, 57, 60], [48, 55, 64], [55, 59, 62]]
BASS = [45, 41, 36, 43]
bar = 4 * BEAT
nbars = int(DUR / bar) + 1
for b in range(nbars):
    t0 = b * bar
    ch, bs = CHORDS[b % 4], BASS[b % 4]
    n = int(bar * SR)
    tt = t_axis(n)
    pad = sum(np.sin(2 * np.pi * note(m) * tt) + 0.35 * np.sin(2 * np.pi * note(m) * 2.003 * tt) for m in ch)
    pad *= env_adsr(n, 0.35, 0.3, 0.8, 0.5) * 0.06
    place(music, pad, t0)
    # bass on beats 1 and 3
    for k in (0, 2):
        nb = int(1.6 * BEAT * SR)
        tb = t_axis(nb)
        bsig = (np.sin(2 * np.pi * note(bs) * tb) + 0.3 * np.sin(2 * np.pi * note(bs) * 2 * tb)) * env_adsr(nb, 0.01, 0.2, 0.6, 0.3) * 0.16
        place(music, bsig, t0 + k * BEAT)
    # pluck arpeggio on eighths, from bar 2 on (the film's first bar stays sparse)
    if b >= 1:
        arp = [ch[0] + 12, ch[1] + 12, ch[2] + 12, ch[1] + 12]
        for k in range(8):
            m = arp[k % 4]
            npk = int(0.35 * SR)
            tp = t_axis(npk)
            pk = (np.sin(2 * np.pi * note(m) * tp) * 0.7 + 0.3 * np.sin(2 * np.pi * note(m) * 3 * tp)) * np.exp(-tp * 9) * 0.05
            place(music, pk, t0 + k * BEAT / 2)
    # soft kick on every beat, hat on off-beats, from bar 2
    if b >= 1:
        for k in range(4):
            nk = int(0.25 * SR)
            tk = t_axis(nk)
            f = 110 * np.exp(-tk * 18) + 42
            kick = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tk * 14) * 0.22
            place(music, kick, t0 + k * BEAT)
            nh = int(0.05 * SR)
            hat = rng.standard_normal(nh) * np.exp(-t_axis(nh) * 80) * 0.025
            hat = hat - lowpass(hat, 6000)
            place(music, hat, t0 + k * BEAT + BEAT / 2)

music_env = np.ones(N)
fade_in = int(0.6 * SR)
music_env[:fade_in] = np.linspace(0, 1, fade_in)
fade_out_start = int((DUR - 2.5) * SR)
music_env[fade_out_start:] = np.linspace(1, 0, N - fade_out_start)
music *= music_env

sfx = np.zeros(N)


def whoosh(start, length=0.5, take=0):
    n = int(length * SR)
    x = rng.standard_normal(n)
    cut = [1800, 2600, 1300][take % 3]
    x = lowpass(x, cut)
    e = np.sin(np.linspace(0, np.pi, n)) ** (1.5 + take * 0.4)
    place(sfx, x * e * 0.5, start - length * 0.45)


def tick(start, amp=0.08):
    n = int(0.018 * SR)
    x = rng.standard_normal(n) * np.exp(-t_axis(n) * 400)
    x = x - lowpass(x, 3000)
    place(sfx, x * amp, start)


def pop(start, amp=0.3):
    n = int(0.12 * SR)
    tt = t_axis(n)
    f = 240 * np.exp(-tt * 30) + 90
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt * 35)
    place(sfx, x * amp, start + 1 / 30)


def riser(end, length=2.0):
    n = int(length * SR)
    x = rng.standard_normal(n)
    out = np.zeros(n)
    seg = n // 8
    for k in range(8):  # rising brightness
        out[k * seg:(k + 1) * seg] = lowpass(x[k * seg:(k + 1) * seg], 600 + k * 700)
    out *= np.linspace(0, 1, n) ** 2 * 0.35
    place(sfx, out, end - length)
    nb = int(0.5 * SR)
    tb = t_axis(nb)
    boom = np.sin(2 * np.pi * np.cumsum(70 * np.exp(-tb * 6) + 38) / SR) * np.exp(-tb * 7) * 0.45
    place(sfx, boom, end)


for i, t in enumerate([4.4, 5.6, 29.0, 42.0, 51.0, 55.5, 72.8]):  # camera moves
    whoosh(t + 0.35, 0.55, i)
for i in range(len("이 계획 herdr로 해")):
    tick(6.7 + i * 0.075)
for i in range(len("herdr --remote me@workpc --session demo")):
    tick(42.9 + i * 0.036, 0.05)
for t in (12.9, 13.1, 13.3):  # task tags land
    pop(t, 0.12)
pop(20.2, 0.3)  # orch.sh drops
for t in (22.6, 23.8, 25.0):  # table cells
    pop(t, 0.15)
pop(53.2, 0.4)  # PASS stamp
for t in (56.3, 57.0, 59.4, 60.2, 61.0):  # verify-law role cards
    pop(t, 0.1)
pop(58.7, 0.25)  # laws chip
pop(65.0, 0.3)  # laws chip lights
for t in (68.4, 69.9):  # config chips
    pop(t, 0.1)
tick(69.3, 0.2)  # switch flip
for i in range(3):  # commits
    pop(74.2 + i * 0.35, 0.22)
riser(78.8, 1.8)  # into the end card

mix = music + sfx
mix /= max(1e-9, np.max(np.abs(mix))) / 0.9
stereo = np.stack([mix, mix], axis=1)
raw = os.path.join(ROOT, "assets", "audio", "soundtrack-raw.wav")
with wave.open(raw, "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((stereo * 32767).astype(np.int16).tobytes())
out = os.path.join(ROOT, "assets", "audio", "soundtrack.wav")
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", "loudnorm=I=-15:TP=-1.5:LRA=11", "-ar", "48000", out], check=True)
os.remove(raw)
print("wrote", out)
