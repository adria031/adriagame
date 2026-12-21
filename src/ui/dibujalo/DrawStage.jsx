import {useEffect,useState} from 'react';
import {GameBackground} from '../components/GameBackground.jsx';
import {GameTimer} from '../components/GameTimer.jsx';
import {PlayerPortrait} from '../components/CharacterPortrait.jsx';
import {Drawing, artwork} from './Drawing.jsx';
import styles from './drawStage.module.css';

const workPhases = {
  phrase:['Escribid la primera frase','escribir'],
  drawing:['¡A dibujar!','dibujar'],
  description:['Describid el dibujo','escribir'],
  titles:['¿Qué era al principio?','inventar'],
};
const jokes=['Este lápiz no juzga. Los demás quizá sí.','El arte abstracto también puntúa.','Si parece una patata, hazla protagonista.',
  'Picasso también empezó con monigotes.','Un círculo con patas siempre funciona.','Prohibido escribir palabras en el dibujo… casi.',
  'Si no sabes dibujarlo, dibuja algo parecido con confianza.','La perspectiva está sobrevalorada.'];
const copy={phrase:'Cada uno escribe una frase que se pueda dibujar',drawing:'Nadie verá la frase original… todavía',
  description:'Mirad el dibujo que os ha llegado y describidlo',titles:'Escribid qué creéis que era la frase original'};
export function DrawStage({phase, remaining, players, motion = true, background=true}) {
  const [joke,setJoke]=useState(0);
  useEffect(()=>{
    if(phase!=='drawing') return;
    const interval=setInterval(()=>setJoke(n=>(n+1)%jokes.length),8000);
    return ()=>clearInterval(interval);
  },[phase]);
  const phaseInfo = workPhases[phase];
  if (!phaseInfo) return null;
  const [title, icon] = phaseInfo;
  return <section className={styles.stage}>
    {background&&<GameBackground scene="writing" motion={motion} />}
    <div className={styles.content}>
      <header className={styles.header}>
        <h1><img src={artwork+'iconos/fase_'+icon+'.png'} alt="" />{title}</h1>
        <GameTimer remaining={remaining} sfx/>
      </header>
      <p className={styles.joke} key={phase==='drawing'?joke:phase}>{phase==='drawing'?jokes[joke]:copy[phase]}</p>
      <ul className={styles.roster} data-many={players.length>8}>
        {players.map(player=><li key={player.player_id}>
          <PlayerPortrait player={player} size={players.length>8?105:145}/>
          <p>{player.confirmed ? '✓ Listo' : 'En el móvil'}</p>
        </li>)}
      </ul>
    </div>
  </section>;
}

export function FramedDrawing({strokes, replay, duration, delay}) {
  return <div className={styles.frame}>
    <img src={artwork+'tv/marco_dibujo.png'} alt="" />
    <div className={styles.drawing}>
      {strokes?.length ? <Drawing strokes={strokes} replay={replay} duration={duration} delay={delay}/> :
        <img src={artwork+'tv/dibujo_vacio.png'} alt="No hay dibujo"/>}
    </div>
  </div>;
}
