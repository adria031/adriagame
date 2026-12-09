import {useEffect,useState} from 'react';
import {MobileStage} from '../stage/Stage.jsx';
import {AutoFitText} from '../components/AutoFitText.jsx';
import {AnswerCard} from '../components/AnswerCard.jsx';
import {GameBackground,useReducedMotion} from '../components/GameBackground.jsx';
import {GameTransition} from '../components/GameTransition.jsx';
import {GameTimer} from '../components/GameTimer.jsx';
import {PlayerPortrait} from '../components/CharacterPortrait.jsx';
import {PodiumActions} from '../components/PodiumActions.jsx';
import {PodiumScene, ScoreboardScene} from '../tv/Scenes.jsx';
import {WaitScreen,MyResultScreen} from '../mobile/Screens.jsx';
import {DrawStage,FramedDrawing} from './DrawStage.jsx';
import {DrawWork} from './DrawWork.jsx';
import {artwork} from './Drawing.jsx';
import styles from './drawGame.module.css';

export const DIBUJALO_SAFE_AREAS = Object.freeze({frame:[140,130,1200,900],option:[22,33,91,65],number:[95,94]});
const colors=['rosa','cian','amarillo','menta','naranja','morado','azul','rojo'];
const debug=()=>new URLSearchParams(location.search).get('debug')==='cards';
const backgrounds={intro:'intro',phrase:'writing',drawing:'voting',description:'scores',titles:'scores',
  preview:'duel',vote:'duel',reveal:'duel',chain:'intro',scores:'scores',finished:'podium'};
const work=['phrase','drawing','description','titles'];

function Option({option, result, players, onVote, disabled}) {
  const people=ids=>ids.map(id=>players.find(player=>player.player_id===id)).filter(Boolean);
  const inactive=result&&!option.original&&!option.voters?.length;
  const image='opcion_'+(inactive?'apagada':colors[option.number-1])+'.png';
  const [left,top,right,bottom]=DIBUJALO_SAFE_AREAS.option;
  const [nx,ny]=DIBUJALO_SAFE_AREAS.number;
  const Tag=onVote?'button':'article';
  return <Tag className={styles.option} onClick={onVote} disabled={onVote&&disabled}>
    <img src={artwork+'tv/'+image} alt="" />
    <b className={styles.number} style={{left:nx/10+'%', top:ny/2+'%'}}>{option.number}</b>
    <span className={styles.optionText} data-debug={debug()} style={{left:left+'%',top:top+'%',right:100-right+'%',bottom:100-bottom+'%'}}><AutoFitText text={option.text} min={onVote?9:15} max={onVote?16:31} maxLines={2}/></span>
    {result&&(option.original||option.voters?.length>0)&&<img className={styles.seal}
      src={artwork+'tv/sello_'+(option.original?'original':'colo')+'.png'} alt={option.original?'Original':'¡Coló!'} />}
    {result&&<div className={styles.voters}>
      {people(option.voters??[]).map(player=><PlayerPortrait key={player.player_id} player={player} size={38}/>)}
      {!option.original&&option.voters?.length>0&&<small>{people(option.authors??[]).map(p=>p.display_name).join(', ')}</small>}
    </div>}
  </Tag>;
}

function ChainItem({step,players,previous=false}) {
  const author=players.find(player=>player.player_id===step.player_id);
  return <article className={styles.chainItem} data-previous={previous}>
    {step.step%2 ? <FramedDrawing strokes={step.body} replay={!previous}/> :
      <AnswerCard variant="bocadillo" side={step.step===0?'A':'B'} text={step.body} />}
    {step.wildcard&&<strong>Comodín</strong>}
    {author&&<PlayerPortrait player={author} size={92}/>}
  </article>;
}

export function DrawTv({view,remaining,busy,onRematch,onLobby,onClose,cue}) {
  const [championship,setChampionship]=useState(false);
  const [transition,setTransition]=useState(null);
  const reduced=useReducedMotion();
  const {phase,players}=view;
  const transitionKey=phase==='intro'?'intro':phase==='preview'?'duel/'+view.chain:phase==='scores'?'scores':null;
  useEffect(()=>{
    if(transitionKey&&!reduced&&!matchMedia('(prefers-reduced-motion: reduce)').matches) setTransition(transitionKey);
  },[transitionKey,reduced]);
  useEffect(()=>setChampionship(false),[view.id]);
  const seconds=Math.ceil(remaining/1000);
  const ready=players.filter(player=>player.confirmed).length;
  useEffect(()=>{
    if(seconds>0&&seconds<=5) cue?.(view.id+'/'+view.version+'/tick/'+seconds,'drawTick');
  },[view.id,view.version,seconds,cue]);
  useEffect(()=>{
    if(work.includes(phase)&&ready>0) cue?.(view.id+'/'+view.version+'/received/'+ready,'drawReceived');
  },[view.id,view.version,phase,ready,cue]);
  useEffect(()=>{
    if(phase==='preview'||(phase==='chain'&&view.step%2)) cue?.(view.id+'/'+view.version+'/pencil','drawPencil');
  },[view.id,view.version,view.step,phase,cue]);
  const last=view.steps?.at(-1);
  const previous=view.steps?.at(-2);
  return <section className={styles.tv}>
    <GameBackground scene={backgrounds[phase]} />
    {work.includes(phase)?<DrawStage phase={phase} remaining={remaining} players={players} background={false}/>:
      <div className={styles.stage}>
        {phase==='intro'&&<div className={styles.intro}><h1>Dibújalo</h1><p>Escribe, dibuja y adivina cómo empezó la cadena.</p></div>}
        {['preview','vote','reveal'].includes(phase)&&<>
          <header><h1>{phase==='preview'?'El dibujo final':'¿Cuál era la frase original?'}</h1><GameTimer remaining={remaining}/></header>
          <div className={styles.duel}>
            <FramedDrawing key={view.chain} strokes={view.drawing} replay={phase==='preview'}/>
            <div className={styles.options}>{view.options?.map(option=><Option key={option.id} option={option} result={phase==='reveal'} players={players}/>)}</div>
          </div>
          <footer className={styles.people}>{players.map(player=><PlayerPortrait key={player.player_id} player={player} size={60} completed={player.confirmed}/>)}</footer>
        </>}
        {phase==='chain'&&last&&<div className={styles.chain} key={view.chain+'/'+view.step}>
          {previous&&<><ChainItem step={previous} players={players} previous/><img className={styles.arrow} src={artwork+'tv/flecha_cadena.png'} alt="" /></>}
          <ChainItem step={last} players={players}/>
        </div>}
        {phase==='scores'&&<ScoreboardScene ranking={view.ranking} participants={players}/>}
        {phase==='finished'&&(championship?<><ScoreboardScene title="Campeonato de Dibújalo" ranking={view.championship} participants={players}/>
          <button type="button" className={styles.back} onClick={()=>setChampionship(false)}>Volver al podio</button></>:
          <PodiumScene ranking={view.ranking} participants={players}><PodiumActions busy={busy} onRematch={onRematch}
            onLobby={onLobby} onClose={onClose} onChampionship={()=>setChampionship(true)}/></PodiumScene>)}
      </div>}
    {transition&&<GameTransition key={transition} scene={transition.split('/')[0]} onCovered={()=>{}} onDone={()=>setTransition(null)}/>}
  </section>;
}

function Titles({titles,perform,busy,disabled}) {
  const [texts,setTexts]=useState({});
  if (titles.every(title=>title.text)) return <p role="status">¡Títulos enviados!</p>;
  return <form className={styles.titles} onSubmit={event=>{
    event.preventDefault();
    void perform('titles',titles.map(({chain})=>({chain,text:texts[chain]?.trim()})));
  }}>
    <h1>Que parezca la original</h1>
    {titles.map(({chain,drawing},i)=><label key={chain}>Título {i+1}
      <FramedDrawing strokes={drawing}/>
      <input maxLength={60} value={texts[chain]??''} onChange={event=>setTexts({...texts,[chain]:event.target.value})} />
    </label>)}
    <button disabled={busy||disabled||titles.some(({chain})=>!texts[chain]?.trim())}>Enviar títulos</button>
  </form>;
}

export function DrawMobile({view,remaining,send,error}) {
  const player=view.players.find(person=>person.player_id===view.me);
  const [busy,setBusy]=useState(false);
  const [receipt,setReceipt]=useState(null);
  const [actionError,setActionError]=useState('');
  async function perform(kind,value) {
    if(busy||remaining===0) return;
    setBusy(true);
    setActionError('');
    try {
      await send(kind,value);
      if(kind==='vote') setReceipt(view.version);
    } catch (failure) {
      setActionError(failure.message);
    } finally {setBusy(false);}
  }
  const exact=view.awards?.find(award=>award.reason==='exact');
  const fooled=view.awards?.find(award=>award.reason==='fooled');
  return <MobileStage><section className={styles.mobile}>
    <GameTimer remaining={remaining}/>
    {work.includes(view.phase)&&view.phase!=='titles'&&view.assignment?
      <DrawWork key={view.version} phase={view.phase} assignment={view.assignment} identity={view.me}
        match={view.id} version={view.version} remaining={remaining}
        submit={value=>send('confirm',value.strokes??value.text,value.revision)}
        saveDraft={value=>send('draft',value.strokes,value.revision)}/>:
      view.phase==='titles'&&view.titles?.length?<Titles key={view.version} titles={view.titles} perform={perform} busy={busy} disabled={remaining===0}/>:
      view.phase==='vote'?(view.excluded?<WaitScreen player={player} title="¡Esta cadena es tuya!" detail="Disfruta del espectáculo"/>:
        view.voted||receipt===view.version?<WaitScreen player={player} title="¡Voto enviado!"/>:
        <div className={styles.mobileOptions}><h1>¿Cuál era la original?</h1>
          {view.options.map(option=><Option key={option.id} option={option} onVote={()=>perform('vote',option.id)} disabled={busy||remaining===0}/>)}</div>):
      ['reveal','chain'].includes(view.phase)?<WaitScreen player={player} title={`+${view.awards?.reduce((sum,award)=>sum+award.points,0)??0} puntos`}>
        {fooled&&<p>¡Tu texto coló {fooled.quantity} {fooled.quantity===1?'vez':'veces'}!</p>}{exact&&<p>¡Clavado!</p>}
      </WaitScreen>:
      view.ranking?<MyResultScreen ranking={view.ranking} participants={view.players} playerId={view.me} final={view.phase==='finished'}/>:
      <WaitScreen player={player}/>}
    {(actionError||error)&&<p role="status">{actionError||error}</p>}
  </section></MobileStage>;
}
