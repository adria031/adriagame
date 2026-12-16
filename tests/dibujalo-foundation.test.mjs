import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
import { CATEGORIES } from '../src/features/dibujalo/rules.js';
import { pointInCanvas } from '../src/features/dibujalo/strokes.js';
import { restoreDrawing, storeDrawing } from '../src/features/dibujalo/drafts.js';

test('el banco de Dibújalo tiene cosas únicas con tres opciones parecidas y distintas', async () => {
  const sql = await readFile(new URL('../supabase/migrations/20261216110000_dibujalo_banco.sql', import.meta.url), 'utf8');
  const rows = [...sql.matchAll(/^  \('(\w+)', '((?:[^']|'')+)', array\[((?:'(?:[^']|'')+'(?:, )?){3})\]\)/gm)]
    .map(([, category, answer, list]) => ({ category, answer, decoys: [...list.matchAll(/'((?:[^']|'')+)'/g)].map(m => m[1]) }));
  assert(rows.length >= 180, 'al menos 180 cosas');
  assert.equal(new Set(rows.map(r => r.answer.toLocaleLowerCase('es'))).size, rows.length);
  for (const { category, answer, decoys } of rows) {
    assert(CATEGORIES.includes(category), category);
    assert.equal(decoys.length, 3, answer);
    assert.equal(new Set([answer, ...decoys].map(x => x.toLocaleLowerCase('es'))).size, 4, answer);
  }
  for (const category of CATEGORIES) assert(rows.filter(r => r.category === category).length >= 25, category);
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

test('RPC de Dibújalo: cada uno dibuja su palabra secreta y los demás la adivinan entre 4 opciones', async t=>{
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
  await db.exec(await migration('20261216110000_dibujalo_banco'));
  await db.exec(await migration('20261216120000_dibujalo_adivina_el_dibujo'));
  for (const n of [3,4,6]) {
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
    // Un dibujo por jugador, cada uno con una cosa distinta del banco.
    const turns=await all('select player_id,step,cue from game_private.draw_turns where match_id=$1',[match]);
    assert.equal(turns.length,n);
    assert.equal(new Set(turns.map(t=>t.player_id)).size,n);
    assert.equal(new Set(turns.map(t=>t.cue)).size,n);
    assert(turns.every(t=>t.step===1));
    assert.equal((await state()).phase,'intro');
    await tick();
    // Todos dibujan a la vez su palabra secreta; la tele no la ve.
    const v=await state();
    assert.equal(v.phase,'drawing');
    assert.equal(v.assignment,undefined);
    const strokes=[{ink:'negro',width:'medio',erase:false,points:[[15,20],[99,200]]}];
    for(const [j,phone] of phones.entries()){
      const privateView=await state(phone.user_id);
      assert.equal(typeof privateView.assignment.input,'string');
      assert(CATEGORIES.includes(privateView.assignment.category));
      assert.equal(privateView.assignment.input,turns.find(t=>t.player_id===phone.id).cue);
      if(j===0){
        await send(phone.user_id,v.version,'draft',strokes);
        assert.deepEqual((await state(phone.user_id)).assignment.draft.strokes,strokes);
        continue; // se queda sin confirmar: al acabar el tiempo cuenta su borrador
      }
      await send(phone.user_id,v.version,'confirm',strokes,2);
    }
    assert.equal(await rpc(host,'draw_tick',match,v.version),false,'no se avanza mientras alguien dibuja');
    await tick();
    const shown=new Set();
    for(let round=0;round<n;round++){
      const preview=await state();
      assert.equal(preview.phase,'preview');
      assert.equal(preview.turn,round+1);
      assert.equal(preview.turns,n);
      assert(!shown.has(preview.chain)); shown.add(preview.chain);
      assert.deepEqual(preview.drawing,strokes);
      await tick();
      const vote=await state();
      assert.equal(vote.phase,'vote');
      // Cuatro opciones: la buena y sus tres parecidas, sin desvelar cuál es.
      assert.equal(vote.options.length,4);
      assert(vote.options.every(option=>!('original' in option)));
      const [right]=await all('select id,body from game_private.draw_options where match_id=$1 and chain=$2 and original',[match,vote.chain]);
      assert.equal(right.body,turns.find(t=>t.player_id===vote.artist).cue);
      const wrong=vote.options.find(option=>option.id!==right.id);
      // Primero 2 s para leer: aún no se puede votar. Después empieza la cuenta atrás de 15 s.
      await assert.rejects(send(phones.find(p=>p.id!==vote.artist).user_id,vote.version,'vote',right.id),/DRAW_VOTE_NOT_OPEN/);
      assert.deepEqual([vote.read_seconds,vote.vote_seconds],[2,15]);
      await all("update game_private.draw_matches set deadline=now()+interval '15 seconds' where id=$1",[match]);
      const voters=phones.filter(phone=>phone.id!==vote.artist);
      for(const [k,phone] of voters.entries()){
        const privateView=await state(phone.user_id);
        assert.equal(privateView.excluded,false);
        assert.deepEqual(privateView.options.map(option=>option.id),vote.options.map(option=>option.id));
        await send(phone.user_id,vote.version,'vote',k===0?right.id:wrong.id);
        await assert.rejects(send(phone.user_id,vote.version,'vote',right.id),/DRAW_ALREADY_VOTED/);
      }
      // El dibujante no vota en su propio dibujo.
      const artist=phones.find(phone=>phone.id===vote.artist);
      assert.equal((await state(artist.user_id)).excluded,true);
      await assert.rejects(send(artist.user_id,vote.version,'vote',right.id),/DRAW_VOTE_FORBIDDEN/);
      // Con todos los votos dentro la votación se cierra sola.
      await tick(false);
      const reveal=await state();
      assert.equal(reveal.phase,'reveal');
      assert.equal(reveal.options.filter(o=>o.original).length,1);
      const correct=reveal.awards.filter(a=>a.reason==='correct');
      assert.deepEqual(correct.map(a=>a.player_id),[voters[0].id]);
      // Votó nada más empezar la cuenta atrás: casi 1000.
      assert(correct[0].points>=950&&correct[0].points<=1000,String(correct[0].points));
      const artistAward=reveal.awards.find(a=>a.reason==='final_artist');
      assert.equal(artistAward.player_id,vote.artist);
      assert.deepEqual([artistAward.quantity,artistAward.points],[1,300]);
      assert(!reveal.awards.some(a=>a.player_id===voters.at(-1).id&&voters.length>1));
      // Los móviles solo ven sus propios premios.
      assert((await state(voters[0].user_id)).awards.every(a=>!('player_id' in a)));
      const before=reveal.players.map(p=>p.points);
      assert.equal(await rpc(host,'draw_tick',match,vote.version),false);
      assert.deepEqual((await state()).players.map(p=>p.points),before);
      await tick();
    }
    assert.equal((await state()).phase,'scores');
    await tick();
    const final=await state();
    assert.equal(final.phase,'finished');
    assert.equal(final.ranking.length,n);
    assert.equal(final.championship.length,n);
    // Cada uno: un acierto (si fue el primero en votar algún dibujo) y 300 por su dibujo acertado.
    const total=final.ranking.reduce((sum,p)=>sum+p.points,0);
    assert(total>=n*(500+300)&&total<=n*(1000+300));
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
