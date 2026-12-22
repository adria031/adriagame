// Paleta exacta del encargo (coincide con las manchas color_*.png).
export const INKS = Object.freeze({
  negro:'#1B1035', blanco:'#FFFFFF', rojo:'#FF4D5E', rosa:'#FF4FA3',
  naranja:'#FF8A3D', amarillo:'#FFD23F', menta:'#3DFFB0', verde:'#35D07F',
  cian:'#2EE6FF', azul:'#2F6BFF', morado:'#7B2FF7', marron:'#9A5B34',
});
// Lienzo lógico 4:3. Las coordenadas se guardan normalizadas (0–1000 en ambos ejes)
// y se pintan sobre 1000×750, la misma proporción que la zona del marco (1200×900).
export const CANVAS_W = 1000;
export const CANVAS_H = 750;
const Y = CANVAS_H / 1000;
export const WIDTHS = Object.freeze({fino:3, medio:7, grueso:15});
export const MAX_STROKES = 150;
export const MAX_POINTS = 240;

export function pointInCanvas(clientX, clientY, rect) {
  const scale = (value, size) => Math.round(1000 * Math.max(0, Math.min(1, value / size)));
  return [scale(clientX - rect.left, rect.width), scale(clientY - rect.top, rect.height)];
}

// Bote de pintura: rellena la zona cerrada donde se tocó con el color elegido (como el cubo del Paint).
// Compara con el color del punto tocado con algo de margen, para que los bordes suavizados no dejen huecos.
export function floodFill(context, x, y, color) {
  const width = context.canvas.width, height = context.canvas.height;
  const sx = Math.max(0, Math.min(width - 1, Math.round(x))), sy = Math.max(0, Math.min(height - 1, Math.round(y)));
  const image = context.getImageData(0, 0, width, height);
  const data = image.data;
  const start = (sy * width + sx) * 4;
  const target = [data[start], data[start + 1], data[start + 2], data[start + 3]];
  const hex = color.replace('#', '');
  const fill = [parseInt(hex.slice(0, 2), 16), parseInt(hex.slice(2, 4), 16), parseInt(hex.slice(4, 6), 16), 255];
  // Lo transparente cuenta como blanco (el lienzo se ve blanco).
  const rgba = i => data[i + 3] < 128 ? [255, 255, 255, 255] : [data[i], data[i + 1], data[i + 2], 255];
  const base = target[3] < 128 ? [255, 255, 255, 255] : [target[0], target[1], target[2], 255];
  if (base[0] === fill[0] && base[1] === fill[1] && base[2] === fill[2]) return;
  const near = i => { const c = rgba(i); return Math.abs(c[0] - base[0]) + Math.abs(c[1] - base[1]) + Math.abs(c[2] - base[2]) <= 150; };
  const seen = new Uint8Array(width * height);
  const stack = [sy * width + sx];
  const painted = [];
  while (stack.length) {
    const pixel = stack.pop();
    if (seen[pixel]) continue;
    seen[pixel] = 1;
    if (!near(pixel * 4)) continue;
    painted.push(pixel);
    const px = pixel % width;
    if (px > 0) stack.push(pixel - 1);
    if (px < width - 1) stack.push(pixel + 1);
    if (pixel >= width) stack.push(pixel - width);
    if (pixel < width * (height - 1)) stack.push(pixel + width);
  }
  // Se pinta también un píxel alrededor para tapar el borde suavizado del trazo.
  const grow = new Uint8Array(width * height);
  for (const pixel of painted) {
    grow[pixel] = 1;
    const px = pixel % width;
    if (px > 0) grow[pixel - 1] = 1;
    if (px < width - 1) grow[pixel + 1] = 1;
    if (pixel >= width) grow[pixel - width] = 1;
    if (pixel < width * (height - 1)) grow[pixel + width] = 1;
  }
  for (let pixel = 0; pixel < grow.length; pixel += 1) {
    if (!grow[pixel]) continue;
    const i = pixel * 4;
    if (!seen[pixel] || near(i)) { data[i] = fill[0]; data[i + 1] = fill[1]; data[i + 2] = fill[2]; data[i + 3] = 255; }
  }
  context.putImageData(image, 0, 0);
}

export function paintDrawing(context, strokes) {
  context.clearRect(0, 0, CANVAS_W, CANVAS_H);
  for (const { ink, width, erase, fill, points } of strokes) {
    if (!points.length) continue;
    if (fill) {
      context.globalCompositeOperation = 'source-over';
      floodFill(context, points[0][0], points[0][1] * Y, INKS[ink]);
      continue;
    }
    context.globalCompositeOperation = erase ? 'destination-out' : 'source-over';
    context.strokeStyle = context.fillStyle = INKS[ink];
    context.lineWidth = WIDTHS[width] * 2;
    context.lineCap = context.lineJoin = 'round';
    const [x,y] = points[0];
    context.beginPath();
    if (points.length === 1) {
      context.arc(x, y * Y, context.lineWidth / 2, 0, Math.PI * 2);
      context.fill();
    } else {
      context.moveTo(x, y * Y);
      for (const [px,py] of points.slice(1)) context.lineTo(px, py * Y);
      context.stroke();
    }
  }
  context.globalCompositeOperation = 'source-over';
}
