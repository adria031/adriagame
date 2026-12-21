import {useState} from 'react';
import {MobileStage} from '../stage/Stage.jsx';
import {GameTimer} from '../components/GameTimer.jsx';
import {PlayerPortrait} from '../components/CharacterPortrait.jsx';
import {ROUND_RULES} from '../../features/adivinalo/rules.js';
import styles from './quizMobile.module.css';
const shapes=['triangulo_rosa','circulo_cian','cuadrado_amarillo','estrella_menta'];
const labels=['Triángulo rosa','Círculo cian','Cuadrado amarillo','Estrella menta'];
const media='/media/adivinalo/';
function Controls({view,remaining,submit,sending,player}){
 const [order,setOrder]=useState([]);
 const [number,setNumber]=useState('');
 const [accepted,setAccepted]=useState(null);
 const [busy,setBusy]=useState(false);
 const type=view.question?.type;
 const locked=busy||sending||remaining===0||accepted!==null||player?.answered;
 async function send(value){
  if(locked)return;
  setBusy(true);
  try{if(await submit(value)){setAccepted(value);navigator.vibrate?.(45);}}
  finally{setBusy(false);}
 }
 const submitted=accepted??player?.response;
 const choice=type==='truefalse'?(submitted===true?0:1):submitted;
 if(accepted!==null||player?.answered)return <div className={styles.wait}><Portrait player={player}/><h1>¡Respuesta enviada!</h1><p>Mira la televisión</p>
  {['choice4','truefalse'].includes(type)&&Number.isInteger(choice)&&<div className={styles.receiptShapes}>
   {shapes.slice(0,type==='truefalse'?2:4).map((shape,index)=><img key={shape}
    src={media+'movil/boton_'+shape+(index===choice?'_elegido':'_apagado')+'.png'} alt={index===choice?'Respuesta elegida':''} />)}
  </div>}
 </div>;
 if(type==='number')return <div className={styles.numeric}>
 <output aria-label="Tu número">{number||'0'} {view.question.unit}</output>
 <div className={styles.keys}>{['1','2','3','4','5','6','7','8','9','−','0','⌫','.'].map(k=><button key={k} disabled={locked} onClick={()=>setNumber(n=>k==='⌫'?n.slice(0,-1):k==='−'?(n.startsWith('-')?n.slice(1):'-'+n):k==='.'?(n.includes('.')?n:n+'.'):n.length<14?n+k:n)}>{k}</button>)}</div>
 <button className={styles.confirm} disabled={locked||!number||!Number.isFinite(Number(number))} onClick={()=>send(Number(number))}>Enviar</button></div>;
 return <><div className={styles.buttons} data-two={type==='truefalse'}>{shapes.slice(0,type==='truefalse'?2:4).map((shape,i)=>{
 const chosen=order.indexOf(i);return <button key={shape} aria-label={labels[i]} disabled={locked||(type==='order'&&chosen>=0)} className={styles.shape} style={{backgroundImage:'url('+media+'movil/boton_'+shape+(chosen>=0?'_elegido':'')+'.png)'}} onClick={()=>{if(type!=='order')return send(type==='truefalse'?i===0:i);const next=[...order,i];setOrder(next);if(next.length===4)send(next);}}>{chosen>=0&&<span className={styles.order}>{chosen+1}</span>}</button>;
 })}</div>{type==='order'&&<div className={styles.actions}><button disabled={locked||!order.length} onClick={()=>setOrder(o=>o.slice(0,-1))}>Deshacer</button></div>}</>;
}
function Portrait({player}){return player?<PlayerPortrait player={{...player,player_id:player.id,display_name:player.name}} size={110}/>:null;}
export function QuizMobile({view,remaining,submit,sending,error,playerId}){
 if(!view)return <MobileStage><p>Esperando partida…</p></MobileStage>;
 const player=view.players.find(p=>p.id===playerId);
 const reveal=view.phase==='reveal',ranking=['round_result','finished'].includes(view.phase);
 return <MobileStage><section className={styles.mobile}><header><span>Ronda {view.round}/3</span><GameTimer remaining={remaining}/></header>
 {error&&<p role="status">{error}</p>}
 {view.phase==='answering'?<Controls key={view.id+'/'+view.position} {...{view,remaining,submit,sending,player}}/>:
 <div className={styles.wait}><Portrait player={player}/>{reveal?<><img className={styles.badge} src={media+'insignias/'+(player?.correct?'acierto':'fallo')+'.png'} alt={player?.correct?'Acierto':'Fallo'}/><h1>{player?.correct?'¡Bien hecho!':'¡A por la siguiente!'}</h1><strong>+{player?.awarded_points??0} puntos</strong>{player?.streak>=3&&<p><img className={styles.streak} src={media+"insignias/racha.png"} alt="" /> Racha de {player.streak}</p>}</>:ranking?<><h1>{view.phase==='finished'?'¡Fin de partida!':'Clasificación'}</h1><strong>{player?.points??0} puntos</strong><p>Posición {view.players.filter(p=>p.points>(player?.points??0)).length+1}</p></>:view.phase==='round_intro'?<><span className={styles.roundTag}>Ronda {view.round} de 3</span><h1>{ROUND_RULES[view.round-1]?.name}</h1><p>{ROUND_RULES[view.round-1]?.rule}</p></>:<><h1>Mira la televisión</h1><p>Prepárate para responder</p></>}</div>}
 </section></MobileStage>;
}
