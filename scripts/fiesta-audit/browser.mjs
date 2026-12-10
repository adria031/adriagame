import {chromium} from 'playwright';
import {createServer} from 'vite';
import {readFile,mkdir,writeFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
const output=process.argv[2]??'/tmp/adria-fiesta-audit';
await mkdir(output,{recursive:true});
const server=await createServer({server:{host:'127.0.0.1',port:4199},logLevel:'error'});
await server.listen();
const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH??'/usr/bin/chromium',args:['--no-sandbox','--autoplay-policy=no-user-gesture-required']});
const url='http://127.0.0.1:4199/scripts/fiesta-audit/index.html';
const names=[...(await readFile('docs/fiesta-locuciones.md','utf8')).matchAll(/^\| ([a-z0-9_]+) \| .*? \|$/gm)].map(([,name])=>name);
const report={captures:[],issues:[],audio:[]};
try{
 const visual=async (width,height,n,mobile)=>{
  const page=await browser.newPage({viewport:{width,height},reducedMotion:'reduce',isMobile:mobile,hasTouch:mobile});
  await page.route(/\.(mp4|webm)$/,route=>route.abort());
  page.on('pageerror',error=>report.issues.push(error.message));
  page.on('console',message=>{if(message.type()==='error'&&!message.text().includes('ERR_FAILED'))report.issues.push(message.text());});
  page.on('response',r=>{if(r.status()>=400)report.issues.push(r.status()+' '+r.url());});
  await page.goto(url+'?n='+n+(mobile?'&mobile':''),{waitUntil:'domcontentloaded'});
  await page.waitForFunction(()=>window.fixture);
  const phases=['welcome','parade','rules','ball','drop','surprise','announce','playing','standings','final_intro','final_show','final_vote','final_reveal','podium','awards','finished'];
  for(const [i,phase] of phases.entries()){
   await page.evaluate(({phase,i})=>{
    const {awards,stage}=window.auditFixtures;
    const categories=['respuesta','dibujo','patinazo'];
    const candidates=[1,2,3].map((number)=>({id:String(number),number,author_id:String(number),votes:4-number,stars:2,
      payload:{prompt:'¿Qué dirías si nadie te estuviera escuchando?',text:'Una respuesta de prueba con palabras un poco más largas.'}}));
    window.fixture({phase,version:i+1,stage,awards,ball:{dropper:'0',drop:1,target:phase==='surprise'?'doble':'dibujalo',slot:1,seed:42,covered:[]},
      final:{index:0,category:'respuesta',categories,candidates}},phase==='standings'?13000:phase==='parade'?5200:18000);
   },{phase,i});
   await page.evaluate(async()=>{await document.fonts.ready;await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));});
   const issues=await page.evaluate(async()=>{
    const missing=[];
    for(const node of document.images)try{await node.decode();}catch{missing.push(node.getAttribute('src'));}
    for(const node of document.querySelectorAll('svg image')) {
      const image=new Image();image.src=node.getAttribute('href');
      try{await image.decode();}catch{missing.push(image.src);}
    }
    const lineup=document.querySelector('[class*="lineup"]');
    if(lineup&&[...lineup.children].some(child=>{const box=child.getBoundingClientRect();return box.left<0||box.right>innerWidth;}))missing.push('Presentación: un retrato fuera de pantalla');
    if(document.documentElement.scrollWidth>innerWidth)missing.push('Desplazamiento horizontal');
    return missing;
   });
   for(const issue of issues)report.issues.push([width,height,n,phase,issue]);
   const path=output+'/'+(mobile?'movil':'tv')+'-'+width+'x'+height+'-'+n+'-'+phase+'.png';
   await page.screenshot({path,animations:'disabled'});report.captures.push(path);
  }
  await page.close();
 };
 const audio=async group=>{
  const page=await browser.newPage();
  await page.goto(url,{waitUntil:'domcontentloaded'});
  for(const name of group){
   const result=await page.evaluate(async name=>{
    const response=await fetch('/media/voice/fiesta/'+name+'.mp3');
    if(!response.ok||!response.headers.get('content-type')?.startsWith('audio/'))throw Error(name);
    const objectUrl=URL.createObjectURL(await response.blob());
    const audio=new Audio(objectUrl);
    audio.playbackRate=4;
    const events=[];
    for(const event of ['playing','ended','error'])audio.addEventListener(event,()=>events.push(event));
    await audio.play();
    await new Promise((resolve,reject)=>{
     audio.addEventListener('ended',resolve,{once:true});
     audio.addEventListener('error',()=>reject(Error(name)),{once:true});
    });
    URL.revokeObjectURL(objectUrl);
    return {duration:audio.duration,events};
   },name);
   assert(result.events[0]==='playing'&&result.events.at(-1)==='ended'&&!result.events.includes('error'),name);
   report.audio.push({name,...result});
  }
  await page.close();
 };
 const hook=async()=>{
  const page=await browser.newPage();
  await page.addInitScript(()=>{
    window.ramps=[];
    window.starts=[];
    window.activeVoice=0;
    window.maxVoice=0;
    const ramp=AudioParam.prototype.linearRampToValueAtTime;
    AudioParam.prototype.linearRampToValueAtTime=function(value,at){window.ramps.push(value);return ramp.call(this,value,at);};
    const Original=window.Audio;
    window.Audio=function(url){
      const audio=new Original(url);
      audio.playbackRate=2;
      let active=false;
      audio.addEventListener('playing',()=>{
        if(active)return;
        active=true;
        window.starts.push(url.split('/').at(-1));
        window.maxVoice=Math.max(window.maxVoice,++window.activeVoice);
      });
      const stop=()=>{if(active){active=false;window.activeVoice--;}};
      for(const event of ['ended','pause','error'])audio.addEventListener(event,stop);
      return audio;
    };
  });
  await page.route('**/nombre_tosti.mp3',async route=>{
    if(route.request().method()==='HEAD')await new Promise(r=>setTimeout(r,350));
    await route.continue();
  });
  await page.goto(url+'?audio',{waitUntil:'domcontentloaded'});
  await page.getByRole('button',{name:'Activar audio'}).click();
  await page.evaluate(()=>window.fixture({phase:'final_reveal',version:9,final:{index:0,category:'respuesta',categories:['respuesta'],
    candidates:[{id:'uno',number:1,author_id:'0',votes:2,stars:6,payload:{prompt:'Pregunta',text:'Respuesta'}}]}},0));
  await page.waitForFunction(()=>window.starts.length===2&&window.activeVoice===0);
  report.engine=await page.evaluate(()=>({tracks:window.starts,rampTargets:window.ramps,maxOverlap:window.maxVoice}));
  assert.deepEqual(report.engine.tracks,['final_ganador.mp3','nombre_tosti.mp3']);
  assert.equal(report.engine.maxOverlap,1);
  assert(report.engine.rampTargets.some(x=>Math.abs(x-.32*.22*10**(-12/20))<.0001));
  assert(Math.abs(report.engine.rampTargets.at(-1)-.32*.22)<.0001);
  await page.reload({waitUntil:'domcontentloaded'});
  await page.waitForFunction(()=>window.fixture);
  await page.evaluate(()=>window.fixture({phase:'final_reveal',version:9,final:{index:0,category:'respuesta',categories:['respuesta'],
    candidates:[{id:'uno',number:1,author_id:'0',votes:2,stars:6,payload:{prompt:'Pregunta',text:'Respuesta'}}]}},0));
  await page.getByRole('button',{name:'Activar audio'}).click();
  await page.waitForTimeout(1000);
  report.engine.replayedAfterReload=await page.evaluate(()=>window.starts.length);
  assert.equal(report.engine.replayedAfterReload,0);
  await page.close();
 };
 const groups=Array.from({length:6},(_,i)=>names.filter((_,index)=>index%6===i));
 const results=await Promise.allSettled([...groups.map(audio),hook(),visual(1280,720,16,false),visual(1920,1080,8,false),visual(390,844,6,true),visual(360,740,4,true)]);
 for(const r of results)if(r.status==='rejected')report.issues.push(String(r.reason));
} finally{
 await writeFile(output+'/browser.json',JSON.stringify(report,null,2));
 await browser.close();await server.close();
}
console.log(JSON.stringify({captures:report.captures.length,issues:report.issues,audio:report.audio.length,engine:report.engine},null,2));
assert.equal(report.issues.length,0);
