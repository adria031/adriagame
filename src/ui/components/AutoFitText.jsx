import { useLayoutEffect, useRef } from 'react';
import styles from './components.module.css';

export function AutoFitText({ text, min, max, maxLines, enabled = true, scrollable = false }) {
  const box = useRef(null);
  const copy = useRef(null);
  const signature = Array.isArray(text) ? JSON.stringify(text) : text;
  useLayoutEffect(() => {
    if (!enabled) return;
    const element = box.current;
    const label = copy.current;
    let cancelled = false;
    let lastSize = '';
    function measure() {
      if (cancelled || !element.clientHeight || !element.clientWidth) return;
      const width = element.clientWidth;
      const availableHeight = element.clientHeight;
      const size = width + '/' + availableHeight;
      label.style.maxWidth = width + 'px';
      if (size === lastSize) return;
      lastSize = size;
      const sample = label.cloneNode(true);
      Object.assign(sample.style, {
        position: 'fixed', inset: '0 auto auto -10000px', visibility: 'hidden',
        width: width + 'px', height: 'auto', maxWidth: 'none',
        fontFamily: getComputedStyle(label).fontFamily,
      });
      document.body.append(sample);
      const fits = font => {
        sample.style.fontSize = font + 'px';
        const height = maxLines ? Math.min(availableHeight, font * 1.12 * maxLines + 1) : availableHeight;
        return sample.offsetHeight <= height + 1 && sample.scrollWidth <= width + 2;
      };
      let low = min;
      let high = max;
      let best = min;
      while (low <= high) {
        const font = Math.floor((low + high) / 2);
        if (fits(font)) {
          best = font;
          low = font + 1;
        } else {
          high = font - 1;
        }
      }
      const found = fits(best);
      sample.remove();
      label.style.fontSize = best + 'px';
      element.dataset.overflow = String(!found && label.scrollHeight > availableHeight + 1);
    }
    const observer = new ResizeObserver(measure);
    document.fonts.ready.then(() => {
      if (cancelled) return;
      observer.observe(element);
      requestAnimationFrame(measure);
    });
    return () => { cancelled = true; observer.disconnect(); };
  }, [signature, min, max, maxLines, enabled]);
  return <div ref={box} className={styles.fit} lang="es" data-autofit data-scrollable={scrollable || undefined} tabIndex={scrollable ? 0 : undefined}>
    <div ref={copy} className={styles.copy}>
      {Array.isArray(text) ? <ol>{text.map((line, index) => <li key={index}>{line}</li>)}</ol> : text}
    </div>
  </div>;
}
