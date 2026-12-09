import React from 'react';
import '@fontsource/fredoka/500.css';
import '@fontsource/fredoka/600.css';
import '@fontsource/fredoka/700.css';
import {createRoot} from 'react-dom/client';
import {DrawWork} from '../../src/ui/dibujalo/DrawWork.jsx';
import {DrawStage} from '../../src/ui/dibujalo/DrawStage.jsx';
import {CHARACTERS_UI} from '../../src/ui/adapters/characters.js';
import {MobileStage,TvStage} from '../../src/ui/stage/Stage.jsx';
import '../../src/ui/tokens.css';
import '../../src/ui/base.css';
const assignment = {input:'Un mapache con corbata reparte pizzas en una montaña rusa.'};
const tv = new URLSearchParams(location.search).has('tv');
const players = CHARACTERS_UI.slice(0,8).map(({serverId},index)=>({
 player_id:String(index),character_id:serverId,display_name:'Jugador '+(index+1),confirmed:index%2===0,
}));
createRoot(document.getElementById('root')).render(tv ? <TvStage motion={false}><DrawStage
 phase="drawing" remaining={45000} players={players} motion={false}/></TvStage> : <MobileStage><DrawWork
 phase="drawing" assignment={assignment} match="demo" identity="demo" version={1} remaining={45000}
 submit={async value=> {window.submitted=value;}} saveDraft={async value=>{window.saved=value;}} /></MobileStage>);
