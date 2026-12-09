"""Vídeos de La Gran Fiesta con la misma canalización que los demás fondos y transiciones.
Uso: python3 fiesta_media.py <stills|render> <dir_salida>"""
import sys, math, random
sys.path.insert(0, '/home/claude')
import cairo
import gen
from gen import W, H, TAU, hx, DARK, outline, star_path, ease_in_out_cubic, ease_out_back, vignette, highlight

PINK, CYAN, YELLOW, MINT = hx('ff4fa3'), hx('2ee6ff'), hx('ffd23f'), hx('3dffb0')
ORANGE, PURPLE, CREAM = hx('ff8a3d'), hx('7b2ff7'), hx('fff8ec')
DEEP = hx('3a1a8a'); MID = hx('5a26c9')
PAL = [PINK, CYAN, YELLOW, MINT, ORANGE]

rng = random.Random(9)
# Confeti y estrellas que caen en bucle perfecto: cada pieza recorre la pantalla un número entero de veces.
PIECES = [dict(x=rng.uniform(0, W), y0=rng.uniform(0, H + 200), laps=rng.choice([1, 1, 2]), sway=rng.uniform(10, 40),
               ph=rng.uniform(0, TAU), spin=rng.choice([-1, 1]) * rng.choice([1, 2]), c=rng.choice(PAL),
               kind=rng.choice(['star', 'rect', 'dot', 'rect']), s=rng.uniform(0.7, 1.3)) for _ in range(70)]

def piece(cr, p, x, y, a):
    cr.save(); cr.translate(x, y); cr.rotate(a); cr.scale(p['s'], p['s'])
    if p['kind'] == 'star':
        star_path(cr, 0, 0, 26, 0, 5, 0.5); outline(cr, p['c'], 6)
    elif p['kind'] == 'rect':
        cr.rectangle(-18, -8, 36, 16); outline(cr, p['c'], 6)
    else:
        cr.arc(0, 0, 11, 0, TAU); outline(cr, p['c'], 6)
    cr.restore()

def fondo_fiesta(cr, t, T):
    cr.set_source_rgba(*DEEP); cr.paint()
    cx, cy = W / 2, H * 0.55
    N = 24
    cr.save(); cr.translate(cx, cy); cr.rotate(TAU / (N / 2) * t / T)
    R = math.hypot(W, H)
    for i in range(0, N, 2):
        a0 = TAU * i / N
        cr.move_to(0, 0); cr.arc(0, 0, R, a0, a0 + TAU / N); cr.close_path()
    cr.set_source_rgba(*MID); cr.fill(); cr.restore()
    g = cairo.RadialGradient(cx, cy, 0, cx, cy, 700)
    g.add_color_stop_rgba(0, 0.75, 0.5, 1, 0.55); g.add_color_stop_rgba(1, 0.75, 0.5, 1, 0)
    cr.set_source(g); cr.paint()
    span = H + 200
    for p in PIECES:
        y = (p['y0'] + span * p['laps'] * t / T) % span - 100
        x = p['x'] + p['sway'] * math.sin(TAU * t / T * p['laps'] + p['ph'])
        piece(cr, p, x, y, p['ph'] + TAU * p['spin'] * t / T)
    vignette(cr, 0.55)

trng = random.Random(4)
BURST = [dict(a=trng.uniform(0, TAU), d=trng.uniform(0, 0.18), c=trng.choice(PAL), r=trng.uniform(40, 90),
              dist=trng.uniform(500, 1300), spin=trng.uniform(-3, 3)) for _ in range(46)]

def tr_fiesta(cr, t, T):
    """Estrellas que crecen desde el centro hasta tapar la pantalla (0,9 s) y se van girando."""
    cx, cy = W / 2, H / 2
    Rm = math.hypot(W, H) * 0.95
    layers = [YELLOW, PINK, CYAN, PURPLE]
    for i, c in enumerate(layers):
        grow = ease_in_out_cubic((t - i * 0.1) / 0.55)
        hole = ease_in_out_cubic((t - 0.95 - (3 - i) * 0.08) / 0.55)
        r = Rm * grow
        rh = Rm * hole
        if r <= rh + 1 or r <= 1: continue
        rot = 0.6 * t + i * 0.3
        cr.new_path()
        star_path(cr, cx, cy, r, rot, 5, 0.62)
        if rh > 1:
            cr.new_sub_path(); star_path(cr, cx, cy, rh, rot, 5, 0.62)
        cr.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
        outline(cr, c, 12)
    # confeti que sale disparado al principio y al final
    for b in BURST:
        for start in (0.0, 0.95):
            k = (t - start - b['d']) / 0.6
            if not 0 < k < 1: continue
            e = 1 - (1 - k) ** 3
            x = cx + math.cos(b['a']) * b['dist'] * e
            y = cy + math.sin(b['a']) * b['dist'] * e
            cr.save(); cr.translate(x, y); cr.rotate(b['spin'] * k)
            s = b['r'] * (1 - 0.6 * k)
            star_path(cr, 0, 0, s, 0, 5, 0.5); outline(cr, b['c'], 8)
            cr.restore()

gen.LOOPS['fondo_fiesta_loop'] = (fondo_fiesta, 12)
gen.TRANS['transicion_fiesta'] = (tr_fiesta, 1.8)

if __name__ == '__main__':
    out = sys.argv[2]
    import os; os.makedirs(out, exist_ok=True)
    if sys.argv[1] == 'stills':
        gen.draw(fondo_fiesta, 3.6, 12, False).write_to_png(f'{out}/fondo_fiesta_loop.png')
        for tt in (0.3, 0.6, 0.9, 1.2, 1.5):
            s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H); cr = cairo.Context(s)
            cr.set_source_rgb(0.85, 0.85, 0.85); cr.paint(); tr_fiesta(cr, tt, 1.8); s.write_to_png(f'{out}/transicion_fiesta_{tt}.png')
    else:
        for name in ('fondo_fiesta_loop', 'transicion_fiesta'):
            gen.render(name, out)
