"use strict";
(()=>{
const el=id=>document.getElementById(id);
let map,layer,devices=[],busy=false,configured=false,selected=null,lastSuccess=0;
const markers=new Map(),rows=new Map();
function init(){
 if(map)return true;
 if(typeof L==="undefined"){el("monitorStatus").textContent="Картографическая библиотека недоступна";return false}
 map=L.map("monitorMap").fitBounds([[40,46],[56,88]]);
 L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png",{maxZoom:18,attribution:"© OpenStreetMap contributors"}).addTo(map);
 layer=L.layerGroup().addTo(map);L.control.scale({imperial:false}).addTo(map);return true;
}
function name(d){return d.alias||d.label}
function detail(d){return d.status==="waiting"?"Нет актуальной позиции":(d.status==="online"?"Онлайн":"Офлайн")+" · ±"+Math.round(d.accuracy)+" м · "+new Date(d.measured_at*1000).toLocaleString("ru-RU")}
function visible(d){return el(d.status==="online"?"monitorOnline":d.status==="waiting"?"monitorWaiting":"monitorOffline").checked&&(name(d)+" "+d.label+" "+d.id).toLowerCase().includes(el("monitorSearch").value.toLowerCase())}
function choose(d,focus=false){selected=d.id; if(focus&&d.status!=="waiting"){map.setView([d.lat,d.lon],Math.max(map.getZoom(),13));markers.get(d.id)?.openPopup()}updateSelection()}
function updateSelection(){
 const d=devices.find(x=>x.id===selected&&visible(x));const panel=el("monitorDetail");
 panel.hidden=!d;
 if(!d){selected=null;return}
 el("monitorName").textContent=name(d);el("monitorDeviceInfo").textContent=d.label+" · "+detail(d);
 el("monitorCoords").textContent=d.status==="waiting"?"Координаты недоступны":d.lat.toFixed(6)+", "+d.lon.toFixed(6);
 el("monitorFollow").disabled=d.status==="waiting";
 for(const [id,row] of rows)row.root.classList.toggle("selected",id===selected);
}
function render(){
 if(!layer)return;
 const shown=devices.filter(visible),ids=new Set(shown.map(d=>d.id)),list=el("monitorDevices");
 for(const [id,m] of markers)if(!ids.has(id)||shown.find(d=>d.id===id)?.status==="waiting"){layer.removeLayer(m);markers.delete(id)}
 for(const [id,row] of rows)if(!ids.has(id)){row.root.remove();rows.delete(id)}
 for(const d of shown){
  if(d.status!=="waiting"){
   const color=d.status==="online"?"#25bd82":"#9099a3",p=[d.lat,d.lon];
   let m=markers.get(d.id);
   if(!m){const text=document.createElement("span");m=L.circleMarker(p,{radius:8,color,fillColor:color,fillOpacity:.9}).addTo(layer).bindPopup(text);m.on("click",()=>{const current=devices.find(x=>x.id===d.id);if(current)choose(current)});markers.set(d.id,m)}
   m.setLatLng(p).setStyle({color,fillColor:color});m.getPopup().getContent().textContent=name(d)+" · "+detail(d);
  }
  let row=rows.get(d.id);
  if(!row){const root=document.createElement("div"),button=document.createElement("button"),sub=document.createElement("small");root.className="monitor-row";button.className="monitor-select";button.append(sub);root.append(button);list.append(root);row={root,button,sub};rows.set(d.id,row)}
  row.button.replaceChildren(document.createTextNode(name(d)),row.sub);row.sub.textContent=detail(d);row.button.onclick=()=>choose(d,true);
 }
 updateSelection();
 const counts=["online","offline","waiting"].map(s=>devices.filter(d=>d.status===s).length);
 el("monitorStatus").textContent=configured?"Онлайн: "+counts[0]+" · Офлайн: "+counts[1]+" · Без GPS: "+counts[2]+" · "+new Date(lastSuccess).toLocaleTimeString("ru-RU"):"Устройств пока нет";
}
function clear(){devices=[];layer?.clearLayers();markers.clear();rows.clear();el("monitorDevices").replaceChildren();el("monitorDetail").hidden=true;selected=null}
async function refresh(){
 if(busy||document.hidden||el("monitoring").hidden||!init())return;
 busy=true;
 try{const d=await api("monitoring/devices");devices=d.devices;configured=d.configured;lastSuccess=Date.now();if(!el("monitoring").hidden&&!document.hidden)render();else clear()}
 catch(e){clear();el("monitorStatus").textContent="Нет данных: "+e.message}
 finally{busy=false}
}
el("monitorRename").onclick=async()=>{const d=devices.find(x=>x.id===selected);if(!d)return;const value=prompt("Имя пользователя (пустое — имя устройства)",d.alias||"");if(value===null)return;try{const result=await api("monitoring/devices/"+encodeURIComponent(d.id)+"/alias",{method:"PUT",headers:{"Content-Type":"application/json","X-Qaz-Action":"monitoring"},body:JSON.stringify({name:value.trim().slice(0,80)})});d.alias=result.alias;render();refresh()}catch(e){notify(e.message)}};
el("monitorFollow").onclick=()=>{const d=devices.find(x=>x.id===selected);if(d)choose(d,true)};
el("monitorReset").onclick=()=>map?.fitBounds([[40,46],[56,88]]);
el("monitorRefresh").onclick=refresh;
for(const id of ["monitorOnline","monitorOffline","monitorWaiting","monitorSearch"])el(id).oninput=render;
document.querySelectorAll("[data-page]").forEach(b=>b.addEventListener("click",()=>{if(b.dataset.page==="monitoring"){if(init())map.invalidateSize();refresh()}else clear()}));
document.addEventListener("visibilitychange",()=>{if(document.hidden)clear();else refresh()});
setInterval(refresh,5000);
})();
