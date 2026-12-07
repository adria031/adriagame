import test from 'node:test';
import assert from 'node:assert/strict';
import { championshipTotals, gamePointsAlreadyCounted } from '../src/features/match/championshipRules.js';

test('totals add multiple games and preserve shared rank', () => {
  const games = [
    {game_id:'one',scores:[{player_id:'a',points:100},{player_id:'b',points:200}]},
    {game_id:'two',scores:[{player_id:'a',points:300},{player_id:'b',points:200}]},
    {game_id:'three',scores:[{player_id:'c',points:400}]},
  ];
  assert.deepEqual(championshipTotals(games),[
    {player_id:'a',points:400,rank:1},
    {player_id:'b',points:400,rank:1},
    {player_id:'c',points:400,rank:1},
  ]);
});

test('same game cannot add points twice', () => {
  const history=[
    {game_id:'first',scores:[{player_id:'a',points:250}]},
    {game_id:'first',scores:[{player_id:'a',points:250}]},
  ];
  assert.deepEqual(championshipTotals(history),[{player_id:'a',points:250,rank:1}]);
  assert.equal(gamePointsAlreadyCounted(history,'first'),true);
  assert.equal(gamePointsAlreadyCounted(history,'second'),false);
});

test('zero points, invalid inputs, and competition ranking are safe', () => {
  const matches=[{game_id:'g',scores:[
    {player_id:'a',points:300},{player_id:'b',points:200},
    {player_id:'c',points:200},{player_id:'d',points:0},
    {player_id:'x',points:-10},{player_id:'y',points:1.5},
  ]}];
  assert.deepEqual(championshipTotals(matches),[
    {player_id:'a',points:300,rank:1},{player_id:'b',points:200,rank:2},
    {player_id:'c',points:200,rank:2},{player_id:'d',points:0,rank:4},
  ]);
  assert.deepEqual(championshipTotals(null),[]);
});
