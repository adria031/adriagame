import test from 'node:test';
import assert from 'node:assert/strict';
import { VISUAL_CUES, visualCue, sparklePosition } from '../src/features/lobby/showVisualPlan.js';

test('all stage scenes have safe bounded visual effects',()=>{
  const names=['intro','question','writing','voting','reveal','scoreboard','tiebreak','podium','postgame'];
  for(const name of names) {
    const cue=visualCue(name);
    assert.equal(typeof cue.flash,'boolean',name);
    assert.equal(typeof cue.beams,'boolean',name);
    assert(Number.isInteger(cue.confetti) && cue.confetti>=0 && cue.confetti<=24,name);
    assert(['warm','violet','gold','amber'].includes(cue.rim),name);
  }
  assert.equal(visualCue('not-a-scene'), VISUAL_CUES.intro);
});

test('writing never flashes, and a podium celebration uses bounded pieces',()=>{
  assert.equal(visualCue('writing').flash,false);
  assert.equal(visualCue('question').flash,false);
  assert.equal(visualCue('voting').flash,false);
  assert.equal(visualCue('podium').flash,true);
  assert.equal(visualCue('podium').confetti,24);
  assert(visualCue('reveal').confetti<visualCue('podium').confetti);
});

test('sparkle locations remain on-screen and stable for every piece',()=>{
  const positions=Array.from({length:24},(_,i)=>sparklePosition(i));
  for (let i=0;i<positions.length;i++) {
    assert.equal(positions[i].left,sparklePosition(i).left);
    const x=parseFloat(positions[i].left);
    assert(x>=4 && x<=96);
    assert.match(positions[i].delay,/^\d+ms$/);
    assert.match(positions[i].duration,/^\d+ms$/);
  }
  assert.equal(sparklePosition(-1),null);
  assert.equal(sparklePosition(1.5),null);
});
