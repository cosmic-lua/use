// The pages of the documentation (site/pages.tl): they need no script and do not load cosmic. A name without a page leads to its place, or the page says that there is none. And the search.
const {chromium}=require('playwright'),assert=require('assert'),server=require('./serve.cjs').serve();(async()=>{await new Promise(done=>server.listen(0,'127.0.0.1',done));const URL0=`http://localhost:${server.address().port}`,b=await chromium.launch();
const still=await(await b.newContext({javaScriptEnabled:false})).newPage();
for(const [at,title,says] of [['/docs','Library','cosmic.csv'],['/docs/cosmic.csv','cosmic.csv','Csv.decode'],['/errors/nil_not_allowed','Nil is its own type','How to fix it'],['/guides/sql','SQL','SQLite'],['/help/test','cosmic test','--bail']]){
 const got=await still.goto(URL0+at);assert.equal(got.status(),200,at);assert.equal(await still.locator('h1').first().textContent(),title,at);assert((await still.locator('main').textContent()).includes(says),at);
 const source=await still.request.get(URL0+at+'.md');assert.equal(source.status(),200,at+'.md');assert((await source.text()).startsWith('# '),at+'.md');}
const example=await still.request.get(URL0+'/try/cosmic.csv.decode.txt');assert.equal(example.status(),200);assert((await example.text()).startsWith('local Csv'));
const p=await(await b.newContext()).newPage(),asked=[],wrong=[];p.on('request',one=>asked.push(new URL(one.url()).pathname));p.on('pageerror',error=>wrong.push(error.message));
await p.goto(URL0+'/docs/cosmic.csv',{waitUntil:'networkidle'});assert(!asked.some(one=>/\.wasm$|\/app\.js$|names\.json$/.test(one)),'a page asks for its own files alone: '+asked);
await p.fill('#search','csv dec');await p.waitForSelector('#found a');await p.keyboard.press('Enter');await p.waitForURL('**/docs/cosmic.csv#Csv.decode');assert(!await p.locator('#found').isVisible());
assert.equal((await p.goto(URL0+'/docs/Csv.decode')).status(),404);await p.waitForURL('**/docs/cosmic.csv#Csv.decode');
await p.goto(URL0+'/errors/nil');await p.waitForSelector('#found.lost a[href="/errors/nil_not_allowed"]');assert((await p.locator('#found').textContent()).startsWith('Nothing here is called nil.'));
// Not one with `=`, `+`, `:` or `@`, none of which any name of cosmic has in its address: Cloudflare leads Chromium in a circle there.
await p.goto(URL0+'/docs/%3Cb%3Ex');await p.waitForSelector('#found.lost');assert.equal(await p.locator('#found p').textContent(),'Nothing here is called <b>x.');
// A module's name may end as a file's does.
for(const name of ['cosmic.html','cosmic.template.html','cosmic.template']){await p.goto(URL0+'/docs/'+name,{waitUntil:'networkidle'});assert.equal(await p.locator('h1').textContent(),name);assert.equal(p.url(),URL0+'/docs/'+name);assert(!await p.locator('#found').isVisible());}
await p.goto(URL0+'/docs/cosmic.csv.html');await p.waitForURL('**/docs/cosmic.csv');
await p.goto(URL0+'/docs/');assert.equal(p.url(),URL0+'/docs');
assert.deepEqual(wrong,[]);await b.close();server.close();})().catch(error=>{console.error(error);process.exit(1);});
