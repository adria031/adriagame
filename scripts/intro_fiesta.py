"""Cabecera de La Gran Fiesta (10 s, sin sonido: la música y los efectos los pone la tele).
Uso: python3 intro_fiesta.py preview t1,t2,...  |  python3 intro_fiesta.py render salida.mp4"""
import sys, os, math, subprocess, random
import cairo
import render as R
from render import W, H, FPS, MEDIA, CREAM, PINK, CYAN, YELLOW, MINT, PURPLE, INK, clamp, ease, back, png, Clip, image, sparkles

DUR = 10.0
FONT = 'Fredoka SemiBold'   # la letra del juego

def text_path(cr, t, size):
    cr.select_font_face(FONT, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL); cr.set_font_size(size)
    e = cr.text_extents(t); cr.move_to(-e.x_bearing - e.width / 2, -e.y_bearing - e.height / 2); cr.text_path(t)
    return e
R.text_path = text_path          # títulos y rótulos con Fredoka
from render import title

def pill(cr, t, x, y, size, fill=YELLOW, k=1.0, rot=0.0):
    if k <= 0.01: return
    cr.save(); cr.translate(x, y); cr.rotate(rot); cr.scale(k, k)
    cr.select_font_face(FONT, cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_NORMAL); cr.set_font_size(size)
    e = cr.text_extents(t); w, h = e.width + size * 1.3, size * 1.75
    R.rrect(cr, -w / 2 + 8, -h / 2 + 10, w, h, h / 2); cr.set_source_rgba(*INK); cr.fill()
    R.rrect(cr, -w / 2, -h / 2, w, h, h / 2); R.fill_stroke(cr, fill, size * 0.12)
    cr.move_to(-e.x_bearing - e.width / 2, -e.y_bearing - e.height / 2); cr.set_source_rgba(*INK); cr.show_text(t)
    cr.restore()

BG = Clip(f'{MEDIA}/bg/fondo_fiesta_loop.mp4', 0, DUR)
WIPE = Clip(f'{MEDIA}/transitions/transicion_fiesta.webm', 0, 1.8, alpha=True)
MODES = [('respondelo', 'Respóndelo', PINK), ('adivinalo', 'Adivínalo', YELLOW), ('dibujalo', 'Dibújalo', CYAN)]
LOGO_T = 4.6

def spotlights(cr, t, alpha):
    """Dos focos de plató que barren el escenario."""
    for i, (x0, phase) in enumerate([(380, 0.0), (1540, 1.7)]):
        a = math.sin(t * 1.6 + phase) * 0.42
        cr.save(); cr.translate(x0, -60); cr.rotate(a)
        g = cairo.LinearGradient(0, 0, 0, H * 1.25)
        g.add_color_stop_rgba(0, 1, 1, 0.9, 0.42 * alpha); g.add_color_stop_rgba(1, 1, 1, 0.9, 0)
        cr.move_to(-30, 0); cr.line_to(30, 0); cr.line_to(330, H * 1.25); cr.line_to(-330, H * 1.25); cr.close_path()
        cr.set_source(g); cr.fill(); cr.restore()

def confetti(cr, t, t0, n=70, seed=9):
    if t < t0: return
    r = random.Random(seed); lt = t - t0
    for i in range(n):
        x = r.uniform(0, W); vy = r.uniform(260, 520); delay = r.uniform(0, 1.2); col = r.choice([PINK, CYAN, YELLOW, MINT, PURPLE])
        y = -40 + (lt - delay) * vy
        if lt < delay or y > H + 40: continue
        cr.save(); cr.translate(x + 40 * math.sin(lt * 3 + i), y); cr.rotate(lt * r.uniform(-6, 6))
        cr.rectangle(-9, -16, 18, 32); cr.set_source_rgba(*col); cr.fill_preserve()
        cr.set_source_rgba(*INK); cr.set_line_width(3); cr.stroke(); cr.restore()

def frame(t):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H); cr = cairo.Context(s)
    cr.set_source_surface(BG.surface(t), 0, 0); cr.paint()
    # 0–2,3 s: luces de plató y «Adria Game presenta…»
    dark = 0.55 * (1 - ease((t - 3.8) / 0.8))
    cr.set_source_rgba(0.06, 0.03, 0.14, dark); cr.paint()
    spotlights(cr, t, 1 - ease((t - 4.0) / 0.6))
    a = ease((t - 0.3) / 0.4) * (1 - ease((t - 2.0) / 0.3))
    title(cr, 'Adria Game presenta…', W / 2, H / 2, 110, CREAM, back((t - 0.3) / 0.5), -0.02, alpha=a)
    # 2,3–4,6 s: los tres juegos entran uno a uno y se juntan
    if 2.2 <= t < LOGO_T + 0.2:
        merge = ease((t - 3.9) / 0.6)
        for i, (icon, name, col) in enumerate(MODES):
            k = back((t - 2.3 - i * 0.4) / 0.4)
            x = (500 + 460 * i) * (1 - merge) + W / 2 * merge; y = 470 * (1 - merge) + H / 2 * merge
            size = 330 * (1 - 0.6 * merge)
            image(cr, png(f'{MEDIA}/fiesta/icono_{icon}.png'), x, y, size, k, (-1) ** i * 0.07 * (1 - merge) + merge * (i - 1) * 2.4)
            title(cr, name, x, y + 240, 66, col, k * (1 - merge), (-1) ** i * 0.03)
    # 4,6 s: transición y golpe del logo
    lt = t - LOGO_T
    if lt >= 0:
        shake = 16 * (1 - clamp(lt / 0.35)) if lt < 0.35 else 0
        cr.save(); cr.translate(shake * math.sin(t * 90), shake * math.cos(t * 77))
        confetti(cr, t, LOGO_T)
        settle = ease((lt - 3.9) / 0.9)          # al final se queda donde lo pone la bienvenida
        y = 470 - 0 * settle; width = 1320 - 140 * settle
        image(cr, png(f'{MEDIA}/fiesta/logo_gran_fiesta.png'), W / 2, y, width,
              back(lt / 0.45) * (1 + 0.02 * math.sin(lt * 5) * (1 - settle)), 0.02 * math.sin(lt * 2) * (1 - settle))
        sparkles(cr, lt, 0.05, W / 2, 470, 34, 900, 7)
        pill(cr, 'Tres juegos · una bola caprichosa · un solo campeón', W / 2, 900, 40, CREAM,
             back((lt - 1.0) / 0.45) * (1 - ease((lt - 4.6) / 0.4)))
        cr.restore()
        if lt < 0.8:
            cr.set_source_surface(WIPE.surface(lt + 1.0), 0, 0); cr.paint()
        if lt < 0.3:
            cr.set_source_rgba(1, 1, 1, 0.85 * (1 - lt / 0.3)); cr.paint()
    s.flush(); return s

if __name__ == '__main__':
    if sys.argv[1] == 'preview':
        for tt in map(float, sys.argv[2].split(',')):
            frame(tt).write_to_png(f'/tmp/in_{tt:05.2f}.png')
    else:
        out = sys.argv[2]; tmp = out[:-4] + '.part.mp4'
        p = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'bgra', '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-',
                              '-c:v', 'libx264', '-crf', '24', '-preset', 'veryfast', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', '-an', tmp],
                             stdin=subprocess.PIPE)
        for i in range(int(DUR * FPS)):
            p.stdin.write(bytes(frame(i / FPS).get_data()))
        p.stdin.close()
        if p.wait() == 0: os.replace(tmp, out)
