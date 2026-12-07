import test from 'node:test';
import assert from 'node:assert/strict';
import {CAMERA_CUES,stageCue,characterReactions,presenterMood,reactionVariant} from '../src/features/lobby/stageDirection.js';

test('TV direction covers game phases, finish and tiebreak',()=>{
  assert.equal(stageCue({lights:3}),'intro');
  assert.equal(stageCue({phase:'answering'}),'writing');
  assert.equal(stageCue({phase:'voting'}),'voting');
  assert.equal(stageCue({phase:'reveal'}),'reveal');
  assert.equal(stageCue({phase:'finished',podium:{required:true,phase:'answering'}}),'tiebreak');
  assert.equal(stageCue({phase:'finished',podium:{required:true,phase:'resolved'}}),'podium');
  assert.equal(stageCue({phase:'finished',postgame:{available:true,status:'runoff'}}),'postgame');
  assert.equal(stageCue({phase:'finished'}),'podium');
});

test('camera plans are deterministic, ordered and finish wide',()=>{
  for(const [name,cues] of Object.entries(CAMERA_CUES)){
    assert(cues.length>0,name);
    assert.deepEqual(cues.map(x=>x.ms),[...cues].map(x=>x.ms).sort((a,b)=>a-b),name);
    assert.equal(cues.at(-1).camera,'wide',name);
  }
});

test('tied authors are highlighted; contenders do not get premature medals',()=>{
  assert.deepEqual(characterReactions({cue:'tiebreak',isTied:true,rank:1}),{
    pose:'surprise',spotlight:true
  });
  assert.deepEqual(characterReactions({cue:'writing',writingStatus:'pending'}),{
    pose:'idle',spotlight:true
  });
  assert.deepEqual(characterReactions({cue:'podium',rank:1}),{
    pose:'victory',spotlight:true
  });
});

test('Bruno and Vera have differentiated reactions',()=>{
  assert.equal(presenterMood('question','bruno'),'speaking');
  assert.equal(presenterMood('question','vera'),'listening');
  assert.equal(presenterMood('tiebreak','bruno'),'surprise');
  assert.equal(presenterMood('podium','vera'),'clap');
});

test('25 contestants get varied, repeatable comic verdict reactions',()=>{
  const poses=Array.from({length:25},(_,i)=>
    characterReactions({cue:'reveal',playerId:`contestant-${i}`}).pose);
  assert(new Set(poses).size >= 3);
  assert.deepEqual(poses,Array.from({length:25},(_,i)=>
    characterReactions({cue:'reveal',playerId:`contestant-${i}`}).pose));
  assert.deepEqual(Array.from({length:25},(_,i)=>reactionVariant(`contestant-${i}`)),
    Array.from({length:25},(_,i)=>reactionVariant(`contestant-${i}`)));
});
