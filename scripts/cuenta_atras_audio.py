"""Sonido del vídeo de la cuenta atrás de La Gran Fiesta (7 s): golpes en 3-2-1, subida,
gran golpe con «¡Que empiece La Gran Fiesta!» y un remate musical.

Uso: python3 scripts/cuenta_atras_audio.py <voz.mp3> <salida.wav>"""
import subprocess
import sys
import wave

import numpy as np

import musica_juego as M

SR = M.SR
DUR = 7.0
NUMBERS = [0.9, 1.65, 2.4, 3.15]   # 4, 3, 2, 1
GO = 3.9


def load_voice(path):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-f', 's16le', '-ac', '1', '-ar', str(SR), '-'],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.int16) / 32768


def whoosh(d, up=True):
    n = int(d * SR); t = np.arange(n) / SR
    x = M.rng.standard_normal(n)
    cut = 500 + 6000 * ((t / d) if up else (1 - t / d)) ** 2
    out = np.zeros(n); a = 0.0
    for i in range(0, n, 256):
        seg = x[i:i + 256]
        out[i:i + 256] = M.lowpass(seg, cut[i])
    return out * np.sin(np.pi * t / d) ** 2


def main(voice_path, out_path):
    tr = M.Track(124, 4)
    tr.length = DUR
    tr.dry = np.zeros((int((DUR + 3) * SR), 2)); tr.wet = np.zeros_like(tr.dry); tr.duck = np.ones(len(tr.dry))
    # «Adria Game presenta…»: barrido suave y campanitas.
    tr.add(whoosh(0.8), 0.0, 0.35, rev=0.4)
    for k, m in enumerate([84, 88, 91]):
        tr.add(M.glock(m), 0.15 + k * 0.12, 0.18, pan=-0.3 + 0.3 * k, rev=0.5)
    # 4, 3, 2, 1: golpe de bombo + caja + nota que sube.
    for i, t in enumerate(NUMBERS):
        tr.add(M.kick(), t, 1.0, rev=0.05)
        tr.add(M.clap(), t, 0.5, rev=0.3)
        tr.add(M.brass([60 + 2 * i, 67 + 2 * i], 0.25), t, 0.5, rev=0.35)
        tr.add(M.bass(36 + 2 * i, 0.5), t, 0.6, rev=0.02)
    # Redoble y subida hacia el logo.
    for k in range(16):
        tr.add(M.snare(), NUMBERS[-1] + 0.25 + k * (0.5 / 16), 0.15 + 0.35 * k / 16, rev=0.2)
    tr.add(whoosh(1.0), GO - 0.95, 0.5, rev=0.3)
    # ¡A jugar!: golpe grande, acorde de metales y destellos de confeti.
    n = int(1.6 * SR); t = np.arange(n) / SR
    boom = np.sin(2 * np.pi * np.cumsum(40 + 120 * np.exp(-t * 10)) / SR) * np.exp(-t * 2.5)
    tr.add(boom, GO, 1.0, rev=0.1)
    tr.add(M.clap(), GO, 0.8, rev=0.5)
    tr.add(M.hat(open_=True), GO, 0.5, rev=0.4)
    tr.add(M.brass([60, 64, 67, 72], 1.6), GO, 0.6, rev=0.45)
    tr.add(M.pad([48, 55, 60, 64], 2.2), GO, 0.5, rev=0.5)
    for k in range(14):
        tr.add(M.glock(84 + [0, 4, 7, 12, 16, 19, 24][k % 7]), GO + 0.15 + k * 0.09, 0.09, pan=(-1) ** k * 0.6, rev=0.5)
    # Remate de house corto bajo la voz, que se apaga al final.
    beat = 60 / 124
    for b in range(5):
        tb = GO + 0.5 + b * beat
        tr.add(M.kick(), tb, 0.45, rev=0.02)
        tr.add(M.hat(), tb + beat / 2, 0.15, pan=0.3)
        tr.add(M.pluck(72 + [0, 4, 7, 4, 0][b], 0.12), tb + beat / 2, 0.18, pan=-0.3, rev=0.3)
    # Mezcla (sin plegar la cola: el vídeo no se repite).
    ir_n = int(1.6 * SR); ti = np.arange(ir_n) / SR
    wet = np.zeros_like(tr.wet)
    for c in range(2):
        ir = M.lowpass(M.rng.standard_normal(ir_n) * np.exp(-ti * 3.5), 5000)
        ir /= np.sqrt((ir ** 2).sum())
        wet[:, c] = M.fftconvolve(tr.wet[:, c], ir)[:len(tr.wet)]
    fx = (tr.dry + wet * 0.9)[:int(DUR * SR)]
    fx = np.tanh(fx / np.abs(fx).max() * 1.5) / np.tanh(1.5) * 0.55
    # Voz encima, con la música algo más baja mientras habla.
    voice = load_voice(voice_path)
    voice = voice / np.abs(voice).max() * 0.95
    i = int((GO + 0.15) * SR)
    j = min(len(fx), i + len(voice))
    env = np.ones(len(fx))
    env[i:j] = 0.55
    fx *= env[:, None]
    fx[i:j] += voice[:j - i, None]
    fade = int(0.6 * SR)
    fx[-fade:] *= np.linspace(1, 0, fade)[:, None]
    fx = np.clip(fx, -1, 1)
    with wave.open(out_path, 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((fx * 32767).astype(np.int16).tobytes())
    print('voz termina en', round((i + len(voice)) / SR, 2))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
