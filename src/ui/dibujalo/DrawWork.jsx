import {useEffect, useRef, useState} from 'react';
import {Drawing, DrawingEditor, artwork} from './Drawing.jsx';
import {restoreDrawing, storeDrawing} from '../../features/dibujalo/drafts.js';
import {WaitScreen} from '../mobile/Screens.jsx';
import styles from './drawWork.module.css';

// Categorías del banco de Dibújalo, para que quien dibuja sepa qué tipo de cosa es.
const CATEGORY = {personas:'una persona',animales:'un animal',objetos:'un objeto',comida:'una comida',lugares:'un lugar',acciones:'una acción'};

const phaseCopy = {
  phrase:{title:'Escribe la frase inicial', image:'fase_escribir', placeholder:'Escribe una frase que se pueda dibujar…'},
  drawing:{title:'Dibuja tu palabra secreta', image:'fase_dibujar'},
  description:{title:'¿Qué ves en el dibujo?', image:'fase_escribir', placeholder:'Describe el dibujo…'},
};

function DrawForm({draftKey, assignment, submit, saveDraft, disabled}) {
  const [snapshot, setSnapshot] = useState(() => restoreDrawing(localStorage, draftKey, assignment.draft));
  const latest = useRef(snapshot);
  const save = useRef(saveDraft);
  useEffect(() => { save.current = saveDraft; }, [saveDraft]);
  const saved = useRef(assignment.draft?.revision ?? 0);
  const [busy, setBusy] = useState(false);
  const [error,setError] = useState('');

  useEffect(() => {
    if (disabled) return;
    let active = true;
    let saving = false;
    const interval = setInterval(async () => {
      const current = latest.current;
      if (current.revision <= saved.current || saving) return;
      saving = true;
      try {
        await save.current(current);
        saved.current = Math.max(saved.current, current.revision);
        if (active) setError('');
      } catch {
        if (active) setError('El borrador está guardado en este móvil. No se pudo sincronizar.');
      } finally {
        saving = false;
      }
    }, 5000);
    return () => {active = false; clearInterval(interval);};
  }, [disabled]);

  function update(strokes) {
    const next = {strokes, revision:latest.current.revision+1};
    latest.current = next;
    storeDrawing(localStorage,draftKey,next);
    setSnapshot(next);
  }
  async function send() {
    setBusy(true);
    setError('');
    try {
      await submit({...latest.current, revision:latest.current.revision+1});
    } catch (failure) {
      setError(failure.message);
    } finally {
      setBusy(false);
    }
  }
  return <>
    <DrawingEditor strokes={snapshot.strokes} onChange={update} disabled={disabled||busy} />
    <button className={styles.confirm} type="button" disabled={disabled||busy||!snapshot.strokes.length} onClick={send}>¡Listo!</button>
    {error && <p role="status">{error}</p>}
  </>;
}

export function DrawWork({phase, assignment, identity, player, match, version, remaining, submit, saveDraft}) {
  const copy = phaseCopy[phase];
  const [text,setText] = useState('');
  const [sending,setSending] = useState(false);
  const [error,setError] = useState('');
  if (!copy || !assignment) return null;
  const disabled = remaining === 0;
  if (assignment.confirmed) return <WaitScreen player={player} title="¡Enviado!" detail="Mira la tele" />;
  async function send(event) {
    event.preventDefault();
    if (sending || disabled || !text.trim()) return;
    setSending(true);
    setError('');
    try { await submit({text:text.trim(),revision:1}); }
    catch (failure) { setError(failure.message); }
    finally { setSending(false); }
  }
  return <section className={styles.work}>
    <h1><img src={artwork+'iconos/'+copy.image+'.png'} alt="" />{copy.title}</h1>
    {phase==='drawing' && typeof assignment.input === 'string' && <p className={styles.prompt}>
      <small>Dibuja{assignment.category ? ' ('+CATEGORY[assignment.category]+')' : ''}:</small> {assignment.input}</p>}
    {phase==='drawing' && <p className={styles.hint}>Sin letras ni números. ¡Que nadie vea tu móvil!</p>}
    {phase==='drawing' ? <DrawForm draftKey={`dibujalo:${identity}:${match}:${version}`}
      assignment={assignment} submit={submit} saveDraft={saveDraft} disabled={disabled} /> :
      <form className={styles.text} onSubmit={send}>
        {phase==='description' && <Drawing strokes={assignment.input ?? []}/>}
        <label htmlFor="draw-turn-text">{copy.title}</label>
        <textarea id="draw-turn-text" maxLength={60} value={text} placeholder={copy.placeholder} onChange={event=>setText(event.target.value)} />
        <small>{text.length}/60</small>
        {phase==='phrase'&&<button type="button" className={styles.surprise} disabled={disabled||!assignment.input}
          onClick={()=>setText(assignment.input.slice(0,60))}>🎲 Sorpréndeme</button>}
        <button className={styles.confirm} disabled={disabled||sending||!text.trim()}>{phase==='phrase'?'Enviar frase':'Enviar descripción'}</button>
        {error && <p role="status">{error}</p>}
      </form>}
  </section>;
}
