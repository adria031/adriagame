import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
import { assignments, chainLength, titleAssignments } from '../src/features/dibujalo/rules.js';
import { pointInCanvas } from '../src/features/dibujalo/strokes.js';
import { restoreDrawing, storeDrawing } from '../src/features/dibujalo/drafts.js';

test('las cadenas reparten tareas y excluyen de los títulos al autor original y al último dibujante', () => {
  for (const count of [4,5,6,7,8]) {
    const roster = Array.from({length:count}, (_, index)=>index);
    const chains = assignments(roster);
    assert(chains.every(chain=>new Set(chain).size===chainLength(count)));
    for (let turn=0;turn<chainLength(count);turn++) {
      assert.equal(new Set(chains.map(chain=>chain[turn])).size,count);
    }
    const titles = titleAssignments(roster);
    for (const [index,chain] of chains.entries()) {
      const pair = titles.filter(title=>title.chain===index).map(title=>title.player);
      assert.equal(new Set(pair).size,2);
      assert(!pair.includes(chain[0]));
      assert(!pair.includes(chain.at(-1)));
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
    const length = chainLength(count);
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
