import { createRoot } from 'react-dom/client';
import '@fontsource/fredoka/500.css';
import '@fontsource/fredoka/600.css';
import '@fontsource/fredoka/700.css';
import '../src/ui/tokens.css';
import '../src/ui/base.css';
import { TvStage } from '../src/ui/stage/Stage.jsx';
import { QuizTv } from '../src/ui/adivinalo/QuizTv.jsx';
import { QuizMobile } from '../src/ui/adivinalo/QuizMobile.jsx';
import { CHARACTERS_UI } from '../src/ui/adapters/characters.js';

const root = createRoot(document.getElementById('root'));
export function show({ screen, phase, type = 'choice4', count=8, receipt=false }) {
  const players = CHARACTERS_UI.slice(0,count).map((c, i) => ({
    id: String(i), name: c.label, character_id: c.serverId,
    answered: receipt || phase === 'reveal', response: type === 'number' ? 100+i : 0,
    correct: true, awarded_points: 1000-i*50, points: 5500-i*300, streak: i<3?3:1,
  }));
  const question = {
    type, category: 'cultura_general',
    prompt: '¿Qué nombre recibió el instrumento conocido por generar una melodía cuando se golpean sus láminas de metal?',
    options: ['Mercurio y sus pequeños planetas', 'Guitarra de cuerda', 'Campanas metálicas de viento', 'Teclado de concierto'],
    unit: 'años', solution: phase==='reveal' ? (type==='number'?100:type==='order'?[0,1,2,3]:type==='truefalse'?true:0) : null,
  };
  if(type==='truefalse') question.options=['Verdadero','Falso'];
  const view = { id: 'preview-quiz', round: phase==='round_intro'?2:3, position: 13, phase, players, question,
    championship:players.map(player=>({...player,player_id:player.id,display_name:player.name})) };
  const shared = { view, remaining: 12500 };
  root.render(screen==='tv' ? <TvStage motion={false}><QuizTv {...shared} motion={false}/></TvStage>
    : <QuizMobile {...shared} playerId="0" submit={async()=>true}/>);
}
window.showQuiz = show;
