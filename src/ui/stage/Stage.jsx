import { useLayoutEffect, useRef, useState } from 'react';
import styles from './stage.module.css';

export function TvStage({ children, motion }) {
  const box = useRef(null);
  const [scale, setScale] = useState(0);
  useLayoutEffect(() => {
    const element = box.current;
    const measure = () => setScale(Math.min(element.clientWidth / 1920, element.clientHeight / 1080));
    const observer = new ResizeObserver(measure);
    observer.observe(element);
    measure();
    return () => observer.disconnect();
  }, []);
  return <div ref={box} className={styles.viewport}>
    <main className={styles.stage} data-motion={motion === false ? 'off' : undefined}
      style={{ '--stage-scale': scale }} data-testid="tv-stage">{children}</main>
  </div>;
}

export function MobileStage({ children, stageRef }) {
  return <main className={styles.mobile} ref={stageRef}>{children}</main>;
}
