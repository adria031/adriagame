import {chromium} from 'playwright';
import {createServer} from 'vite';
import assert from 'node:assert/strict';
import {mkdir} from 'node:fs/promises';
const server = await createServer({server:{host:'127.0.0.1',port:4192},logLevel:'error'});
await server.listen();
const browser=await chromium.launch({executablePath:'/usr/bin/chromium',args:['--no-sandbox']});
try {
  await mkdir('docs/screens/dibujalo',{recursive:true});
  for (const [width,height] of [[390,844],[360,740]]) {
    const page=await browser.newPage({viewport:{width,height},isMobile:true,hasTouch:true});
    await page.goto('http://127.0.0.1:4192/scripts/dibujalo-fixture/index.html');
    const canvas=page.locator('canvas');
    const rect=await canvas.boundingBox();
    await page.getByRole('button',{name:'morado'}).tap();
    const cdp=await page.context().newCDPSession(page);
    const origin={x:rect.x+35,y:rect.y+50};
    await cdp.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[origin]});
    for(let i=1;i<=16;i++) await cdp.send('Input.dispatchTouchEvent',{type:'touchMove',touchPoints:[{x:origin.x+i*9,y:origin.y+35*Math.sin(i/2)}]});
    await cdp.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[]});
    await page.waitForFunction(()=>window.saved?.strokes?.length===1);
    const segments = await page.evaluate(()=>window.saved.strokes[0].points.length);
    assert(segments>4);
    await page.getByRole('button',{name:'Deshacer'}).tap();
    await page.getByRole('button',{name:'Rehacer'}).tap();
    await page.reload();
    await page.getByRole('button',{name:'Confirmar dibujo'}).tap();
    await page.waitForFunction(()=>window.submitted?.strokes?.length===1);
    assert(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth));
    await page.screenshot({path:'docs/screens/dibujalo/lienzo-'+width+'x'+height+'.png'});
    await page.close();
  }
  for (const [width,height] of [[1280,720],[1920,1080]]) {
    const page=await browser.newPage({viewport:{width,height},reducedMotion:'reduce'});
    await page.goto('http://127.0.0.1:4192/scripts/dibujalo-fixture/index.html?tv');
    await page.getByRole('heading',{name:'¡A dibujar!'}).waitFor();
    assert.equal(await page.getByRole('listitem').count(),8);
    const portraits = await page.getByRole('listitem').evaluateAll(nodes=>nodes.map(node=>node.getBoundingClientRect().toJSON()));
    assert(portraits.every(rect=>rect.top>=0&&rect.bottom<=height&&rect.left>=0&&rect.right<=width));
    await page.screenshot({path:'docs/screens/dibujalo/tv-ocho-'+width+'x'+height+'.png'});
    await page.close();
  }
} finally { await browser.close(); await server.close(); }
