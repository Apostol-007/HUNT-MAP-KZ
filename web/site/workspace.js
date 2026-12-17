"use strict";
(()=>{
const root=document.querySelector(".workspace"),rail=document.querySelector(".map-toolbar"),dock=$("inspectorDock"),panels=[...dock.querySelectorAll(":scope > aside")];
const links={quickRoute:"routePanel",quickMarks:"marksPanel",quickField:"panel",quickLayers:"panel",quickOffline:"offlineCenter",quickWeather:"weatherPanel",quickPro:"fieldPro",quickAstro:"astroPanel",quickLibrary:"libraryPanel",panelToggle:"panel"};
// Existing handlers remain authoritative. Enforce one visible inspector after they run.
function reconcile(preferred){const visible=panels.filter(p=>!p.hidden);if(visible.length>1){const keep=visible.includes(preferred)?preferred:visible.at(-1);for(const p of visible)if(p!==keep){const close=p.querySelector(".panel-head button");if(close)close.click();else p.hidden=true}}for(const [id,p] of Object.entries(links)){const b=$(id);b.dataset.open=String(!$(p).hidden)}dock.hidden=!panels.some(p=>!p.hidden);root.classList.toggle("dock-open",!dock.hidden)}
for(const [id,target] of Object.entries(links))$(id).addEventListener("click",()=>queueMicrotask(()=>reconcile($(target))));
const observer=new MutationObserver(records=>{const opened=records.filter(r=>!r.target.hidden).at(-1)?.target;reconcile(opened)});
for(const p of panels)observer.observe(p,{attributes:true,attributeFilter:["hidden"]});
const command=$("commandQuery"),results=$("commandResults");let token=0;
function hideResults(){token++;results.hidden=true;results.replaceChildren()}
$("commandSearch").onsubmit=async e=>{e.preventDefault();const q=command.value.trim(),id=++token;if(q.length<2)return;results.hidden=false;results.textContent="Поиск…";try{const match=q.match(/^(-?\d+(?:\.\d+)?)\s*[,; ]\s*(-?\d+(?:\.\d+)?)$/);let rows=match?[{lat:Number(match[1]),lon:Number(match[2]),name:q}]:await searchAddresses(q);if(id!==token)return;results.replaceChildren();for(const row of rows){const p=[row.lon,row.lat];if(!valid(p))continue;const b=document.createElement("button");b.type="button";b.textContent=[row.name,row.address,row.house].filter(Boolean).join(" · ")||q;b.onclick=()=>{hideResults();focus(p);window.qazPointMenu?.open(p,null,null)};results.append(b)}if(!results.children.length)results.textContent="Ничего не найдено"}catch(e){if(id===token)results.textContent=e.message}};
command.addEventListener("input",hideResults);
document.querySelectorAll("[data-base]").forEach(b=>b.onclick=()=>setMode(b.dataset.base));
function baseState(){document.querySelectorAll("[data-base]").forEach(b=>b.setAttribute("aria-pressed",String(b.dataset.base===mode)))}
new MutationObserver(baseState).observe($("standard"),{attributes:true,attributeFilter:["aria-pressed"]});baseState();
$("workspaceMode").onclick=()=>{const active=document.body.classList.toggle("focus-map");$("workspaceMode").setAttribute("aria-pressed",String(active));$("workspaceMode").textContent=active?"Вернуть инструменты":"На весь экран";hideResults();window.qazPointMenu?.close()};
document.addEventListener("keydown",e=>{if(e.key==="Escape"){hideResults();window.qazPointMenu?.close();if(document.body.classList.contains("focus-map"))$("workspaceMode").click()}});
function section(panelId,key){const p=$(panelId),buttons=[...p.querySelectorAll("[data-inspector-tab]")];if(!buttons.some(b=>b.dataset.inspectorTab===key))return;for(const b of buttons)b.setAttribute("aria-pressed",String(b.dataset.inspectorTab===key));for(const v of p.querySelectorAll("[data-inspector-section]"))v.hidden=v.dataset.inspectorSection!==key;p.scrollTop=0}
for(const p of panels)for(const b of p.querySelectorAll("[data-inspector-tab]"))b.onclick=()=>section(p.id,b.dataset.inspectorTab);
window.qazInspector={section};
$("markCreate").onclick=()=>{if(!map||!loaded)return;const c=map.getCenter();window.qazMarks.newAt([c.lng,c.lat])};
$("quickMarks").addEventListener("click",()=>{if(!$("marksPanel").hidden)section("marksPanel","list")});
$("quickOffline").addEventListener("click",()=>{if(!$("offlineCenter").hidden)section("offlineCenter","catalog")});
let frame=0;function resizeMap(){cancelAnimationFrame(frame);frame=requestAnimationFrame(()=>{if(map)map.resize()})}if(typeof ResizeObserver==="function")new ResizeObserver(resizeMap).observe($("map"));else{window.addEventListener("resize",resizeMap);new MutationObserver(resizeMap).observe(dock,{attributes:true,attributeFilter:["hidden"]});new MutationObserver(resizeMap).observe(document.body,{attributes:true,attributeFilter:["class"]})}
reconcile();
})();
