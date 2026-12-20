import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {fiestaScript,PARADE_INTRO,PARADE_SECONDS,AWARD_INTRO,AWARD_SECONDS} from '../src/features/fiesta/presenter.js';
import {CHARACTERS_UI} from '../src/ui/adapters/characters.js';

test('las 90 tomas tienen un evento y caben completas en las ventanas automáticas', t=>{
  const root=new URL('../',import.meta.url);
  const names=[...readFileSync(new URL('docs/fiesta-locuciones.md',root),'utf8').matchAll(/^\| ([a-z0-9_]+) \| .*? \|$/gm)].map(([,name])=>name);
  assert.equal(names.length,90);
  const duration=new Map();
  try{execFileSync('ffprobe',['-version'],{stdio:'ignore'});}catch{t.skip('Requiere ffprobe');return;}
  for(const name of names){
    const file=new URL('public/media/voice/fiesta/'+name+'.mp3',root);
    duration.set(name,Number(execFileSync('ffprobe',['-v','error','-show_entries','format=duration','-of','csv=p=0',decodeURIComponent(file.pathname)])));
  }
  const players=CHARACTERS_UI.map(({serverId},i)=>({player_id:String(i),seat:i,character_id:serverId,
   rank:i+1,previous_rank:i+1,stars:50-i}));
  const seen=new Set();
  function clip(phase,window,extra={}){
    let end=0;
    for(const entry of fiestaScript({id:'auditoria',phase,players,stage_no:1,series_no:1,...extra})){
      assert(duration.has(entry.line),entry.line);
      seen.add(entry.line);
      end=Math.max(entry.at,end)+duration.get(entry.line);
    }
    assert(end+.15<=window,`${phase} termina en ${end}, ventana ${window}`);
  }
  clip('countdown',7);
  for(const id of ['a','b'])clip('welcome',12,{id});
  clip('welcome',12,{series_no:2});
  clip('welcome',12,{opening_kind:'rematch'});
  clip('rules',25);
  clip('parade',PARADE_INTRO+PARADE_SECONDS*players.length);
  for(const stage_no of [1,2,3,4])clip('ball',11,{stage_no});
  clip('drop',8);
  for(const target of ['doble','rebote'])clip('surprise',6,{ball:{target}});
  for(const mode of ['respondelo','adivinalo','mentiroso','dibujalo'])clip('announce',10.5,{stage:{mode,doubled:true}});
  for(const mode of ['respondelo','adivinalo','mentiroso','dibujalo'])clip('announce',6.5,{stage:{mode,doubled:false}});
  for(const mode of ['respondelo','adivinalo','mentiroso','dibujalo'])clip('howto',18.5,{stage:{mode}});
  clip('standings',20,{stage_no:2});
  clip('standings',20,{players:players.map((x,i)=>i===1?{...x,rank:1}:x)});
  clip('standings',20,{players:players.map((x,i)=>i===0?{...x,stars:60}:x)});
  clip('standings',20,{players:players.map((x,i)=>i===0?{...x,previous_rank:6}:x)});
  clip('final_intro',16.7,{final:{categories:[]}});
  clip('final_intro',13,{final:{categories:['patinazo']}});
  for(const category of ['respuesta','dibujo','mentira','patinazo'])clip('final_show',12,{final:{category}});
  clip('final_vote',20);
  for(const person of players)clip('final_reveal',10,{final:{candidates:[{votes:1,author_id:person.player_id}]}});
  clip('podium',22);
  const awards=['picasso','engano','cerebrito','payaso','remontada','alma'].map(award=>({award,players:['0']}));
  clip('awards',AWARD_INTRO+AWARD_SECONDS*awards.length,{awards});
  clip('finished',Infinity);
  assert.deepEqual([...seen].sort(),names.sort());
});

test('los subtítulos del presentador son los textos de la tabla de locuciones', async ()=>{
  const {VOICE_TEXT}=await import('../src/features/fiesta/voiceText.js');
  const doc=readFileSync(new URL('../docs/fiesta-locuciones.md',import.meta.url),'utf8');
  const rows=[...doc.matchAll(/^\| ([a-z0-9_]+) \| (.*?) \|$/gm)];
  assert.deepEqual(Object.keys(VOICE_TEXT).sort(),rows.map(([,name])=>name).sort());
  for(const [,name,text] of rows) assert(text.startsWith(VOICE_TEXT[name]),name);
});
