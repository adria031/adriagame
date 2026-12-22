import {useEffect, useRef, useState} from 'react';
import {INKS, WIDTHS, MAX_STROKES, MAX_POINTS, CANVAS_W, CANVAS_H, pointInCanvas, paintDrawing} from '../../features/dibujalo/strokes.js';
import styles from './drawing.module.css';

export const artwork = '/media/dibujalo/';
const EMPTY = [];

// Con «replay», el dibujo se traza solo, punto a punto, como si lo estuvieran dibujando en directo:
// empieza tras «delay» ms y tarda «duration» ms. Al terminar (o sin replay) se pinta entero.
export function partialStrokes(strokes, shown) {
  const out = [];
  let left = shown;
  for (const stroke of strokes) {
    if (left <= 0) break;
    const count = Math.max(1, stroke.points.length);
    out.push(left >= count ? stroke : {...stroke, points: stroke.points.slice(0, Math.max(1, left))});
    left -= count;
  }
  return out;
}

export function Drawing({strokes = EMPTY, replay = false, duration = 1500, delay = 0}) {
  const canvas = useRef(null);
  const geometry = JSON.stringify(strokes);
  useEffect(() => {
    const strokes = JSON.parse(geometry);
    const context = canvas.current.getContext('2d');
    if (!replay || matchMedia('(prefers-reduced-motion: reduce)').matches) {
      paintDrawing(context, strokes);
      return;
    }
    const total = strokes.reduce((sum, stroke) => sum + Math.max(1, stroke.points.length), 0);
    const start = performance.now() + delay;
    let frame;
    paintDrawing(context, []);
    function play(now) {
      const progress = Math.max(0, Math.min(1, (now - start) / duration));
      // Un poco más despacio al principio de cada dibujo, para que se vea el primer trazo.
      const shown = Math.ceil(total * (1 - Math.pow(1 - progress, 1.4)));
      paintDrawing(context, partialStrokes(strokes, shown));
      if (progress < 1) frame = requestAnimationFrame(play);
    }
    frame = requestAnimationFrame(play);
    return () => cancelAnimationFrame(frame);
  }, [geometry, replay, duration, delay]);
  return <canvas ref={canvas} className={styles.canvas} width={CANVAS_W} height={CANVAS_H} role="img" aria-label="Dibujo" />;
}

export function DrawingEditor({strokes, onChange, disabled}) {
  const [ink, setInk] = useState('negro');
  const [width, setWidth] = useState('medio');
  const [erase, setErase] = useState(false);
  const [bucket, setBucket] = useState(false);
  const [temporary, setTemporary] = useState(null);
  const [redo, setRedo] = useState([]);
  const active = useRef(null);

  const pointsUsed = list => list.reduce((n,stroke)=>n+stroke.points.length,0);
  function start(event) {
    if (disabled || active.current || pointsUsed(strokes)>=6000 || strokes.length >= MAX_STROKES || event.button !== 0) return;
    const rect = event.currentTarget.getBoundingClientRect();
    const point = pointInCanvas(event.clientX,event.clientY,rect);
    if (bucket) {
      // El cubo rellena con un toque: se guarda como un «trazo» de un solo punto marcado como relleno.
      onChange([...strokes,{ink, width, erase:false, fill:true, points:[point]}]);
      setRedo([]);
      return;
    }
    event.currentTarget.setPointerCapture(event.pointerId);
    const stroke = {ink, width, erase, points:[point]};
    active.current = {pointer:event.pointerId, rect, stroke, done:[]};
    setTemporary([stroke]);
  }

  function move(event) {
    const current = active.current;
    if (disabled || current?.pointer !== event.pointerId) return;
    // Los móviles agrupan movimientos rápidos: se recogen todos para que la línea siga al dedo.
    const events = event.nativeEvent.getCoalescedEvents?.() ?? [];
    for (const sample of events.length ? events : [event]) {
      const point = pointInCanvas(sample.clientX,sample.clientY,current.rect);
      const last = current.stroke.points.at(-1);
      if (Math.hypot(last[0]-point[0],last[1]-point[1]) < 3) continue;
      const used = pointsUsed(strokes) + pointsUsed(current.done) + current.stroke.points.length;
      if (used >= 6000) break;
      if (current.stroke.points.length >= MAX_POINTS) {
        // Trazo lleno: se cierra y sigue otro desde el mismo punto (antes se borraban puntos y la línea se enderezaba).
        if (strokes.length + current.done.length + 2 > MAX_STROKES) break;
        current.done.push(current.stroke);
        current.stroke = {...current.stroke, points:[last]};
      }
      current.stroke.points.push(point);
    }
    setTemporary([...current.done, {...current.stroke, points:[...current.stroke.points]}]);
  }

  function end(event) {
    const current = active.current;
    if (current?.pointer !== event.pointerId) return;
    active.current = null;
    setTemporary(null);
    if (!disabled) {
      onChange([...strokes,...current.done,current.stroke]);
      setRedo([]);
    }
  }

  function reset() {
    setRedo([]);
    onChange([]);
  }

  function tool(name, file, action, selected = false, unavailable = false) {
    return <button key={file} type="button" className={styles.tool} aria-label={name}
      aria-pressed={selected || undefined} disabled={disabled || unavailable} onClick={action}>
      {selected && <img className={styles.selected} src={artwork+'movil/aro_seleccion.png'} alt="" />}
      <img src={artwork+'movil/'+file+'.png'} alt="" />
    </button>;
  }

  return <div className={styles.editor}>
    <div className={styles.surface} aria-label="Lienzo táctil" onPointerDown={start} onPointerMove={move}
      onPointerUp={end} onPointerCancel={end} onLostPointerCapture={end}>
      <Drawing strokes={temporary ? [...strokes,...temporary] : strokes} />
    </div>
    <div className={styles.tools} aria-label="Colores">
      {Object.keys(INKS).map(color => tool(color,'color_'+color,() => { setInk(color);setErase(false); },ink===color&&!erase))}
    </div>
    <div className={styles.tools} aria-label="Herramientas">
      {tool('Lápiz','herramienta_lapiz',() => { setErase(false); setBucket(false); },!erase&&!bucket)}
      {tool('Bote de pintura','herramienta_cubo',() => { setErase(false); setBucket(true); },bucket)}
      {tool('Goma','herramienta_goma',() => { setErase(true); setBucket(false); },erase)}
      {Object.keys(WIDTHS).map(size => tool(size,'grosor_'+size,() => setWidth(size),size===width))}
      {tool('Deshacer','herramienta_deshacer',() => { setRedo([...redo,strokes.at(-1)]); onChange(strokes.slice(0,-1)); },false,!strokes.length)}
      <button type="button" className={styles.redo} aria-label="Rehacer" disabled={disabled||!redo.length}
        onClick={() => { onChange([...strokes,redo.at(-1)]);setRedo(redo.slice(0,-1)); }}>
        <img src={artwork+'movil/herramienta_deshacer.png'} alt="" /></button>
      {tool('Limpiar lienzo','herramienta_papelera',reset,false,!strokes.length)}
    </div>
  </div>;
}
