"use strict";
(()=>{
const root=$("astroPanel"),core=window.qazAstro,zone="Asia/Almaty";
let selected=null,picking=false;
const dateFmt=new Intl.DateTimeFormat("en-CA",{timeZone:zone,year:"numeric",month:"2-digit",day:"2-digit"});
const time=t=>t===null?"—":new Date(t).toLocaleTimeString("ru-RU",{timeZone:zone,hour:"2-digit",minute:"2-digit"});
function today(){const p=dateFmt.formatToParts(new Date()),get=k=>p.find(x=>x.type===k).value;return get("year")+"-"+get("month")+"-"+get("day")}
$("astroDate").value=today();
function render(){if(!selected||!valid(selected))return;const date=$("astroDate").value;const start=Date.parse(date+"T00:00:00+05:00");if(!Number.isFinite(start))return;const e=core.events(start,start+86400000,selected),p=core.position(Date.now(),selected),m=core.position(Date.now(),selected,true);$("astroLocation").textContent=selected[1].toFixed(4)+", "+selected[0].toFixed(4)+" · UTC+5";for(const id of ["sunrise","sunset","dawn","dusk","moonrise","moonset"])$("astro-"+id).textContent=time(e[id]);$("astroDay").textContent=Math.floor(e.daylight/3600000)+" ч "+Math.floor(e.daylight/60000%60)+" мин";$("astroPhase").textContent=e.phase+" · "+Math.round(e.illumination*100)+"%";$("astroSunNow").textContent=Math.round(p.az)+"° / "+Math.round(p.alt)+"°";$("astroMoonNow").textContent=Math.round(m.az)+"° / "+Math.round(m.alt)+"°";$("astroMoonLight").style.width=Math.round(e.illumination*100)+"%"}
function open(){panel(false);for(const id of ["routePanel","weatherPanel","offlineCenter","fieldPro"])$(id).hidden=true;root.hidden=!root.hidden;if(!root.hidden){selected=selected||(map?.getCenter().toArray());render()}}
$("quickAstro").onclick=open;$("astroClose").onclick=()=>{root.hidden=true;picking=false};$("astroCenter").onclick=()=>{if(map){selected=map.getCenter().toArray();render()}};$("astroGPS").onclick=()=>{const f=lastRouteFix;if(f&&valid(f.xy)&&Number.isFinite(f.accuracy)&&f.accuracy<=100&&f.accuracy>=0&&Date.now()-f.at<30000&&f.at<=Date.now()+5000){selected=f.xy;render()}else $("astroLocation").textContent="Нет свежего GPS"};$("astroPick").onclick=()=>{picking=true;$("astroLocation").textContent="Выберите точку на карте"};$("astroDate").onchange=render;
for(const id of ["panelToggle","quickRoute","quickField","quickLayers","quickWeather","quickPro","quickOffline"])$(id).addEventListener("click",()=>{root.hidden=true;picking=false});
window.qazAstroUI={pick(p){if(!picking)return false;picking=false;selected=p;render();return true}};setInterval(()=>{if(!root.hidden)render()},60000);
})();
