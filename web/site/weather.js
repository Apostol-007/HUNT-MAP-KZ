"use strict";
(()=>{
const key="qaz.weather.v1",gridKey="qaz.weather.grid.v1",root=$("weatherPanel");
const fields="temperature_2m,apparent_temperature,relative_humidity_2m,dew_point_2m,wind_speed_10m,wind_direction_10m,wind_gusts_10m,pressure_msl,surface_pressure,precipitation,precipitation_probability,cloud_cover,visibility,weather_code,is_day";
let point=null,grid=null,picking=false,seq=0,gseq=0,layer="none",markers=[],cached=false,selected=null;
function read(k){try{return JSON.parse(localStorage.getItem(k)||"null")}catch{return null}}
function write(k,v){try{localStorage.setItem(k,JSON.stringify(v));return true}catch{return false}}
point=read(key);grid=read(gridKey);
const num=(v,d=0)=>Number.isFinite(v)?v.toFixed(d):"—";
const dir=v=>Number.isFinite(v)?["С","СВ","В","ЮВ","Ю","ЮЗ","З","СЗ"][Math.round(((v%360+360)%360)/45)%8]+" "+Math.round(v)+"°":"—";
const time=v=>new Date(v).toLocaleString("ru-RU",{day:"numeric",month:"short",hour:"2-digit",minute:"2-digit"});
function timestamp(s){return typeof s==="string"?Date.parse(s.endsWith("Z")?s:s+"Z"):NaN}
let relativeData=null;
function relative(){const f=lastRouteFix,d=relativeData,api=window.qazAstro;$("wxRelative").textContent="Курс GPS неизвестен";$("wxDownwind").textContent=d&&Number.isFinite(d.from)?"Поток воздуха к "+dir((d.from+180)%360):"";if(!d||!api||!f||!valid(f.xy)||distance(f.xy,d.xy)>10000||Date.now()-f.at>30000||!Number.isFinite(f.heading)||!Number.isFinite(f.speed)||f.speed<=2||!Number.isFinite(f.accuracy)||f.accuracy>50||Date.now()<d.hour||Date.now()>=d.hour+3600000)return;const q=api.relativeWind(d.from,d.speed,f.heading);if(q)$("wxRelative").textContent=(q.head>=0?"Встречный ":"Попутный ")+Math.abs(q.head).toFixed(1)+" · боковой "+Math.abs(q.cross).toFixed(1)+" км/ч "+(q.cross>=0?"справа":"слева")}
function clearPoint(){relativeData=null;relative();window.qazWeatherMotion?.setScene(null);$("wxSceneName").textContent="Нет данных";$("wxDays").replaceChildren();for(const id of ["wxLocation","wxTemp","wxFeels","wxWind","wxDir","wxGust","wxPressure","wxHumidity","wxRain","wxCloud","wxVis","wxDew","wxSun"])$(id).textContent="—";$("wxArrow").style.visibility="hidden";$("wxHours").replaceChildren()}
function render(){
 const h=point?.data?.hourly;
 if(!h||!Array.isArray(h.time)||!h.time.length||!valid(point.xy)){clearPoint();$("wxStatus").textContent="Нет сохранённого прогноза";return}
 const now=Date.now(),index=h.time.findIndex(t=>timestamp(t)+3600000>now),i=index<0?h.time.length-1:index;
 const v=k=>h[k]?.[i];const code=v("weather_code");const scene=code===0?"Ясно":[1,2,3].includes(code)?"Облачно":[45,48].includes(code)?"Туман":[71,73,75,77,85,86].includes(code)?"Снег":[95,96,99].includes(code)?"Гроза":Number.isFinite(code)&&code>=51?"Осадки":"Условия неизвестны";$("wxSceneName").textContent=scene;window.qazWeatherMotion?.setScene({code,night:v("is_day")===0});$("wxLocation").textContent=point.xy[1].toFixed(3)+", "+point.xy[0].toFixed(3);
 $("wxStatus").textContent=(cached||!navigator.onLine?"КЕШ · ":"Прогноз · ")+"получен "+time(point.at)+" · час "+time(timestamp(h.time[i]))+(index<0?" · прогноз истёк":"");
 $("wxTemp").textContent=num(v("temperature_2m"))+"°";$("wxFeels").textContent="Ощущается "+num(v("apparent_temperature"))+"°";
 $("wxWind").textContent=num(v("wind_speed_10m"))+" км/ч";$("wxDir").textContent="Из "+dir(v("wind_direction_10m"));
 $("wxGust").textContent="Порывы "+num(v("wind_gusts_10m"))+" км/ч";
 const d=v("wind_direction_10m");relativeData={from:d,speed:v("wind_speed_10m"),xy:point.xy,hour:timestamp(h.time[i])};relative();$("wxArrow").style.transform=Number.isFinite(d)?"rotate("+((d+180)%360)+"deg)":"none";$("wxArrow").style.visibility=Number.isFinite(d)?"visible":"hidden";
 $("wxPressure").textContent=num(v("pressure_msl"))+" гПа";$("wxHumidity").textContent=num(v("relative_humidity_2m"))+"%";
 $("wxRain").textContent=num(v("precipitation"),1)+" мм · "+num(v("precipitation_probability"))+"%";
 $("wxCloud").textContent=num(v("cloud_cover"))+"%";$("wxVis").textContent=Number.isFinite(v("visibility"))?num(v("visibility")/1000,1)+" км":"—";$("wxDew").textContent=num(v("dew_point_2m"))+"°";
 const daily=point.data.daily,di=daily?.time?.findIndex(t=>t===h.time[i].slice(0,10));$("wxSun").textContent=di>=0&&daily.sunrise?.[di]&&daily.sunset?.[di]?"Восход "+time(timestamp(daily.sunrise[di]))+" · Закат "+time(timestamp(daily.sunset[di])):"";
 const list=$("wxHours");list.replaceChildren();for(let j=i;j<Math.min(i+48,h.time.length);j++){const b=document.createElement("div"),t=document.createElement("small"),a=document.createElement("strong"),w=document.createElement("span");t.textContent=time(timestamp(h.time[j]));a.textContent=num(h.temperature_2m?.[j])+"°";w.textContent=dir(h.wind_direction_10m?.[j])+" · "+num(h.wind_speed_10m?.[j])+" км/ч";b.append(t,a,w);list.append(b)}
 const days=$("wxDays");days.replaceChildren();const groups=new Map();for(let j=i;j<h.time.length;j++){const date=h.time[j].slice(0,10),val=h.temperature_2m?.[j];if(!Number.isFinite(val))continue;if(!groups.has(date))groups.set(date,[]);groups.get(date).push(val)}for(const [date,values] of groups){const row=document.createElement("div");row.className="wx-day";const label=document.createElement("span"),range=document.createElement("strong");label.textContent=new Date(date+"T12:00:00Z").toLocaleDateString("ru-RU",{weekday:"short",day:"numeric",month:"short"});range.textContent=num(Math.min(...values))+"° / "+num(Math.max(...values))+"°";row.append(label,range);days.append(row)}
}
async function request(params){return get("https://api.open-meteo.com/v1/forecast?"+new URLSearchParams(params),18000)}
async function update(xy){if(!valid(xy))return;selected=xy.slice();const token=++seq;root.hidden=false;$("wxStatus").textContent="Загрузка прогноза…";if(!navigator.onLine){cached=true;if(point&&distance(point.xy,xy)<10000){render()}else {clearPoint();$("wxStatus").textContent="Нет сохранённого прогноза для выбранной точки"};return}
 try{const d=await request({latitude:xy[1].toFixed(5),longitude:xy[0].toFixed(5),hourly:fields,daily:"sunrise,sunset",timezone:"UTC",forecast_days:7,wind_speed_unit:"kmh"});if(token!==seq)return;if(!Array.isArray(d.hourly?.time)||!d.hourly.time.length||!d.hourly.time.every(t=>Number.isFinite(timestamp(t))))throw Error("Нет корректных данных");point={xy,at:Date.now(),data:d};cached=false;const stored=write(key,point);render();if(!stored)$("wxStatus").textContent+=" · не удалось сохранить для офлайн"}catch(e){if(token!==seq)return;cached=true;if(point&&distance(point.xy,xy)<10000){render();$("wxStatus").textContent+=" · обновление недоступно"}else {clearPoint();$("wxStatus").textContent="Прогноз для этой точки недоступен"}}
}
function paint(){window.qazWeatherMotion?.configure(grid,layer);markers.forEach(m=>m.remove());markers=[];if(!map||layer==="none"||!grid)return;const k={wind:"wind_speed_10m",pressure:"pressure_msl",rain:"precipitation",temp:"temperature_2m"}[layer];for(const p of (grid.points||[]).filter((_,i)=>i%Math.max(1,Math.floor((grid.points||[]).length/9))===0)){if(!valid(p.xy)||!Number.isFinite(p[k]))continue;const el=document.createElement("div");el.className="wx-map-marker";if(layer==="wind"&&Number.isFinite(p.wind_direction_10m)){const arrow=document.createElement("span");arrow.className="wx-map-arrow";arrow.textContent="↑";arrow.style.transform="rotate("+((p.wind_direction_10m+180-map.getBearing()+360)%360)+"deg)";el.append(arrow)}const txt=document.createElement("span");txt.textContent=num(p[k],layer==="rain"?1:0)+({wind:" км/ч",pressure:" гПа",rain:" мм",temp:"°"}[layer]);el.append(txt);markers.push(new maplibregl.Marker({element:el}).setLngLat(p.xy).addTo(map))}}
async function loadGrid(){const token=++gseq;if(!map||layer==="none"){paint();$("wxGridStatus").textContent="Слой выключен";return}const b=map.getBounds(),w=b.getWest(),e=b.getEast(),s=b.getSouth(),n=b.getNorth();if(e-w>3||n-s>3||w< -180||e>180||s< -85||n>85){grid=null;paint();$("wxGridStatus").textContent="Приблизьте карту (до 3° × 3°)";return}
 const bounds=[w,s,e,n],hour=Math.floor(Date.now()/3600000)*3600000;
 const usable=grid&&grid.bounds&&grid.bounds[0]<=w&&grid.bounds[1]<=s&&grid.bounds[2]>=e&&grid.bounds[3]>=n;
 if(!navigator.onLine){if(!usable){grid=read(gridKey);if(!(grid&&grid.bounds&&grid.bounds[0]<=w&&grid.bounds[1]<=s&&grid.bounds[2]>=e&&grid.bounds[3]>=n))grid=null}paint();$("wxGridStatus").textContent=grid?"Кеш сетки · "+time(grid.hour):"Нет кеша этой области";return}
 $("wxGridStatus").textContent="Загрузка сетки…";const pts=[],width=8,height=6;for(let y=0;y<height;y++)for(let x=0;x<width;x++)pts.push([w+(e-w)*x/(width-1),s+(n-s)*y/(height-1)]);
 try{const ks="wind_speed_10m,wind_direction_10m,pressure_msl,precipitation,temperature_2m",data=await request({latitude:pts.map(p=>p[1].toFixed(5)).join(","),longitude:pts.map(p=>p[0].toFixed(5)).join(","),hourly:ks,timezone:"UTC",forecast_days:1,wind_speed_unit:"kmh"});if(token!==gseq)return;if(!Array.isArray(data)||data.length!==pts.length)throw Error("Неполная сетка");const points=data.map((d,j)=>{const i=d.hourly?.time?.findIndex(t=>timestamp(t)===hour);if(i<0||i===undefined)throw Error("Нет нужного часа");const p={xy:pts[j]};for(const k of ks.split(","))p[k]=d.hourly[k]?.[i];return p});grid={bounds,hour,at:Date.now(),points,width,height};const stored=write(gridKey,grid);paint();$("wxGridStatus").textContent="Модельный прогноз · "+time(hour)+" · 48 точек · интерполяция, не радар"+(stored?"":" · не сохранено для офлайн")}catch(e){if(token!==gseq)return;if(!usable)grid=null;paint();$("wxGridStatus").textContent=grid?"Кеш сетки · "+time(grid.hour):"Сетка недоступна"}
}
$("quickWeather").onclick=()=>{panel(false);$("routePanel").hidden=true;root.hidden=!root.hidden;if(!root.hidden){const xy=selected||map?.getCenter().toArray();if(xy)update(xy);else{cached=true;render()}}};
$("wxClose").onclick=()=>{seq++;root.hidden=true;picking=false;root.classList.remove("picking")};
$("wxCenter").onclick=()=>{if(map)update(map.getCenter().toArray())};
$("wxGPS").onclick=()=>{const f=lastRouteFix;if(f&&Date.now()-f.at<30000&&Date.now()-f.at>=-5000&&Number.isFinite(f.accuracy)&&f.accuracy>=0&&f.accuracy<=100)update(f.xy);else $("wxStatus").textContent="Включите GPS и дождитесь свежей позиции"};
$("wxPick").onclick=()=>{picking=true;root.classList.add("picking");$("wxStatus").textContent="Нажмите нужную точку карты"};
$("wxLayer").onchange=()=>{layer=$("wxLayer").value;loadGrid()};
$("wxGridRefresh").onclick=loadGrid;
window.qazWeather={paint,pick(xy){if(!picking)return false;picking=false;root.classList.remove("picking");update(xy);return true}};
for(const id of ["panelToggle","quickRoute","quickField","quickLayers"])$(id).addEventListener("click",()=>{root.hidden=true;picking=false;root.classList.remove("picking")});
cached=true;render();setInterval(()=>{if(!root.hidden)relative()},2000);
})();
