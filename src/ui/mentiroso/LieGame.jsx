import {useEffect,useState} from 'react';
import {MobileStage} from '../stage/Stage.jsx';
import {AutoFitText} from '../components/AutoFitText.jsx';
import {GameBackground,useReducedMotion} from '../components/GameBackground.jsx';
import {GameTransition} from '../components/GameTransition.jsx';
import {GameTimer} from '../components/GameTimer.jsx';
import {PlayerPortrait} from '../components/CharacterPortrait.jsx';
import {PodiumActions} from '../components/PodiumActions.jsx';
import {PodiumScene, ScoreboardScene} from '../tv/Scenes.jsx';
import {WaitScreen,MyResultScreen,WriteScreen} from '../mobile/Screens.jsx';
import {DIBUJALO_SAFE_AREAS} from '../dibujalo/DrawGame.jsx';
import {artwork} from '../dibujalo/Drawing.jsx';
import {lieMessage} from '../../features/mentiroso/useLie.js';
import draw from '../dibujalo/drawGame.module.css';
import {scoresQuip,useQuip, useSpotlight } from '../../features/presenter/quips.js';
import styles from './lieGame.module.css';

// Mentiroso reutiliza los gráficos de Dibújalo (tarjetas de opción, sellos e iconos de fase).
const colors=['rosa','cian','amarillo','menta','naranja','morado','azul','rojo'];
const backgrounds={intro:'intro',write:'writing',vote:'duel',reveal:'duel',scores:'scores',finished:'podium'};
const number=new Intl.NumberFormat('es-ES');
const STEP=2500;
const colorOf=option=>colors[(option.slot-1)%colors.length];
// Todas las opciones con la misma forma (mayúscula inicial): que la verdad no se delate por cómo está escrita.
export const shape=text=>{const clean=String(text??'').trim();return clean.charAt(0).toLocaleUpperCase('es-ES')+clean.slice(1);};

// La frase con el hueco: en la revelación se rellena con la verdad.
function Prompt({text,answer,size='tv'}) {
  const [before,after='']=String(text??'').split('___');
  return <span className={styles.prompt} data-size={size}>
    {before}<span className={styles.blank} data-filled={Boolean(answer)||undefined}>{answer||'______'}</span>{after}
  </span>;
}

// En la votación, los primeros segundos son para leer: la cuenta atrás (y los puntos por rapidez) empieza después.
function voteClock(view,remaining){
  const voteMs=(view.vote_seconds??20)*1000;
  const reading=view.phase==='vote'&&remaining>voteMs;
  return {reading,remaining:view.phase==='vote'?Math.min(remaining,voteMs):remaining};
}

// Orden de la revelación: primero las mentiras que engañaron a alguien (de menos a más votos) y al final la verdad.
export function revealOrder(options=[]) {
  const fooled=options.filter(option=>!option.truth&&option.voters?.length)
    .sort((a,b)=>a.voters.length-b.voters.length||a.slot-b.slot);
  const truth=options.find(option=>option.truth);
  return truth?[...fooled,truth]:fooled;
}

function useRevealStep(view) {
  const [step,setStep]=useState(0);
  useEffect(()=>{
    setStep(0);
    if(view.phase!=='reveal') return;
    const total=revealOrder(view.options).length;
    const timers=Array.from({length:total},(_,index)=>setTimeout(()=>setStep(index+1),600+index*STEP));
    return ()=>timers.forEach(clearTimeout);
  },[view.id,view.version,view.phase]);
  return step;
}

function Option({option,players,shown,truthShown,count}) {
  const people=ids=>(ids??[]).map(id=>players.find(player=>player.player_id===id)).filter(Boolean);
  const [left,top,right,bottom]=DIBUJALO_SAFE_AREAS.option;
  const [nx,ny]=DIBUJALO_SAFE_AREAS.number;
  const dim=truthShown&&!option.truth;
  const authors=people(option.authors);
  return <article className={draw.option} data-shown={shown||undefined}>
    <img src={artwork+'tv/opcion_'+colorOf(option)+'.png'} alt="" />
    <img className={draw.dim} data-on={dim} src={artwork+'tv/opcion_apagada.png'} alt="" />
    <b className={draw.number} style={{left:nx/10+'%',top:ny/2+'%'}}>{option.slot}</b>
    <span className={draw.optionText} style={{left:left+'%',top:top+'%',right:100-right+'%',bottom:100-bottom+'%'}}>
      <AutoFitText text={shape(option.text)} min={16} max={count>6?30:38} maxLines={2}/></span>
    {shown&&option.truth&&<strong className={draw.correctBadge}>¡La verdad!</strong>}
    {shown&&!option.truth&&option.voters?.length>0&&<img className={draw.seal} data-kind="colo" src={artwork+'tv/sello_colo.png'} alt="¡Coló!" />}
    {shown&&!option.truth&&<span className={styles.author}>
      {option.house?'Mentira de la casa':authors.map(player=><PlayerPortrait key={player.player_id} player={{...player,display_name:''}} size={40}/>)}
    </span>}
    {shown&&<div className={draw.voters}>
      {people(option.voters).map(player=><PlayerPortrait key={player.player_id} player={{...player,display_name:''}} size={44}/>)}
    </div>}
  </article>;
}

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

const phaseIcons=[['inventar','Inventa una mentira'],['adivinar','Encuentra la verdad']];

export function LieTv({view,remaining:rawRemaining,busy,onRematch,onLobby,onClose,cue}) {
  const {reading,remaining}=voteClock(view,rawRemaining);
  const [championship,setChampionship]=useState(false);
  const [transition,setTransition]=useState(null);
  const reduced=useReducedMotion();
  const step=useRevealStep(view);
  // Pullitas del presentador: una mentira que engaña a varios, nadie encuentra la verdad, y la clasificación.
  const lieVoters=(view.options??[]).reduce((sum,option)=>sum+(option.voters?.length??0),0);
  const lieQuip=view.phase!=='reveal'||!lieVoters?null:!(view.options.find(option=>option.truth)?.voters?.length)?'nadie_verdad'
    :view.options.some(option=>!option.truth&&(option.voters?.length??0)>=2)?'mentira_cuela':null;
  useQuip(lieQuip&&view.id+'/'+view.number,lieQuip,2500);
  const bestLie=lieQuip==='mentira_cuela'?[...view.options].filter(option=>!option.truth&&option.authors?.length).sort((x,y)=>(y.voters?.length??0)-(x.voters?.length??0))[0]:null;
  const liar=bestLie?(view.players??[]).find(p=>p.player_id===bestLie.authors[0]):null;
  useSpotlight(liar&&view.id+'/'+view.number+'/spot',liar,`¡Ha engañado a ${bestLie?.voters?.length}!`,5000);
  const lieScores=view.phase==='scores'?scoresQuip(view.ranking,view.id+view.number):null;
  useQuip(lieScores&&view.id+'/'+view.number+'/scores',lieScores,1500);
  const {phase,players}=view;
  const transitionKey=phase==='intro'?'intro':phase==='write'?'duel/'+view.number:phase==='scores'?'scores':null;
  useEffect(()=>{
    if(transitionKey&&!reduced&&!matchMedia('(prefers-reduced-motion: reduce)').matches) setTransition(transitionKey);
  },[transitionKey,reduced]);
  useEffect(()=>setChampionship(false),[view.id]);
  const seconds=Math.ceil(remaining/1000);
  const ready=players.filter(player=>player.sent).length;
  useEffect(()=>{
    if(['write','vote'].includes(phase)&&!reading&&seconds>0&&seconds<=5) cue?.(view.id+'/'+view.version+'/tick/'+seconds,'drawTick');
  },[view.id,view.version,phase,seconds,reading,cue]);
  useEffect(()=>{
    if(['write','vote'].includes(phase)&&ready>0) cue?.(view.id+'/'+view.version+'/received/'+ready,'drawReceived');
  },[view.id,view.version,phase,ready,cue]);
  useEffect(()=>{ if(phase==='write') cue?.(view.id+'/'+view.version+'/phase','drawPhase'); },[view.id,view.version,phase,cue]);
  const order=phase==='reveal'?revealOrder(view.options):[];
  useEffect(()=>{
    if(phase==='reveal'&&step>0) cue?.(view.id+'/'+view.version+'/step/'+step,step===order.length?'drawSeal':'drawPencil');
  },[view.id,view.version,phase,step,order.length,cue]);
  const truthShown=phase==='reveal'&&step>=order.length&&order.length>0;
  const inRound=view.round_last-view.round_first+1;
  const position=view.number-view.round_first+1;
  const title=phase==='write'?`Ronda ${view.round} de ${view.rounds}`:phase==='vote'?(reading?'Leed las respuestas…':'¿Cuál es la verdad?')
    :truthShown?'¡Era verdad!':'¿Quién ha colado?';
  const authors=players.filter(player=>player.author);
  return <section className={draw.tv}>
    <GameBackground scene={backgrounds[phase]} />
    <div className={draw.stage} data-phase={phase}>
      {phase==='intro'&&<div className={draw.intro}>
        <h1>Mentiroso</h1>
        <p>Cada uno recibe en el móvil un dato curioso y verdadero… con un hueco.</p>
        <p>Inventa una mentira que parezca real para engañar a los demás y luego, en la tele, encuentra la verdad en las preguntas de los otros. ¡Cada uno que caiga en tu mentira te da puntos!</p>
        <ol>{phaseIcons.map(([icon,label])=><li key={icon}><img src={artwork+'iconos/fase_'+icon+'.png'} alt="" />{label}</li>)}</ol>
      </div>}
      {['write','vote','reveal'].includes(phase)&&<>
        <header>
          <h1>{title}</h1>
          <People players={players} awards={view.awards} showPoints={truthShown} live={['write','vote'].includes(phase)}/>
          <GameTimer remaining={phase==='reveal'?null:remaining} sfx={['write','vote'].includes(phase)}/>
        </header>
        <div className={styles.board} data-phase={phase}>
          {view.last&&phase!=='reveal'&&<span className={styles.double}>¡Ronda final: puntos dobles!</span>}
          {phase==='write'?<span className={styles.prompt} data-size="big">Cada uno tiene su pregunta en el móvil.<br/>¡Inventad una mentira que parezca verdad!</span>
            :<Prompt text={view.prompt} answer={truthShown?view.answer:null}/>}
          {phase==='write'&&<p className={styles.hint}>{ready}/{players.length} mentiras listas · {inRound} preguntas en esta ronda</p>}
          {phase!=='write'&&<p className={styles.meta}>Pregunta {position} de {inRound}
            {authors.length>0&&<> · La han escrito {authors.map(player=><PlayerPortrait key={player.player_id} player={{...player,display_name:''}} size={48}/>)}</>}
            {phase==='vote'&&' · Ellos no votan'}</p>}
          {phase!=='write'&&<div className={styles.options} data-many={view.options.length>6||undefined}>
            {view.options.map(option=><Option key={option.id} option={option} players={players} count={view.options.length}
              shown={phase==='reveal'&&order.indexOf(option)>-1&&order.indexOf(option)<step||truthShown} truthShown={truthShown}/>)}
          </div>}
        </div>
      </>}
      {phase==='scores'&&<ScoreboardScene ranking={view.ranking} participants={players}/>}
      {phase==='finished'&&(championship?<><ScoreboardScene title="Campeonato de Mentiroso" ranking={view.championship} participants={players}/>
        <button type="button" className={draw.back} onClick={()=>setChampionship(false)}>Volver al podio</button></>:
        <PodiumScene ranking={view.ranking} participants={players}><PodiumActions busy={busy} onRematch={onRematch}
          onLobby={onLobby} onClose={onClose} onChampionship={()=>setChampionship(true)}/></PodiumScene>)}
    </div>
    {transition&&<GameTransition key={transition} scene={transition.split('/')[0]} onCovered={()=>{}} onDone={()=>setTransition(null)}/>}
  </section>;
}

export function LieMobile({view,remaining:rawRemaining,send,error}) {
  const {reading,remaining}=voteClock(view,rawRemaining);
  const player=view.players.find(person=>person.player_id===view.me);
  const [busy,setBusy]=useState(false);
  const [draft,setDraft]=useState('');
  const [editing,setEditing]=useState(false);
  const [voted,setVoted]=useState(null);
  const [actionError,setActionError]=useState('');
  useEffect(()=>{setDraft('');setEditing(false);setActionError('');},[view.id,view.number,view.phase]);
  async function perform(kind,value) {
    if(busy||remaining===0) return false;
    setBusy(true);
    setActionError('');
    try {
      await send(kind,value);
      if(kind==='vote') setVoted(view.version);
      return true;
    } catch (failure) {
      setActionError(lieMessage(failure));
      return false;
    } finally {setBusy(false);}
  }
  const mine=view.awards??[];
  const total=mine.reduce((sum,award)=>sum+award.points,0);
  const found=mine.some(award=>award.reason==='truth');
  const fooled=mine.find(award=>award.reason==='fooled');
  const detail=view.excluded?(fooled?`¡${fooled.quantity} ${fooled.quantity===1?'persona cayó':'personas cayeron'} en tu mentira!`:'Nadie cayó en tu mentira')
    :found?'¡Encontraste la verdad!':'No encontraste la verdad';
  const message=actionError||(error&&lieMessage(error));
  let content;
  if(view.phase==='write'&&view.me&&(!view.my_lie||editing)) {
    content=<WriteScreen question={<><Prompt text={view.prompt} size="plain"/>
      <span className={styles.truth}>La verdad es «{view.answer}»: ¡no la escribas!</span></>} drafts={[draft]} open={remaining!==0} busy={busy}
      ready={draft.trim().length>0&&!busy&&remaining!==0} max={40} label="Tu mentira" placeholder="Algo que parezca verdad…"
      submitLabel="¡Colarla!" error={null} onDraft={(_,value)=>setDraft(value)}
      onSubmit={async event=>{event.preventDefault(); if(await perform('lie',draft.trim())) setEditing(false);}}/>;
  } else if(view.phase==='write'&&view.my_lie) {
    content=<WaitScreen player={player} title="¡Mentira enviada!" detail={`«${view.my_lie}»`}>
      <button type="button" className={styles.change} onClick={()=>{setDraft(view.my_lie);setEditing(true);}}>Cambiarla</button>
    </WaitScreen>;
  } else if(view.phase==='vote'&&view.me&&view.excluded) {
    content=<WaitScreen player={player} title="¡Es tu pregunta!" detail="Tú no votas: a ver quién cae en tu mentira"/>;
  } else if(view.phase==='vote'&&view.me) {
    content=view.voted||voted===view.version?<WaitScreen player={player} title="¡Voto enviado!" detail="Mira la tele"/>:
      <div className={draw.mobileOptions}>
        <h1>¿Cuál es la verdad?</h1>
        <Prompt text={view.prompt} size="mobile"/>
        {reading&&<p className={draw.mobileNote}>Lee las respuestas… ¡ahora empieza la cuenta atrás!</p>}
        {view.options.map(option=><button key={option.id} type="button" className={draw.voteCard} data-color={colorOf(option)}
          disabled={busy||reading||remaining===0||option.mine} data-mine={option.mine||undefined} onClick={()=>perform('vote',option.id)}
          aria-label={`Opción ${option.slot}: ${shape(option.text)}${option.mine?' (tuya)':''}`}>
          <b>{option.slot}</b><span>{shape(option.text)}</span>{option.mine&&<i className={draw.mine}>Tuya</i>}
        </button>)}
      </div>;
  } else if(view.phase==='reveal') {
    content=<WaitScreen player={player} title={`+${number.format(total)} puntos`} detail={detail}/>;
  } else if(view.ranking) {
    content=<MyResultScreen ranking={view.ranking} participants={view.players} playerId={view.me} final={view.phase==='finished'}/>;
  } else content=<WaitScreen player={player}/>;
  return <MobileStage><section className={draw.mobile}>
    {['write','vote'].includes(view.phase)&&<div className={draw.timer}><GameTimer remaining={remaining}/></div>}
    {view.last&&['write','vote'].includes(view.phase)&&<span className={styles.doubleMobile}>¡Puntos dobles!</span>}
    {content}
    {message&&<p role="status" className={draw.error}>{message}</p>}
  </section></MobileStage>;
}
