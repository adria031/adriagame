import test from 'node:test';
import assert from 'node:assert/strict';
import { SHOW_SOUNDS, soundForStage, soundCueKey } from '../src/features/lobby/showSoundPlan.js';

test('every TV stage has an original, bounded and short effects sequence',()=>{
  for (const [scene, notes] of Object.entries(SHOW_SOUNDS)) {
    assert(notes.length >= 1 && notes.length <= 6, scene);
    assert(notes.every(note => Number.isFinite(note.hz) && note.hz >= 150 && note.hz <= 1600));
    assert(notes.every(note => note.at >= 0 && note.for >= .04 && note.for <= .45));
    assert(Math.max(...notes.map(note => note.at + note.for)) < 1.5, scene);
    assert.equal(soundForStage(scene),notes);
  }
  assert.equal(soundForStage('unknown'),null);
});

test('one sound per game, round and scene rather than per refresh',()=>{
  const base={gameId:'test-game',scene:'writing',roundNumber:1};
  assert.equal(soundCueKey(base),soundCueKey({...base,phaseVersion:27}));
  assert.notEqual(soundCueKey(base),soundCueKey({...base,scene:'voting'}));
  assert.notEqual(soundCueKey(base),soundCueKey({...base,roundNumber:2}));
  assert.notEqual(soundCueKey({...base,moment:'duelo-a'}),soundCueKey({...base,moment:'duelo-b'}));
  assert.equal(soundCueKey({...base,moment:'duelo-a'}),soundCueKey({...base,moment:'duelo-a'}));
  assert.equal(soundCueKey({gameId:'test-game',scene:'missing'}),null);
  assert.equal(soundCueKey({scene:'podium'}),null);
});
