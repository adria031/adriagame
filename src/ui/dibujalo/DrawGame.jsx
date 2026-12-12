import {useEffect,useRef,useState} from 'react';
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

// Zonas medidas sobre los PNG originales (no se modifican los gráficos).
// frame: x, y, ancho, alto de la zona del dibujo en marco_dibujo.png (1480×1180).
// option: zona segura del texto en % (izquierda, arriba, derecha, abajo) de opcion_*.png (1000×200).
// number: centro del círculo del número en px de opcion_*.png.
export const DIBUJALO_SAFE_AREAS = Object.freeze({frame:[140,130,1200,900],option:[22,33,91,65],number:[95,94]});
const colors=['rosa','cian','amarillo','menta','naranja','morado','azul','rojo'];
const debug=()=>typeof location!=='undefined'&&new URLSearchParams(location.search).get('debug')==='cards';
const backgrounds={intro:'intro',phrase:'writing',drawing:'voting',description:'scores',titles:'scores',
  preview:'duel',vote:'duel',reveal:'duel',chain:'intro',scores:'scores',finished:'podium'};
const work=['phrase','drawing','description','titles'];
const number=new Intl.NumberFormat('es-ES');

function Option({option, result, players, onVote, disabled, compact=false}) {
  const people=ids=>ids.map(id=>players?.find(player=>player.player_id===id)).filter(Boolean);
  const inactive=result&&!option.original;
  const image='opcion_'+(inactive?'apagada':colors[option.number-1])+'.png';
  const [left,top,right,bottom]=DIBUJALO_SAFE_AREAS.option;
  const [nx,ny]=DIBUJALO_SAFE_AREAS.number;
  const Tag=onVote?'button':'article';
  if(compact) return <button type="button" className={styles.voteCard} data-color={colors[option.number-1]} onClick={onVote}
    disabled={disabled||!onVote||option.mine} data-mine={option.mine||undefined}
    aria-label={`Opción ${option.number}: ${option.text}${option.mine?' (tuya)':''}`}>
    <b>{option.number}</b><span>{option.text}</span>{option.mine&&<i className={styles.mine}>Tuya</i>}
  </button>;
  const fooled=result&&!option.original&&option.voters?.length>0;
  return <Tag type={onVote?'button':undefined} className={styles.option} onClick={onVote} disabled={onVote&&disabled}
    data-compact={compact} data-result={result||undefined} aria-label={onVote?`Opción ${option.number}: ${option.text}`:undefined}>
    {/* Las dos imágenes apiladas: el texto no se mueve al apagarse la opción. */}
    <img src={artwork+'tv/opcion_'+colors[option.number-1]+'.png'} alt="" />
    <img className={styles.dim} data-on={inactive} src={artwork+'tv/opcion_apagada.png'} alt="" />
    <b className={styles.number} style={{left:nx/10+'%', top:ny/2+'%'}}>{option.number}</b>
    <span className={styles.optionText} data-debug={debug()} style={{left:left+'%',top:top+'%',right:100-right+'%',bottom:100-bottom+'%'}}>
      <AutoFitText text={option.text} min={compact?11:20} max={compact?20:40} maxLines={2}/></span>
    {result&&option.original&&<img className={styles.seal} data-kind="original" src={artwork+'tv/sello_original.png'} alt="¡Original!" />}
    {fooled&&<img className={styles.seal} data-kind="colo" src={artwork+'tv/sello_colo.png'} alt="¡Coló!" />}
    {result&&<div className={styles.voters}>
      {people(option.voters??[]).map(player=><PlayerPortrait key={player.player_id} player={{...player,display_name:''}} size={compact?30:52}/>)}
      {!option.original&&option.voters?.length>0&&option.authors?.length>0&&<small>de {people(option.authors??[]).map(p=>p.display_name).join(' y ')}</small>}
    </div>}
  </Tag>;
}

function ChainItem({step,players,previous=false}) {
  const author=players.find(player=>player.player_id===step.player_id);
  return <article className={styles.chainItem} data-previous={previous}>
    {step.step%2 ? <FramedDrawing strokes={step.body} replay={!previous} duration={1500}/> :
      <AnswerCard variant="bocadillo" side={step.step===0?'A':'B'} text={step.body} />}
    <footer>
      {author&&<PlayerPortrait player={author} size={previous?90:130}/>}
      {step.wildcard&&<strong className={styles.wildcard}>Comodín</strong>}
    </footer>
  </article>;
}

function People({players,awards,showPoints}) {
  const gained=id=>awards?.filter(award=>award.player_id===id).reduce((sum,award)=>sum+award.points,0)??0;
  return <ul className={styles.people}>{players.map(player=>{
    const points=gained(player.player_id);
    return <li key={player.player_id}>
      {showPoints&&points>0&&<b className={styles.gain}>+{number.format(points)}</b>}
      <PlayerPortrait player={player} size={72} completed={!showPoints&&player.confirmed}/>
    </li>;
  })}</ul>;
}

const phaseIcons=[['escribir','Escribe'],['dibujar','Dibuja'],['inventar','Adivina'],['adivinar','Vota']];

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
    if(['phrase','drawing','description','titles','vote'].includes(phase)&&seconds>0&&seconds<=5)
      cue?.(view.id+'/'+view.version+'/tick/'+seconds,'drawTick');
  },[view.id,view.version,phase,seconds,cue]);
  useEffect(()=>{
    if((work.includes(phase)||phase==='vote')&&ready>0) cue?.(view.id+'/'+view.version+'/received/'+ready,'drawReceived');
  },[view.id,view.version,phase,ready,cue]);
  useEffect(()=>{
    if(work.includes(phase)) cue?.(view.id+'/'+view.version+'/phase','drawPhase');
    if(phase==='preview'||(phase==='chain'&&view.step%2)) cue?.(view.id+'/'+view.version+'/pencil','drawPencil');
    if(phase==='chain') cue?.(view.id+'/'+view.version+'/carousel','drawCarousel');
  },[view.id,view.version,view.step,phase,cue]);
  const sealTimer=useRef(null);
  useEffect(()=>{
    if(phase!=='reveal') return;
    sealTimer.current=setTimeout(()=>{
      cue?.(view.id+'/'+view.version+'/seal','drawSeal');
      if(view.awards?.some(award=>award.reason==='exact')) cue?.(view.id+'/'+view.version+'/exact','drawExact');
    },450);
    return ()=>clearTimeout(sealTimer.current);
  },[view.id,view.version,phase,cue,view.awards]);
  const last=view.steps?.at(-1);
  const previous=view.steps?.at(-2);
  const chainAuthor=players.find(player=>player.player_id===view.steps?.[0]?.player_id);
  return <section className={styles.tv}>
    <GameBackground scene={backgrounds[phase]} />
    {work.includes(phase)?<DrawStage phase={phase} remaining={remaining} players={players} background={false}/>:
      <div className={styles.stage} data-phase={phase}>
        {phase==='intro'&&<div className={styles.intro}>
          <h1>Dibújalo</h1>
          <p>Escribe una frase, dibuja lo que te llegue y describe el dibujo de otro.</p>
          <p>Al final, escribid qué creéis que era la frase original: si acertáis, puntos; si no, ¡a ver si alguien cae en la vuestra!</p>
          <ol>{phaseIcons.map(([icon,label])=><li key={icon}><img src={artwork+'iconos/fase_'+icon+'.png'} alt="" />{label}</li>)}</ol>
        </div>}
        {['preview','vote','reveal'].includes(phase)&&<>
          <header>
            <h1>{phase==='preview'?'El dibujo final':phase==='vote'?'¿Cuál era la frase original?':'¡La original era…!'}</h1>
            <People players={players} awards={view.awards} showPoints={phase==='reveal'}/>
            <GameTimer remaining={remaining}/>
          </header>
          <div className={styles.duel} data-phase={phase}>
            <FramedDrawing key={view.chain} strokes={view.drawing} replay={phase==='preview'} duration={3600}/>
            {phase!=='preview'&&<div className={styles.options}>{view.options?.map(option=>
              <Option key={option.id} option={option} result={phase==='reveal'} players={players}/>)}</div>}
          </div>
        </>}
        {phase==='chain'&&last&&<>
          <header className={styles.chainHeader}>
            <h1>La cadena{chainAuthor?` de ${chainAuthor.display_name}`:''}</h1>
            <span>Paso {view.step+1} de {view.length}</span>
          </header>
          <div className={styles.chain} key={view.chain+'/'+view.step}>
            {previous&&<><ChainItem step={previous} players={players} previous/><img className={styles.arrow} src={artwork+'tv/flecha_cadena.png'} alt="" /></>}
            <ChainItem step={last} players={players}/>
          </div>
        </>}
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
  if (titles.every(title=>title.text)) return null;
  return <form className={styles.titles} onSubmit={event=>{
    event.preventDefault();
    void perform('titles',titles.map(({chain})=>({chain,text:texts[chain]?.trim()})));
  }}>
    <h1><img src={artwork+'iconos/fase_inventar.png'} alt="" />¿Qué era al principio?</h1>
    <p>Escribe qué crees que era la frase original. Si aciertas, ¡puntos! Si no, tu respuesta sale en la votación y ganas si alguien la elige.</p>
    {titles.map(({chain,drawing},i)=><label key={chain}>
      <FramedDrawing strokes={drawing}/>
      <span>Dibujo {i+1}</span>
      <input maxLength={60} value={texts[chain]??''} placeholder="Creo que era…"
        onChange={event=>setTexts({...texts,[chain]:event.target.value})} />
    </label>)}
    <button className={styles.primary} disabled={busy||disabled||titles.some(({chain})=>!texts[chain]?.trim())}>Enviar respuestas</button>
  </form>;
}

const awardCopy={correct:'¡Acertaste la original!',guessed:'¡Adivinaste la frase original!',original:'Tu frase original fue reconocida',final_artist:'Tu dibujo final se entendió',
  fooled:'¡Tu texto coló!',exact:'¡Clavado!'};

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
      setReceipt(view.version);
    } catch (failure) {
      setActionError(failure.message);
    } finally {setBusy(false);}
  }
  const exact=view.awards?.find(award=>award.reason==='exact');
  const fooled=view.awards?.find(award=>award.reason==='fooled');
  const correct=view.awards?.some(award=>['correct','guessed'].includes(award.reason));
  const total=view.awards?.reduce((sum,award)=>sum+award.points,0)??0;
  const titlesSent=view.titles?.length&&(view.titles.every(title=>title.text)||receipt===view.version);
  return <MobileStage><section className={styles.mobile}>
    {!['reveal','chain','scores','finished'].includes(view.phase)&&<div className={styles.timer}><GameTimer remaining={remaining}/></div>}
    {work.includes(view.phase)&&view.phase!=='titles'&&view.assignment?
      <DrawWork key={view.version} phase={view.phase} assignment={view.assignment} identity={view.me} player={player}
        match={view.id} version={view.version} remaining={remaining}
        submit={value=>send('confirm',value.strokes??value.text,value.revision)}
        saveDraft={value=>send('draft',value.strokes,value.revision)}/>:
      view.phase==='titles'&&view.titles?.length?(titlesSent?<WaitScreen player={player} title="¡Respuestas enviadas!" detail="Mira la tele"/>:
        <Titles key={view.version} titles={view.titles} perform={perform} busy={busy} disabled={remaining===0}/>):
      view.phase==='vote'?(view.voted||receipt===view.version?<WaitScreen player={player} title="¡Voto enviado!" detail="Mira la tele"/>:
        view.options?.length?<div className={styles.mobileOptions}>
          <h1>{view.excluded?'¡En este dibujo has participado!':view.guessed?'¡La adivinaste!':'¿Cuál era la original?'}</h1>
          {(view.excluded||view.guessed)&&<p className={styles.mobileNote}>
            {view.guessed?'Ya sumas tus puntos: mira qué eligen los demás.':'Hoy no votas: mira qué eligen los demás.'}</p>}
          {view.options.map(option=><Option key={option.id} compact option={option}
            onVote={view.excluded||view.guessed?undefined:()=>perform('vote',option.id)} disabled={busy||remaining===0}/>)}</div>:
        <WaitScreen player={player} title="Mira la tele" detail="En esta cadena no te queda nada que votar"/>):
      ['reveal','chain'].includes(view.phase)?<WaitScreen player={player} title={`+${number.format(total)} puntos`}
        detail={correct?'¡Acertaste la original!':view.excluded?'Era tu dibujo':'Esta vez no acertaste'}>
        {fooled&&<p className={styles.badge}>¡Tu texto coló {fooled.quantity} {fooled.quantity===1?'vez':'veces'}!</p>}
        {exact&&<p className={styles.badge}>¡Clavado!</p>}
        {view.awards?.filter(award=>['original','final_artist'].includes(award.reason)).map(award=>
          <p key={award.reason}>{awardCopy[award.reason]} (+{number.format(award.points)})</p>)}
      </WaitScreen>:
      view.ranking?<MyResultScreen ranking={view.ranking} participants={view.players} playerId={view.me} final={view.phase==='finished'}/>:
      <WaitScreen player={player}/>}
    {(actionError||error)&&<p role="status" className={styles.error}>{actionError||error}</p>}
  </section></MobileStage>;
}
