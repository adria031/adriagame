import {useEffect,useRef,useState} from 'react';
import {MobileStage} from '../stage/Stage.jsx';
import {GameBackground,useReducedMotion} from '../components/GameBackground.jsx';
import {GameTransition} from '../components/GameTransition.jsx';
import {GameTimer} from '../components/GameTimer.jsx';
import {PlayerPortrait} from '../components/CharacterPortrait.jsx';
import {PodiumActions} from '../components/PodiumActions.jsx';
import {PodiumScene, ScoreboardScene} from '../tv/Scenes.jsx';
import {WaitScreen,MyResultScreen} from '../mobile/Screens.jsx';
import {FramedDrawing} from '../dibujalo/DrawStage.jsx';
import {Drawing,DrawingEditor,artwork} from '../dibujalo/Drawing.jsx';
import {restoreDrawing,storeDrawing} from '../../features/dibujalo/drafts.js';
import {sketchMessage} from '../../features/sketch/useSketch.js';
import draw from '../dibujalo/drawGame.module.css';
import work from '../dibujalo/drawWork.module.css';
import {scoresQuip,useQuip, useSpotlight } from '../../features/presenter/quips.js';
import styles from './sketchGame.module.css';

// Dibújalo (duelos 1 contra 1). Reutiliza los gráficos del Dibújalo anterior: marco, lienzo, iconos y estilos.
const CATEGORY={personas:'una persona',animales:'un animal',objetos:'un objeto',comida:'una comida',lugares:'un lugar',acciones:'una acción'};
const backgrounds={intro:'intro',draw:'writing',vote:'duel',reveal:'duel',scores:'scores',finished:'podium'};
const number=new Intl.NumberFormat('es-ES');
const SIDES={A:'pink',B:'cyan'};

// live: en directo quién falta por enviar o votar (los autores no votan su pregunta o su duelo).
function People({players,awards,showPoints,live=false}) {
  const gained=id=>awards?.filter(award=>award.player_id===id).reduce((sum,award)=>sum+award.points,0)??0;
  return <ul className={draw.people}>{players.map(player=>{
    const points=gained(player.player_id);
    return <li key={player.player_id}>
      {showPoints&&points>0&&<b className={draw.gain}>+{number.format(points)}</b>}
      <span className={styles.portrait} data-author={player.author||undefined}>
        <PlayerPortrait player={player} size={72} completed={!showPoints&&player.sent} live={live&&!player.author}
          mood={showPoints?(points>0?'win':'lose'):undefined}/></span>
    </li>;
  })}</ul>;
}

function Contender({drawing,players,awards,shown,total}) {
  const author=players.find(player=>player.player_id===drawing.player_id);
  const voters=(drawing.voters??[]).map(id=>players.find(player=>player.player_id===id)).filter(Boolean);
  const points=awards?.filter(award=>award.player_id===drawing.player_id&&['votes','sweep'].includes(award.reason)).reduce((s,a)=>s+a.points,0)??0;
  const sweep=awards?.some(award=>award.player_id===drawing.player_id&&award.reason==='sweep');
  const share=shown&&total?Math.round(100*voters.length/total):null;
  return <article className={styles.contender} data-side={drawing.side} data-shown={shown||undefined}
    data-winner={shown&&total&&voters.length*2>total||undefined}>
    <b className={styles.badge} data-color={SIDES[drawing.side]}>{drawing.side}</b>
    <FramedDrawing strokes={drawing.strokes} replay={!shown} duration={3400} delay={drawing.side==='A'?300:4000}/>
    {shown&&<div className={styles.result}>
      {author&&<span className={styles.author}><PlayerPortrait player={{...author,display_name:''}} size={58}/>{author.display_name}</span>}
      <strong className={styles.share}>{share}%</strong>
      {points>0&&<b className={draw.gain}>+{number.format(points)}</b>}
      <div className={styles.voters}>{voters.map(player=><PlayerPortrait key={player.player_id} player={{...player,display_name:''}} size={64}/>)}</div>
    </div>}
    {sweep&&<strong className={styles.sweep}>¡Arrasa!</strong>}
  </article>;
}

// Votación en el móvil: los dos dibujos se trazan a la vez que en la tele (A y luego B) y se vota al terminar.
const REPLAY_DONE=7600;
function MobileVote({view,busy,remaining,vote}) {
  const [ready,setReady]=useState(false);
  useEffect(()=>{const timer=setTimeout(()=>setReady(true),REPLAY_DONE);return()=>clearTimeout(timer);},[]);
  return <div className={styles.mobileVote}>
    <h1>{ready?'¿Cuál te gusta más?':'Mira cómo se dibujan…'}</h1>
    <p className={draw.mobileNote}>{view.word}</p>
    {(view.drawings??[]).map(drawing=><button key={drawing.side} type="button" className={styles.voteDrawing}
      data-color={SIDES[drawing.side]} disabled={!ready||busy||remaining===0} onClick={()=>vote(drawing.side)}
      aria-label={`Votar el dibujo ${drawing.side}`}>
      <b>{drawing.side}</b><Drawing strokes={drawing.strokes} replay duration={3400} delay={drawing.side==='A'?300:4000}/>
    </button>)}
  </div>;
}

export function SketchTv({view,remaining,busy,onRematch,onLobby,onClose,cue}) {
  const [championship,setChampionship]=useState(false);
  const [transition,setTransition]=useState(null);
  const reduced=useReducedMotion();
  const {phase,players}=view;
  const transitionKey=phase==='intro'?'intro':phase==='draw'?'duel/'+view.round:phase==='scores'?'scores':null;
  useEffect(()=>{
    if(transitionKey&&!reduced&&!matchMedia('(prefers-reduced-motion: reduce)').matches) setTransition(transitionKey);
  },[transitionKey,reduced]);
  useEffect(()=>setChampionship(false),[view.id]);
  const seconds=Math.ceil((remaining??0)/1000);
  const ready=players.filter(player=>player.sent).length;
  useEffect(()=>{
    if(['draw','vote'].includes(phase)&&seconds>0&&seconds<=5) cue?.(view.id+'/'+view.version+'/tick/'+seconds,'drawTick');
  },[view.id,view.version,phase,seconds,cue]);
  useEffect(()=>{
    if(['draw','vote'].includes(phase)&&ready>0) cue?.(view.id+'/'+view.version+'/received/'+ready,'drawReceived');
  },[view.id,view.version,phase,ready,cue]);
  useEffect(()=>{ if(phase==='draw') cue?.(view.id+'/'+view.version+'/phase','drawPhase'); },[view.id,view.version,phase,cue]);
  useEffect(()=>{ if(phase==='reveal') cue?.(view.id+'/'+view.version+'/reveal','drawSeal'); },[view.id,view.version,phase,cue]);
  const inRound=view.round_last-view.round_first+1;
  const position=view.number-view.round_first+1;
  const shown=phase==='reveal';
  const total=shown?(view.drawings??[]).reduce((sum,d)=>sum+(d.voters?.length??0),0):0;
  const title=phase==='draw'?`Ronda ${view.round} de ${view.rounds}`:`Duelo ${position} de ${inRound}`;
  // Pullitas del presentador: dibujo en blanco, empate, «arrasa» y la clasificación.
  const sides=view.drawings??[];
  const counts=sides.map(drawing=>drawing.voters?.length??0);
  const sketchQuip=!shown?null:sides.some(drawing=>!drawing.strokes?.length)?'dibujo_vacio'
    :total>0&&counts[0]===counts[1]?'dibujo_empate':total>=2&&counts.includes(total)?'dibujo_arrasa':null;
  useQuip(sketchQuip&&view.id+'/'+view.number,sketchQuip,1200);
  const spotDrawer=sketchQuip==='dibujo_arrasa'?(view.players??[]).find(p=>p.player_id===sides[counts.indexOf(total)]?.player_id):null;
  useSpotlight(spotDrawer&&view.id+'/'+view.number+'/spot',spotDrawer,'¡Arrasa con su dibujo!',2600);
  const sketchScores=phase==='scores'?scoresQuip(view.ranking,view.id+view.round):null;
  useQuip(sketchScores&&view.id+'/'+view.round+'/scores',sketchScores,1500);
  return <section className={draw.tv}>
    <GameBackground scene={backgrounds[phase]} />
    <div className={draw.stage} data-phase={phase}>
      {phase==='intro'&&<div className={draw.intro}>
        <h1>Dibújalo</h1>
        <p>Por parejas, los dos dibujáis lo mismo… y en la tele se enfrentan vuestros dibujos.</p>
        <p>Los demás votan el que más les gusta. ¡Cuantos más votos, más puntos!</p>
        <ol>
          <li><img src={artwork+'iconos/fase_dibujar.png'} alt="" />Dibuja en el móvil</li>
          <li><img src={artwork+'iconos/fase_adivinar.png'} alt="" />Vota el mejor</li>
        </ol>
      </div>}
      {['draw','vote','reveal'].includes(phase)&&<>
        <header>
          <h1>{title}</h1>
          <People players={players} awards={view.awards} showPoints={shown} live={['draw','vote'].includes(phase)}/>
          <GameTimer remaining={shown?null:remaining} sfx={['draw','vote'].includes(phase)}/>
        </header>
        <div className={styles.board} data-phase={phase}>
          {view.last&&phase!=='reveal'&&<span className={styles.double}>¡Ronda final: puntos dobles!</span>}
          {phase==='draw'?<>
            <p className={styles.card}>Cada pareja tiene lo mismo en el móvil.<br/>¡A dibujar, que se acaba el tiempo!</p>
            <p className={styles.hint}>{ready}/{players.length} artistas listos · {inRound} duelos en esta ronda</p>
          </>:<>
            <p className={styles.word}><small>Los dos han dibujado{view.category?' '+CATEGORY[view.category]:''}:</small> {view.word}</p>
            <div className={styles.duel}>
              {(view.drawings??[]).map(drawing=><Contender key={view.number+drawing.side} drawing={drawing} players={players}
                awards={view.awards} shown={shown} total={total}/>)}
              <b className={styles.versus}>VS</b>
            </div>
            {phase==='vote'&&<p className={styles.hint}>¿Cuál os gusta más? Votad en el móvil · los autores no votan</p>}
          </>}
        </div>
      </>}
      {phase==='scores'&&<ScoreboardScene ranking={view.ranking} participants={players}/>}
      {phase==='finished'&&(championship?<><ScoreboardScene title="Campeonato de Dibújalo" ranking={view.championship} participants={players}/>
        <button type="button" className={draw.back} onClick={()=>setChampionship(false)}>Volver al podio</button></>:
        <PodiumScene ranking={view.ranking} participants={players}><PodiumActions busy={busy} onRematch={onRematch}
          onLobby={onLobby} onClose={onClose} onChampionship={()=>setChampionship(true)}/></PodiumScene>)}
    </div>
    {transition&&<GameTransition key={transition} scene={transition.split('/')[0]} onCovered={()=>{}} onDone={()=>setTransition(null)}/>}
  </section>;
}

// Un dibujo del móvil: guarda el borrador cada 5 s (si se acaba el tiempo, cuenta tal cual) y lo entrega con «¡Listo!».
function SketchForm({task,index,count,identity,match,version,disabled,send}) {
  const key=`dibujalo-duelo:${identity}:${match}:${task.number}`;
  const [snapshot,setSnapshot]=useState(()=>restoreDrawing(localStorage,key,task.draft));
  const latest=useRef(snapshot);
  const saved=useRef(task.draft?.revision??0);
  const sender=useRef(send);
  useEffect(()=>{ sender.current=send; },[send]);
  const [busy,setBusy]=useState(false);
  const [error,setError]=useState('');
  useEffect(()=>{
    if(disabled) return;
    let active=true, saving=false;
    const interval=setInterval(async()=>{
      const current=latest.current;
      if(current.revision<=saved.current||saving||!current.strokes.length) return;
      saving=true;
      try { await sender.current('draft',{number:task.number,strokes:current.strokes},current.revision); saved.current=current.revision; if(active) setError(''); }
      catch { if(active) setError('El borrador está guardado en este móvil. No se pudo sincronizar.'); }
      finally { saving=false; }
    },5000);
    return ()=>{active=false;clearInterval(interval);};
  },[disabled,task.number]);
  function update(strokes){
    const next={strokes,revision:latest.current.revision+1};
    latest.current=next; storeDrawing(localStorage,key,next); setSnapshot(next);
  }
  async function confirm(){
    setBusy(true); setError('');
    try { await send('confirm',{number:task.number,strokes:latest.current.strokes},latest.current.revision+1); }
    catch(failure){ setError(sketchMessage(failure)); }
    finally { setBusy(false); }
  }
  return <section className={work.work} key={match+':'+task.number}>
    <h1><img src={artwork+'iconos/fase_dibujar.png'} alt="" />{count>1?`Dibujo ${index+1} de ${count}`:'¡A dibujar!'}</h1>
    <p className={work.prompt}><small>Dibuja{task.category?' ('+CATEGORY[task.category]+')':''}:</small> {task.word}</p>
    <p className={work.hint}>Tu rival dibuja lo mismo. Sin letras ni números: ¡que se entienda y que guste!</p>
    <DrawingEditor strokes={snapshot.strokes} onChange={update} disabled={disabled||busy}/>
    <button className={work.confirm} type="button" disabled={disabled||busy||!snapshot.strokes.length} onClick={confirm}>¡Listo!</button>
    {error&&<p role="status">{error}</p>}
  </section>;
}

export function SketchMobile({view,remaining,send,error}) {
  const player=view.players.find(person=>person.player_id===view.me);
  const [busy,setBusy]=useState(false);
  const [voted,setVoted]=useState(null);
  const [actionError,setActionError]=useState('');
  useEffect(()=>setActionError(''),[view.version]);
  async function vote(side){
    if(busy||remaining===0) return;
    setBusy(true); setActionError('');
    try { await send('vote',side); setVoted(view.version); }
    catch(failure){ setActionError(sketchMessage(failure)); }
    finally { setBusy(false); }
  }
  const mine=view.awards??[];
  const total=mine.reduce((sum,award)=>sum+award.points,0);
  const myVotes=mine.find(award=>award.reason==='votes')?.quantity??0;
  const sweep=mine.some(award=>award.reason==='sweep');
  let content;
  if(view.phase==='draw'&&view.me) {
    const tasks=view.tasks??[];
    const index=tasks.findIndex(task=>!task.confirmed);
    content=index<0?<WaitScreen player={player} title={tasks.length>1?'¡Dibujos entregados!':'¡Dibujo entregado!'} detail="Mira la tele"/>:
      <SketchForm key={tasks[index].number} task={tasks[index]} index={index} count={tasks.length} identity={view.me}
        match={view.id} version={view.version} disabled={remaining===0} send={send}/>;
  } else if(view.phase==='vote'&&view.me&&view.excluded) {
    content=<WaitScreen player={player} title="¡Es tu duelo!" detail="Tú no votas: a ver qué dibujo gusta más"/>;
  } else if(view.phase==='vote'&&view.me) {
    content=view.voted||voted===view.version?<WaitScreen player={player} title="¡Voto enviado!" detail="Mira la tele"/>:
      <MobileVote key={view.id+':'+view.number} view={view} busy={busy} remaining={remaining} vote={vote}/>;
  } else if(view.phase==='reveal') {
    content=<WaitScreen player={player} title={view.excluded?`+${number.format(total)} puntos`:'Mira la tele'}
      detail={view.excluded?(sweep?`¡Te has llevado todos los votos! (${myVotes})`:`${myVotes} ${myVotes===1?'voto':'votos'} para tu dibujo`):undefined}/>;
  } else if(view.ranking) {
    content=<MyResultScreen ranking={view.ranking} participants={view.players} playerId={view.me} final={view.phase==='finished'}/>;
  } else content=<WaitScreen player={player}/>;
  const message=actionError||(error&&sketchMessage(error));
  return <MobileStage><section className={draw.mobile}>
    {['draw','vote'].includes(view.phase)&&<div className={draw.timer}><GameTimer remaining={remaining}/></div>}
    {view.last&&['draw','vote'].includes(view.phase)&&<span className={styles.doubleMobile}>¡Puntos dobles!</span>}
    {content}
    {message&&<p role="status" className={draw.error}>{message}</p>}
  </section></MobileStage>;
}
