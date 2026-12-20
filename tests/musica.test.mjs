import test from 'node:test';
import assert from 'node:assert/strict';
import {existsSync} from 'node:fs';
import {MUSIC_LOOP,musicTrack} from '../src/features/lobby/musicPlan.js';

test('cada tema de música existe como archivo', ()=>{
  for(const name of Object.keys(MUSIC_LOOP))
    assert(existsSync(new URL('../public/media/music/'+name+'.mp3',import.meta.url)),name);
});

test('un tema por juego y por momento', ()=>{
  assert.equal(musicTrack({}),'sala');
  assert.equal(musicTrack({inFiesta:true}),'fiesta');
  assert.equal(musicTrack({showFiesta:true,fiestaPhase:'countdown'}),null);
  assert.equal(musicTrack({showFiesta:true,fiestaPhase:'welcome'}),'fiesta');
  assert.equal(musicTrack({showFiesta:true,fiestaPhase:'final_vote'}),'votacion');
  assert.equal(musicTrack({showFiesta:true,fiestaPhase:'awards'}),'podio');
  assert.equal(musicTrack({drawingPhase:'drawing'}),'dibujalo');
  assert.equal(musicTrack({liePhase:'write'}),'mentiroso');
  assert.equal(musicTrack({liePhase:'vote'}),'votacion');
  assert.equal(musicTrack({liePhase:'finished'}),'podio');
  assert.equal(musicTrack({drawingPhase:'vote'}),'votacion');
  assert.equal(musicTrack({drawingPhase:'finished'}),'podio');
  assert.equal(musicTrack({quizPhase:'question'}),'adivinalo');
  assert.equal(musicTrack({quizPhase:'finished'}),'podio');
  assert.equal(musicTrack({inMatch:true,matchScene:'writing'}),'respondelo');
  assert.equal(musicTrack({inMatch:true,matchScene:'voting'}),'votacion');
  assert.equal(musicTrack({inMatch:true,matchScene:'podium'}),'podio');
});
