"use strict";
// QAZ TRAIL PRO на сайте. Платный режим включает владелец в админке; пока он выключен, всё бесплатно.
// В платном режиме спутник, гибрид и загрузка карт для поездки требуют PRO-код.
(()=>{
const KEY="qaztrail.pro",DEVICE="qaztrail.device";
let state={paid:false,pro:true,until:null};
const stored=()=>{try{return JSON.parse(localStorage.getItem(KEY)||"null")||{}}catch{return {}}};
function device(){let d=localStorage.getItem(DEVICE);if(!/^[A-Za-z0-9_-]{8,64}$/.test(d||"")){d="web-"+crypto.getRandomValues(new Uint32Array(4)).join("").slice(0,24);localStorage.setItem(DEVICE,d)}return d}
// Offline: trust the last answer from the server.
try{const s=stored();if(typeof s.paid==="boolean")state={paid:s.paid,pro:!!s.pro,until:s.until||null}}catch{}
function save(){const s=stored();localStorage.setItem(KEY,JSON.stringify({...s,paid:state.paid,pro:state.pro,until:state.until}))}
async function refresh(){
  try{
    const s=stored(),h={};if(s.token)h["X-Qaz-Pro"]=s.token;
    const r=await fetch("/v1/pro/status?device="+encodeURIComponent(device()),{cache:"no-store",headers:h});if(!r.ok)return;
    const d=await r.json();if(typeof d.paid!=="boolean")return;
    state={paid:d.paid,pro:!!d.pro,until:d.until||null};save();apply();
  }catch{}
}
const has=()=>!state.paid||state.pro;
function apply(){
  const badge=document.getElementById("proBadge");
  if(badge){badge.hidden=!state.paid;badge.textContent=state.pro?"PRO ✓":"PRO";badge.setAttribute("aria-label",state.pro?"QAZ TRAIL PRO активен":"Подключить QAZ TRAIL PRO")}
  for(const b of document.querySelectorAll('[data-base="satellite"],[data-base="hybrid"],#satellite,#hybrid,#offlineSave,#expSave,#regionDownload'))b.classList.toggle("pro-locked",!has());
  // A saved satellite view must not stay open once PRO is gone.
  if(!has()&&typeof mode!=="undefined"&&mode!=="standard"&&typeof setMode==="function"){if(typeof loaded!=="undefined"&&loaded&&!styleSwitch)setMode("standard");else setTimeout(apply,500)}
}
function dialog(){
  let d=document.getElementById("proDialog");
  if(!d){
    d=document.createElement("dialog");d.id="proDialog";d.className="pro-dialog";
    d.innerHTML='<form method="dialog"><h2>QAZ TRAIL PRO</h2><p id="proText"></p><label>PRO-код<input id="proCode" autocomplete="off" maxlength="40" placeholder="XXXX-XXXX-XXXX"></label><p id="proMsg" role="status"></p><div class="actions"><button type="button" id="proActivate">Активировать</button><button value="close">Закрыть</button></div></form>';
    document.body.append(d);
    d.querySelector("#proActivate").onclick=activate;
  }
  d.querySelector("#proText").textContent=state.pro?"PRO активен"+(state.until?" до "+new Date(state.until*1000).toLocaleDateString("ru-RU"):"")+".":"Спутник, гибрид и загрузка карт для поездки доступны с PRO. Обычная карта, маршруты, GPS, метки, треки, погода и угодья — бесплатно. Введите код, который вы получили.";
  d.querySelector("#proMsg").textContent="";
  d.showModal?d.showModal():d.setAttribute("open","");
}
async function activate(){
  const msg=document.getElementById("proMsg"),code=document.getElementById("proCode").value.trim();
  if(code.length<4){msg.textContent="Введите код";return}
  msg.textContent="Проверка…";
  try{
    const r=await fetch("/v1/pro/activate",{method:"POST",cache:"no-store",headers:{"Content-Type":"application/json"},body:JSON.stringify({code,device:device(),platform:"web"})});
    const d=await r.json().catch(()=>({}));
    if(!r.ok){msg.textContent=typeof d.detail==="string"?d.detail:"Код не принят";return}
    localStorage.setItem(KEY,JSON.stringify({...stored(),token:d.token}));
    await refresh();msg.textContent=state.pro?"PRO активирован":"Код принят, но PRO не подтверждён";
    document.getElementById("proText").textContent="PRO активен.";
  }catch{msg.textContent="Нет связи с сервером"}
}
// Capture phase: runs before the map's own handlers.
document.addEventListener("click",e=>{
  const t=e.target.closest?.('[data-base="satellite"],[data-base="hybrid"],#satellite,#hybrid,#offlineSave,#expSave,#regionDownload');
  if(!t||has())return;e.preventDefault();e.stopImmediatePropagation();dialog();
},true);
const header=document.querySelector("header nav");
if(header){const b=document.createElement("button");b.type="button";b.id="proBadge";b.className="pro-badge";b.hidden=true;b.onclick=dialog;header.append(b)}
window.qazPro={has,state:()=>({...state}),open:dialog,refresh};
apply();refresh();
document.addEventListener("visibilitychange",()=>{if(!document.hidden)refresh()});
})();
