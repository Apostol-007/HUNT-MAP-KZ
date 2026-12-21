"use strict";
// Подписка PRO: переключатель платного режима и PRO-коды для планшета и сайта.
(()=>{
const el=id=>document.getElementById(id);
const date=t=>t?new Date(t*1000).toLocaleDateString("ru-RU"):"—";
async function call(path,options={}){
 const r=await fetch("/ops/v2/pro"+path,{cache:"no-store",signal:AbortSignal.timeout(12000),...options,headers:{"Content-Type":"application/json","X-Qaz-Action":"pro",...(options.headers||{})}});
 if(!r.ok){let m="HTTP "+r.status;try{m=(await r.json()).detail||m}catch{}throw Error(typeof m==="string"?m:"Ошибка запроса")}
 return r.json();
}
function cell(row,text,cls){const td=document.createElement("td");td.textContent=text;if(cls)td.className=cls;row.append(td);return td}
function render(data){
 const paid=data.paid;
 el("proMode").checked=paid;
 el("proModeText").textContent=paid?"Платный режим ВКЛЮЧЁН: спутник, топография, загрузка новых карт и «Полевой компьютер» доступны только с PRO.":"Платный режим ВЫКЛЮЧЕН: все PRO-функции бесплатны на iPhone, планшете и сайте.";
 el("proModeText").className=paid?"pill ok":"pill";
 el("proChanged").textContent=data.changed_at?"Изменено "+new Date(data.changed_at*1000).toLocaleString("ru-RU")+" · "+(data.changed_by||""):"Ещё не менялось";
 const body=el("proCodes");body.replaceChildren();
 if(!data.codes.length){const tr=document.createElement("tr");cell(tr,"Кодов пока нет").colSpan=6;body.append(tr)}
 for(const c of data.codes){
  const tr=document.createElement("tr");
  cell(tr,c.label);cell(tr,"…"+c.hint);cell(tr,c.used+" из "+c.max_devices);
  cell(tr,c.expires_at?"до "+date(c.expires_at):"бессрочно");
  cell(tr,c.revoked?"отозван":c.active?"действует":"истёк",c.active?"ok":"");
  const td=cell(tr,"");
  if(!c.revoked){const b=document.createElement("button");b.type="button";b.textContent="Отозвать";b.onclick=()=>revoke(c);td.append(b)}
  body.append(tr);
 }
}
async function load(){try{el("proStatus").textContent="Загрузка…";render(await call(""));el("proStatus").textContent=""}catch(e){el("proStatus").textContent=e.message}}
async function setMode(){
 const want=el("proMode").checked;
 const text=want?"Включить платный режим? Пользователи без PRO потеряют спутник, топографию и загрузку новых карт. Уже скачанные карты останутся.":"Выключить платный режим? Все PRO-функции станут бесплатными для всех.";
 if(!confirm(text)){el("proMode").checked=!want;return}
 try{await call("/mode",{method:"PUT",body:JSON.stringify({paid:want})});await load()}catch(e){el("proStatus").textContent=e.message;el("proMode").checked=!want}
}
async function create(e){
 e.preventDefault();
 const days=Number(el("proDays").value)||null,label=el("proLabel").value.trim();
 if(!label)return;
 try{
  const r=await call("/codes",{method:"POST",body:JSON.stringify({label,days,max_devices:Number(el("proDevices").value)||1})});
  el("proNewCode").hidden=false;el("proNewValue").textContent=r.code;el("proLabel").value="";
  await load();
 }catch(err){el("proStatus").textContent=err.message}
}
async function revoke(c){
 if(!confirm("Отозвать код «"+c.label+"»? PRO на его устройствах выключится при следующей проверке."))return;
 try{await call("/codes/"+c.id+"/revoke",{method:"POST"});await load()}catch(e){el("proStatus").textContent=e.message}
}
el("proMode").onchange=setMode;el("proForm").onsubmit=create;el("proRefresh").onclick=load;
el("proCopy").onclick=async()=>{try{await navigator.clipboard.writeText(el("proNewValue").textContent);el("proCopy").textContent="Скопировано"}catch{el("proCopy").textContent="Выделите и скопируйте"}};
document.querySelector('[data-page="pro"]').addEventListener("click",load);
})();
