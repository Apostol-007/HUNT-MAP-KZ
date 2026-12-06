"use strict";
(()=>{
let dbPromise;
function db(){return dbPromise||(dbPromise=new Promise((resolve,reject)=>{const r=indexedDB.open("qaz-address-regions-v1",1);r.onupgradeneeded=()=>r.result.createObjectStore("regions");r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error)}))}
async function all(){const d=await db();return new Promise((resolve,reject)=>{const r=d.transaction("regions").objectStore("regions").getAll();r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error)})}
async function put(k,v){const d=await db();return new Promise((resolve,reject)=>{const t=d.transaction("regions","readwrite");t.objectStore("regions").put(v,k);t.oncomplete=resolve;t.onabort=()=>reject(t.error);t.onerror=()=>reject(t.error)})}
let busy=false;
async function status(){try{const rows=await all();$("addressStatus").textContent="Сохранено районов: "+rows.length+" · адресов: "+rows.reduce((n,p)=>n+p.rows.length,0)}catch{$("addressStatus").textContent="Хранилище недоступно"}}
$("addressDownload").onclick=async()=>{if(busy||!loaded)return;busy=true;try{const c=map.getCenter(),x=Math.floor(c.lng*10)/10,y=Math.floor(c.lat*10)/10,k=x.toFixed(1)+","+y.toFixed(1);$("addressStatus").textContent="Загрузка адресов района…";const rows=await all();if(rows.length>=20&&!rows.some(p=>p.key===k))throw Error("Лимит 20 районов; очистите сохранённые адреса");const d=await get("/v1/web/address-region?"+new URLSearchParams({west:x.toFixed(1),south:y.toFixed(1)}),30000);if(!Array.isArray(d.items)||d.items.length>20000||d.truncated)throw Error("Слишком много адресов или неполный пакет");const items=d.items.filter(p=>valid([p.lon,p.lat])&&typeof p.name==="string");await put(k,{key:k,rows:items,at:Date.now()});await status()}catch(e){$("addressStatus").textContent=e.message}finally{busy=false}};
$("addressClear").onclick=async()=>{if(busy||!confirm("Удалить загруженные адресные районы?"))return;busy=true;try{const d=await db();await new Promise((resolve,reject)=>{const t=d.transaction("regions","readwrite");t.objectStore("regions").clear();t.oncomplete=resolve;t.onerror=()=>reject(t.error)});await status()}catch(e){$("addressStatus").textContent=e.message}finally{busy=false}};
window.qazAddresses={async search(q){const words=q.toLowerCase().trim().split(/\s+/).filter(Boolean);if(!words.length)return [];const packs=[{rows:window.qazBundles?.addresses()||[]},...await all()],out=[];for(const p of packs)for(const a of p.rows){if(words.every(w=>[a.name,a.address,a.house].join(" ").toLowerCase().includes(w)))out.push(a);if(out.length>=25)return out}return out}};
status();
})();
