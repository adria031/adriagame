import { useEffect, useState } from 'react';
import { Settings2, Volume2, VolumeX } from 'lucide-react';
import { useParams } from 'react-router-dom';
import { Brand } from './Brand.jsx';
import { Stage } from './Stage.jsx';
import { DEMO_COUNTS, getDemoSession, isSessionCode, playerUrl, saveDemoSession } from './session.js';
import { usePartyMusic } from './usePartyMusic.js';

export function HostLobby() {
  const { code } = useParams();
  if (code && !isSessionCode(code)) return <main className="mobile-shell"><Brand /><p>Esta sesión no es válida.</p><a href="/">Volver al plató</a></main>;
  return <Lobby key={code ?? 'principal'} code={code} />;
}

function Lobby({ code }) {
  const [session, setSession] = useState(() => {
    const existing = getDemoSession();
    return code && code !== existing.code ? { code, count: 7 } : existing;
  });
  const [arrivals, setArrivals] = useState([]);
  const [settings, setSettings] = useState(false);
  const [motion, setMotion] = useState(true);
  const [startMessage, setStartMessage] = useState(false);
  const music = usePartyMusic();

  useEffect(() => { saveDemoSession(session); }, [session]);
  useEffect(() => {
    if (!arrivals.length) return;
    const timeout = setTimeout(() => setArrivals([]), 1100);
    return () => clearTimeout(timeout);
  }, [arrivals]);

  function setCount(count) {
    setArrivals(Array.from({ length: Math.max(0, count - session.count) }, (_, index) => session.count + index));
    setSession({ ...session, count });
    setStartMessage(false);
  }

  return (
    <div className="tv-shell" data-motion={motion ? undefined : 'off'}>
      <div className="spotlights" aria-hidden="true"><i /><i /><i /></div>
      <header className="tv-top">
        <Brand />
        <div className="tv-controls">
          <span className="demo-tag"><i /> DEMOSTRACIÓN LOCAL</span>
          <button className="icon-button" aria-label={music.playing ? 'Silenciar música' : 'Activar música'} aria-pressed={music.playing} onClick={music.toggleMusic}>
            {music.playing ? <Volume2 size={21} /> : <VolumeX size={21} />}
          </button>
          <button className="icon-button" aria-label="Ajustes del anfitrión" aria-expanded={settings} aria-controls="host-settings" onClick={() => setSettings(!settings)}><Settings2 size={21} /></button>
        </div>
        <section className="settings-panel" id="host-settings" hidden={!settings} aria-label="Ajustes del anfitrión">
          <h2>Ajustes del anfitrión</h2>
          <label htmlFor="volume">Volumen</label>
          <input id="volume" type="range" min="0" max="1" step=".05" value={music.volume} onChange={(event) => music.updateVolume(Number(event.target.value))} />
          <label className="motion-setting"><input type="checkbox" checked={motion} onChange={(event) => setMotion(event.target.checked)} /> Animaciones del plató</label>
          <fieldset>
            <legend>Participantes de demostración</legend>
            <div className="count-options">{DEMO_COUNTS.map((count) => (
              <button key={count} type="button" aria-pressed={session.count === count} onClick={() => setCount(count)}>{count}</button>
            ))}</div>
          </fieldset>
        </section>
      </header>
      <main className="tv-layout">
        <Stage count={session.count} arrivals={arrivals} code={session.code} url={playerUrl(session.code)} onStart={() => setStartMessage(true)} />
      </main>
      <footer className="tv-footer">
        <p>Los participantes de esta demo se ajustan en la TV. Los móviles funcionan por separado.</p>
        <p className="live-message" role="status">{music.unavailable ? 'El navegador no ha podido reproducir la música.' : startMessage ? 'Inicio ensayado. Las rondas estarán disponibles en una fase posterior.' : ''}</p>
      </footer>
    </div>
  );
}
