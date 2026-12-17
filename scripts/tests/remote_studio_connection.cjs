const fs=require('fs'),assert=require('assert'),vm=require('vm');
// Run from repository root with node scripts/tests/remote_studio_connection.cjs
// Simulate the desktop DOM, WebSocket and clock without using a microphone or network.
for(const file of ['lib/services/remote_web_page.dart']){
const html=fs.readFileSync(file,'utf8'),nodes={},sent=[];
class Element {
 constructor(tag){this.tagName=tag.toUpperCase();this.dataset={};this.style={};this.classList=new Set();this.classList.contains=this.classList.has;this.classList.remove=this.classList.delete;this.classList.toggle=(k,v)=>{if(v??!this.classList.has(k)){this.classList.add(k);return true}this.classList.delete(k);return false};this.children=[];this.value='';this.clientWidth=820;this.clientHeight=400}
 setAttribute(k,v){this[k]=v}addEventListener(k,f){this['on'+k]=f}append(...ch){this.children.push(...ch)}replaceChildren(){this.children=[]}focus(){}before(n){this.minus=n}after(n){this.plus=n}stepUp(){this.value++}stepDown(){this.value--}click(){if(!this.disabled)this.onclick()}getBoundingClientRect(){return {top:0,height:400}}
}
let cmds=[],ctrl=[];
for(let [,tag,attrs] of html.matchAll(/<(\w+)([^>]*)>/g)){
 let n=new Element(tag);
 for(let [,k,v] of attrs.matchAll(/([\w-]+)="([^"]*)"/g)){if(k==='id'){assert(!nodes[v]);nodes[v]=n}if(k.startsWith('data-'))n.dataset[k.slice(5)]=v;else n[k]=v}
 if(n.dataset.cmd)cmds.push(n);if(attrs.includes('data-control'))ctrl.push(n);if(attrs.includes(' hidden'))n.hidden=true;
}
const doc=Object.assign(new Element('document'),{body:new Element('body'),getElementById:id=>nodes[id],createElement:t=>new Element(t),createTextNode:t=>t,querySelectorAll:s=>s==='[data-control]'?ctrl:cmds,querySelector:s=>cmds.find(x=>x.dataset.cmd==='undo_seek')});
const ctx={document:doc,window:new Element('window'),crypto:require('crypto').webcrypto,location:{host:'test'},sessionStorage:{getItem(){},setItem(){},removeItem(){}},confirm:()=>true,ResizeObserver:class{observe(){}},WebSocket:class{readyState=1;send(v){sent.push(JSON.parse(v))}close(){}},setTimeout:()=>0,clearTimeout(){},clearInterval(){},setInterval:()=>0};
vm.createContext(ctx);const run=s=>vm.runInContext(s,ctx);
let tick=0;const jobs=new Map(),sockets=[];
Object.assign(ctx,{location:{host:'flowtext.local:8765',port:'8765'},setTimeout:(f,ms)=>{jobs.set(++tick,{f,ms});return tick},clearTimeout:id=>jobs.delete(id),WebSocket:class{constructor(url){this.url=url;this.readyState=1;sockets.push(this)}send(v){sent.push(JSON.parse(v))}close(){this.readyState=3}}});
function advance(ms){const t=[...jobs].find(([id,v])=>v.ms===ms);assert(t,'missing timer '+ms);jobs.delete(t[0]);t[1].f()}
const msg=(type,data={})=>sockets.at(-1).onmessage({data:JSON.stringify({type,...data})});
const hello=()=>msg('hello',{session:'a'.repeat(24)});
const pair=()=>{hello();msg('paired',{ip:'192.168.1.4',name:'flowtext.local'});assert(nodes.play.disabled);msg('state',{state:{script:'Um teste',wordOffsets:[[0,2],[3,8]],readingIndex:1,scriptRevision:1,scriptEditable:true,fontSize:36,speed:40}})};
run(html.split('<script>')[1].split('</script>')[0]);
nodes.pin.value='123456';nodes.connect.click();pair();assert(!nodes.play.disabled);
nodes.editScript.click();nodes.scriptDraft.value='Meu rascunho';nodes.scriptDraft.oninput();
doc.onvisibilitychange();assert.equal(sent.at(-1).type,'ping');msg('pong',{ip:'192.168.1.4',name:'flowtext.local'});assert.equal(sockets.length,1);
sockets[0].onclose();assert(nodes.play.disabled);advance(600);assert(sockets[1].url.includes('192.168.1.4:8765'));pair();assert.equal(nodes.scriptDraft.value,'Meu rascunho');
sockets[0].onclose();assert(run('paired'));run('probe()');advance(12000);advance(600);assert(sockets.at(-1).url.includes('flowtext.local'));advance(7000);advance(1200);assert(sockets.at(-1).url.includes('192.168.1.4'));
const n=sent.length;msg('hello',{session:'b'.repeat(24)});assert.equal(sent.length,n);advance(2400);pair();
assert.deepEqual(sent.map(m=>m.type),['pair','ping','pair','ping','pair']);
nodes.disconnect.click();assert(!run('desired'));assert.equal(jobs.size,0);
console.log('OK: paired, visibility, heartbeat, fallback, stale socket, timeout, different session, draft, no command replay, logout');
}
