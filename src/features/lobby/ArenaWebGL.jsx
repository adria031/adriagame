/**
 * Lightweight single-context WebGL stage for up to 25 contestants.
 * These are real lit 3D triangle meshes, not flat portraits or CSS pseudo-3D.
 * One canvas shares the GPU context; the accessible DOM keeps names and seats.
 */
import { useEffect, useRef } from 'react';
import { CHARACTER_BY_ID, CHARACTERS } from '../characters/catalog.js';

const vertexSource = `
attribute vec3 aPosition;
attribute vec3 aNormal;
uniform mat4 uModel;
uniform vec2 uCenter;
uniform vec2 uSize;
varying vec3 vNormal;
void main() {
  vec4 p = uModel * vec4(aPosition, 1.0);
  // Orthographic TV camera with subtle depth projection.
  gl_Position = vec4(uCenter + p.xy * uSize + p.z * vec2(uSize.x * .27, uSize.y * .13),
                     .1 + p.z * .012, 1.0);
  vNormal = normalize(mat3(uModel) * aNormal);
}`;
const fragmentSource = `
precision mediump float;
uniform vec3 uColor;
varying vec3 vNormal;
void main() {
  vec3 light = normalize(vec3(-.5, .9, 1.8));
  float diffuse = max(dot(normalize(vNormal), light), 0.0);
  float lighting = .56 + diffuse * .42;
  gl_FragColor = vec4(uColor * lighting, 1.0);
}`;

function compile(gl, kind, source) {
  const shader = gl.createShader(kind);
  gl.shaderSource(shader, source);
  gl.compileShader(shader);
  if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
    const message = gl.getShaderInfoLog(shader);
    gl.deleteShader(shader);
    throw new Error(message || 'Could not compile WebGL shader');
  }
  return shader;
}

function createRenderer(canvas) {
  const gl = canvas.getContext('webgl', {
    antialias: true, alpha: true, depth: true, preserveDrawingBuffer: false,
  });
  if (!gl) return null;
  let program;
  try {
    program = gl.createProgram();
    const vert = compile(gl, gl.VERTEX_SHADER, vertexSource);
    const frag = compile(gl, gl.FRAGMENT_SHADER, fragmentSource);
    gl.attachShader(program, vert);
    gl.attachShader(program, frag);
    gl.linkProgram(program);
    gl.deleteShader(vert);
    gl.deleteShader(frag);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) {
      throw new Error(gl.getProgramInfoLog(program));
    }
  } catch (error) {
    if (program) gl.deleteProgram(program);
    throw error;
  }
  gl.useProgram(program);
  const positionAttribute = gl.getAttribLocation(program, 'aPosition');
  const normalAttribute = gl.getAttribLocation(program, 'aNormal');
  const uniforms = Object.fromEntries(['uModel', 'uCenter', 'uSize', 'uColor'].map(name =>
    [name, gl.getUniformLocation(program, name)]));
  gl.enable(gl.DEPTH_TEST);
  gl.depthFunc(gl.LEQUAL);
  gl.enable(gl.CULL_FACE);
  gl.cullFace(gl.BACK);
  gl.clearColor(0,0,0,0);

  const mesh = sphereMesh(10, 14);
  const buffer = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
  gl.bufferData(gl.ARRAY_BUFFER, mesh, gl.STATIC_DRAW);
  gl.enableVertexAttribArray(positionAttribute);
  gl.vertexAttribPointer(positionAttribute, 3, gl.FLOAT, false, 24, 0);
  gl.enableVertexAttribArray(normalAttribute);
  gl.vertexAttribPointer(normalAttribute, 3, gl.FLOAT, false, 24, 12);

  function resize(width, height) {
    const dpr = Math.min(window.devicePixelRatio || 1, 1.5);
    const w = Math.max(1, Math.round(width * dpr));
    const h = Math.max(1, Math.round(height * dpr));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
    }
    gl.viewport(0, 0, w, h);
  }
  function draw(model, color, center, size) {
    gl.uniformMatrix4fv(uniforms.uModel, false, model);
    gl.uniform2fv(uniforms.uCenter, center);
    gl.uniform2fv(uniforms.uSize, size);
    gl.uniform3fv(uniforms.uColor, color);
    gl.drawArrays(gl.TRIANGLES, 0, mesh.length / 6);
  }
  function dispose() {
    gl.deleteBuffer(buffer);
    gl.deleteProgram(program);
  }
  return { gl, resize, draw, dispose };
}

function sphereMesh(rows, cols) {
  const result = [];
  function point(lat, lon) {
    const phi = lat * Math.PI, theta = lon * Math.PI * 2;
    const x = Math.sin(phi) * Math.cos(theta);
    const y = Math.cos(phi);
    const z = Math.sin(phi) * Math.sin(theta);
    return [x,y,z, x,y,z];
  }
  for (let r=0; r<rows; r++) for (let c=0; c<cols; c++) {
    const a=point(r/rows,c/cols), b=point((r+1)/rows,c/cols);
    const d=point(r/rows,(c+1)/cols), e=point((r+1)/rows,(c+1)/cols);
    result.push(...a,...d,...b, ...d,...e,...b);
  }
  return new Float32Array(result);
}

function rgb(hex) {
  const match = /^#([\da-f]{6})$/i.exec(hex || '');
  if (!match) return new Float32Array([.6,.45,.65]);
  const n = parseInt(match[1],16);
  return new Float32Array([((n>>16)&255)/255,((n>>8)&255)/255,(n&255)/255]);
}

function matrix(x,y,z,sx,sy,sz,yaw=0, tilt=0) {
  const c=Math.cos(yaw), s=Math.sin(yaw);
  const ct=Math.cos(tilt), st=Math.sin(tilt);
  return new Float32Array([
    c*sx, st*s*sx,-ct*s*sx,0,
    0,ct*sy,st*sy,0,
    s*sz,-st*c*sz,ct*c*sz,0,
    x,y,z,1
  ]);
}

const ink = rgb('#31203e');
const white = rgb('#fff6ea');
const pink = rgb('#e17d95');
const gold = rgb('#eac06e');
const shadow = rgb('#49375b');

const PRESENTERS = {
  bruno: {
    character_id: 'host-bruno', seat_number: 71, accessory_id: 'bow', presenter: 'bruno',
  },
  vera: {
    character_id: 'host-vera', seat_number: 72, accessory_id: 'none', presenter: 'vera',
  },
};
const PRESENTER_STYLES = {
  bruno: { hair:'sweep', skin:'#e8ac81', hairColor:'#29243a', outfit:'#8458a5', face:'square', expression:'grin' },
  vera: { hair:'long', skin:'#b47661', hairColor:'#3d2c40', outfit:'#68bbae', face:'round', expression:'laugh' },
};

function drawPerson(renderer, profile, center, size, seconds, cameraYaw, active, medal, pose = 'idle') {
  const def = (profile.presenter && PRESENTER_STYLES[profile.presenter]) ||
    CHARACTER_BY_ID.get(profile.character_id) ||
    CHARACTERS[(profile.seat_number ?? 1) % CHARACTERS.length];
  const skin=rgb(def.skin), hair=rgb(def.hairColor), shirt=rgb(def.outfit);
  const wobble=Math.sin(seconds * 1.7+(profile.seat_number ?? 0)*.7);
  const energetic = ['victory','clap','laugh','celebrate','speaking'].includes(pose);
  const surprised = ['surprise','thinking'].includes(pose);
  const bow=pose === 'defeat' ? .17 : active ? Math.sin(seconds*7)*.14 : energetic ? Math.sin(seconds*6)*.12 : wobble*.034;
  const yaw=cameraYaw+Math.sin(seconds*.65+(profile.seat_number ?? 1))*.06;
  const faceTall=def.face==='tall' ? 1.09 : def.face==='round' ? .92 : 1;
  const faceWide=def.face==='square' ? 1.07 : def.face==='tall' ? .88 : 1;
  const render=(x,y,z,sx,sy,sz,color,angle=yaw,lean=0) =>
    renderer.draw(matrix(x,y,z,sx,sy,sz,angle,lean),color,center,size);
  // Two boots and legs, full torso, arms and hands.
  render(-.25,-1.13,0,.19,.44,.2,shadow);
  render(.25,-1.13,0,.19,.44,.2,shadow);
  render(-.25,-1.44,.15,.25,.13,.35,ink);
  render(.25,-1.44,.15,.25,.13,.35,ink);
  render(0,-.52,0,.68,.67,.40,shirt,yaw,bow);
  const wave = energetic ? .55 + Math.sin(seconds*9)*.35 : active ? .25 : 0;
  render(-.69,-.48,.06,.22,.52,.24,shirt,yaw,-wave);
  render(.69,-.48,.06,.22,.52,.24,shirt,yaw,wave);
  render(-.70,-.82,.14,.18,.20,.2,skin);
  render(.70,-.82,.14,.18,.20,.2,skin);
  render(0,.35,0,.55*faceWide,.68*faceTall,.50,skin,yaw,bow);
  // Hair silhouette differs for all eight hair families.
  if(def.hair!=='bald') {
    const base=def.hair==='long' ? .48 : .57;
    render(0,1.02,-.04,.60*faceWide,base,.51,hair,yaw,bow);
    if(def.hair==='tuft'||def.hair==='sweep')
      render(def.hair==='sweep'?.22:-.2,1.40,.01,.30,.34,.31,hair,yaw,bow-.2);
    if(def.hair==='bun')
      render(.33,1.38,-.16,.35,.33,.32,hair);
    if(def.hair==='puffs') {
      render(-.54,1.10,-.04,.32,.34,.33,hair);
      render(.54,1.10,-.04,.32,.34,.33,hair);
    }
    if(def.hair==='curl') for(const [x,y] of [[-.43,1.17],[.05,1.34],[.48,1.16]])
      render(x,y,.10,.27,.25,.29,hair);
    if(def.hair==='long'||def.hair==='bob'){
      render(-.55,.58,-.12,.19,.64,.34,hair);
      render(.55,.58,-.12,.19,.64,.34,hair);
    }
  }
  // Eyes, nose, cheeks and a visible smile.
  const eyes=Math.max(.31, .36*faceWide);
  render(-eyes,.47,.47,.073,.095,.075,ink);
  render(eyes,.47,.47,.073,.095,.075,ink);
  render(0,.23,.55,.095,.12,.08,skin);
  render(-.43,.17,.43,.12,.085,.07,pink);
  render(.43,.17,.43,.12,.085,.07,pink);
  if(def.expression==='gasp' || surprised) render(0,-.02,.52,.13,.18,.062,ink);
  else render(0,-.07,.51,.25,def.expression==='laugh'?.15:.07,.065,ink);
  if(def.expression==='grin'||def.expression==='laugh')
    render(0,-.03,.56,.14,.028,.025,white);

  const accessory = profile.accessory_id;
  if(accessory==='hat') {
    render(0,1.48,0,.62,.16,.50,shadow);
    render(0,1.77,0,.40,.34,.39,shadow);
  } else if(accessory==='crown') {
    render(0,1.38,0,.49,.21,.42,gold);
    for(const x of [-.32,0,.32]) render(x,1.61,0,.14,.23,.17,gold);
  } else if(accessory==='glasses') {
    render(-eyes,.45,.56,.23,.20,.055,shadow);
    render(eyes,.45,.56,.23,.20,.055,shadow);
    render(0,.47,.55,.15,.04,.06,shadow);
  } else if(accessory==='bow') {
    render(-.20,-.26,.40,.25,.16,.12,pink);
    render(.20,-.26,.40,.25,.16,.12,pink);
    render(0,-.26,.48,.10,.10,.09,gold);
  }
  if(medal===1) {
    render(0,1.90,0,.12,.16,.12,gold);
  }
  if(profile.presenter) {
    // Separate cartoon presenters, with their own wardrobe and microphone.
    render(.77,-.23,.52,.11,.44,.10,shadow,yaw,-.45);
    render(.77,.08,.56,.20,.20,.18,ink);
    render(.77,.11,.65,.13,.06,.10,gold);
  }
}

function renderFrame(renderer, canvas, arena, players, seconds, motion) {
  const bounds = canvas.getBoundingClientRect();
  if(bounds.width < 5 || bounds.height < 5) return;
  renderer.resize(bounds.width,bounds.height);
  renderer.gl.clear(renderer.gl.COLOR_BUFFER_BIT | renderer.gl.DEPTH_BUFFER_BIT);
  const camera = arena.dataset.camera;
  const yaw = motion && camera === 'left' ? -.27 : motion && camera === 'right' ? .27 : 0;
  const cards = [...arena.querySelectorAll('.arena-player')];
  for(let i=0;i<Math.min(cards.length,25);i++){
    const card=cards[i], el=card.querySelector('.arena-character');
    if(!el)continue;
    const r=el.getBoundingClientRect();
    const center=new Float32Array([
      ((r.left+r.width*.5-bounds.left)/bounds.width)*2-1,
      1-((r.top+r.height*.5-bounds.top)/bounds.height)*2
    ]);
    // Keep meshes within their corresponding projected seats.
    const avatarPixels=Math.min(Math.max(r.width,r.height)*.72,100);
    const size=new Float32Array([avatarPixels/bounds.width*.72,
                                 avatarPixels/bounds.height*.70]);
    const medal=Number(card.dataset.medal||0);
    drawPerson(renderer,players[i],center,size,seconds,yaw,
      card.dataset.spotlight === 'true',medal,card.dataset.pose ?? 'idle');
  }
  for(const anchor of arena.querySelectorAll('.arena-presenter[data-presenter]')) {
    const profile=PRESENTERS[anchor.dataset.presenter];
    if(!profile) continue;
    const r=anchor.getBoundingClientRect();
    if(r.width<10 || r.height<20) continue;
    const center=new Float32Array([
      ((r.left+r.width*.5-bounds.left)/bounds.width)*2-1,
      1-((r.top+r.height*.42-bounds.top)/bounds.height)*2
    ]);
    const pixels=Math.min(r.height*.73,115);
    const size=new Float32Array([pixels/bounds.width*.72,
                                 pixels/bounds.height*.70]);
    drawPerson(renderer,profile,center,size,seconds,yaw,
      motion && camera!=='wide',0,anchor.dataset.mood ?? 'idle');
  }
}

export function ArenaWebGL({ players, motion = true, sceneKey = '', onReady }) {
  const canvas=useRef(null);
  const onReadyRef=useRef(onReady);
  const staticRefreshRef=useRef(null);
  onReadyRef.current=onReady;
  useEffect(() => {
    if (!motion) {
      // Refresh the already-created GPU context when a still scene changes.
      staticRefreshRef.current?.();
    }
  }, [sceneKey, motion]);
  useEffect(()=>{
    const element=canvas.current;
    const arena=element?.closest('.arena');
    if(!element||!arena)return;
    let renderer, frame, last=0, stopped=false, started=performance.now();
    const safeReady=value=>onReadyRef.current?.(value);
    const lost=event=>{event.preventDefault();stopped=true;safeReady(false);};
    element.addEventListener('webglcontextlost',lost);
    try {
      renderer=createRenderer(element);
      if(!renderer){safeReady(false);return;}
      safeReady(true);
    } catch { safeReady(false);return; }
    function draw(now) {
      try {renderFrame(renderer,element,arena,players,motion?(now-started)/1000:0,motion);}
      catch {safeReady(false);stopped=true;}
    }
    staticRefreshRef.current = () => draw(performance.now());
    function tick(now) {
      if(stopped)return;
      if(now-last>42) {
        draw(now);
        last=now;
      }
      if(!stopped)frame=requestAnimationFrame(tick);
    }
    // Reduced motion and the host's motion toggle save GPU power:
    // render a static frame, then refresh it only when the stage resizes.
    const observer = !motion && typeof ResizeObserver !== 'undefined'
      ? new ResizeObserver(() => draw(performance.now())) : null;
    if(motion) frame=requestAnimationFrame(tick);
    else {
      draw(performance.now());
      observer?.observe(arena);
    }
    return ()=>{
      stopped=true;
      cancelAnimationFrame(frame);
      observer?.disconnect();
      element.removeEventListener('webglcontextlost',lost);
      renderer?.dispose();
      staticRefreshRef.current = null;
      safeReady(false);
    };
  },[players,motion]);
  return <canvas className="arena-webgl" ref={canvas} aria-hidden="true"/>;
}
