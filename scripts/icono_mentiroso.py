"""Icono de Mentiroso para La Gran Fiesta, con el mismo estilo que los demás (mancha punteada con borde grueso).

Uso: python3 scripts/icono_mentiroso.py
Parte del contorno de icono_respondelo.png (mismo trazo y sombra), lo rellena de cian punteado
y dibuja encima una cara pícara con la nariz larga del mentiroso."""
import math
import numpy as np
import cairo
from PIL import Image
from scipy import ndimage

BASE = 'public/media/fiesta/'
INK = (27 / 255, 16 / 255, 53 / 255)
src = np.array(Image.open(BASE + 'icono_respondelo.png').convert('RGBA'))
dark = (src[..., 0] == 27) & (src[..., 1] == 16) & (src[..., 2] == 53)
lab, n = ndimage.label(dark)
# El aro exterior es el componente oscuro más grande.
ring = lab == (np.argmax(np.bincount(lab.ravel())[1:]) + 1)
inside = ndimage.binary_fill_holes(ring) & ~ring
out = src.copy()
# Los píxeles suavizados del borde mezclan tinta y rosa: se rehacen como mezcla de tinta y cian.
ink, pink, cyan = np.array([27, 16, 53.]), np.array([255, 79, 163.]), np.array([46, 230, 255.])
px = src[..., :3].astype(float)
t = np.clip(((px - ink) @ (pink - ink)) / ((pink - ink) @ (pink - ink)), 0, 1)
near = np.linalg.norm(px - (ink + t[..., None] * (pink - ink)), axis=-1) < 40
edge = near & ~dark & (src[..., 3] > 0) & ndimage.binary_dilation(ring, iterations=4)
out[edge, :3] = (ink + t[edge, None] * (cyan - ink)).round()
out[inside] = (46, 230, 255, 255)
yy, xx = np.mgrid[:320, :320]
for cy in np.arange(25.5, 320, 26):
    for cx in np.arange(25.5, 320, 26):
        dot = ((yy - cy) ** 2 + (xx - cx) ** 2 <= 4.2 ** 2) & ndimage.binary_erosion(inside, iterations=6)
        out[dot] = (92, 235, 255, 255)

surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, 320, 320)
c = cairo.Context(surface)
c.set_line_join(cairo.LINE_JOIN_ROUND)
c.set_line_cap(cairo.LINE_CAP_ROUND)


def fill_stroke(rgb, width=8):
    c.set_source_rgb(*[v / 255 for v in rgb])
    c.fill_preserve()
    c.set_source_rgb(*INK)
    c.set_line_width(width)
    c.stroke()


# Nariz larga (por detrás de la cara), con su pequeña rama y hoja.
c.save()
c.translate(150, 172)
c.rotate(math.radians(-16))
c.move_to(10, -19)
c.line_to(118, -12)
c.arc(118, 0, 12, -math.pi / 2, math.pi / 2)
c.line_to(10, 19)
c.close_path()
fill_stroke((255, 217, 176))
c.move_to(84, -14)
c.curve_to(88, -28, 96, -36, 106, -40)
c.set_line_width(6)
c.stroke()
c.move_to(106, -40)
c.curve_to(120, -54, 138, -48, 142, -42)
c.curve_to(130, -30, 114, -30, 106, -40)
fill_stroke((120, 220, 140), 5)
c.restore()

# Cara.
c.arc(130, 170, 78, 0, 2 * math.pi)
fill_stroke((255, 210, 63))
# Mejillas.
c.set_source_rgba(255 / 255, 79 / 255, 163 / 255, 0.55)
for x in (88, 150):
    c.arc(x, 192, 11, 0, 2 * math.pi)
    c.fill()
# Ojos pícaros: párpados medio cerrados mirando de lado.
for x in (100, 150):
    c.arc(x, 152, 15, 0, 2 * math.pi)
    c.set_source_rgb(1, 1, 1)
    c.fill_preserve()
    c.set_source_rgb(*INK)
    c.set_line_width(6)
    c.stroke()
    c.arc(x + 6, 156, 6.5, 0, 2 * math.pi)
    c.fill()
    c.move_to(x - 17, 146)
    c.line_to(x + 17, 141)
    c.set_line_width(7)
    c.stroke()
# Cejas arqueadas y sonrisa torcida.
c.set_line_width(7)
c.move_to(84, 126); c.curve_to(92, 118, 104, 118, 112, 124); c.stroke()
c.move_to(138, 120); c.curve_to(146, 112, 160, 114, 166, 122); c.stroke()
c.move_to(96, 204); c.curve_to(112, 214, 136, 214, 152, 196); c.stroke()

overlay = np.frombuffer(surface.get_data(), np.uint8).reshape(320, 320, 4)[..., [2, 1, 0, 3]].astype(float)
alpha = overlay[..., 3:4] / 255
rgb = np.where(alpha > 0, overlay[..., :3] / np.maximum(alpha, 1e-6), 0)
base = out.astype(float)
base[..., :3] = rgb * alpha + base[..., :3] * (1 - alpha)
base[..., 3] = np.maximum(base[..., 3], overlay[..., 3])
Image.fromarray(base.round().clip(0, 255).astype(np.uint8)).save(BASE + 'icono_mentiroso.png')
print('ok')
