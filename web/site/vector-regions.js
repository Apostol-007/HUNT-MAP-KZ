"use strict";
(()=>{
const key="qaz-vector-active-v1",store="regions";let dbPromise,selected="",busy=false,seq=0,active=null;
function db(){return dbPromise||(dbPromise=new Promise((resolve,reject)=>{const q=indexedDB.open("qaz-vector-regions-v1",1);q.onupgradeneeded=()=>q.result.createObjectStore(store);q.onsuccess=()=>resolve(q.result);q.onerror=()=>reject(q.error)}))}
async function op(mode,fn){const d=await db();return new Promise((resolve,reject)=>{const t=d.transaction(store,mode),r=fn(t.objectStore(store));t.oncomplete=()=>resolve(r.result);t.onerror=()=>reject(t.error);t.onabort=()=>reject(t.error)})}
const list=()=>op("readonly",s=>s.getAllKeys()),read=id=>op("readonly",s=>s.get(id));
function status(t){$("vectorStatus").textContent=t}
function layers(){return [
 {id:"qaz-vector-land",type:"fill",source:"qaz-vector-region",filter:["all",["==",["geometry-type"],"Polygon"],["==",["get","kind"],"land"]],paint:{"fill-color":"#536f50","fill-opacity":.45}},
 {id:"qaz-vector-water",type:"fill",source:"qaz-vector-region",filter:["all",["==",["geometry-type"],"Polygon"],["==",["get","kind"],"water"]],paint:{"fill-color":"#398ab1","fill-opacity":.8}},
 {id:"qaz-vector-buildings",type:"fill",source:"qaz-vector-region",minzoom:12,filter:["all",["==",["geometry-type"],"Polygon"],["==",["get","kind"],"building"]],paint:{"fill-color":"#a4a19a","fill-opacity":.8}},
 {id:"qaz-vector-lines",type:"line",source:"qaz-vector-region",filter:["==",["geometry-type"],"LineString"],layout:{"line-join":"round","line-cap":"round"},paint:{"line-color":["match",["get","kind"],"water","#4eaee0","rail","#87919e","boundary","#a87b9e",["match",["get","highway"],["motorway","trunk","primary"],"#efb75c",["track","path","footway"],"#c59b66","#d5d8ce"]],"line-width":["interpolate",["linear"],["zoom"],7,.6,12,1.8,17,4]}},
 {id:"qaz-vector-points",type:"circle",source:"qaz-vector-region",filter:["==",["geometry-type"],"Point"],paint:{"circle-radius":3,"circle-color":"#d8e6cb"}}
]}
function paint(){if(!map||!loaded||!map.getSource("qaz-route"))return;for(const l of layers().reverse())if(map.getLayer(l.id))map.removeLayer(l.id);if(map.getSource("qaz-vector-region"))map.removeSource("qaz-vector-region");if(!active)return;map.addSource("qaz-vector-region",{type:"geojson",data:active.data,attribution:"© OpenStreetMap contributors · ODbL (для OSM-данных)"});for(const l of layers())map.addLayer(l,"qaz-coverage-fill")}
async function refresh(){const ids=await list(),sel=$("vectorRegions");sel.replaceChildren();for(const id of ids){const o=document.createElement("option");o.value=id;o.textContent=id;sel.append(o)}if(ids.includes(selected))sel.value=selected;status(ids.length+" локальных векторных районов"+(active?" · активен "+selected:""))}
async function activate(id,move=true){window.qazBundles?.hide();const token=++seq;if(!id)return;const p=await read(id);if(token!==seq)return;if(!p)throw Error("Пакет отсутствует");active=p;selected=id;try{localStorage.setItem(key,id)}catch{}paint();if(move&&map&&loaded){const b=p.bounds;if(b[0]===b[2]&&b[1]===b[3])focus([b[0],b[1]]);else fit([[b[0],b[1]],[b[2],b[3]]])}await refresh()}
$("vectorImport").onchange=async e=>{if(busy)return;busy=true;try{const file=e.target.files[0];if(!file)return;if(file.size>25000000)throw Error("Максимум 25 МБ");const p=window.qazVectorCore.normalize(JSON.parse(await file.text())),id=file.name.slice(0,150),ids=await list();if(ids.length>=6&&!ids.includes(id))throw Error("Лимит 6 районов");if(ids.includes(id)&&!confirm("Заменить район "+id+"?"))return;await op("readwrite",s=>s.put(p,id));await activate(id);status("Установлен "+id+" · "+p.data.features.length+" объектов · "+p.vertices+" вершин")}catch(err){status(err.message)}finally{busy=false;e.target.value=""}};
$("vectorActivate").onclick=async()=>{try{await activate($("vectorRegions").value)}catch(e){status(e.message)}};
$("vectorHide").onclick=()=>{seq++;active=null;selected="";try{localStorage.removeItem(key)}catch{}paint();status("Локальная векторная карта выключена")};
$("vectorDelete").onclick=async()=>{if(busy)return;const id=$("vectorRegions").value;if(!id||!confirm("Удалить район "+id+"?"))return;busy=true;try{await op("readwrite",s=>s.delete(id));if(id===selected)$("vectorHide").click();await refresh()}catch(e){status(e.message)}finally{busy=false}};
window.qazVector={paint,showBundle(p,name,move){seq++;active=p;selected=name;paint();if(move&&map&&loaded){const b=p.bounds;fit([[b[0],b[1]],[b[2],b[3]]])}},hideBundle(){seq++;active=null;selected="";paint()}};
(async()=>{try{const id=localStorage.getItem(key);if(id&&!localStorage.getItem("qaz-unified-active"))await activate(id,false);else await refresh()}catch(e){status(e.message)}})();
})();
