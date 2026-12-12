import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
import { assignments, chainLength, titleAssignments } from '../src/features/dibujalo/rules.js';
import { pointInCanvas } from '../src/features/dibujalo/strokes.js';
import { restoreDrawing, storeDrawing } from '../src/features/dibujalo/drafts.js';

test('las cadenas reparten tareas y solo adivinan quienes no han tocado ese dibujo', () => {
  assert.throws(()=>chainLength(2),RangeError);
  assert.deepEqual([3,4,5,6,7,8,9,12,16].map(chainLength),[2,2,2,4,4,4,4,4,4]);
  for (const count of [3,4,5,6,7,8,9,12,16]) {
    const roster = Array.from({length:count}, (_, index)=>index);
    const chains = assignments(roster);
    assert(chains.every(chain=>new Set(chain).size===Math.min(count,chainLength(count))));
    for (let turn=0;turn<chainLength(count);turn++) {
      assert.equal(new Set(chains.map(chain=>chain[turn])).size,count);
    }
    const titles = titleAssignments(roster);
    for (const [index,chain] of chains.entries()) {
      const pair = titles.filter(title=>title.chain===index).map(title=>title.player);
      assert.equal(new Set(pair).size,count-chainLength(count)>=2?2:1);
      for(const player of chain) assert(!pair.includes(player));
    }
  }
});

test('la recuperación elige la revisión más reciente y conserva las coordenadas normalizadas', () => {
  const values = new Map();
  const storage = { getItem:(key)=>values.get(key), setItem:(key,value)=>values.set(key,value) };
  const rect = {left:20,top:50,width:300,height:210};
  const strokes = [{ink:'negro',width:'medio',erase:false,points:[pointInCanvas(170,155,rect),pointInCanvas(400,10,rect)]}];
  assert.deepEqual(strokes[0].points,[[500,500],[1000,0]]);
  storeDrawing(storage,'mock',{revision:2,strokes});
  assert.deepEqual(restoreDrawing(storage,'mock',{revision:1,strokes:[]}),{revision:2,strokes});
  assert.deepEqual(restoreDrawing(storage,'mock',{revision:3,strokes:[]}),{revision:3,strokes:[]});
});

test('Postgres local crea asignaciones simultáneas y conserva los borradores privados con revisión', async t => {
  const db = new PGlite();
  t.after(()=>db.close());
  await db.exec(`
    create role anon;
    create role authenticated;
    create schema game_private;
    create table public.rooms(id uuid primary key default gen_random_uuid());
    create table public.players(id uuid primary key default gen_random_uuid(),
      room_id uuid references public.rooms, status text, display_name text, character_id text, accessory_id text);
  `);
  for (const migration of ['20261209210500_dibujalo_storage','20261209210600_dibujalo_prompts','20261209210700_dibujalo_core','20261209210800_dibujalo_chain_flow']) {
    await db.exec(await readFile(new URL('../supabase/migrations/'+migration+'.sql',import.meta.url),'utf8'));
  }
  assert.deepEqual((await db.query('select kind,count(*)::int from game_private.draw_prompts group by kind order by kind')).rows,
    [{kind:'phrase',count:200},{kind:'wildcard',count:30}]);

  for (const count of [4,6,8]) {
    const {rows:[room]} = await db.query('insert into public.rooms default values returning id');
    const {rows:players} = await db.query(`insert into public.players(room_id,status,display_name)
      select $1,'active','Prueba '||i from generate_series(1,$2::integer) i returning id`,[room.id,count]);
    // Motor base (primeras migraciones): cadena de 4 pasos.
    const length = 4;
    const timing = {phrase:40,drawing:75,description:35,titles:60,preview:4,vote:20,reveal:2.5,scores:10};
    const {rows:[match]} = await db.query(`select game_private.draw_create($1,$2,$3,$4,$5) as id`,
      [room.id,players.map(p=>p.id),length,count,JSON.stringify(timing)]);
    const {rows:[summary]} = await db.query(`select count(*)::int n,count(distinct cue)::int cues from game_private.draw_turns where match_id=$1`,[match.id]);
    assert.deepEqual(summary,{n:count*length,cues:count});
    const {rows:[titles]} = await db.query('select count(*)::int n from game_private.draw_titles where match_id=$1',[match.id]);
    assert.equal(titles.n,count*2);

    const advance = async version => (await db.query('select game_private.draw_advance_chain($1,$2) applied',[match.id,version])).rows[0].applied;
    assert.equal(await advance(1),false);
    for(const player of players) {
      await db.query("select game_private.draw_write_turn($1,$2,1,to_jsonb('Mi frase'::text),1,true)",[match.id,player.id]);
    }
    assert.equal(await advance(1),true);
    assert.equal(await advance(1),false);
    const assignment = (await db.query('select game_private.draw_assignment($1,$2) assignment',[match.id,players[0].id])).rows[0].assignment;
    assert.deepEqual(assignment,{chain:count,confirmed:false,input:'Mi frase',draft:null});
    const drawing = [{ink:'negro',width:'medio',erase:false,points:[[500,120],[500,140]]}];
    const draft = (revision,confirm)=>db.query('select game_private.draw_write_turn($1,$2,2,$3,$4,$5) as applied',
      [match.id,players[0].id,JSON.stringify(drawing),revision,confirm]);
    assert.equal((await draft(1,false)).rows[0].applied,true);
    assert.equal((await draft(1,false)).rows[0].applied,false);
    const recovered = (await db.query('select game_private.draw_assignment($1,$2) assignment',[match.id,players[0].id])).rows[0].assignment;
    assert.deepEqual(recovered.draft,{revision:1,strokes:drawing});
    assert.equal((await draft(2,true)).rows[0].applied,true);
    assert.equal((await draft(3,true)).rows[0].applied,false);
  }
  await db.exec('set role authenticated');
  await assert.rejects(db.query('select * from game_private.draw_turns'),/permission denied/);
  await db.exec('reset role');
});

test('RPC de Dibújalo recorren partida, exclusiones, votos y recuperación con identidades independientes', async t=>{
  const db=new PGlite();
  t.after(()=>db.close());
  await db.exec(`
    create role anon;
    create role authenticated;
    create role service_role;
    create schema auth;
    create schema game_private;
    create function auth.uid() returns uuid language sql stable as $$
      select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
    create table public.rooms(id uuid primary key default gen_random_uuid(), code text default 'DRAWQA',
      host_user_id uuid not null default gen_random_uuid(),host_seen_at timestamptz default now(),status text default 'lobby',
      updated_at timestamptz default now(),closed_at timestamptz,active_mode text check(active_mode in ('adivinalo','respondelo')));
    create table public.players(id uuid primary key default gen_random_uuid(),room_id uuid references public.rooms,
      user_id uuid default gen_random_uuid(),last_seen_at timestamptz default now(),status text default 'active',
      display_name text,character_id text,accessory_id text,avatar_id text);
    create table game_private.quiz_matches(room_id uuid);
    create function public.heartbeat_player(p_room_id uuid) returns jsonb language sql as $$select '{}'::jsonb$$;
    create function game_private.fail(text,text) returns jsonb language sql as $$select jsonb_build_object('error',$1)$$;
    create function game_private.done(jsonb) returns jsonb language sql as $$select jsonb_build_object('ok',true,'data',$1)$$;
    create function game_private.clear_active_room_mode() returns trigger language plpgsql as $$
      begin if new.status in ('lobby','closed') then new.active_mode:=null; end if; return new; end $$;
    create trigger clear_mode before update of status on public.rooms for each row execute function game_private.clear_active_room_mode();
  `);
  const files=['10500_dibujalo_storage','10600_dibujalo_prompts','10700_dibujalo_core','10800_dibujalo_chain_flow',
    '10900_dibujalo_voting','11000_dibujalo_rpc','11100_dibujalo_views','11200_dibujalo_room_bridge',
    '11300_dibujalo_ajustes','11400_dibujalo_frases_v2','11900_dibujalo_opciones_movil','12000_dibujalo_adivinar_original'];
  for(const file of files) await db.exec(await readFile(new URL('../supabase/migrations/202612092'+file+'.sql',import.meta.url),'utf8'));
  // Reparto según jugadores (producción): draw_start arranca con draw_launch, que elige 2 o 4 pasos.
  const migration=name=>readFile(new URL('../supabase/migrations/'+name+'.sql',import.meta.url),'utf8');
  await db.exec('alter table game_private.draw_matches add column if not exists fiesta_stage uuid');
  const hooks=await migration('20261209211600_fiesta_enganche_motores');
  const timings=hooks.indexOf('create or replace function game_private.draw_default_timings');
  await db.exec(hooks.slice(timings,hooks.indexOf('$function$;',hooks.indexOf('$function$',timings)+10)+11));
  await db.exec(await migration('20261212200000_dibujalo_segun_jugadores'));
  const limits=await migration('20261209211800_sin_limite_jugadores');
  await db.exec(limits.slice(limits.indexOf('CREATE OR REPLACE FUNCTION public.draw_start'),limits.indexOf('end $function$;',limits.indexOf('CREATE OR REPLACE FUNCTION public.draw_start'))+15));
  const all=async(q,args=[]) => (await db.query(q,args)).rows;
  const rpc=async (id,fn,...args)=>{
    await all("select set_config('request.jwt.claim.sub',$1,false)",[id]);
    await db.exec('set role authenticated');
    try {return (await all('select public.'+fn+'('+args.map((_,i)=>'$'+(i+1)).join(',')+') value',args))[0].value;}
    finally {await db.exec('reset role');}
  };
  for (const n of [4,5,6,7,8]) {
    const [room]=await all('insert into public.rooms default values returning *');
    const phones=await all("insert into public.players(room_id,display_name,character_id,accessory_id) select $1,'QA '||i,'alba','hat' from generate_series(1,$2::integer) i returning *",[room.id,n]);
    const host=room.host_user_id;
    const match=await rpc(host,'draw_start',room.id);
    const state= (who=host)=>rpc(who,'draw_state',room.id);
    const send=(who,v,kind,value,rev=1)=>rpc(who,'draw_send',match,v,kind,JSON.stringify(value),rev);
    const expire=()=>all("update game_private.draw_matches set deadline=now()-interval '1 second' where id=$1",[match]);
    const tick=async (advanceTime=true)=>{
      const v=await state();
      if(advanceTime)await expire();
      return rpc(host,'draw_tick',match,v.version);
    };
    assert.equal(await state(crypto.randomUUID()),null);
    assert.equal((await rpc(phones[0].user_id,'draw_recover',room.code)).player.accessory_id,'hat');
    assert.equal((await rpc(phones[0].user_id,'heartbeat_player',room.id)).ok,true);
    const titleCounts=await all('select player_id,count(*)::int n from game_private.draw_titles where match_id=$1 group by player_id',[match]);
    assert.equal(titleCounts.length,n);
    assert(titleCounts.every(row=>row.n===2));
    await tick();
    // draw_start usa draw_launch: 2 pasos con menos de 6 jugadores y 4 desde 6.
    const [{chain_length:length}]=await all('select chain_length from game_private.draw_matches where id=$1',[match]);
    assert.equal(length,n>=6?4:2);
    const strokes=[{ink:'negro',width:'medio',erase:false,points:[[15,20],[99,200]]}];
    for(let i=0;i<length;i++){
      const v=await state();
      assert.equal(v.assignment,undefined);
      if(i===2){
        await expire();
        await assert.rejects(send(phones[0].user_id,v.version,'confirm','Tarde'),/DRAW_OUTSIDE_WINDOW/);
      } else {
        for(const [j,phone] of phones.entries()){
          const privateView=await state(phone.user_id);
          assert(privateView.assignment);
          if(i%2&&j===0){
            await send(phone.user_id,v.version,'draft',strokes);
            assert.deepEqual((await state(phone.user_id)).assignment.draft.strokes,strokes);
            if(i===1) continue;
          }
          await send(phone.user_id,v.version,'confirm',i%2?strokes:i===0?'Café con luna':'cafe CON luna',2);
        }
      }
      await tick(i===2||i===1);
    }
    const v=await state();
    assert.equal(v.phase,'titles');
    assert.equal(v.titles,undefined);
    // El primer jugador adivina la frase original (en minúsculas, sin artículos, en otro orden y con una errata);
    // los demás escriben respuestas que no la aciertan.
    const original=async chain=>(await all(`select body#>>'{}' t from game_private.draw_turns where match_id=$1 and chain=$2 and step=0`,[match,chain]))[0].t;
    const sloppy=text=>{
      const words=text.toLowerCase().split(' ').filter(w=>!['un','una','el','la','los','las'].includes(w)).reverse();
      const longest=words.reduce((a,b)=>b.length>a.length?b:a);
      return words.map(w=>w===longest?w.slice(0,-1):w).join(' ');
    };
    const guessedChains=new Set();
    for(const [index,phone] of phones.entries()){
      const privateView=await state(phone.user_id);
      assert.equal(privateView.titles.length,2);
      const answers=[];
      for(const {chain} of privateView.titles){
        if(index===0){ guessedChains.add(chain); answers.push({chain,text:sloppy(await original(chain))}); }
        else answers.push({chain,text:'Otro título'});
      }
      await send(phone.user_id,v.version,'titles',answers);
    }
    await tick(false);
    for(let round=0;round<n;round++){
      assert.equal((await state()).phase,'preview');
      await tick();
      const vote=await state();
      assert(vote.options.length<=6);
      assert(vote.options.every(option=>!('original' in option)&&!('authors' in option)));
      let exclusions=0;
      const guessedHere=guessedChains.has(vote.chain);
      if(guessedHere){
        const view0=await state(phones[0].user_id);
        assert.equal(view0.guessed,true);
        const [answer]=await all('select body from game_private.draw_titles where match_id=$1 and chain=$2 and player_id=$3',[match,vote.chain,phones[0].id]);
        assert(!view0.options.some(option=>option.text===answer.body),'la respuesta acertada no sale como opción');
        await assert.rejects(send(phones[0].user_id,vote.version,'vote',view0.options[0].id),/DRAW_VOTE_FORBIDDEN/);
      }
      for(const phone of phones){
        if(guessedHere&&phone===phones[0]) continue;
        const privateView=await state(phone.user_id);
        // El móvil ve las mismas opciones que la tele, con las suyas marcadas y sin desvelar cuál es la original.
        assert.deepEqual(privateView.options.map(option=>option.id),vote.options.map(option=>option.id));
        assert(privateView.options.every(option=>typeof option.mine==='boolean'&&!('original' in option)&&!('authors' in option)));
        const own=privateView.options.find(option=>option.mine);
        if(own) await assert.rejects(send(phone.user_id,vote.version,'vote',own.id),/DRAW_VOTE_FORBIDDEN/);
        const free=privateView.options.filter(option=>!option.mine);
        if(privateView.excluded){
          exclusions++;
          await assert.rejects(send(phone.user_id,vote.version,'vote',vote.options[0].id),/DRAW_VOTE_FORBIDDEN/);
        } else if(free.length){
          await send(phone.user_id,vote.version,'vote',free[0].id);
          await assert.rejects(send(phone.user_id,vote.version,'vote',free[0].id),/DRAW_ALREADY_VOTED/);
        }
      }
      // Quien ha hecho algún paso del dibujo no vota.
      assert.equal(exclusions,length);
      // Siempre hay al menos 4 opciones (con señuelos del banco si hacen falta).
      assert(vote.options.length>=4);
      await tick(false);
      const reveal=await state();
      assert.equal(reveal.phase,'reveal');
      const guessedAward=reveal.awards.find(a=>a.reason==='guessed'&&a.player_id===phones[0].id);
      assert.equal(Boolean(guessedAward),guessedHere);
      if(guessedHere) assert.equal(guessedAward.points,1000);
      assert.equal(reveal.options.filter(o=>o.original).length,1);
      // La TV recibe los premios de todos para animar los puntos; los móviles solo los suyos.
      assert(Array.isArray(reveal.awards));
      assert(reveal.awards.every(a=>a.player_id&&a.points>0));
      assert((await state(phones[0].user_id)).awards.every(a=>!('player_id' in a)));
      // Nadie que conociera la frase original puede ganar ¡Clavado!.
      const cheats=await all(`select a.player_id from game_private.draw_awards a
        where a.match_id=$1 and a.reason='exact' and exists(select from game_private.draw_turns t
          where t.match_id=a.match_id and t.chain=a.chain and t.step in (0,1) and t.player_id=a.player_id)`,[match]);
      assert.equal(cheats.length,0);
      const before=reveal.players.map(p=>p.points);
      assert.equal(await rpc(host,'draw_tick',match,vote.version),false);
      assert.deepEqual((await state()).players.map(p=>p.points),before);
      await tick();
      for(let j=0;j<length;j++){
        assert.equal((await state()).steps.length,j+1);
        assert.equal((await state(phones[0].user_id)).steps,undefined);
        await tick();
      }
    }
    await tick();
    const final=await state();
    assert.equal(final.phase,'finished');
    assert.equal(final.ranking.length,n);
    assert.equal(final.championship.length,n);
    await rpc(host,'draw_leave',room.id,match,false);
    assert.equal(await state(),null);
  }
});

test('el banco de frases v2 tiene 200 frases únicas, activas y de 60 caracteres como máximo', async () => {
  const seed = JSON.parse(await readFile(new URL('../supabase/seed/dibujalo.json', import.meta.url), 'utf8'));
  assert.equal(seed.phrases.length, 200);
  assert.equal(new Set(seed.phrases.map(p => p.toLocaleLowerCase('es'))).size, 200);
  assert(seed.phrases.every(p => [...p].length >= 10 && [...p].length <= 60));
  assert.equal(seed.wildcards.length, 30);
  const sql = await readFile(new URL('../supabase/migrations/20261209211400_dibujalo_frases_v2.sql', import.meta.url), 'utf8');
  assert.match(sql, /set active = false where kind = 'phrase'/);
  assert.doesNotMatch(sql, /delete from/i);
});

test('el lienzo usa la paleta exacta del encargo y proporción 4:3', async () => {
  const { INKS, CANVAS_W, CANVAS_H } = await import('../src/features/dibujalo/strokes.js');
  assert.deepEqual(INKS, {negro:'#1B1035',blanco:'#FFFFFF',rojo:'#FF4D5E',rosa:'#FF4FA3',naranja:'#FF8A3D',amarillo:'#FFD23F',
    menta:'#3DFFB0',verde:'#35D07F',cian:'#2EE6FF',azul:'#2F6BFF',morado:'#7B2FF7',marron:'#9A5B34'});
  assert.equal(CANVAS_W / CANVAS_H, 4 / 3);
});
