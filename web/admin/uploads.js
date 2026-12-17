"use strict";
(()=>{
const el=id=>document.getElementById(id);
const hdr={"X-Qaz-Action":"upload"};
let active=false,paused=false;
async function call(path,options={}){
 const response=await fetch("/ops/v2/uploads"+path,{cache:"no-store",...options,headers:{...hdr,...options.headers}});
 const d=await response.json().catch(()=>({detail:"HTTP "+response.status}));
 if(!response.ok){const error=new Error(typeof d.detail==="string"?d.detail:JSON.stringify(d.detail));error.status=response.status;throw error}return d;
}
function status(text){el("uploadStatus").textContent=text}
function progress(d){el("uploadProgress").value=100*d.offset/d.size;status(d.name+" · "+(100*d.offset/d.size).toFixed(1)+"%")}
async function list(){
 try{const d=await call("");const body=el("uploadRows");body.replaceChildren();
 for(const row of d.items){const tr=document.createElement("tr");
 for(const v of [row.name,(row.offset/1048576).toFixed(1)+" / "+(row.size/1048576).toFixed(1)+" МиБ",row.state==="published"?"Опубликован":"Подготовка"]){const td=document.createElement("td");td.textContent=v;tr.append(td)}
 const td=document.createElement("td");
 if(row.state==="staged"){
 const publish=document.createElement("button");publish.textContent="Проверить и опубликовать";publish.disabled=active||row.offset!==row.size;publish.onclick=async()=>{if(!confirm("Опубликовать "+row.name+"?"))return;publish.disabled=true;status("Проверка SHA-256 и структуры IPA…");try{const result=await call("/"+row.id+"/publish",{method:"POST",signal:AbortSignal.timeout(180000)});status("Опубликован: "+result.name);await list();await loadInventory()}catch(e){status(e.message);publish.disabled=false}};
 const discard=document.createElement("button");discard.textContent="Удалить черновик";discard.disabled=active;discard.onclick=async()=>{if(!confirm("Удалить только незавершённую загрузку?"))return;try{await call("/"+row.id,{method:"DELETE"});await list()}catch(e){status(e.message)}};
 td.append(publish,discard)}
 tr.append(td);body.append(tr)}
 }catch(e){status(e.message)}
}
el("uploadForm").onsubmit=async e=>{
 e.preventDefault();if(active)return;
 const file=el("ipaFile").files[0],hash=el("ipaHash").value.trim().toLowerCase();
 if(!file||!file.size||file.size>2*1024**3||!/^[a-f0-9]{64}$/.test(hash)){status("Проверьте размер и SHA-256");return}
 active=true;paused=false;el("pauseUpload").disabled=false;el("uploadForm").querySelector('[type="submit"]').disabled=true;
 try{
 let d=await call("",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({name:file.name,size:file.size,sha256:hash})});
 if(d.state==="published"){status("Этот релиз уже опубликован");return}
 progress(d);
 while(d.offset<file.size&&!paused){
  const offset=d.offset,chunk=file.slice(offset,offset+d.chunk_size);
  d=await call("/"+d.id+"?offset="+offset,{method:"PUT",headers:{"Content-Type":"application/octet-stream"},body:chunk,signal:AbortSignal.timeout(60000)});
  progress(d);
 }
 status(paused?"Приостановлено. Выберите тот же файл и SHA-256 для продолжения.":"Загрузка завершена. Нажмите «Проверить и опубликовать».");
 }catch(e){status("Загрузка прервана: "+e.message+". Повторите загрузку того же файла для докачки.")}
 finally{active=false;el("pauseUpload").disabled=true;el("uploadForm").querySelector('[type="submit"]').disabled=false;await list()}
};
el("pauseUpload").onclick=()=>{paused=true;status("Пауза после текущего блока…")};
el("reloadUploads").onclick=list;
document.querySelector('[data-page="inventory"]').addEventListener("click",list);
})();
