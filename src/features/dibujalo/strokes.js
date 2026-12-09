export const INKS = Object.freeze({
  negro:'#241b30', blanco:'#ffffff', rojo:'#ec4163', rosa:'#f661aa',
  naranja:'#fa9043', amarillo:'#ffda58', menta:'#66dcbe', verde:'#47a667',
  cian:'#18cbdc', azul:'#406ce3', morado:'#9a56d1', marron:'#956249',
});
export const WIDTHS = Object.freeze({fino:3, medio:7, grueso:15});
export const MAX_STROKES = 150;
export const MAX_POINTS = 240;

export function pointInCanvas(clientX, clientY, rect) {
  const scale = (value, size) => Math.round(1000 * Math.max(0, Math.min(1, value / size)));
  return [scale(clientX - rect.left, rect.width), scale(clientY - rect.top, rect.height)];
}

export function paintDrawing(context, strokes) {
  context.clearRect(0, 0, 1000, 700);
  for (const { ink, width, erase, points } of strokes) {
    if (!points.length) continue;
    context.globalCompositeOperation = erase ? 'destination-out' : 'source-over';
    context.strokeStyle = context.fillStyle = INKS[ink];
    context.lineWidth = WIDTHS[width] * 2;
    context.lineCap = context.lineJoin = 'round';
    const [x,y] = points[0];
    context.beginPath();
    if (points.length === 1) {
      context.arc(x, y * .7, context.lineWidth / 2, 0, Math.PI * 2);
      context.fill();
    } else {
      context.moveTo(x, y * .7);
      for (const [px,py] of points.slice(1)) context.lineTo(px, py * .7);
      context.stroke();
    }
  }
  context.globalCompositeOperation = 'source-over';
}
