import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { chromium } from 'playwright';
import { createServer } from 'vite';

const out = 'docs/screens/adivinalo';
await mkdir(out, { recursive:true });
const server=await createServer({ server:{host:'127.0.0.1',port:4194},logLevel:'error' });
await server.listen();
let browser;
try {
  browser=await chromium.launch(process.env.CHROMIUM_PATH ? {
    executablePath:process.env.CHROMIUM_PATH,args:['--no-sandbox'],
  } : { channel:'chrome' });
  for (const [screen,width,height] of [['tv',1920,1080],['tv',1366,768],['mobile',390,844]]) {
    const page=await browser.newPage({viewport:{width,height},reducedMotion:'reduce'});
    const errors=[];
    page.on('pageerror',error=>errors.push(error.message));
    await page.goto('http://127.0.0.1:4194/scripts/adivinalo-screens.html');
    await page.waitForFunction(()=>window.showQuiz);
    const cases=[
      {phase:'round_intro'},{phase:'question',count:3},{phase:'answering'},
      {phase:'answering',type:'truefalse'},{phase:'answering',type:'number'},
      {phase:'answering',type:'order'},{phase:'answering',receipt:true},
      {phase:'reveal'},{phase:'reveal',type:'number'},{phase:'reveal',type:'order'},
      {phase:'round_result'},{phase:'finished'},
    ];
    for (const props of cases) {
      await page.evaluate(props=>window.showQuiz(props),{screen,...props});
      await page.evaluate(async () => {
        await document.fonts.ready;
        await new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)));
        await Promise.all([...document.images].map(img=>img.decode()));
      });
      assert.deepEqual(errors,[]);
      assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
      if(screen==='tv'&&props.phase==='reveal'&&!props.type) {
        const cards=await page.locator('img[src*="/tv/respuesta_"]').evaluateAll(nodes=>nodes.map(node=>node.getBoundingClientRect().toJSON()));
        const roster=await page.locator('img[src*="/characters/"]').evaluateAll(nodes=>nodes.map(node=>node.getBoundingClientRect().toJSON()));
        assert.equal(roster.length,8);
        assert(roster.every(rect=>rect.bottom<=height));
        assert(roster.every(rect=>cards.every(card=>rect.right<=card.left||rect.left>=card.right||rect.bottom<=card.top||rect.top>=card.bottom)));
        assert(roster.every((a,i)=>roster.slice(i+1).every(b=>a.right<=b.left||b.right<=a.left||a.bottom<=b.top||b.bottom<=a.top)));
      }
      const label=[props.phase,props.type??'choice4',props.count??8,props.receipt?'enviada':'',width+'x'+height].filter(Boolean).join('_');
      await page.screenshot({path:out+'/'+label+'.png'});
    }
    await page.close();
    console.log(width+'×'+height+': '+cases.length+' capturas');
  }
} finally { await browser?.close(); await server.close(); }
