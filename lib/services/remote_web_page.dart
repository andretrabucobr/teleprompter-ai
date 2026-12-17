/// Painel local sem dependências externas. O roteiro chega somente após PIN.
const remoteWebPage = r'''
<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>FlowText Remote Studio</title>
<style>
*{box-sizing:border-box}
:root{color-scheme:dark;--brand:#D1D93F;--on-brand:#171B06;--background:#111519;--line:#333842;--soft:#aab4c1;--panel:#1b1e25}
body{margin:0;background:var(--background);color:#eff5f8;font:15px/1.45 system-ui,sans-serif}
header,.row,#pair,#progress,#controls,#editActions,.steps{display:flex;align-items:center;gap:8px;flex-wrap:wrap}
header,.row,#progress{justify-content:space-between}
header{padding:15px max(2vw,16px);border-bottom:1px solid var(--line);background:var(--background)}
h1,h2,p{margin:0}h1{font-size:20px;letter-spacing:-.6px}h2{font-size:16px}
.brand{display:flex;gap:12px;align-items:center}.brand svg{color:var(--brand);width:35px;height:35px}
small,.muted,#status{color:var(--soft);font-size:13px}
#status{border-radius:20px;background:#232c34;padding:6px 12px}
.online #status,#percent,output{color:var(--brand);font-variant-numeric:tabular-nums}
.online #pin,.online #connect,body:not(.online) #disconnect{display:none}
main{padding:20px;display:grid;grid-template-columns:minmax(0,1fr) 304px;gap:18px;max-width:1640px;margin:auto;align-items:start}
section,aside{min-width:0;background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:18px}
aside{display:grid;gap:16px}
button,input,select,textarea{font:inherit}
button,select,#pin,textarea{color:inherit;background:#343943;border:1px solid #545b66;border-radius:9px;padding:9px 13px;min-height:42px}
button{display:inline-flex;align-items:center;justify-content:center;gap:7px;font-weight:600;font-size:14px;cursor:pointer}
button:hover:enabled{background:#454b57;border-color:#7b939f}
button:active:enabled{transform:translateY(1px)}
:focus-visible{outline:3px solid var(--brand);outline-offset:3px}
:disabled{opacity:.45;cursor:default}
button.primary{background:var(--brand);color:var(--on-brand);border-color:transparent}
button.primary:hover:enabled{background:var(--brand);box-shadow:0 0 0 2px var(--on-brand),0 0 0 3px var(--brand)}
button[aria-pressed=true]{color:var(--brand);background:var(--on-brand);border-color:var(--brand)}
button svg{width:18px;height:18px;flex:none}
#pin{max-width:160px}#reader{height:clamp(255px,calc(100dvh - 365px),900px);margin:14px 0;background:#070809;border:1px solid #29333b;border-radius:12px;overflow:auto;overscroll-behavior:contain;padding:0 5%;text-align:center;font-size:28px;line-height:1.5;white-space:pre-wrap;overflow-wrap:anywhere;touch-action:pan-y;scrollbar-color:#425461 transparent}
#reader:before,#reader:after{content:'';display:block;height:36%}#reader:after{height:64%}
#reader:empty:before{height:100%;display:grid;place-items:center;content:'Conecte o aparelho pelo PIN para visualizar o roteiro.';font-size:17px;color:var(--soft)}
.online #reader:empty:before{content:'Aguardando roteiro…'}
#reader span{cursor:pointer}#reader span:not(.active):hover{background:#33444e}
#reader.locked{overflow:hidden;touch-action:auto}#reader.locked span{cursor:default}
.read{color:#90a0ab}.active{background:var(--brand);color:var(--on-brand);border-radius:4px}.target{outline:1px solid var(--brand);border-radius:4px}
#progress{font-size:14px;font-variant-numeric:tabular-nums}#percent{margin-right:auto}
input{accent-color:var(--brand)}input[type=range]{width:100%;margin:0;height:28px;cursor:pointer}
#controls{justify-content:center;gap:6px;margin:8px 0 14px}
#controls button{min-height:48px}#play{min-width:130px;font-size:16px}#play:before{content:'';border:7px solid transparent;border-left:11px solid currentColor;border-right:0}
#play.running:before{border:0;border-inline:4px solid;height:14px;width:4px}
#rec{width:100%;color:#ffafb7;border-color:#7c424b;background:#341f26}#rec:before{content:'';background:#ff707d;height:11px;width:11px;border-radius:50%}
#rec.running:before{border-radius:2px}#record{color:#ff95a0}
hr{width:100%;border:0;border-top:1px solid var(--line);margin:0}
#mode{width:58%}.steps{flex-wrap:nowrap;margin-top:6px}.steps button{min-width:40px;font-size:20px;padding:4px}
.steps input{min-width:0}#mirror{width:18px;height:18px;vertical-align:middle}
#scriptEditor{margin:16px 0}#scriptDraft{display:block;width:100%;min-height:210px;resize:vertical;margin:12px 0;line-height:1.6}
#message,#editStatus{color:#ffcd85;margin-top:8px}#message:empty{display:none}
#marks{display:grid;gap:6px;max-height:190px;overflow:auto}
#marks div{display:flex;gap:5px}#marks button:first-child{flex:1;min-width:0;justify-content:start}
#marks span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.focus aside{display:none}.focus main{grid-template-columns:minmax(0,1fr)}
@media(max-width:1100px){#controls button{padding:8px}main{padding:12px;gap:12px;grid-template-columns:minmax(0,1fr) 275px}section,aside{padding:12px}}
@media(max-width:940px){main{grid-template-columns:minmax(0,1fr)}}
@media(max-width:620px){#controls{display:grid;grid-template-columns:repeat(3,1fr)}#play{min-width:0}#controls button{font-size:13px;gap:4px}#controls svg{display:none}#reader{height:42dvh}#pair{gap:5px}header{padding:12px}button{padding:8px}#pin{max-width:145px}}
@media(min-width:941px) and (max-width:1140px){
 #controls{display:grid;grid-template-columns:repeat(3,1fr)}
}
@media(max-width:620px),(min-width:941px) and (max-width:1140px){
 #controls [data-value="-1"]{order:-3}#play{order:-2}#controls [data-value="1"]{order:-1}
}
#controls button svg{pointer-events:none}
#reader.locked span:hover:not(.active){background:none}
#seek:disabled{cursor:default}
</style></head><body>
<header>
<div class="brand"><svg viewBox="0 0 36 36" fill="none" stroke="currentColor" stroke-width="4" stroke-linecap="round" aria-hidden="true"><path d="M4 7h28M13 17h15M13 27h9"/><path d="M3 14l5 4-5 4z" fill="currentColor" stroke-width="2"/></svg><div><h1>Oitosete FlowText</h1><small>Remote Studio · Rede local</small></div></div>
<div id="pair"><span id="status" role="status">Desconectado</span><input id="pin" type="password" inputmode="numeric" maxlength="6" placeholder="PIN de 6 dígitos" aria-label="PIN"><button id="connect" class="primary">Conectar</button><button id="disconnect">Sair</button></div>
</header>
<main><section>
<div class="row"><h2>Monitor do roteiro</h2><div class="row">
<button id="lock" aria-pressed="false" title="Bloquear cliques e rolagem no monitor" data-control>Bloquear</button>
<button id="focusMode" aria-pressed="false" title="Ocultar ou mostrar ajustes (F)">Modo foco</button>
<button id="editScript" data-control><svg aria-hidden="true" viewBox="0 0 24 24" stroke="currentColor" stroke-width="2" fill="none" stroke-linejoin="round" stroke-linecap="round"><path d="M14 5l5 5 M4 20l5-1L21 7l-5-5L4 14z"/></svg>Editar roteiro</button></div></div>
<p id="message" role="status"></p>
<div id="reader" tabindex="0" aria-label="Roteiro"></div>
<div id="progress"><span id="position">Sem roteiro</span><strong id="percent"></strong><span id="record"></span></div>
<input type="range" id="seek" min="0" max="0" value="0" aria-label="Posição no roteiro" data-control>
<div id="controls">
<button data-cmd="seek_word" data-value="0" data-control><svg aria-hidden="true" viewBox="0 0 24 24" stroke="currentColor" stroke-width="2" fill="none" stroke-linejoin="round" stroke-linecap="round"><path d="M5 5v14 M18 5l-9 7 9 7z"/></svg>Início</button>
<button data-cmd="seek_paragraph" data-value="-1" title="Parágrafo anterior (↑)" data-control><svg aria-hidden="true" viewBox="0 0 24 24" stroke="currentColor" stroke-width="2" fill="none" stroke-linejoin="round" stroke-linecap="round"><path d="M5 15l7-7 7 7"/></svg>Anterior</button>
<button id="play" class="primary" data-control>Iniciar</button>
<button data-cmd="seek_paragraph" data-value="1" title="Próximo parágrafo (↓)" data-control><svg aria-hidden="true" viewBox="0 0 24 24" stroke="currentColor" stroke-width="2" fill="none" stroke-linejoin="round" stroke-linecap="round"><path d="M5 9l7 7 7-7"/></svg>Próximo</button>
<button id="end" data-control><svg aria-hidden="true" viewBox="0 0 24 24" stroke="currentColor" stroke-width="2" fill="none" stroke-linejoin="round" stroke-linecap="round"><path d="M19 5v14 M6 5l9 7-9 7z"/></svg>Final</button>
<button data-cmd="undo_seek" title="Desfazer reposicionamento" data-control><svg aria-hidden="true" viewBox="0 0 24 24" stroke="currentColor" stroke-width="2" fill="none" stroke-linejoin="round" stroke-linecap="round"><path d="M9 5l-6 6 6 6 M4 11h10a6 6 0 0 1 6 6v2"/></svg>Desfazer</button>
</div>
<p class="muted" id="hint"></p>
<p class="muted">Espaço · Iniciar ou pausar　 ↑ ↓ · Parágrafos　 M · Marcar　 F · Foco</p>
<div id="scriptEditor" hidden><strong>Editor de roteiro</strong><p class="muted">Edite ou cole o texto. Para salvar, pause a leitura e encerre a gravação. Ao alterar o roteiro, o leitor retorna ao início; depois, selecione a palavra de retomada.</p><textarea id="scriptDraft" maxlength="100000" aria-label="Editar roteiro" spellcheck="true"></textarea><div id="editActions"><button id="saveScript" class="primary">Salvar no aparelho</button><button id="reloadScript">Recarregar do aparelho</button><button id="closeEditor">Cancelar</button></div><p id="editStatus" role="status"></p></div>
</section>
<aside>
<div class="row"><h2>Apresentador</h2></div>
<div id="voiceReady" class="muted" role="status" hidden></div>
<label class="row">Modo<select id="mode" data-control><option value="voice">Voz</option><option value="speed">Velocidade</option></select></label>
<div><label class="row" for="font">Fonte <output id="fontOut">36</output></label><div class="steps"><input type="range" id="font" min="12" max="200" value="36" data-control></div></div>
<div><label class="row" for="speed">Velocidade <output id="speedOut">40</output></label><div class="steps"><input type="range" id="speed" min="10" max="140" value="40" data-control></div></div>
<label><input type="checkbox" id="mirror" data-control> Espelhar no apresentador</label>
<hr>
<div class="row"><h2>Marcadores</h2><button id="mark" data-control>+ Marcar</button></div>
<div id="marks"></div>
<hr>
<button id="rec" data-control>Iniciar gravação</button>
<p class="muted" id="recHelp"></p>
<div id="route" class="muted" style="overflow-wrap:anywhere;user-select:all"></div>
<p class="muted">Use uma rede Wi-Fi confiável. A conexão local não é criptografada.</p>
</aside></main>
<script>
'use strict';
const $=id=>document.getElementById(id), reader=$('reader');let ws=null, paired=false, desired=false, pin='', retry=0, timer, heartbeat, seq=0, state={}, words=[], oldScript=null, oldIndex=-1, oldHighlight=-1, userScroll=false, scrollTimer, suppressUntil=0;
let editRevision=null,pendingEdit=null,editBase='',awaitingSave=false;
let clientId;try{clientId=sessionStorage.getItem('flowtext-id');}catch(e){}if(!clientId){clientId=Array.from(crypto.getRandomValues(new Uint8Array(20)),v=>v.toString(16).padStart(2,'0')).join('');try{sessionStorage.setItem('flowtext-id',clientId);}catch(e){}}
try{$('pin').value=sessionStorage.getItem('flowtext-pin')||'';}catch(e){}
let locked=false;
const marks=new Set();
function showMarks(){
  const box=$('marks');
  box.replaceChildren();
  $('mark').disabled=!paired||!words.length||marks.has(state.readingIndex||0);
  if(!marks.size){
    box.className='muted';
    box.textContent='Marque a palavra atual para voltar a ela nesta sessão.';
    return;
  }
  box.className='';
  for(const i of [...marks].sort((a,b)=>a-b)){
    const row=document.createElement('div'),go=document.createElement('button'),label=document.createElement('span'),remove=document.createElement('button');
    label.textContent=(i+1)+' · '+words.slice(i,i+5).map(w=>w.textContent).join(' ');
    go.append(label);go.title=label.textContent;go.disabled=!paired;
    go.onclick=()=>seek(i);
    remove.textContent='×';remove.setAttribute('aria-label','Remover marcador '+(i+1));
    remove.onclick=()=>{marks.delete(i);showMarks();};
    row.append(go,remove);box.append(row);
  }
  $('mark').disabled=!paired||!words.length||marks.has(state.readingIndex||0);
}
$('mark').onclick=()=>{
  const i=state.readingIndex||0;
  if(!paired||!words[i])return;
  marks.add(i);showMarks();
  if(document.body.classList.contains('focus'))$('message').textContent='Marcador salvo na palavra '+(i+1)+'.';
};
function follow(){
  clearTimeout(scrollTimer);userScroll=false;suppressUntil=Date.now()+450;
  center(oldHighlight>=0?oldHighlight:oldIndex);
}
function setLock(value){
  locked=value;
  reader.classList.toggle('locked',locked);
  $('lock').setAttribute('aria-pressed',String(locked));
  $('lock').textContent=locked?'Desbloquear':'Bloquear';
  $('lock').title=locked?'Liberar cliques e rolagem':'Bloquear cliques e rolagem no monitor';
  $('hint').textContent=locked?'Monitor bloqueado. Os botões e atalhos continuam ativos.':'Clique numa palavra ou role o monitor para reposicionar o apresentador.';
  $('seek').disabled=locked||!paired||!words.length;
  follow();
}
$('lock').onclick=()=>setLock(!locked);
$('focusMode').onclick=()=>{
  const focus=document.body.classList.toggle('focus');
  $('focusMode').setAttribute('aria-pressed',String(focus));
  $('focusMode').textContent=focus?'Sair do foco':'Modo foco';
  follow();
};
new ResizeObserver(()=>{if(paired&&words.length){suppressUntil=Date.now()+450;resizeText(state);follow();}}).observe(reader);
for(const key of ['font','speed']){
  const slider=$(key);
  for(const sign of [-1,1]){
    const button=document.createElement('button');
    button.textContent=sign<0?'−':'+';
    button.setAttribute('data-control','');
    button.setAttribute('aria-label',(sign<0?'Diminuir ':'Aumentar ')+(key==='font'?'fonte':'velocidade'));
    button.onclick=()=>{
      const prev=slider.value;
      if(sign<0)slider.stepDown();else slider.stepUp();
      if(prev!==slider.value){slider.oninput();slider.onchange();}
    };
    if(sign<0)slider.before(button);else slider.after(button);
  }
}
function updatePanel(){
  const voice=$('voiceReady');
  voice.hidden=!paired||state.scrollMode!=='voice';
  const detail=state.voiceListening?'Voz · Escutando':state.voicePreparing?'Voz · Preparando…':state.voicePrepared?'Voz · Motor pronto':'Voz · Em espera';
  if(voice.textContent!==detail)voice.textContent=detail;
  document.body.classList.toggle('online',paired||desired);
  $('percent').textContent=paired&&words.length?Math.min(100,Math.round(((state.readingIndex||0)+1)*100/words.length))+'%':'';
  $('mark').disabled=!paired||!words.length||marks.has(state.readingIndex||0);
  $('seek').disabled=locked||!paired||!words.length;
  $('recHelp').textContent=!paired?'Conecte o aparelho para controlar a gravação.':state.recording?'Gravação em andamento.':state.mode!=='camera'?'Ative o modo câmera no aparelho.':!state.allowRemoteRecording?'Autorize a gravação remota no aparelho.':'Gravação remota autorizada.';
  $('play').classList.toggle('running',!!state.playing);
  $('rec').classList.toggle('running',!!state.recording);
  if(!state.script){$('play').textContent='Iniciar';$('seek').value=0;}
  if(!paired){$('record').textContent='';$('rec').textContent='Iniciar gravação';}
  if($('marks').dataset.online!==String(paired)){
    $('marks').dataset.online=String(paired);showMarks();
  }
}
setLock(false);

function status(s){if(!paired){clearTimeout(scrollTimer);userScroll=false;}$('status').textContent=s;document.querySelectorAll('[data-control]').forEach(x=>x.disabled=!paired);if(paired){$('rec').disabled=state.mode!=='camera'||(!state.recording&&!state.allowRemoteRecording);$('mode').disabled=!!state.recording;}updatePanel();syncEditor();}
function send(type,value){if(!paired||!ws||ws.readyState!==1)return null;const id=++seq;try{ws.send(JSON.stringify({v:1,id,type,value}));return id;}catch(e){lost(ws);return null;}}
function disconnect(clear=true){if(clear&&editorOpen()&&$('scriptDraft').value!==editBase&&!confirm('Descartar o rascunho não salvo?'))return; if(clear)closeEditor();desired=false;paired=false;clearTimeout(watchdog);clearTimeout(probeTimer);probeTimer=null;
session=direct=local=route='';$('route').textContent='';
try{sessionStorage.removeItem('flowtext-session');sessionStorage.removeItem('flowtext-pin');}catch(_){}
clearTimeout(timer);clearInterval(heartbeat);let old=ws;ws=null;if(old)old.close();if(clear){$('pin').value='';try{sessionStorage.removeItem('flowtext-pin');}catch(e){}reader.replaceChildren();words=[];oldScript=null;oldIndex=oldHighlight=-1;state={};marks.clear();showMarks();setLock(false);$('message').textContent='';$('position').textContent='Sem roteiro';}status('Desconectado');}
let session='',direct='',local='',route='',probeTimer,watchdog;
function addresses(m){
  const ip=String(m.ip||'');
  const suffix=location.port?':'+location.port:'';
  if(/^(?:\d{1,3}\.){3}\d{1,3}$/.test(ip)&&ip.split('.').every(n=>+n<=255)){
    direct=ip+suffix;
    $('route').textContent='Acesso por IP: http://'+direct+'/';
  }
  local=/^[a-z0-9-]+\.local$/i.test(m.name||'')?m.name+suffix:'';
}
function lost(sock){
  if(sock!==ws)return;
  clearTimeout(watchdog);clearTimeout(probeTimer);probeTimer=null;clearInterval(heartbeat);
  ws=null;paired=false;
  if(sock)try{sock.close();}catch(_){}
  if(!desired)return;
  if(pendingEdit!==null){pendingEdit=null;awaitingSave=true;}
  clearTimeout(timer);
  status('Reconectando…');
  route=route===direct?(local||location.host):(direct||location.host);
  timer=setTimeout(open,Math.min(8000,600*2**Math.min(retry++,4)));
}
function probe(){
  const sock=ws;
  if(!desired)return;
  if(!sock){clearTimeout(timer);open();return;}
  if(!paired||probeTimer)return;
  try{
    sock.send(JSON.stringify({v:1,type:'ping'}));
    probeTimer=setTimeout(()=>lost(sock),12000);
  }catch(_){lost(sock);}
}
function open(){
  if(!desired||ws)return;
  clearTimeout(timer);
  status(retry?'Reconectando…':'Conectando…');
  route=route||location.host;
  let sock;
  try{sock=new WebSocket('ws://'+route+'/remote?studio=2');}
  catch(_){lost(null);return;}
  ws=sock;
  watchdog=setTimeout(()=>lost(sock),7000);
  let candidate='',accepted=false;
  sock.onmessage=e=>{
    if(ws!==sock)return;
    let m;try{m=JSON.parse(e.data);}catch(_){return;}
    if(m.type==='hello'&&!candidate){
      if(!/^[A-Za-z0-9_-]{24}$/.test(m.session||'')||(session&&session!==m.session)){
        if(route!==location.host){lost(sock);return;}
        disconnect(false);
        $('message').textContent='A sessão mudou. Confira o endereço e informe o PIN atual.';
        return;
      }
      candidate=m.session;
      try{sock.send(JSON.stringify({v:1,type:'pair',pin,clientId}));}catch(_){lost(sock);}
    }else if(m.type==='paired'&&candidate){
      accepted=true;
      session=candidate;addresses(m);
      try{sessionStorage.setItem('flowtext-session',session);sessionStorage.setItem('flowtext-pin',pin);}catch(_){}
    }else if(m.type==='pong'&&paired){
      clearTimeout(probeTimer);probeTimer=null;addresses(m);
    }else if(m.type==='pair_denied'){
      disconnect(false);$('message').textContent=m.message||'PIN recusado';
    }else if(m.type==='busy'){
      disconnect(false);$('message').textContent='Outro controle conectado. Libere-o antes de tentar novamente.';
    }else if(m.type==='state'&&accepted){
      if(!paired){
        clearTimeout(watchdog);paired=true;retry=0;
        heartbeat=setInterval(probe,6000);
      }
      render(m.state);
    }else if(m.type==='ack'){if(m.id===pendingEdit){pendingEdit=null;awaitingSave=false;if(m.ok){closeEditor();$('message').textContent='Roteiro salvo no aparelho.';syncEditor();}else{$('message').textContent=m.message||'Não foi possível salvar';syncEditor();}}else if(!m.ok){$('message').textContent=m.message||'Comando recusado';}}
  };
  sock.onclose=()=>lost(sock);
  sock.onerror=()=>lost(sock);
}
function connect(saved=''){pin=$('pin').value.trim();if(!/^\d{6}$/.test(pin)){$('message').textContent='Informe o PIN de seis dígitos.';return;}disconnect(false);desired=true;retry=0;$('message').textContent='';session=typeof saved==='string'?saved:'';open();}
$('connect').onclick=connect;$('disconnect').onclick=()=>disconnect();$('pin').onkeydown=e=>{if(e.key==='Enter')connect();};document.addEventListener('visibilitychange',()=>{if(!document.hidden)probe();});window.addEventListener('online',probe);window.addEventListener('pageshow',probe);
function editorOpen(){return !$('scriptEditor').hidden;}
function closeEditor(){$('scriptEditor').hidden=true;$('scriptDraft').value='';editRevision=null;editBase='';pendingEdit=null;awaitingSave=false;}
function loadEditor(){editRevision=state.scriptRevision;editBase=state.script||'';$('scriptDraft').value=editBase;pendingEdit=null;awaitingSave=false;syncEditor();}
function syncEditor(){
  $('editScript').disabled=!paired||!Number.isInteger(state.scriptRevision)||editorOpen();
  if(!editorOpen())return;
  const draft=$('scriptDraft').value, busy=pendingEdit!==null, ready=paired&&Number.isInteger(state.scriptRevision);
  if(awaitingSave&&ready&&state.script===draft&&state.scriptEditable){closeEditor();$('message').textContent='Roteiro salvo no aparelho.';syncEditor();return;}
  if(awaitingSave&&ready&&state.scriptEditable)awaitingSave=false;
  const conflict=ready&&(state.scriptRevision!==editRevision||state.script!==editBase);
  $('scriptDraft').disabled=busy;
  $('saveScript').disabled=!ready||busy||awaitingSave||conflict||!state.scriptEditable||!draft.trim()||draft.length>100000||draft===editBase;
  $('reloadScript').disabled=!ready||busy;
  $('closeEditor').disabled=busy;
  $('editStatus').textContent=busy?'Salvando no aparelho…':!ready?'Sem conexão. Seu rascunho foi mantido.':awaitingSave?'Verificando o salvamento…':conflict?'O roteiro no aparelho mudou. Copie seu rascunho antes de recarregar.':!state.scriptEditable?'Pause a leitura e encerre a gravação para salvar.':draft.length.toLocaleString('pt-BR')+' / 100.000 caracteres';
}
$('editScript').onclick=()=>{$('scriptEditor').hidden=false;loadEditor();$('scriptDraft').focus();};
$('scriptDraft').oninput=syncEditor;
$('reloadScript').onclick=()=>{if($('scriptDraft').value===editBase||confirm('Substituir o rascunho pela versão do aparelho?'))loadEditor();};
$('closeEditor').onclick=()=>{if($('scriptDraft').value===editBase||confirm('Descartar alterações não salvas?')){closeEditor();syncEditor();}};
$('saveScript').onclick=()=>{if($('saveScript').disabled)return;pendingEdit=send('set_script',{revision:editRevision,text:$('scriptDraft').value});syncEditor();};
function center(i){if(!words[i])return;suppressUntil=Date.now()+400;const r=reader.getBoundingClientRect(),w=words[i].getBoundingClientRect();reader.scrollTop+=w.top-r.top-reader.clientHeight*.36;}
function resizeText(s){const size=Math.max(12,Math.min(120,(s.fontSize||36)*reader.clientWidth/Math.max(s.viewportWidth||320,320)))+'px';if(reader.style.fontSize!==size){suppressUntil=Date.now()+400;reader.style.fontSize=size;if(!userScroll)center(oldHighlight>=0?oldHighlight:oldIndex);}}
function render(s){state=s;const script=s.script||'';if(script!==oldScript){clearTimeout(scrollTimer);userScroll=false;suppressUntil=Date.now()+450;marks.clear();showMarks();oldScript=script;oldIndex=oldHighlight=-1;words=[];reader.replaceChildren();let at=0;for(const [start,end] of s.wordOffsets||[]){reader.append(document.createTextNode(script.slice(at,start)));const span=document.createElement('span');span.textContent=script.slice(start,end);span.dataset.index=words.length;words.push(span);reader.append(span);at=end;}reader.append(document.createTextNode(script.slice(at)));}
const i=Math.max(0,s.readingIndex||0),h=s.highlightIndex??-1;if(oldIndex!==i||oldHighlight!==h){words[oldIndex]?.classList.remove('target');words[oldHighlight]?.classList.remove('active');if(oldHighlight!==h){for(let j=Math.max(0,Math.min(oldHighlight,h));j<=Math.max(oldHighlight,h)&&j<words.length;j++)words[j].classList.toggle('read',j<h);}words[i]?.classList.add('target');words[h]?.classList.add('active');oldIndex=i;oldHighlight=h;if(!userScroll)center(h>=0?h:i);}
$('position').textContent=words.length?`${Math.min(i+1,words.length)} / ${words.length} palavras`:'Sem roteiro';$('seek').max=Math.max(0,words.length-1);if(document.activeElement!==$('seek'))$('seek').value=i;$('play').textContent=s.playing?'Pausar':'Iniciar';$('record').textContent=s.recording?'● Gravando':'';$('rec').textContent=s.recording?'Encerrar gravação':'Iniciar gravação';$('mode').value=s.scrollMode||'voice';$('mirror').checked=!!s.mirror;for(const k of ['font','speed']){let v=k==='font'?s.fontSize:s.speed;if(document.activeElement!==$(k))$(k).value=v;$(k+'Out').textContent=Math.round(v||0);}resizeText(s);status('Conectado');document.querySelector('[data-cmd="undo_seek"]').disabled=!s.undoAvailable;}
function seek(i){if(!paired||!words[i])return;userScroll=false;clearTimeout(scrollTimer);send('seek_word',i);center(i);}
reader.addEventListener('click',e=>{if(!locked&&e.target.dataset.index!==undefined)seek(Number(e.target.dataset.index));});function markScroll(){if(locked||!paired)return;userScroll=true;clearTimeout(scrollTimer);scrollTimer=setTimeout(()=>{const r=reader.getBoundingClientRect(),y=r.top+r.height*.36;let best=-1,dist=Infinity;for(let i=0;i<words.length;i++){let w=words[i].getBoundingClientRect();let d=Math.abs(w.top-y);if(d<dist){dist=d;best=i;}}if(best>=0)seek(best);else userScroll=false;},250);}
reader.addEventListener('pointerdown',e=>{if(e.target===reader&&!locked&&paired&&e.offsetX>=reader.clientWidth){suppressUntil=0;markScroll();}});
reader.addEventListener('wheel',()=>{suppressUntil=0;markScroll();},{passive:true});reader.addEventListener('touchmove',()=>{suppressUntil=0;markScroll();},{passive:true});reader.addEventListener('scroll',()=>{if(userScroll&&Date.now()>suppressUntil)markScroll();},{passive:true});
$('seek').oninput=()=>{userScroll=true;center(Number($('seek').value));};$('seek').onchange=()=>seek(Number($('seek').value));$('play').onclick=()=>send(state.playing?'pause':'play');$('end').onclick=()=>seek(words.length-1);$('mirror').onchange=()=>send('set_mirror',$('mirror').checked);$('mode').onchange=()=>send('set_scroll_mode',$('mode').value);$('rec').onclick=()=>send(state.recording?'record_stop':'record_start');for(const k of ['font','speed']){$(k).oninput=()=>$(k+'Out').textContent=$(k).value;$(k).onchange=()=>send(k==='font'?'set_font_size':'set_speed',Number($(k).value));}document.querySelectorAll('[data-cmd]').forEach(b=>b.onclick=()=>send(b.dataset.cmd,b.dataset.value===undefined?undefined:Number(b.dataset.value)));document.addEventListener('keydown',e=>{if(e.altKey||e.metaKey||e.ctrlKey||e.repeat||e.isComposing)return;
if(['INPUT','SELECT','TEXTAREA'].includes(e.target.tagName))return;
if(e.key.toLowerCase()==='f'){$('focusMode').click();return;}
if(!paired)return;
if(e.key.toLowerCase()==='m'){$('mark').click();return;}
if(e.target.tagName==='BUTTON'&&e.key===' ')return;if(locked&&e.target===reader&&['PageUp','PageDown','Home','End'].includes(e.key)){e.preventDefault();return;}if(e.key===' '){e.preventDefault();$('play').click();}else if(e.key==='ArrowUp'||e.key==='ArrowDown'){e.preventDefault();send('seek_paragraph',e.key==='ArrowUp'?-1:1);}});status('Desconectado');try{const saved=sessionStorage.getItem('flowtext-session');if(saved&&/^\d{6}$/.test($('pin').value))connect(saved);}catch(_){}
</script></body></html>
''';
