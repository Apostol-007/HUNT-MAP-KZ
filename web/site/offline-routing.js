"use strict";
(()=>{
const dbName="qaz-routing-v1";let dbPromise,worker=null,serial=0;
function db(){return dbPromise||(dbPromise=new Promise((resolve,reject)=>{const q=indexedDB.open(dbName,1);q.onupgradeneeded=()=>q.result.createObjectStore("packs");q.onsuccess=()=>resolve(q.result);q.onerror=()=>reject(q.error)}))}
async function read(){const d=await db();return new Promise((resolve,reject)=>{const q=d.transaction("packs").objectStore("packs").get("active");q.onsuccess=()=>resolve(q.result);q.onerror=()=>reject(q.error)})}
async function write(value){const d=await db();return new Promise((resolve,reject)=>{const t=d.transaction("packs","readwrite");t.objectStore("packs").put(value,"active");t.oncomplete=resolve;t.onerror=()=>reject(t.error);t.onabort=()=>reject(t.error)})}
function run(data,stops,mode){return new Promise((resolve,reject)=>{const w=new Worker("/routing-worker.js?v=5.2"),id=++serial;const timer=setTimeout(()=>{w.terminate();reject(Error("Расчёт превысил лимит времени"))},30000);const finish=(err,v)=>{clearTimeout(timer);w.terminate();err?reject(err):resolve(v)};w.onmessage=e=>{if(e.data.id===id)finish(e.data.error?Error(e.data.error):null,e.data.result)};w.onerror=()=>finish(Error("Локальный движок недоступен"));w.postMessage({id,data,stops,mode})})}
async function status(){try{const p=await read();$("graphStatus").textContent=p?"Граф сохранён: "+p.name:"Нет загруженной дорожной сети"}catch{$("graphStatus").textContent="Локальное хранилище недоступно"}}
$("graphImport").onchange=async e=>{const file=e.target.files[0];if(!file)return;try{if(file.size>30000000)throw Error("Максимум 30 МБ");$("graphStatus").textContent="Проверка дорожной сети…";const data=JSON.parse(await file.text());await run(data,null,"pedestrian");await write({name:file.name,data});await status()}catch(err){$("graphStatus").textContent=err.message}finally{e.target.value=""}};
window.qazOfflineRoute={async route(stops,mode){const p=await read();if(!p)throw Error("Загрузите дорожный GeoJSON в Офлайн-картах");return run(p.data,stops,mode)}};
status();
})();
