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

export function paintDrawing(context, strokes) {
  context.clearRect(0, 0, CANVAS_W, CANVAS_H);
  for (const { ink, width, erase, points } of strokes) {
    if (!points.length) continue;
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
