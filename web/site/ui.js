"use strict";
// QAZ TRAIL UI 8: состояние GPS одним значком и сворачиваемая панель на телефоне.
(()=>{
const hud=document.querySelector(".drive-hud"),status=document.getElementById("gpsStatus"),accuracy=document.getElementById("hudAccuracy");
if(!hud||!status)return;
function classify(){
  const text=(status.textContent||"").toLowerCase();
  const m=/(\d+(?:[.,]\d+)?)\s*м\b/.exec(status.textContent||"")||/(\d+(?:[.,]\d+)?)/.exec(accuracy?.textContent||"");
  let state="off";
  if(!/выключен|запрещ|недоступ|ошибк|ожидани|нет сигнала/.test(text)&&m){const v=parseFloat(m[1].replace(",","."));state=v<=25?"good":"rough"}
  if(hud.dataset.gps!==state)hud.dataset.gps=state;
}
const watch=new MutationObserver(classify);
watch.observe(status,{childList:true,characterData:true,subtree:true});
if(accuracy)watch.observe(accuracy,{childList:true,characterData:true,subtree:true});
classify();
const toggle=document.createElement("button");
toggle.type="button";toggle.className="hud-toggle";toggle.setAttribute("aria-expanded","false");toggle.setAttribute("aria-label","Показать данные GPS");
toggle.onclick=()=>{const open=hud.classList.toggle("hud-open");toggle.setAttribute("aria-expanded",String(open));toggle.setAttribute("aria-label",open?"Свернуть данные GPS":"Показать данные GPS")};
hud.prepend(toggle);
})();
