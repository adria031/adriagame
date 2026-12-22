import {useEffect,useState} from 'react';
import {GameTransition} from '../components/GameTransition.jsx';
import {useQuizAudio} from '../../features/adivinalo/useQuizAudio.js';
import {GameBackground} from '../components/GameBackground.jsx';
import {PodiumActions} from '../components/PodiumActions.jsx';
import {GameTimer} from '../components/GameTimer.jsx';
import {AutoFitText} from '../components/AutoFitText.jsx';
import {PlayerPortrait} from '../components/CharacterPortrait.jsx';
import {ScoreboardScene,PodiumScene} from '../tv/Scenes.jsx';
import {ROUND_RULES,TOTAL_QUESTIONS,answerSeconds} from '../../features/adivinalo/rules.js';
import {scoresQuip,useQuip, useSpotlight } from '../../features/presenter/quips.js';
import styles from './quiz.module.css';

export const ADIVINALO_SAFE_AREAS={answer:[28,32,86,68],points:[15,32,85,68],number:[32,32,67,67]};
const shapes=['triangulo_rosa','circulo_cian','cuadrado_amarillo','estrella_menta'];
const categories={cultura_general:'Cultura general',cine_y_series:'Cine y series',musica:'Música',deportes:'Deportes',ciencia:'Ciencia',geografia:'Geografía',historia:'Historia',espana:'España'};
const media='/media/adivinalo/';
function Portrait({player,size=72,completed=false,mood,live=false}){return <PlayerPortrait player={{...player,player_id:player.id,display_name:player.name}} size={size} completed={completed} mood={mood} delay={.3} live={live}/>;}
function ResultPortrait({ player, medal }) {
 return <div className={styles.resultPlayer}>
  <Portrait player={player} size={48} mood={player.correct?'win':'lose'} />
  <span className={styles.badges}>
   <img src={media+'insignias/'+(player.correct?'acierto':'fallo')+'.png'} alt={player.correct?'Acierto':'Fallo'} />
   {player.streak>=3&&<img src={media+'insignias/racha.png'} alt="Racha" />}
   {medal&&<img src={media+'insignias/medalla_'+medal+'.png'} alt={`Puesto ${medal}`} />}
   <small>+{player.awarded_points??0}</small>
  </span>
 </div>;
}
function Card({index,label,state,players=[],medals,order}){
 const suffix=state==='correct'?'_correcta':state==='dim'?'_apagada':'';
 return <div className={styles.cardGroup}><div className={styles.card} data-state={state}>
 <img src={media+'tv/respuesta_'+shapes[index]+suffix+'.png'} alt="" />
 {order&&<span className={styles.orderBadge}>{order}</span>}
 <div className={styles.safe}><AutoFitText text={label} min={28} max={54} maxLines={2}/></div></div>
 {players.length>0&&<div className={styles.group}>{players.map(p=><ResultPortrait key={p.id} player={p} medal={medals.get(p.id)}/>)}</div>}</div>;
}
export function QuizTv({view,remaining,motion=true,onRematch,onLobby,onClose,busy=false}){
 const [transition,setTransition]=useState(null);
 const [championship,setChampionship]=useState(false);
 useEffect(()=>setChampionship(false),[view?.id]);
 const phaseKey=view?.phase==='round_intro'?'intro-'+view.round:view?.phase==='round_result'?'scores-'+view.round:view?.phase==='finished'?'podium':null;
 useEffect(()=>{if(phaseKey&&motion&&!window.matchMedia('(prefers-reduced-motion: reduce)').matches)setTransition(phaseKey);else setTransition(null);},[phaseKey,motion]);
 useQuizAudio(view,remaining);
 // Pullitas del presentador: nadie acierta, aciertan todos, una racha de tres y la clasificación de la ronda.
 const quizPlayers=view?.players??[];
 const quizQuip=view?.phase!=='reveal'||quizPlayers.length<2?null:!quizPlayers.some(p=>p.correct)?'nadie_acierta'
   :quizPlayers.every(p=>p.correct)?'todos_aciertan':quizPlayers.some(p=>p.correct&&p.streak===3)?'racha':null;
 useQuip(quizQuip&&view.id+'/'+view.position,quizQuip,700);
 const onlyRight=view?.phase==='reveal'&&quizPlayers.length>=3&&quizPlayers.filter(p=>p.correct).length===1?quizPlayers.find(p=>p.correct):null;
 useSpotlight(onlyRight&&view.id+'/'+view.position+'/spot',onlyRight&&{...onlyRight,player_id:onlyRight.id,display_name:onlyRight.name},'¡El único que lo sabía!',1800);
 const quizRanking=[...quizPlayers].sort((a,b)=>b.points-a.points).map((p,i,all)=>({...p,rank:all.findIndex(o=>o.points===p.points)+1}));
 const quizScores=view?.phase==='round_result'?scoresQuip(quizRanking,view.id+view.round):null;
 useQuip(quizScores&&view.id+'/'+view.round+'/scores',quizScores,1500);
 if(!view)return null;
 const {phase,question:q,players,round,position}=view;
 const reveal=phase==='reveal',rule=ROUND_RULES[round-1];
 const participants=players.map(p=>({...p,player_id:p.id,display_name:p.name}));
 const rankPlayers=rows=>rows.map((p,i)=>({...p,rank:rows.findIndex(other=>other.points===p.points)+1}));
 const ranking=rankPlayers(participants);
 const medals=new Map(reveal&&round===2?players.filter(p=>p.correct&&p.awarded_points>=300)
   .sort((a,b)=>b.awarded_points-a.awarded_points).slice(0,3).map((p,i)=>[p.id,i+1]):[]);
 const scene=phase==='finished'?'podium':phase==='round_result'?'scores':phase==='round_intro'?'intro':round===1?'duel':round===2?'voting':'writing';
 const options=q?.type==='order'&&reveal?q.solution.map(i=>({i,label:q.options[i]})):(q?.options??[]).map((label,i)=>({i,label}));
 return <section className={styles.tv}><GameBackground scene={scene} motion={motion}/>
 <header className={styles.header}><span>Ronda {round}/3 · {position}/{TOTAL_QUESTIONS}</span><GameTimer remaining={remaining} sfx={phase==='answering'}/></header>
 {phase==='round_intro'?<div className={styles.intro}><h1>{rule.name}</h1>{round===2&&<img src={media+"insignias/dedo_rapido.png"} alt="" />}<p>{rule.rule}</p></div>:
 phase==='finished'&&championship?<><ScoreboardScene title="Campeonato de Adivínalo" ranking={rankPlayers(view.championship??[])} participants={participants}/><button className={styles.champBack} onClick={()=>setChampionship(false)}>Volver al podio</button></>:phase==='finished'?<PodiumScene ranking={ranking} participants={participants}><PodiumActions busy={busy} onRematch={onRematch} onLobby={onLobby} onClose={onClose}
 onChampionship={view.championship?.length ? () => setChampionship(true) : undefined}/></PodiumScene>:
 phase==='round_result'?<ScoreboardScene ranking={ranking} participants={participants}/>:
 q&&<div className={styles.questionScene}><div className={styles.category}><img src={media+'categorias/categoria_'+q.category+'.png'} alt=""/>{categories[q.category]}</div>
 <div className={styles.prompt}><AutoFitText text={q.prompt} min={40} max={68} maxLines={2}/></div>
 {round===3&&phase==='answering'&&<div className={styles.value}>{Math.round(200+1800*Math.min(1,(remaining??0)/(answerSeconds(q.type)*1000)))} puntos</div>}
 {phase!=='question'&&(q.type==='number'?<div className={styles.numeric}>{reveal?<><strong>{q.solution} {q.unit}</strong><div className={styles.group}>{players.filter(p=>p.answered).sort((a,b)=>Math.abs(a.response-q.solution)-Math.abs(b.response-q.solution)).map(p=><div key={p.id}><Portrait player={p} mood={p.correct?'win':'lose'}/><span>{p.response} · +{p.awarded_points}</span></div>)}</div></>:<strong>Introduce tu número en el móvil</strong>}</div>:
 <div className={styles.cards}>{options.map(({i,label},order)=><Card key={i} index={i} label={label} order={q.type==='order'&&reveal?order+1:undefined} medals={medals} state={reveal&&q.type!=='order'?(q.solution===(q.type==='truefalse'?i===0:i)?'correct':'dim'):'normal'} players={reveal&&q.type!=='order'?players.filter(p=>p.answered&&p.response===(q.type==='truefalse'?i===0:i)):[]}/>)}</div>)}
 {(!reveal||q.type==='order')&&<footer className={styles.players}>{players.map(p=><div key={p.id}><Portrait player={p} completed={p.answered} live={view.phase==='answering'} mood={reveal?(p.correct?'win':'lose'):undefined}/>{reveal&&<small>{p.correct?'✓':'×'} +{p.awarded_points??0}{p.streak>=3&&<img className={styles.streak} src={media+'insignias/racha.png'} alt="Racha"/>}</small>}</div>)}</footer>}</div>}
 {transition&&<GameTransition key={transition} scene={transition.split('-')[0]} onCovered={()=>{}} onDone={()=>setTransition(null)}/>}
 </section>;
}
