"use strict";
(()=>{
const el=id=>document.getElementById(id);
let map, layer, devices=[], busy=false, configured=false;
function init(){
 if(map){map.invalidateSize();return true}
 if(typeof L==="undefined"){el("monitorStatus").textContent="Картографическая библиотека недоступна";return false}
 map=L.map("monitorMap").fitBounds([[40,46],[56,88]]);
 L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png",{maxZoom:18,attribution:"© OpenStreetMap contributors"}).addTo(map);
 layer=L.layerGroup().addTo(map);return true;
}
function render(){
 if(!layer)return;
 layer.clearLayers();const list=el("monitorDevices");list.replaceChildren();
 for(const d of devices){
  const name=d.alias||d.label;
  if(!el(d.status==="online"?"monitorOnline":d.status==="waiting"?"monitorWaiting":"monitorOffline").checked||!(name+" "+d.label).toLowerCase().includes(el("monitorSearch").value.toLowerCase()))continue;
  const color=d.status==="online"?"#25bd82":"#9099a3", p=[d.lat,d.lon];
  const detail=document.createElement("span");detail.textContent=name+" · "+d.label+" · "+(d.status==="waiting"?"Ожидает GPS":(d.status==="online"?"Онлайн":"Офлайн")+" · ±"+Math.round(d.accuracy)+" м · "+new Date(d.measured_at*1000).toLocaleString("ru-RU"));
  if(d.status!=="waiting") L.circleMarker(p,{radius:8,color,fillColor:color,fillOpacity:.9}).addTo(layer).bindPopup(detail);
  const row=document.createElement("div"),button=document.createElement("button"),rename=document.createElement("button");
  button.textContent=detail.textContent;button.disabled=d.status==="waiting";button.onclick=()=>map.setView(p,13);
  rename.textContent="Подписать";rename.onclick=async()=>{const value=prompt("Имя пользователя (пустое — имя устройства)",d.alias||"");if(value===null)return;try{await api("monitoring/devices/"+encodeURIComponent(d.id)+"/alias",{method:"PUT",headers:{"Content-Type":"application/json","X-Qaz-Action":"monitoring"},body:JSON.stringify({name:value.trim().slice(0,80)})});await refresh()}catch(e){notify(e.message)}};
  row.append(button,rename);list.append(row);
 }
 el("monitorStatus").textContent=configured? "Онлайн: "+devices.filter(d=>d.status==="online").length+" · Офлайн: "+devices.filter(d=>d.status==="offline").length+" · Ожидают GPS: "+devices.filter(d=>d.status==="waiting").length+" · "+new Date().toLocaleTimeString("ru-RU"):"Приём телеметрии ещё не настроен";
}
function clear(){devices=[];layer?.clearLayers();el("monitorDevices").replaceChildren()}
async function refresh(){
 if(busy||document.hidden||el("monitoring").hidden||!init())return;
 busy=true;
 try{const d=await api("monitoring/devices");devices=d.devices;configured=d.configured;if(!el("monitoring").hidden&&!document.hidden)render();else clear()}
 catch(e){clear();el("monitorStatus").textContent="Нет данных: "+e.message}
 finally{busy=false}
}
el("monitorReset").onclick=()=>map?.fitBounds([[40,46],[56,88]]);
for(const id of ["monitorOnline","monitorOffline","monitorWaiting","monitorSearch"])el(id).oninput=render;
document.querySelectorAll("[data-page]").forEach(b=>b.addEventListener("click",()=>{if(b.dataset.page==="monitoring")refresh();else clear()}));
document.addEventListener("visibilitychange",()=>{if(document.hidden)clear();else refresh()});
setInterval(refresh,5000);
})();
