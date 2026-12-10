import {createRoot} from 'react-dom/client';
import {useState} from 'react';
import {useFiestaVoice} from '../../src/ui/fiesta/useFiestaVoice.js';
import {usePartyMusic} from '../../src/features/lobby/usePartyMusic.js';
import {FiestaTv} from '../../src/ui/fiesta/FiestaTv.jsx';
import {FiestaMobile} from '../../src/ui/fiesta/FiestaMobile.jsx';
import {TvStage} from '../../src/ui/stage/Stage.jsx';
import {CHARACTERS_UI} from '../../src/ui/adapters/characters.js';
import '@fontsource/fredoka/500.css';
import '@fontsource/fredoka/600.css';
import '@fontsource/fredoka/700.css';
import '../../src/ui/tokens.css';
import '../../src/ui/base.css';

const query=new URLSearchParams(location.search);
const players=CHARACTERS_UI.slice(0,Number(query.get('n')??4)).map(({serverId},i)=>({
 player_id:String(i),character_id:serverId,display_name:'Concursante '+(i+1),rank:i+1,previous_rank:i+1,
 seat:i+1,stars:50-i,gained:10-i,series_stars:80-i,gained_position:i+1,connected:true,
}));
const stage={stage_no:1,mode:'dibujalo',doubled:true};
const awardNames=['picasso','engano','cerebrito','payaso','remontada','alma'];
const noop=()=>{};
function Harness(){
 const [active,setActive]=useState(false);
 const [view,setView]=useState({id:'auditoria',version:1,phase:'welcome',players,stage_no:1,series_no:1,stages:[stage],stage,me:'0'});
 const [elapsed,setElapsed]=useState(0);
 const music=usePartyMusic();
 window.fixture=(values,ms=0)=>{setView(v=>({...v,...values}));setElapsed(ms);};
 const mobile=query.has('mobile');
 useFiestaVoice(active?view:null,elapsed,active,music.setDucked);
 const fiesta={view,elapsed,remaining:10000,command:noop,send:noop};
 return <>
 {query.has('audio')&&<button style={{position:'relative',zIndex:5}} onClick={()=>{void music.toggleMusic();setActive(true);}}>Activar audio</button>}
 {mobile?<FiestaMobile fiesta={fiesta}/>:<TvStage><FiestaTv fiesta={fiesta} cue={noop} actions={{}} /></TvStage>}
 </>;
}
window.auditFixtures={players,awards:awardNames.map((award,i)=>({award,players:[String(i%players.length)],value:4})),stage};
createRoot(document.getElementById('root')).render(<Harness/>);
