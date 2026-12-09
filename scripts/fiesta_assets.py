"""Gráficos de La Gran Fiesta con la estética original: contorno tinta grueso, sombra dura,
colores de la casa, manchas con lunares y brillos. Uso: python3 fiesta_assets.py <dir_salida>"""
import sys, os, math, random
sys.path.insert(0, '/home/claude')
from gen import hx, DARK, WHITE, TAU, star_path, blob_path
from quiz_assets import O, line, shine, dots, tile_path, circle_bg, icon_base
import cairo

PINK, CYAN, YELLOW, MINT = hx('ff4fa3'), hx('2ee6ff'), hx('ffd23f'), hx('3dffb0')
ORANGE, RED, PURPLE, BLUE = hx('ff8a3d'), hx('ff4d5e'), hx('7b2ff7'), hx('2f6bff')
GREEN, BROWN = hx('35d07f'), hx('9a5b34')
CREAM = hx('fff8ec'); LAVENDER = hx('e7d5f0'); BUTTER = hx('f6e5a5')
OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/fiesta_out'
os.makedirs(OUT, exist_ok=True)

def surf(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h); cr = cairo.Context(s)
    cr.set_line_join(cairo.LINE_JOIN_ROUND); cr.set_line_cap(cairo.LINE_CAP_ROUND)
    return s, cr

def save(s, name):
    s.flush(); s.write_to_png(os.path.join(OUT, name + '.png')); print('ok', name)

def text_path(cr, t, x, y, size, rot=0.0, anchor='center'):
    cr.save(); cr.translate(x, y); cr.rotate(rot)
    cr.select_font_face('Montserrat', cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD); cr.set_font_size(size)
    e = cr.text_extents(t)
    dx = -e.x_bearing - e.width / 2 if anchor == 'center' else -e.x_bearing
    cr.move_to(dx, -e.y_bearing - e.height / 2); cr.text_path(t); cr.restore()

def text(cr, t, x, y, size, fill, lw=12, rot=0.0, shadow=8):
    if shadow:
        text_path(cr, t, x + shadow, y + shadow * 1.2, size, rot); cr.set_source_rgba(*DARK); cr.set_line_width(lw); cr.stroke_preserve(); cr.fill()
    text_path(cr, t, x, y, size, rot); cr.set_source_rgba(*DARK); cr.set_line_width(lw); cr.stroke_preserve()
    cr.set_source_rgba(*fill); cr.fill()

def star(cr, x, y, R, rot=0.0, fill=YELLOW, lw=10, inner=0.5):
    # Estrella de puntas redondeadas: el trazo redondo suaviza las puntas.
    star_path(cr, x, y, R, rot, 5, inner); O(cr, fill, lw)

def confetti(cr, w, h, n, seed, margin=0, avoid=None):
    rng = random.Random(seed)
    for _ in range(n):
        x, y = rng.uniform(margin, w - margin), rng.uniform(margin, h - margin)
        if avoid and avoid[0] < x < avoid[2] and avoid[1] < y < avoid[3]: continue
        c = rng.choice([PINK, CYAN, YELLOW, MINT, ORANGE, PURPLE])
        k = rng.random()
        cr.save(); cr.translate(x, y); cr.rotate(rng.uniform(0, TAU))
        if k < 0.4:
            cr.rectangle(-14, -6, 28, 12); O(cr, c, 5)
        elif k < 0.7:
            cr.arc(0, 0, 9, 0, TAU); O(cr, c, 5)
        else:
            star(cr, 0, 0, 17, 0, c, 5)
        cr.restore()

# ── Estrella de Fiesta ────────────────────────────────────────────────────────
def estrella(size):
    s, cr = surf(size, size); k = size / 256
    cr.scale(k, k)
    star(cr, 136, 140, 112, 0, DARK, 14)                # sombra dura
    star(cr, 124, 128, 112, 0, YELLOW, 14)
    star_path(cr, 124, 128, 112, 0, 5, 0.5); cr.save(); cr.clip()
    star(cr, 124, 150, 64, 0, hx('ffb300'), 0); cr.restore()
    shine(cr, 82, 92, 44, 12)
    return s

# ── Cartel «¡Ya jugado!» ──────────────────────────────────────────────────────
def cartel():
    s, cr = surf(500, 310)
    cr.save(); cr.translate(262, 168); cr.rotate(-0.06); tile_path(cr, 440, 230, 2.1); cr.restore(); cr.set_source_rgba(*DARK); cr.fill()
    cr.save(); cr.translate(250, 152); cr.rotate(-0.06); tile_path(cr, 440, 230, 2.1); cr.restore(); O(cr, CREAM, 11)
    cr.save(); cr.translate(250, 152); cr.rotate(-0.06); tile_path(cr, 440, 230, 2.1); cr.restore(); cr.save(); cr.clip(); dots(cr, 500, 310, 24, 4, 0.18); cr.restore()
    text(cr, '¡YA', 250, 108, 74, RED, 11, -0.06, 0)
    text(cr, 'JUGADO!', 250, 192, 74, RED, 11, -0.06, 0)
    # cinta adhesiva en las esquinas
    for (x, y, r) in ((70, 52, -0.7), (432, 44, 0.7)):
        cr.save(); cr.translate(x, y); cr.rotate(r); cr.rectangle(-62, -18, 124, 36)
        cr.set_source_rgba(1, 0.97, 0.75, 0.9); cr.fill_preserve(); cr.set_source_rgba(*DARK); cr.set_line_width(5); cr.stroke(); cr.restore()
    return s

# ── Rótulos de sorpresa ───────────────────────────────────────────────────────
def burst(cr, cx, cy, R, n, fill, rot=0.0, lw=12):
    for i in range(n * 2 + 1):
        r = R if i % 2 == 0 else R * 0.78
        a = rot + TAU * i / (n * 2)
        p = (cx + r * math.cos(a), cy + r * 0.47 * math.sin(a))
        cr.move_to(*p) if i == 0 else cr.line_to(*p)
    cr.close_path(); O(cr, fill, lw)

def rotulo(kind):
    W, H = 1000, 460
    s, cr = surf(W, H)
    col = PURPLE if kind == 'doble' else ORANGE
    cr.save(); cr.translate(14, 18); burst(cr, 500, 230, 470, 16, DARK, 0.1); cr.restore()
    burst(cr, 500, 230, 470, 16, col, 0.1)
    cr.save(); burst(cr, 500, 230, 470, 16, col, 0.1); cr.restore()
    burst(cr, 500, 230, 380, 16, YELLOW if kind == 'doble' else PINK, 0.3, 9)
    if kind == 'doble':
        text(cr, '¡DOBLE', 500, 168, 112, CREAM, 14, -0.05)
        text(cr, 'O NADA!', 500, 292, 112, CREAM, 14, -0.05)
        cr.arc(838, 112, 70, 0, TAU); O(cr, MINT, 10); text(cr, 'x2', 838, 112, 64, CREAM, 10, 0.15, 0)
    else:
        text(cr, '¡REBOTE!', 500, 230, 136, CREAM, 15, -0.06)
        # muelle y líneas de movimiento
        pts = [(150 + (i % 2) * 44, 360 - i * 26) for i in range(9)]
        line(cr, pts, 12)
        for x in (820, 860, 900):
            line(cr, [(x, 330), (x, 400)], 10)
    confetti(cr, W, H, 18, 11 if kind == 'doble' else 12, 30, (110, 60, 890, 400))
    return s

# ── Iconos (320 px, mancha de color con lunares, como los de Adivínalo y Dibújalo) ──
def ic_respondelo(cr):
    circle_bg(cr, PINK)
    cr.move_to(80, 100); cr.curve_to(80, 80, 95, 70, 115, 70); cr.line_to(215, 70); cr.curve_to(235, 70, 250, 82, 250, 102)
    cr.line_to(250, 178); cr.curve_to(250, 198, 236, 210, 215, 210); cr.line_to(150, 210); cr.line_to(110, 250); cr.line_to(118, 210)
    cr.line_to(115, 210); cr.curve_to(95, 210, 80, 198, 80, 178); cr.close_path(); O(cr, WHITE, 11)
    for x in (125, 165, 205):
        cr.arc(x, 140, 15, 0, TAU); O(cr, YELLOW, 7)
    shine(cr, 100, 92, 40, 9)

def ic_adivinalo(cr):
    circle_bg(cr, YELLOW)
    text(cr, '?', 160, 152, 210, WHITE, 13, -0.08, 0)
    cr.arc(214, 232, 18, 0, TAU); O(cr, PINK, 7)

def ic_dibujalo(cr):
    circle_bg(cr, CYAN)
    cr.save(); cr.translate(160, 165); cr.rotate(-0.78)
    cr.rectangle(-30, -110, 60, 150); O(cr, YELLOW, 10)
    cr.rectangle(-30, -130, 60, 30); O(cr, PINK, 10)
    cr.move_to(-30, 40); cr.line_to(30, 40); cr.line_to(0, 100); cr.close_path(); O(cr, hx('ffd9b0'), 10)
    cr.move_to(-9, 82); cr.line_to(9, 82); cr.line_to(0, 100); cr.close_path(); cr.set_source_rgba(*DARK); cr.fill()
    line(cr, [(-10, -100), (-10, 30)], 6, hx('ffb300'))
    cr.restore()
    line(cr, [(70, 262), (110, 245), (150, 262), (190, 245)], 9)

def casilla_doble():
    s, cr = surf(160, 160)
    cr.arc(84, 86, 64, 0, TAU); cr.set_source_rgba(*DARK); cr.fill()
    cr.arc(78, 78, 64, 0, TAU); O(cr, CREAM, 9)
    text(cr, 'x2', 78, 78, 62, PURPLE, 9, -0.08, 0)
    return s

def casilla_rebote():
    s, cr = surf(160, 160)
    cr.arc(84, 86, 64, 0, TAU); cr.set_source_rgba(*DARK); cr.fill()
    cr.arc(78, 78, 64, 0, TAU); O(cr, CREAM, 9)
    pts = [(58 + (i % 2) * 40, 118 - i * 12) for i in range(7)]
    line(cr, pts, 9, ORANGE)
    cr.arc(78, 36, 13, 0, TAU); O(cr, PINK, 6)
    return s

def ic_cat_respuesta(cr):
    circle_bg(cr, PINK)
    cr.arc(160, 150, 92, 0, TAU); O(cr, YELLOW, 11)
    cr.arc(125, 128, 12, 0, TAU); cr.set_source_rgba(*DARK); cr.fill()
    cr.arc(195, 128, 12, 0, TAU); cr.set_source_rgba(*DARK); cr.fill()
    cr.move_to(108, 165); cr.curve_to(130, 215, 190, 215, 212, 165); cr.close_path(); O(cr, RED, 9)
    line(cr, [(98, 105), (138, 112)], 9); line(cr, [(222, 105), (182, 112)], 9)
    for (x, y) in ((62, 212), (258, 98)):
        cr.save(); cr.translate(x, y); cr.arc(0, 0, 10, 0, TAU); O(cr, CYAN, 6); cr.restore()
    shine(cr, 105, 85, 34, 9)

def ic_cat_dibujo(cr):
    circle_bg(cr, CYAN)
    cr.rectangle(72, 82, 176, 150); O(cr, hx('ffb300'), 11)
    cr.rectangle(94, 104, 132, 106); O(cr, WHITE, 9)
    line(cr, [(104, 190), (134, 150), (160, 178), (186, 132), (214, 190)], 8, PINK)
    cr.arc(200, 126, 13, 0, TAU); O(cr, YELLOW, 6)
    cr.save(); cr.translate(246, 238); cr.rotate(-0.8); cr.rectangle(-12, -52, 24, 80); O(cr, PINK, 8); cr.restore()

def ic_cat_patinazo(cr):
    circle_bg(cr, ORANGE)
    # piel de plátano
    cr.move_to(160, 120); cr.curve_to(150, 170, 100, 205, 70, 240); cr.curve_to(110, 230, 140, 210, 160, 180)
    cr.curve_to(180, 210, 210, 230, 250, 240); cr.curve_to(220, 205, 170, 170, 160, 120); cr.close_path(); O(cr, YELLOW, 11)
    cr.move_to(160, 120); cr.curve_to(158, 150, 162, 165, 160, 182); cr.set_source_rgba(*DARK); cr.set_line_width(7); cr.stroke()
    cr.rectangle(150, 88, 20, 34); O(cr, BROWN, 8)
    for (x, y) in ((92, 100), (236, 104)):
        star(cr, x, y, 22, 0.3, WHITE, 6)

def ic_picasso(cr):
    circle_bg(cr, PURPLE)
    cr.move_to(160, 70); cr.curve_to(250, 70, 270, 160, 230, 200); cr.curve_to(205, 225, 185, 190, 165, 215)
    cr.curve_to(145, 245, 75, 235, 68, 170); cr.curve_to(62, 110, 100, 70, 160, 70); cr.close_path(); O(cr, CREAM, 11)
    cr.arc(118, 180, 18, 0, TAU); O(cr, LAVENDER, 7)
    for (x, y, c) in ((110, 118, PINK), (150, 98, YELLOW), (195, 110, CYAN), (215, 155, MINT)):
        cr.arc(x, y, 16, 0, TAU); O(cr, c, 7)
    cr.save(); cr.translate(232, 236); cr.rotate(-0.7); cr.rectangle(-9, -70, 18, 90); O(cr, BROWN, 7)
    cr.move_to(-14, -70); cr.curve_to(-16, -95, 16, -95, 14, -70); cr.close_path(); O(cr, PINK, 7); cr.restore()

def ic_engano(cr):
    circle_bg(cr, RED)
    cr.move_to(62, 130); cr.curve_to(70, 100, 120, 100, 160, 118); cr.curve_to(200, 100, 250, 100, 258, 130)
    cr.curve_to(262, 175, 230, 205, 200, 200); cr.curve_to(180, 196, 170, 172, 160, 172)
    cr.curve_to(150, 172, 140, 196, 120, 200); cr.curve_to(90, 205, 58, 175, 62, 130); cr.close_path(); O(cr, PURPLE, 11)
    for x in (118, 202):
        cr.save(); cr.translate(x, 150); cr.scale(1.4, 1); cr.arc(0, 0, 18, 0, TAU); cr.restore(); O(cr, CREAM, 7)
        cr.arc(x + 4, 152, 7, 0, TAU); cr.set_source_rgba(*DARK); cr.fill()
    line(cr, [(258, 128), (282, 230)], 7)
    star(cr, 282, 236, 18, 0, YELLOW, 6)
    shine(cr, 88, 122, 28, 8)

def ic_cerebrito(cr):
    circle_bg(cr, CYAN)
    cr.move_to(160, 70); cr.line_to(270, 120); cr.line_to(160, 170); cr.line_to(50, 120); cr.close_path(); O(cr, DARK, 10)
    cr.move_to(100, 145); cr.line_to(100, 205); cr.curve_to(130, 235, 190, 235, 220, 205); cr.line_to(220, 145)
    cr.line_to(160, 172); cr.close_path(); O(cr, PURPLE, 10)
    line(cr, [(250, 128), (250, 200)], 7, YELLOW); cr.arc(250, 212, 14, 0, TAU); O(cr, YELLOW, 6)
    shine(cr, 110, 104, 40, 8)

def ic_payaso(cr):
    circle_bg(cr, YELLOW)
    cr.move_to(160, 52); cr.line_to(212, 150); cr.line_to(108, 150); cr.close_path(); O(cr, CYAN, 10)
    for (x, y, c) in ((146, 118, PINK), (174, 132, MINT)):
        cr.arc(x, y, 8, 0, TAU); O(cr, c, 4)
    cr.arc(160, 48, 16, 0, TAU); O(cr, PINK, 7)
    cr.arc(160, 205, 56, 0, TAU); O(cr, RED, 11)
    shine(cr, 128, 180, 30, 10)

def ic_remontada(cr):
    circle_bg(cr, MINT)
    cr.move_to(76, 236); cr.line_to(76, 196); cr.line_to(140, 196); cr.line_to(140, 156); cr.line_to(196, 156); cr.line_to(196, 118)
    cr.line_to(172, 118); cr.line_to(220, 62); cr.line_to(268, 118); cr.line_to(244, 118); cr.line_to(244, 204)
    cr.line_to(188, 204); cr.line_to(188, 236); cr.close_path(); O(cr, PINK, 11)
    star(cr, 98, 128, 22, 0.2, YELLOW, 6)

def ic_alma(cr):
    circle_bg(cr, PINK)
    cr.move_to(160, 245); cr.curve_to(70, 185, 55, 140, 70, 108); cr.curve_to(88, 72, 140, 70, 160, 112)
    cr.curve_to(180, 70, 232, 72, 250, 108); cr.curve_to(265, 140, 250, 185, 160, 245); cr.close_path(); O(cr, RED, 11)
    shine(cr, 92, 112, 34, 10)
    for (x, y, r) in ((266, 70, 20), (58, 220, 15), (262, 226, 12)):
        star(cr, x, y, r, 0.2, YELLOW, 6)

# ── Logo «La Gran Fiesta» ─────────────────────────────────────────────────────
def logo():
    W, H = 1600, 780
    s, cr = surf(W, H)
    confetti(cr, W, H, 46, 21, 40, (180, 150, 1420, 680))
    # cinta «LA GRAN»
    cr.save(); cr.translate(800, 150); cr.rotate(-0.04)
    for dx, dy, c in ((12, 14, DARK), (0, 0, PINK)):
        cr.move_to(-330 + dx, -62 + dy); cr.line_to(330 + dx, -62 + dy); cr.line_to(300 + dx, dy); cr.line_to(330 + dx, 62 + dy)
        cr.line_to(-330 + dx, 62 + dy); cr.line_to(-300 + dx, dy); cr.close_path()
        if c is DARK: cr.set_source_rgba(*DARK); cr.fill()
        else: O(cr, c, 12)
    cr.restore()
    text(cr, 'LA GRAN', 800, 146, 96, CREAM, 13, -0.04, 0)
    letters = 'FIESTA'
    colors = [YELLOW, MINT, CYAN, ORANGE, PINK, PURPLE]
    x = 175
    rng = random.Random(5)
    for i, ch in enumerate(letters):
        cr.select_font_face('Montserrat', cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD); cr.set_font_size(330)
        adv = cr.text_extents(ch).x_advance
        rot = rng.uniform(-0.1, 0.1)
        y = 440 + (18 if i % 2 else -10)
        text(cr, ch, x + adv / 2, y, 330, colors[i], 18, rot, 14)
        x += adv - 6
    for (sx, sy, r, rot) in ((150, 330, 54, 0.2), (1460, 300, 62, -0.2), (1400, 640, 40, 0.4)):
        star(cr, sx + 8, sy + 10, r, rot, DARK, 9); star(cr, sx, sy, r, rot, YELLOW, 9)
    return s

if __name__ == '__main__':
    save(estrella(256), 'estrella'); save(estrella(96), 'estrella_pequena')
    save(cartel(), 'cartel_ya_jugado')
    save(rotulo('doble'), 'rotulo_doble'); save(rotulo('rebote'), 'rotulo_rebote')
    save(casilla_doble(), 'casilla_doble'); save(casilla_rebote(), 'casilla_rebote')
    for name, fn in (('icono_respondelo', ic_respondelo), ('icono_adivinalo', ic_adivinalo), ('icono_dibujalo', ic_dibujalo),
                     ('categoria_respuesta', ic_cat_respuesta), ('categoria_dibujo', ic_cat_dibujo), ('categoria_patinazo', ic_cat_patinazo),
                     ('premio_picasso', ic_picasso), ('premio_engano', ic_engano), ('premio_cerebrito', ic_cerebrito),
                     ('premio_payaso', ic_payaso), ('premio_remontada', ic_remontada), ('premio_alma', ic_alma)):
        save(icon_base(fn), name)
    save(logo(), 'logo_gran_fiesta')
