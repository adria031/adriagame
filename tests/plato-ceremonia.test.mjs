import test from 'node:test';
import assert from 'node:assert/strict';
import {podiumStageRows,rankingPages,roundBumperCopy} from '../src/features/match/ceremonyRules.js';

const row = (player_id,rank,points=0) => ({player_id,rank,points});
test('a standard podium is staged silver-gold-bronze without changing ranks',()=>{
  const input=[row('c',3,300),row('a',1,500),row('b',2,400)];
  assert.deepEqual(podiumStageRows(input).map(x=>x.player_id),['b','a','c']);
  assert.deepEqual(input.map(x=>x.player_id),['c','a','b']);
});
test('ties or small rooms never cause a fabricated winner',()=>{
  assert.deepEqual(podiumStageRows([row('a',1),row('b',1),row('c',3)])
    .map(x=>x.player_id),['a','b','c']);
  assert.deepEqual(podiumStageRows([row('x',1)]).map(x=>x.player_id),['x']);
  assert.deepEqual(podiumStageRows([]),[]);
  assert.deepEqual(podiumStageRows(null),[]);
});
test('duplicate players do not appear in ceremony',()=>{
  assert.deepEqual(podiumStageRows([row('a',1),row('a',1),row('b',2)])
    .map(x=>x.player_id),['a','b']);
});
test('25 player standings split into complete pages without losing players',()=>{
  const all=Array.from({length:25},(_,i)=>row(`id-${i}`,i+1,1000-i));
  const pages=rankingPages(all);
  assert.deepEqual(pages.map(page=>page.length),[6,6,6,6,1]);
  assert.deepEqual(pages.flat(),all);
  assert.deepEqual(rankingPages([],6),[]);
  assert.deepEqual(rankingPages(all,0),[]);
});

test('round transitions retain the exact next round and never invent a fourth',()=>{
  assert.equal(roundBumperCopy(1).next,2);
  assert.equal(roundBumperCopy(2).next,3);
  assert.equal(roundBumperCopy(3).next,null);
  assert.match(roundBumperCopy(3).headline,/podio/);
  assert.equal(roundBumperCopy(4),null);
  assert.equal(roundBumperCopy(0),null);
});
