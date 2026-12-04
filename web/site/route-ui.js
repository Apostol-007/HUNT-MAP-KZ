"use strict";
(()=>{
let entries=[null,null],labels=["",""],pickIndex=null,seq=0;
const root=$("routePanel"),inputs=$("routeInputs"),results=$("routeResults");
function show(){panel(false);root.hidden=false;render()}
function close(){root.classList.remove("picking");root.hidden=true;pickIndex=null;if(tool==="route")setTool("route")}
function sync(){if(entries.filter(Boolean).length===stops.length&&entries.filter(Boolean).every((p,i)=>p===stops[i]))return;entries=stops.slice();while(entries.length<2)entries.push(null);labels=entries.map(p=>p?p[1].toFixed(5)+", "+p[0].toFixed(5):"");render()}
function commit(){stops=entries.filter(Boolean);drawStops();render()}
function choose(i,p,label){entries[i]=p;labels[i]=label;pickIndex=null;seq++;results.replaceChildren();if(tool==="route")setTool("route");commit();focus(p);calculate()}
function calculate(){if(entries.every(Boolean)&&entries.length>=2&&loaded)$("build").click()}
function render(){inputs.replaceChildren();entries.forEach((p,i)=>{const row=document.createElement("div"),dot=document.createElement("span"),input=document.createElement("input"),btn=document.createElement("button");row.className="route-input-row";dot.className="route-dot";dot.textContent=i===0?"A":i===entries.length-1?"B":String(i);input.value=labels[i]||"";input.placeholder=i===0?"Откуда":i===entries.length-1?"Куда":"Через";input.setAttribute("aria-label",input.placeholder);input.oninput=()=>{entries[i]=null;labels[i]=input.value;seq++;stops=entries.filter(Boolean);invalidateRoute();stopMarkers.forEach(m=>m.remove());stopMarkers=[]};input.onkeydown=e=>{if(e.key==="Enter"){e.preventDefault();search(i,input.value)}};let timer;input.addEventListener("input",()=>{clearTimeout(timer);timer=setTimeout(()=>{if(input.isConnected&&input.value===labels[i])search(i,input.value)},550)});btn.textContent="На карте";btn.onclick=()=>{pickIndex=i;if(tool!=="route")setTool("route");results.textContent="Выберите точку на карте";if(innerWidth<=740)root.classList.add("picking")};row.append(dot,input,btn);inputs.append(row)})}
async function search(i,q){q=q.trim();const token=++seq;results.replaceChildren();if(q.length<2)return;const match=q.match(/^(-?\d+(?:\.\d+)?)\s*[,; ]\s*(-?\d+(?:\.\d+)?)$/);if(match){const p=[Number(match[2]),Number(match[1])];if(valid(p))choose(i,p,q);return}results.textContent="Поиск…";try{const items=await searchAddresses(q);if(token!==seq)return;results.replaceChildren();for(const item of items){const p=[item.lon,item.lat];if(!valid(p))continue;const b=document.createElement("button");b.textContent=[item.name,item.address,item.house].filter(Boolean).join(" · ");b.onclick=()=>choose(i,p,b.textContent);results.append(b)}if(!results.children.length)results.textContent=navigator.onLine?"Ничего не найдено":"В сохранённых адресах не найдено"}catch{if(token===seq)results.textContent="Поиск недоступен. Выберите точку на карте."}}
window.qazRoute={sync,calculate,summary(t){const box=$("routeSummary");box.hidden=false;box.textContent=Math.round(t.summary.time/60)+" мин  ·  "+t.summary.length.toFixed(1)+" км"},pick(p){if(pickIndex===null)return false;const i=pickIndex;root.classList.remove("picking");choose(i,p,p[1].toFixed(5)+", "+p[0].toFixed(5));return true}};
$("quickRoute").onclick=show;$("routeClose").onclick=close;
$("panelToggle").addEventListener("click",()=>{if(!$("panel").hidden)close()});
$("quickLayers").addEventListener("click",close);$("quickField").addEventListener("click",close);
$("routeGPS").onclick=()=>{if(lastRouteFix&&Date.now()-lastRouteFix.at<30000&&lastRouteFix.accuracy<=100)choose(0,lastRouteFix.xy,"Моё местоположение");else if(navigator.geolocation)navigator.geolocation.getCurrentPosition(p=>{if(!valid([p.coords.longitude,p.coords.latitude]))return;choose(0,[p.coords.longitude,p.coords.latitude],"Моё местоположение")},()=>{results.textContent="GPS недоступен"},{enableHighAccuracy:true,timeout:12000});else results.textContent="GPS недоступен"};
$("routeSwap").onclick=()=>{entries.reverse();labels.reverse();commit();calculate()};
$("routeAdd").onclick=()=>{if(entries.length>=8)return;entries.splice(entries.length-1,0,null);labels.splice(labels.length-1,0,"");render();invalidateRoute()};
$("clearRoute").onclick=()=>{entries=[null,null];labels=["",""];pickIndex=null;results.replaceChildren();$("routeSummary").hidden=true;commit()};
document.querySelectorAll("[data-profile]").forEach(b=>b.onclick=()=>{$("profile").value=b.dataset.profile;for(const x of document.querySelectorAll("[data-profile]"))x.setAttribute("aria-pressed",String(x===b));invalidateRoute();calculate()});
const build=$("build").onclick;$("build").onclick=()=>{if(!entries.every(Boolean)){results.textContent="Укажите все точки маршрута";return}stops=entries.slice();return build()};
render();
})();
