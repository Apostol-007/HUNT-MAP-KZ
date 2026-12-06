"use strict";
(()=>{
const label=document.getElementById("offlineStatus");
let busy=false,cancel=false;
async function status(){try{const estimate=await navigator.storage?.estimate?.().catch(()=>null);const cache=await caches.open("qaz-map-data-v1");const n=(await cache.keys()).length;label.textContent=(navigator.onLine?"Интернет доступен":"Офлайн · сохранённая карта")+" · "+n+" ресурсов"+(estimate?" · "+Math.round((estimate.usage||0)/1048576)+" МБ в хранилище":"");}catch(e){label.textContent="Хранилище недоступно: "+e.message}}
if(!("serviceWorker" in navigator)||!("caches" in window)){label.textContent="Офлайн-кеш не поддерживается этим браузером";document.getElementById("offlineSave").disabled=true;return}
navigator.serviceWorker.register("/sw.js",{updateViaCache:"none"}).then(()=>navigator.serviceWorker.ready).then(status).catch(e=>label.textContent="Ошибка офлайн-кеша: "+e.message);
for(const ev of ["online","offline"])window.addEventListener(ev,status);
document.getElementById("offlineSave").onclick=async()=>{
 if(busy||!map||!loaded||!navigator.onLine)return;busy=true;cancel=false;try{
 await navigator.serviceWorker.ready;if(!navigator.serviceWorker.controller)throw Error("Откройте карту повторно после установки кеша");
 const persistent=await navigator.storage?.persist?.().catch(()=>false);
 const bounds=map.getBounds(),west=bounds.getWest(),east=bounds.getEast(),south=Math.max(-85,bounds.getSouth()),north=Math.min(85,bounds.getNorth());
 if(east-west>30||west< -180||east>180)throw Error("Приблизьте нужный район");
 const z=Math.max(8,Math.min(13,Math.floor(map.getZoom()))),n=2**z;
 const x=l=>Math.max(0,Math.min(n-1,Math.floor((l+180)/360*n))),y=l=>Math.max(0,Math.min(n-1,Math.floor((1-Math.asinh(Math.tan(l*Math.PI/180))/Math.PI)/2*n)));
 const count=(x(east)-x(west)+1)*(y(south)-y(north)+1);
 if(count>400)throw Error("Слишком большая область: приблизьте карту");
 if(!confirm("Скачать "+count+" спутниковых тайлов Z"+z+" для текущей области?"))return;
 let ok=0,fail=0;
 for(let i=x(west);i<=x(east)&&!cancel;i++)for(let j=y(north);j<=y(south)&&!cancel;j++){
 try{const res=await fetch("/v1/web/satellite/"+z+"/"+i+"/"+j+"?render=2",{signal:AbortSignal.timeout(12000)});if(res.status===429)throw Error("rate");if(res.ok&&res.headers.get("content-type")?.startsWith("image/")&&await (await caches.open("qaz-map-data-v1")).match(new URL("/v1/web/satellite/"+z+"/"+i+"/"+j+"?render=2",location.origin).href))ok++;else fail++}catch(e){fail++;if(e.message==="rate")throw Error("Лимит сервера; повторите позже")}
 label.textContent="Загрузка: "+(ok+fail)+"/"+count+" · сохранено "+ok;await new Promise(r=>setTimeout(r,100));
 }
 label.textContent=(cancel?"Остановлено":"Завершено")+" · "+ok+" сохранено, "+fail+" недоступно"+(persistent?" · постоянное хранилище":" · браузер может удалить кеш");
 }catch(e){label.textContent=e.message}finally{busy=false}
};
document.getElementById("offlineCancel").onclick=()=>cancel=true;
document.getElementById("offlineClear").onclick=async()=>{if(busy||!confirm("Удалить кеш карт? Метки и треки останутся."))return;await caches.delete("qaz-map-data-v1");await status()};
document.getElementById("offlineCheck").onclick=status;
})();
