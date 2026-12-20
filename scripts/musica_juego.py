"""Música original de Adria Game: un bucle por momento del juego, sintetizado desde cero.

Uso: python3 scripts/musica_juego.py <carpeta_salida_wav>
Genera sala, fiesta, respondelo, adivinalo, dibujalo, mentiroso, votacion y podio (.wav estéreo que
empalman sin corte al repetirse). Después se pasan a mp3 con ffmpeg."""
import os
import sys
import wave

import numpy as np
from scipy.signal import fftconvolve, lfilter

SR = 44100
rng = np.random.default_rng(31)


def hz(m):
    return 440 * 2 ** ((m - 69) / 12)


def adsr(n, a=0.005, d=0.1, s=0.6, r=0.1, hold=None):
    t = np.arange(n) / SR
    hold = n / SR - r if hold is None else hold
    e = np.where(t < a, t / max(a, 1e-4), s + (1 - s) * np.exp(-(t - a) / max(d, 1e-4)))
    rel = np.clip((t - hold) / max(r, 1e-4), 0, 1)
    return e * (1 - rel)


def additive(freq, dur, weights, detune=0.0, vib=0.0, bright_decay=0.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    f = freq * (1 + vib * np.sin(2 * np.pi * 5.5 * t) * np.clip(t * 3, 0, 1))
    phase = 2 * np.pi * np.cumsum(f) / SR
    for k, w in enumerate(weights, start=1):
        if freq * k > SR / 2.2 or w == 0:
            continue
        damp = np.exp(-t * bright_decay * (k - 1)) if bright_decay else 1
        out += w * damp * np.sin(k * phase + k * 0.7)
        if detune:
            out += w * damp * np.sin(k * phase * (1 + detune) + k * 1.3)
    return out


SAW = [1 / k for k in range(1, 24)]
SQUARE = [1 / k if k % 2 else 0 for k in range(1, 24)]
SOFT = [1, 0.5, 0.25, 0.12, 0.06]


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    return lfilter([1 - a], [1, -a], x)


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


# --- Instrumentos -------------------------------------------------------------
def kick(g=1.0):
    n = int(0.35 * SR); t = np.arange(n) / SR
    x = np.sin(2 * np.pi * np.cumsum(48 + 130 * np.exp(-t * 30)) / SR) * np.exp(-t * 7)
    x += highpass(rng.standard_normal(n), 3000) * np.exp(-t * 200) * 0.3
    return x * g


def snare(g=1.0):
    n = int(0.25 * SR); t = np.arange(n) / SR
    body = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30)
    noise = highpass(rng.standard_normal(n), 1500) * np.exp(-t * 18)
    return (body * 0.6 + noise * 0.7) * g


def clap(g=1.0):
    n = int(0.3 * SR); t = np.arange(n) / SR
    e = sum(np.exp(-np.clip(t - d, 0, None) * 60) * (t >= d) for d in (0, 0.011, 0.022))
    e = e + 0.5 * np.exp(-np.clip(t - 0.03, 0, None) * 14) * (t >= 0.03)
    return highpass(rng.standard_normal(n), 1200) * e * 0.5 * g


def hat(g=1.0, open_=False):
    n = int((0.25 if open_ else 0.05) * SR); t = np.arange(n) / SR
    return highpass(rng.standard_normal(n), 7000) * np.exp(-t * (14 if open_ else 90)) * g


def shaker(g=1.0):
    n = int(0.08 * SR); t = np.arange(n) / SR
    return highpass(rng.standard_normal(n), 5000) * np.sin(np.pi * t / t[-1]) ** 2 * g


def bass(m, dur, kind='pluck', g=1.0):
    x = additive(hz(m), dur + 0.05, SAW[:10] if kind != 'sub' else [1, 0.3, 0.1])
    x = lowpass(x, 600 if kind == 'pluck' else 900)
    return x * adsr(len(x), 0.004, 0.18, 0.55, 0.05) * g


def pluck(m, dur=0.3, g=1.0):
    x = additive(hz(m), dur + 0.4, SAW[:12], detune=0.004, bright_decay=6)
    return x * adsr(len(x), 0.003, 0.12, 0.0, 0.1) * g


def marimba(m, g=1.0):
    n = int(0.6 * SR); t = np.arange(n) / SR
    f = hz(m)
    x = np.sin(2 * np.pi * f * t) * np.exp(-t * 7) + 0.35 * np.sin(2 * np.pi * f * 4 * t) * np.exp(-t * 25)
    return x * np.clip(t / 0.002, 0, 1) * g


def glock(m, g=1.0):
    n = int(1.2 * SR); t = np.arange(n) / SR
    f = hz(m)
    x = np.sin(2 * np.pi * f * t) * np.exp(-t * 3.5) + 0.4 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 9)
    return x * np.clip(t / 0.001, 0, 1) * g


def pad(notes, dur, g=1.0):
    x = sum(additive(hz(m), dur + 0.6, SAW[:8], detune=0.006) for m in notes)
    x = lowpass(x, 1400)
    return x * adsr(len(x), 0.25, 0.5, 0.8, 0.5, hold=dur) * g / len(notes)


def stab(notes, dur=0.18, g=1.0, kind=SAW):
    x = sum(additive(hz(m), dur + 0.2, kind[:14], detune=0.005, bright_decay=4) for m in notes)
    return x * adsr(len(x), 0.004, 0.08, 0.35, 0.08, hold=dur) * g / len(notes)


def lead(m, dur, g=1.0, kind=SQUARE):
    x = additive(hz(m), dur + 0.1, kind, vib=0.004)
    x = lowpass(x, 3500)
    return x * adsr(len(x), 0.01, 0.15, 0.7, 0.06, hold=dur) * g


def brass(notes, dur, g=1.0):
    x = sum(additive(hz(m), dur + 0.15, SAW[:16], detune=0.003, vib=0.003) for m in notes)
    t = np.arange(len(x)) / SR
    x = lowpass(x, 2400) * (0.6 + 0.4 * np.exp(-t * 4))
    return x * adsr(len(x), 0.03, 0.2, 0.75, 0.1, hold=dur) * g / len(notes)


# --- Mezcla -------------------------------------------------------------------
class Track:
    def __init__(self, bpm, bars, beats=4):
        self.beat = 60 / bpm
        self.length = bars * beats * self.beat
        n = int((self.length + 3) * SR)
        self.dry = np.zeros((n, 2))
        self.wet = np.zeros((n, 2))
        self.duck = np.ones(n)
        self.bars = bars
        self.beats = beats

    def at(self, bar, beat=0.0):
        return (bar * self.beats + beat) * self.beat

    def add(self, x, t, g=1.0, pan=0.0, rev=0.15):
        i = int(round(t * SR))
        j = min(len(self.dry), i + len(x))
        if j <= i:
            return
        left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        seg = x[:j - i] * g
        self.dry[i:j, 0] += seg * left * (1 - rev * 0.5)
        self.dry[i:j, 1] += seg * right * (1 - rev * 0.5)
        self.wet[i:j, 0] += seg * left * rev
        self.wet[i:j, 1] += seg * right * rev

    def pump(self, t, depth=0.35):
        i = int(t * SR)
        n = int(self.beat * 0.9 * SR)
        j = min(len(self.duck), i + n)
        curve = 1 - depth * np.exp(-np.arange(j - i) / SR * 9)
        self.duck[i:j] = np.minimum(self.duck[i:j], curve)

    def render(self, path):
        ir_n = int(1.8 * SR)
        t = np.arange(ir_n) / SR
        wet = np.zeros_like(self.wet)
        for c in range(2):
            ir = rng.standard_normal(ir_n) * np.exp(-t * 3.2)
            ir = lowpass(ir, 5000)
            ir /= np.sqrt((ir ** 2).sum())
            wet[:, c] = fftconvolve(self.wet[:, c], ir)[:len(self.wet)]
        mix = self.dry * self.duck[:, None] + wet * 0.9
        # Bucle sin costura: la cola que sobra se suma al principio.
        L = int(round(self.length * SR))
        tail = mix[L:]
        loop = mix[:L].copy()
        loop[:len(tail)] += tail[:L]
        # Compresión suave y normalización.
        loop = np.tanh(loop / np.abs(loop).max() * 1.6) / np.tanh(1.6)
        loop *= 0.89
        data = (loop * 32767).astype(np.int16)
        with wave.open(path, 'wb') as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data.tobytes())
        return self.length


def drums(tr, bar, style, fill=False):
    for b in range(tr.beats):
        t = tr.at(bar, b)
        if style in ('floor', 'big'):
            tr.add(kick(), t, 0.9, rev=0.02); tr.pump(t)
            if b % 2: tr.add(clap(), t, 0.55, pan=0.05, rev=0.25)
            tr.add(hat(), t + tr.beat / 2, 0.22, pan=0.35, rev=0.05)
            if style == 'big': tr.add(hat(open_=True), t + tr.beat / 2, 0.12, pan=-0.3, rev=0.1)
        elif style == 'bounce':
            if b in (0, 2) or (b == 3 and bar % 2): tr.add(kick(), t + (tr.beat / 2 if b == 3 else 0), 0.8, rev=0.02)
            if b % 2: tr.add(snare(), t, 0.45, rev=0.2)
            for h in range(2): tr.add(hat(), t + h * tr.beat / 2, 0.16 if h else 0.1, pan=0.3)
        elif style == 'swing':
            if b in (0, 2): tr.add(kick(), t, 0.65, rev=0.02)
            if b % 2: tr.add(snare(), t, 0.32, rev=0.3)
            tr.add(shaker(), t, 0.12, pan=-0.4); tr.add(shaker(), t + tr.beat * 0.66, 0.18, pan=-0.4)
        elif style == 'tick':
            if b in (0, 2): tr.add(kick(), t, 0.75, rev=0.02)
            if b == 2: tr.add(snare(), t, 0.3, rev=0.25)
            for h in range(4): tr.add(hat(), t + h * tr.beat / 4, 0.12 if h % 2 else 0.18, pan=0.4)
        elif style == 'drive':
            tr.add(kick(), t, 0.85, rev=0.02); tr.pump(t, 0.45)
            if b % 2: tr.add(snare(), t, 0.5, rev=0.25)
            for h in range(4): tr.add(hat(), t + h * tr.beat / 4, 0.1 + 0.08 * (h == 2), pan=0.3)
        elif style == 'soft':
            if b == 0: tr.add(kick(), t, 0.55, rev=0.02)
            if b == 2: tr.add(kick(), t + tr.beat / 2, 0.4, rev=0.02)
            if b % 2: tr.add(clap(), t, 0.3, rev=0.35)
            tr.add(shaker(), t + tr.beat / 2, 0.13, pan=0.4)
    if fill:
        t = tr.at(bar, tr.beats - 1)
        for k in range(4): tr.add(snare(), t + k * tr.beat / 4, 0.25 + 0.1 * k, rev=0.2)


def chord_notes(root, quality):
    shape = {'maj': [0, 4, 7], 'min': [0, 3, 7], 'maj7': [0, 4, 7, 11], 'min7': [0, 3, 7, 10],
             '7': [0, 4, 7, 10], 'sus': [0, 5, 7], 'add9': [0, 4, 7, 14]}[quality]
    return [root + s for s in shape]


# --- Temas --------------------------------------------------------------------
def sala():
    """Sala de espera: funky relajado, Rhodes y bajo con groove."""
    tr = Track(102, 16)
    prog = [(62, 'min7'), (67, '7'), (60, 'maj7'), (57, 'min7')]
    mel = [(0, 74), (0.75, 72), (1.5, 69), (2.5, 72), (3, 74), (5, 76), (5.5, 74), (6, 72), (7, 67)]
    for bar in range(16):
        root, q = prog[bar % 4]
        notes = chord_notes(root, q)
        drums(tr, bar, 'soft' if bar < 4 else 'bounce', fill=bar % 8 == 7)
        for b in (0, 1.5, 2.5, 3.5):
            tr.add(stab(notes, 0.22, kind=SOFT * 3), tr.at(bar, b), 0.32, pan=-0.2, rev=0.3)
        for b, off in ((0, 0), (0.75, 12), (1.5, 0), (2.5, 7), (3, 10), (3.5, 12)):
            tr.add(bass(root - 24 + off, tr.beat * 0.6), tr.at(bar, b), 0.55, rev=0.02)
        if bar >= 4 and bar % 2 == 0:
            for beat, m in mel:
                if beat < 8:
                    tr.add(marimba(m + (2 if bar % 8 >= 4 and beat > 4 else 0)), tr.at(bar, beat), 0.28, pan=0.25, rev=0.35)
    return tr


def fiesta():
    """La Gran Fiesta: house brillante con metales y campanitas, como el tráiler."""
    tr = Track(124, 16)
    prog = [(57, 'min'), (53, 'maj'), (60, 'maj'), (55, 'maj')]
    hook = [(0, 76), (0.5, 76), (1, 79), (1.5, 76), (2.5, 74), (3, 72), (4, 72), (4.5, 74), (5, 76), (6, 79), (6.5, 81), (7, 79)]
    for bar in range(16):
        root, q = prog[bar % 4]
        notes = chord_notes(root, q)
        drums(tr, bar, 'big' if bar >= 8 else 'floor', fill=bar in (7, 15))
        for b in range(8):
            tr.add(pluck(notes[b % 3] + 12, 0.12), tr.at(bar, b / 2), 0.22, pan=0.3 if b % 2 else -0.3, rev=0.25)
        for b in range(4):
            tr.add(bass(root - 24, tr.beat * 0.4), tr.at(bar, b + 0.5), 0.6, rev=0.02)
        tr.add(pad(notes, tr.at(1) * 0.98), tr.at(bar), 0.35, rev=0.4)
        if bar >= 4 and bar % 2 == 0:
            for beat, m in hook:
                tr.add(brass([m, m - 5 if bar >= 8 else m], tr.beat * 0.42), tr.at(bar, beat), 0.3, rev=0.25)
                if bar >= 8: tr.add(glock(m + 12), tr.at(bar, beat), 0.12, pan=0.4, rev=0.4)
    return tr


def respondelo():
    """Respóndelo: escritura con humor, pizzicato saltarín y silbidos."""
    tr = Track(112, 16)
    prog = [(60, 'maj'), (65, 'maj'), (67, 'maj'), (60, 'maj'), (57, 'min'), (62, 'min'), (67, '7'), (60, 'maj')]
    mel = [(0, 72), (0.5, 76), (1, 79), (2, 77), (2.5, 76), (3, 74)]
    for bar in range(16):
        root, q = prog[bar % 8]
        notes = chord_notes(root, q)
        drums(tr, bar, 'bounce', fill=bar % 8 == 7)
        for b, off in ((0, 0), (1, 7), (2, 12), (3, 7)):
            tr.add(bass(root - 24 + off, tr.beat * 0.35, 'sub'), tr.at(bar, b), 0.6, rev=0.02)
        for b in (0.5, 1.5, 2.5, 3.5):
            for k, m in enumerate(notes):
                tr.add(pluck(m, 0.08), tr.at(bar, b) + k * 0.006, 0.12, pan=-0.3, rev=0.2)
        if bar % 2 == 0 and bar >= 2:
            for beat, m in mel:
                shift = {0: 0, 2: 5, 4: 7, 6: 0}[bar % 8 if bar % 8 in (0, 2, 4, 6) else 0]
                tr.add(lead(m + shift - (12 if bar >= 8 else 0), tr.beat * 0.4, kind=[1, 0.2, 0.05]), tr.at(bar, beat), 0.22, pan=0.25, rev=0.35)
    return tr


def adivinalo():
    """Adivínalo: concurso, arpegios con tensión y reloj de fondo."""
    tr = Track(118, 16)
    prog = [(57, 'min'), (57, 'min'), (53, 'maj7'), (55, 'maj'), (57, 'min'), (52, 'maj'), (53, 'maj'), (52, '7')]
    for bar in range(16):
        root, q = prog[bar % 8]
        notes = chord_notes(root, q)
        drums(tr, bar, 'tick', fill=bar % 8 == 7)
        arp = notes + [notes[0] + 12]
        for k in range(16):
            m = arp[[0, 1, 2, 3, 2, 1, 2, 3][k % 8]] + 12
            tr.add(pluck(m, 0.06), tr.at(bar, k / 4), 0.11 + 0.05 * (k % 4 == 0), pan=0.35 if k % 2 else -0.35, rev=0.25)
        for b in (0, 1.5, 2, 3):
            tr.add(bass(root - 24, tr.beat * 0.5), tr.at(bar, b), 0.55, rev=0.02)
        if bar >= 8:
            tr.add(pad(notes, tr.at(1) * 0.98), tr.at(bar), 0.3, rev=0.45)
            if bar % 2:
                tr.add(lead(notes[-1] + 12, tr.beat * 1.5, kind=SAW[:6]), tr.at(bar, 2), 0.14, rev=0.4)
    return tr


def dibujalo():
    """Dibújalo: lo-fi tranquilo con marimba para concentrarse dibujando."""
    tr = Track(96, 16)
    prog = [(65, 'maj7'), (64, 'min7'), (62, 'min7'), (67, '7')]
    mel = [(0, 76), (1, 79), (1.5, 81), (2, 79), (3, 76), (4.5, 74), (5, 72), (6, 74)]
    for bar in range(16):
        root, q = prog[bar % 4]
        notes = chord_notes(root, q)
        drums(tr, bar, 'swing' if bar >= 2 else 'soft')
        tr.add(pad(notes, tr.at(1) * 0.98), tr.at(bar), 0.4, rev=0.5)
        for b, off in ((0, 0), (1.66, 7), (2, 12), (3.33, 7)):
            tr.add(bass(root - 24 + off, tr.beat * 0.5, 'sub'), tr.at(bar, b), 0.5, rev=0.02)
        for b in (0.66, 2.66):
            for m in notes[1:]:
                tr.add(marimba(m), tr.at(bar, b), 0.12, pan=-0.3, rev=0.35)
        if bar >= 4 and bar % 2 == 0:
            for beat, m in mel:
                tr.add(marimba(m + (0 if bar % 8 < 4 else -3)), tr.at(bar, beat), 0.3, pan=0.3, rev=0.4)
    return tr


def mentiroso():
    """Mentiroso: sigiloso y pícaro, bajo a saltos y pizzicatos en menor, para pensar una buena trola."""
    tr = Track(104, 16)
    prog = [(57, 'min'), (57, 'min'), (53, 'maj7'), (52, '7')]
    sneak = [(0, 69), (0.5, 72), (1, 71), (1.5, 69), (2.5, 68), (3, 69)]
    for bar in range(16):
        root, q = prog[bar % 4]
        notes = chord_notes(root, q)
        drums(tr, bar, 'swing' if bar >= 2 else 'soft', fill=bar % 8 == 7)
        for b, off in ((0, 0), (0.75, 12), (1.5, 7), (2, 0), (2.75, 12), (3.5, 7)):
            tr.add(bass(root - 24 + off, tr.beat * 0.25), tr.at(bar, b), 0.5, rev=0.02)
        for b in (1, 3):
            for m in notes:
                tr.add(pluck(m + 12, 0.05), tr.at(bar, b), 0.1, pan=-0.3, rev=0.3)
        if bar >= 4:
            for beat, m in sneak:
                tr.add(pluck(m + 12 + (0 if bar % 8 < 4 else -2), 0.08), tr.at(bar, beat), 0.24, pan=0.3, rev=0.35)
        if bar >= 8 and bar % 2:
            tr.add(glock(notes[0] + 24), tr.at(bar, 3.5), 0.08, pan=0.4, rev=0.5)
            tr.add(pad(notes, tr.at(1) * 0.98), tr.at(bar), 0.22, rev=0.5)
    return tr


def votacion():
    """Votación: pulso intenso, bajo en semicorcheas y suspense."""
    tr = Track(128, 16)
    prog = [(62, 'min'), (58, 'maj'), (60, 'maj'), (57, 'sus')]
    riff = [(0, 74), (0.75, 77), (1.5, 74), (2, 81), (3, 79), (3.5, 77)]
    for bar in range(16):
        root, q = prog[bar % 4]
        notes = chord_notes(root, q)
        drums(tr, bar, 'drive', fill=bar % 4 == 3)
        for k in range(8):
            tr.add(bass(root - 24 + (12 if k % 4 == 3 else 0), tr.beat * 0.3), tr.at(bar, k / 2), 0.55, rev=0.02)
        for b in (0, 0.75, 1.5, 2.5, 3.25):
            tr.add(stab([n + 12 for n in notes], 0.14), tr.at(bar, b), 0.22, pan=-0.25, rev=0.3)
        if bar >= 4:
            for beat, m in riff:
                tr.add(lead(m + (0 if bar % 8 < 4 else 2), tr.beat * 0.35, kind=SAW[:10]), tr.at(bar, beat), 0.17, pan=0.25, rev=0.3)
        if bar % 4 == 3:
            n = int(tr.beat * 4 * SR); t = np.arange(n) / SR
            rise = highpass(rng.standard_normal(n), 2000) * (t / t[-1]) ** 2
            tr.add(rise, tr.at(bar), 0.12, rev=0.3)
    return tr


def podio():
    """Podio: fanfarria triunfal con metales, timbales y campanas."""
    tr = Track(120, 16)
    prog = [(60, 'maj'), (65, 'maj'), (67, 'maj'), (60, 'maj'), (57, 'min'), (65, 'maj'), (67, 'sus'), (67, 'maj')]
    fanfare = [(0, 72), (0.66, 72), (1, 72), (2, 79), (3, 77), (3.33, 76), (3.66, 74)]
    for bar in range(16):
        root, q = prog[bar % 8]
        notes = chord_notes(root, q)
        drums(tr, bar, 'big' if bar >= 4 else 'floor', fill=bar % 8 == 7)
        tr.add(brass([n + 12 for n in notes], tr.beat * 0.9), tr.at(bar), 0.35, rev=0.3)
        tr.add(brass([n + 12 for n in notes], tr.beat * 0.4), tr.at(bar, 2.5), 0.25, rev=0.3)
        tr.add(pad(notes, tr.at(1) * 0.98), tr.at(bar), 0.3, rev=0.45)
        for b in range(4):
            tr.add(bass(root - 24, tr.beat * 0.8), tr.at(bar, b), 0.55, rev=0.02)
        if bar % 2 == 0:
            for beat, m in fanfare:
                tr.add(lead(m + (5 if bar % 8 == 4 else 0), tr.beat * 0.3, kind=SAW[:12]), tr.at(bar, beat), 0.2, pan=0.2, rev=0.35)
        else:
            for k, m in enumerate([84, 88, 91, 96]):
                tr.add(glock(m), tr.at(bar, 2 + k * 0.25), 0.1, pan=0.4, rev=0.45)
    return tr


THEMES = {'sala': sala, 'fiesta': fiesta, 'respondelo': respondelo, 'adivinalo': adivinalo,
          'dibujalo': dibujalo, 'mentiroso': mentiroso, 'votacion': votacion, 'podio': podio}

if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    only = sys.argv[2:] or list(THEMES)
    for name in only:
        length = THEMES[name]().render(os.path.join(out, name + '.wav'))
        print(name, round(length, 4))
