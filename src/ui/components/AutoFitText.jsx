import { useLayoutEffect, useRef } from 'react';
import styles from './components.module.css';

export function AutoFitText({ text, min, max, maxLines }) {
  const box = useRef(null);
  const copy = useRef(null);
  const signature = Array.isArray(text) ? JSON.stringify(text) : text;
  useLayoutEffect(() => {
    const element = box.current;
    const label = copy.current;
    let cancelled = false;
    let lastSize = '';
    function measure() {
      if (cancelled || !element.clientHeight || !element.clientWidth) return;
      const size = element.clientWidth + '/' + element.clientHeight;
      if (size === lastSize) return;
      lastSize = size;
      let low = min;
      let high = max;
      let best = min;
      while (low <= high) {
        const font = Math.floor((low + high) / 2);
        label.style.fontSize = font + 'px';
        const height = maxLines ? Math.min(element.clientHeight, font * 1.12 * maxLines + 1) : element.clientHeight;
        if (label.scrollHeight <= height && label.scrollWidth <= element.clientWidth) {
          best = font;
          low = font + 1;
        } else {
          high = font - 1;
        }
      }
      label.style.fontSize = best + 'px';
      element.dataset.overflow = String(label.scrollHeight > element.clientHeight || label.scrollWidth > element.clientWidth);
    }
    const observer = new ResizeObserver(measure);
    document.fonts.ready.then(() => {
      if (cancelled) return;
      observer.observe(element);
      measure();
    });
    return () => { cancelled = true; observer.disconnect(); };
  }, [signature, min, max, maxLines]);
  return <div ref={box} className={styles.fit} lang="es" data-autofit>
    <div ref={copy} className={styles.copy}>
      {Array.isArray(text) ? <ol>{text.map((line, index) => <li key={index}>{line}</li>)}</ol> : text}
    </div>
  </div>;
}
