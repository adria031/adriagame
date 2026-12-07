import test from 'node:test';
import assert from 'node:assert/strict';
import { podiumTieGroups, hasPendingPodiumTies, podiumTieElectorIds } from '../src/features/match/podiumRules.js';

const row = (player_id, rank, points = 0) => ({ player_id, rank, points });

test('normal podium does not need a tiebreaker', () => {
  assert.deepEqual(podiumTieGroups([row('a',1), row('b',2), row('c',3), row('d',4)]), []);
  assert.equal(hasPendingPodiumTies([row('a',1), row('b',2)]), false);
});

test('tie for first, second or third is detected', () => {
  assert.deepEqual(podiumTieGroups([row('b',1),row('a',1),row('c',3)]),
    [{rank:1, playerIds:['a','b']}]);
  assert.deepEqual(podiumTieGroups([row('a',1),row('b',2),row('c',2),row('d',4)]),
    [{rank:2, playerIds:['b','c']}]);
  assert.deepEqual(podiumTieGroups([row('a',1),row('b',2),row('c',3),row('d',3)]),
    [{rank:3, playerIds:['c','d']}]);
});

test('detects multiple simultaneous podium ties and larger groups', () => {
  const ranking = [row('a',1),row('b',1),row('c',3),row('d',3),row('e',3),row('f',6)];
  assert.deepEqual(podiumTieGroups(ranking), [
    {rank:1,playerIds:['a','b']},
    {rank:3,playerIds:['c','d','e']},
  ]);
});

test('tie below podium and malformed entries are ignored', () => {
  assert.deepEqual(podiumTieGroups([row('a',1),row('b',2),row('c',3),row('d',4),row('e',4),null]), []);
  assert.deepEqual(podiumTieGroups(undefined), []);
  assert.deepEqual(podiumTieGroups([row('a',1),row('a',1),row('b',2)]), []);
});

test('only active, non-tied participants may vote in a tiebreaker', () => {
  assert.deepEqual(podiumTieElectorIds([
    {player_id:'a',status:'active'},
    {player_id:'b',status:'active'},
    {player_id:'c',status:'active'},
    {player_id:'d',status:'disconnected'},
    {player_id:'c',status:'active'},
  ],['a','b']),['c']);
  assert.deepEqual(podiumTieElectorIds([
    {player_id:'a',status:'active'}, {player_id:'b',status:'active'}
  ],['a','b']),[]);
});
