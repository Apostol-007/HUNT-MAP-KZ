"use strict";
(()=>{
let promise,busy=false;
function db(){return promise||(promise=new Promise((resolve,reject)=>{const q=indexedDB.open("qaz-unified-regions-v1",1);q.onupgradeneeded=()=>q.result.createObjectStore("regions");q.onsuccess=()=>resolve(q.result);q.onerror=()=>reject(q.error)}))}
async function op(mode,fn){const d=await db();return new Promise((resolve,reject)=>{const t=d.transaction("regions",mode),q=fn(t.objectStore("regions"));t.oncomplete=()=>resolve(q.result);t.onerror=()=>reject(t.error);t.onabort=()=>reject(t.error)})}
const all=()=>op("readonly",s=>s.getAll()),read=id=>op("readonly",s=>s.get(id));
let active=null;
function msg(t){$("bundleStatus").textContent=t}
async function refresh(){const ids=await op("readonly",s=>s.getAllKeys()),sel=$("bundleList");sel.replaceChildren();for(const id of ids){const o=document.createElement("option");o.value=id;o.textContent=id;sel.append(o)}if(active)sel.value=active.id;msg(ids.length+" единых районов"+(active?" · "+active.name+" · адресов "+active.addresses.length:""))}
async function activate(id,move=true){const p=await read(id);if(!p)throw Error("Район отсутствует");active=p;window.qazVector.showBundle(p.vector,p.name,move);try{localStorage.setItem("qaz-unified-active",id)}catch{}await refresh()}
function hide(){active=null;window.qazVector.hideBundle();try{localStorage.removeItem("qaz-unified-active")}catch{}}
$("bundleImport").onchange=async e=>{if(busy)return;busy=true;try{const file=e.target.files[0];if(!file)return;if(file.size>40000000)throw Error("Максимум 40 МБ");const raw=await file.arrayBuffer(),hash=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",raw)),v=>v.toString(16).padStart(2,"0")).join(""),expected=$("bundleHash").value.trim().toLowerCase();if(expected&&(!/^[a-f0-9]{64}$/.test(expected)||expected!==hash))throw Error("SHA-256 не совпадает");const p=window.qazRegionCore.validate(JSON.parse(new TextDecoder().decode(raw)),window.qazVectorCore.normalize);await window.qazOfflineRoute.validate(p.roads);const ids=await op("readonly",s=>s.getAllKeys());if(ids.length>=4&&!ids.includes(p.id))throw Error("Лимит 4 единых районов");if(!confirm("Установить "+p.name+"? Адресов: "+p.addresses.length+(expected?" · SHA-256 совпал":" · контрольная сумма не предоставлена")))return;await op("readwrite",s=>s.put({...p,hash},p.id));await activate(p.id);msg("Сохранено атомарно · "+(expected?"SHA-256 проверен":"SHA-256 вычислен, источник не проверен")+" · адресов "+p.addresses.length)}catch(err){msg(err.message)}finally{busy=false;e.target.value=""}};
$("bundleActivate").onclick=async()=>{if(busy)return;try{await activate($("bundleList").value)}catch(e){msg(e.message)}};
$("bundleHide").onclick=()=>{hide();refresh().catch(e=>msg(e.message))};
$("bundleDelete").onclick=async()=>{if(busy)return;const id=$("bundleList").value;if(!id||!confirm("Удалить весь район "+id+"?"))return;busy=true;try{await op("readwrite",s=>s.delete(id));if(active?.id===id)hide();await refresh()}catch(e){msg(e.message)}finally{busy=false}};
window.qazBundles={roads:()=>active?[active.roads]:[],addresses:()=>active?.addresses||[],hide};
(async()=>{try{const id=localStorage.getItem("qaz-unified-active");if(id)await activate(id,false);else await refresh()}catch(e){msg(e.message)}})();
})();
