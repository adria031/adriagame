import {useEffect,useState} from 'react';
import {GameTransition} from '../components/GameTransition.jsx';
import {useQuizAudio} from '../../features/adivinalo/useQuizAudio.js';
import {GameBackground} from '../components/GameBackground.jsx';
import {GameTimer} from '../components/GameTimer.jsx';
import {AutoFitText} from '../components/AutoFitText.jsx';
import {PlayerPortrait} from '../components/CharacterPortrait.jsx';
import {ScoreboardScene,PodiumScene} from '../tv/Scenes.jsx';
import {ROUND_RULES,answerSeconds} from '../../features/adivinalo/rules.js';
import styles from './quiz.module.css';

export const ADIVINALO_SAFE_AREAS={answer:[28,32,86,68],points:[15,32,85,68],number:[32,32,67,67]};
const shapes=['triangulo_rosa','circulo_cian','cuadrado_amarillo','estrella_menta'];
const categories={cultura_general:'Cultura general',cine_y_series:'Cine y series',musica:'Música',deportes:'Deportes',ciencia:'Ciencia',geografia:'Geografía',historia:'Historia',espana:'España'};
const media='/media/adivinalo/';
function Portrait({player,size=72,completed=false}){return <PlayerPortrait player={{...player,player_id:player.id,display_name:player.name}} size={size} completed={completed}/>;}
function Card({index,label,state,players=[]}){
 const suffix=state==='correct'?'_correcta':state==='dim'?'_apagada':'';
 return <div className={styles.cardGroup}><div className={styles.card} data-state={state} style={{backgroundImage:'url('+media+'tv/respuesta_'+shapes[index]+suffix+'.png)'}}>
 <div className={styles.safe}><AutoFitText text={label} min={28} max={54} maxLines={2}/></div></div>
 {players.length>0&&<div className={styles.group}>{players.map(p=><div key={p.id}><Portrait player={p} size={72}/><small>+{p.awarded_points??0}</small></div>)}</div>}</div>;
}
export function QuizTv({view,remaining,motion=true,onRematch,onLobby,busy=false}){
 const [transition,setTransition]=useState(null);
 const [championship,setChampionship]=useState(false);
 useEffect(()=>setChampionship(false),[view?.id]);
 const phaseKey=view?.phase==='round_intro'?'intro-'+view.round:view?.phase==='round_result'?'scores-'+view.round:view?.phase==='finished'?'podium':null;
 useEffect(()=>{if(phaseKey&&motion&&!window.matchMedia('(prefers-reduced-motion: reduce)').matches)setTransition(phaseKey);else setTransition(null);},[phaseKey,motion]);
 useQuizAudio(view,remaining);
 if(!view)return null;
 const {phase,question:q,players,round,position}=view;
 const reveal=phase==='reveal',rule=ROUND_RULES[round-1];
 const participants=players.map(p=>({...p,player_id:p.id,display_name:p.name}));
 const ranking=participants.map((p,i)=>({...p,rank:i+1}));
 const scene=phase==='finished'?'podium':phase==='round_result'?'scores':phase==='round_intro'?'intro':round===1?'duel':round===2?'voting':'writing';
 const options=q?.type==='order'&&reveal?q.solution.map(i=>({i,label:q.options[i]})):(q?.options??[]).map((label,i)=>({i,label}));
 return <section className={styles.tv}><GameBackground scene={scene} motion={motion}/>
 <header className={styles.header}><span>Ronda {round}/3 · {position}/15</span><GameTimer remaining={remaining}/></header>
 {phase==='round_intro'?<div className={styles.intro}><h1>{rule.name}</h1><p>{rule.rule}</p></div>:
 phase==='finished'&&championship?<><ScoreboardScene title="Campeonato de Adivínalo" ranking={(view.championship??[]).map((p,i)=>({...p,rank:i+1}))} participants={participants}/><button className={styles.champBack} onClick={()=>setChampionship(false)}>Volver al podio</button></>:phase==='finished'?<PodiumScene ranking={ranking} participants={participants}><nav className={styles.postgame}><button disabled={!view.championship?.length} onClick={()=>setChampionship(true)}>Campeonato</button><button disabled={busy} onClick={onRematch}>Revancha</button><button disabled={busy} onClick={onLobby}>Cambiar de modo</button></nav></PodiumScene>:
 phase==='round_result'?<ScoreboardScene ranking={ranking} participants={participants}/>:
 q&&<div className={styles.questionScene}><div className={styles.category}><img src={media+'categorias/categoria_'+q.category+'.png'} alt=""/>{categories[q.category]}</div>
 <div className={styles.prompt}><AutoFitText text={q.prompt} min={40} max={68} maxLines={2}/></div>
 {round===3&&phase==='answering'&&<div className={styles.value}>{Math.round(200+1800*Math.min(1,(remaining??0)/(answerSeconds(q.type)*1000)))} puntos</div>}
 {phase!=='question'&&(q.type==='number'?<div className={styles.numeric}>{reveal?<><strong>{q.solution} {q.unit}</strong><div className={styles.group}>{players.filter(p=>p.answered).sort((a,b)=>Math.abs(a.response-q.solution)-Math.abs(b.response-q.solution)).map(p=><div key={p.id}><Portrait player={p}/><span>{p.response} · +{p.awarded_points}</span></div>)}</div></>:<strong>Introduce tu número en el móvil</strong>}</div>:
 <div className={styles.cards}>{options.map(({i,label},order)=><Card key={i} index={i} label={q.type==='order'&&reveal?(order+1)+'. '+label:label} state={reveal&&q.type!=='order'?(q.solution===(q.type==='truefalse'?i===0:i)?'correct':'dim'):'normal'} players={reveal&&q.type!=='order'?players.filter(p=>p.answered&&p.response===(q.type==='truefalse'?i===0:i)):[]}/>)}</div>)}
 <footer className={styles.players}>{players.map(p=><div key={p.id}><Portrait player={p} completed={p.answered}/>{reveal&&<small>{p.correct?'✓':'×'} +{p.awarded_points??0}{p.streak>=3?' · 🔥':''}</small>}</div>)}</footer></div>}
 {transition&&<GameTransition key={transition} scene={transition.split('-')[0]} onCovered={()=>{}} onDone={()=>setTransition(null)}/>}
 </section>;
}
