import { useEffect, useRef, useState } from 'react';
import { HOWTO } from '../../features/fiesta/howto.js';
import fiesta from '../fiesta/fiestaMobile.module.css';
import styles from './howto.module.css';
import { TextSizeToggle } from '../mobile/TextSizeToggle.jsx';

const LABEL = { respondelo: 'Respóndelo', adivinalo: 'Adivínalo', mentiroso: 'Mentiroso', dibujalo: 'Dibújalo' };

// Los tres pasos de «cómo se juega», los mismos que enseña la tele.
export function HowtoSteps({ mode }) {
  return <section className={fiesta.howto}>
    <h1>Cómo se juega a {LABEL[mode]}</h1>
    <ol>{(HOWTO[mode] ?? []).map(step => <li key={step.title}><strong>{step.title}</strong><span>{step.text}</span></li>)}</ol>
  </section>;
}

// Botón «?» en la esquina del móvil durante la partida. Cada «autoKey» nuevo (el primer momento de un juego suelto)
// lo abre solo una vez; se cierra con «¡Entendido!» o, si «forceClose», al empezar a jugar.
export function HowtoHelp({ mode, autoKey = null, forceClose = false }) {
  const [open, setOpen] = useState(false);
  const shown = useRef(new Set());
  useEffect(() => {
    if (!autoKey || shown.current.has(autoKey)) return;
    shown.current.add(autoKey);
    setOpen(true);
  }, [autoKey]);
  useEffect(() => { if (forceClose) setOpen(false); }, [forceClose]);
  useEffect(() => {
    document.body.dataset.help = 'on';
    return () => { delete document.body.dataset.help; };
  }, []);
  if (!HOWTO[mode]) return null;
  return <>
    <button type="button" className={styles.help} aria-label="Cómo se juega" onClick={() => setOpen(true)}>?</button>
    {open && <div className={styles.sheet} role="dialog" aria-modal="true" aria-label={'Cómo se juega a ' + LABEL[mode]}>
      <HowtoSteps mode={mode} />
      <TextSizeToggle />
      <button type="button" className={styles.close} onClick={() => setOpen(false)}>¡Entendido!</button>
    </div>}
  </>;
}
