"use strict";
// Local field journal. No automatic upload of personal tracks or markers.
(()=>{
const key="qaztrail.web.tracks.v1",limit=20000;
let tracks=[],active=null,last=null,returnPath=null,returnIndex=0,selected=null;
try{const d=JSON.parse(localStorage.getItem(key)||"[]");if(Array.isArray(d))tracks=d.filter(t=>typeof t.id==="string"&&Array.isArray(t.segments)&&t.segments.every(s=>Array.isArray(s)&&s.every(p=>valid(p.xy)&&Number.isFinite(p.at))))}catch{}
function save(){try{localStorage.setItem(key,JSON.stringify(tracks));return true}catch{message("Хранилище заполнено. Экспортируйте трек.");return false}}
function features(t){return t.segments.filter(s=>s.length>=2).map(s=>F("LineString",s.map(p=>p.xy)))}
function points(t){return t.segments.flat()}
function meters(t){return t.segments.reduce((total,s)=>total+s.reduce((n,p,i)=>n+(i?distance(s[i-1].xy,p.xy):0),0),0)}
function paint(){dataSource("qaz-field",FC(tracks.flatMap(features)));dataSource("qaz-return",FC(returnPath?[F("LineString",returnPath)]:[]))}
function fresh(){return last&&Date.now()-last.at<30000&&Date.now()-last.at>=-5000}
function stats(){
 const t=active||tracks.find(x=>x.id===selected)||tracks[0],p=t&&points(t),ok=fresh();
 $("fieldStats").textContent=(ok?"GPS ±"+Math.round(last.accuracy)+" м":"Нет свежего GPS")+" · "+(ok&&last.speed!==null?(last.speed*3.6).toFixed(1)+" км/ч":"— км/ч")+" · "+(ok&&last.altitude!==null?Math.round(last.altitude)+" м":"— м")+(t?" · "+(meters(t)/1000).toFixed(2)+" км":"");
 $("trackStart").disabled=!!active;$("trackPause").disabled=!active;$("trackStop").disabled=!active;
 $("trackPause").textContent=active?.paused?"Продолжить":"Пауза";
 $("trackReturn").disabled=!(ok&&last.accuracy<=50&&t&&t.segments.filter(s=>s.length).length===1&&p.length>=2&&meters(t)>=15);
 if(returnPath&&ok){let best=Infinity,idx=returnIndex;for(let i=returnIndex;i<Math.min(returnPath.length,returnIndex+151);i++){const d=distance(last.xy,returnPath[i]);if(d<best){best=d;idx=i}}if(best<=Math.max(30,last.accuracy*2))returnIndex=idx;let remaining=0;for(let i=returnIndex+1;i<returnPath.length;i++)remaining+=distance(returnPath[i-1],returnPath[i]);$("returnInfo").textContent="До начала по треку: "+(remaining/1000).toFixed(2)+" км · Отклонение: "+Math.round(best)+" м"+(best>Math.max(30,last.accuracy*2)?" · Вернитесь к записанному пути":"")}
 else $("returnInfo").textContent=returnPath?"Возврат: ожидается свежая позиция":"";
}
function list(){const box=$("trackList");box.replaceChildren();for(const t of tracks.filter(t=>t.name.toLowerCase().includes($("trackFilter").value.trim().toLowerCase()))){const row=document.createElement("div"),b=document.createElement("button"),ex=document.createElement("button"),del=document.createElement("button");row.className="field-row";b.textContent=t.name+" · "+(meters(t)/1000).toFixed(2)+" км";b.setAttribute("aria-pressed",String(t.id===selected));b.onclick=()=>{selected=t.id;list();stats();const p=points(t);if(p.length)fit(p.map(x=>x.xy))};ex.textContent="GPX";ex.onclick=()=>{const seg=t.segments.filter(s=>s.length).map(s=>"<trkseg>"+s.map(p=>'<trkpt lat="'+p.xy[1]+'" lon="'+p.xy[0]+'"><time>'+new Date(p.at).toISOString()+"</time></trkpt>").join("")+"</trkseg>").join("");exportFile("qaz-track-"+t.id+".gpx",'<?xml version="1.0"?><gpx version="1.1" creator="QAZ TRAIL" xmlns="http://www.topografix.com/GPX/1/1"><trk>'+seg+"</trk></gpx>","application/gpx+xml")};del.textContent="Удалить";del.disabled=t===active;del.onclick=()=>{if(confirm("Удалить локальный трек?")){tracks=tracks.filter(x=>x!==t);returnPath=null;save();paint();list();stats()}};const rename=document.createElement("button");rename.textContent="Имя";rename.onclick=()=>{const name=prompt("Название трека",t.name);if(name===null)return;const old=t.name;t.name=name.trim().slice(0,100)||"Трек";if(!save())t.name=old;list()};row.append(b,ex,rename,del);box.append(row)}}
window.qazField={paint,gpsLost(){last=null;if(active&&!active.paused&&active.segments.at(-1)?.length){active.segments.push([]);save()}stats()},fix(p){const c=p.coords,xy=[c.longitude,c.latitude],at=p.timestamp;if(!valid(xy)||!Number.isFinite(at)||Date.now()-at>30000||at>Date.now()+5000||!Number.isFinite(c.accuracy)||c.accuracy>100||c.accuracy<0)return;last={xy,at,accuracy:c.accuracy,speed:c.speed,altitude:c.altitude};if(active&&!active.paused&&c.accuracy<=50){let s=active.segments.at(-1),prev=s?.at(-1);if(prev&&at<=prev.at){stats();return}if(prev&&at-prev.at<1000){stats();return}if(!s||!prev||at-prev.at>120000){if(!s||s.length){s=[];active.segments.push(s)}}else if(distance(prev.xy,xy)/(at-prev.at)*1000>80){active.segments.push([]);stats();return}if(points(active).length>=limit){active.paused=true;save();message("Лимит трека достигнут. Экспортируйте запись.")}else{s.push({xy,at});if(!save())active.paused=true;paint()}}stats()}};
$("trackStart").onclick=()=>{if(active)return;if(tracks.length>=50){message("Максимум 50 треков. Экспортируйте старые.");return}const title=prompt("Название трека","Трек "+new Date().toLocaleString("ru-RU"));if(title===null)return;active={id:crypto.randomUUID(),name:title.trim().slice(0,100)||"Трек",segments:[[]],paused:false};tracks.unshift(active);if(!save()){tracks.shift();active=null;return}if(gpsWatch===null)locate();list();stats()};
$("trackPause").onclick=()=>{if(!active)return;active.paused=!active.paused;if(!active.paused)active.segments.push([]);save();stats()};
$("trackStop").onclick=()=>{if(!active)return;active=null;save();list();stats()};
$("trackReturn").onclick=()=>{if($("trackReturn").disabled)return;const t=active||tracks.find(x=>x.id===selected)||tracks[0];returnPath=points(t).map(p=>p.xy).reverse();returnIndex=0;paint();fit(returnPath);stats()};
$("returnStop").onclick=()=>{returnPath=null;paint();stats()};
$("quickField").onclick=()=>{panel(true);$("fieldTitle").scrollIntoView({block:"start"})};
$("trackFilter").oninput=list;list();stats();setInterval(stats,1000);
})();
