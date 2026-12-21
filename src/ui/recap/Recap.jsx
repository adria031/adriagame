import { useEffect, useRef, useState } from 'react';
import { GameBackground } from '../components/GameBackground.jsx';
import { PlayerPortrait } from '../components/CharacterPortrait.jsx';
import { AnswerCard } from '../components/AnswerCard.jsx';
import { FramedDrawing } from '../dibujalo/DrawStage.jsx';
import styles from './recap.module.css';

const OPEN = 3000;
const SLIDE = 5500;
const CLOSE = 2600;

function Slide({ slide }) {
  return <div className={styles.slide} data-kind={slide.kind}>
    <p className={styles.eyebrow}>{slide.title}</p>
    {slide.question && <p className={styles.question}>{slide.question}</p>}
    <div className={styles.body}>
      {(slide.kind === 'answer' || slide.kind === 'lie') && <div className={styles.card}>
        <AnswerCard variant="nube" side={slide.kind === 'lie' ? 'B' : 'A'} text={slide.text} winner={!slide.flop}
          state={slide.flop ? 'loser' : 'normal'} /></div>}
      {slide.kind === 'drawing' && <div className={styles.drawing}><FramedDrawing strokes={slide.strokes} replay duration={3000} delay={300} /></div>}
      <div className={styles.who}>
        {slide.player && <PlayerPortrait player={slide.player} size={slide.kind === 'person' ? 300 : 190}
          mood={slide.flop ? 'lose' : 'win'} delay={.6} />}
        <strong className={styles.detail}>{slide.detail}</strong>
      </div>
    </div>
  </div>;
}

// Resumen de la partida antes del podio: apertura, mejores momentos y «¡al podio!». El anfitrión puede saltarlo.
export function Recap({ title, slides, motion = true, onDone }) {
  const [index, setIndex] = useState(-1);
  const done = useRef(onDone);
  done.current = onDone;
  useEffect(() => {
    const timers = [];
    slides.forEach((_, i) => timers.push(setTimeout(() => setIndex(i), OPEN + i * SLIDE)));
    timers.push(setTimeout(() => setIndex(slides.length), OPEN + slides.length * SLIDE));
    timers.push(setTimeout(() => done.current?.(), OPEN + slides.length * SLIDE + CLOSE));
    return () => timers.forEach(clearTimeout);
  }, [slides]);
  return <section className={styles.recap} aria-label="Resumen de la partida">
    <GameBackground scene="podium" motion={motion} />
    {index < 0 && <div className={styles.title} key="open"><p>Lo mejor de</p><h1>{title}</h1></div>}
    {index >= 0 && index < slides.length && <Slide key={index} slide={slides[index]} />}
    {index >= slides.length && <div className={styles.title} key="close"><p>Y ahora…</p><h1>¡El podio!</h1></div>}
    <ol className={styles.dots} aria-hidden="true">{slides.map((_, i) => <li key={i} data-on={i === index || undefined} />)}</ol>
    <button type="button" className={styles.skip} onClick={() => done.current?.()}>Saltar resumen</button>
  </section>;
}
