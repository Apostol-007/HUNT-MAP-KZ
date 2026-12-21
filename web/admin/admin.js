"use strict";
const $=id=>document.getElementById(id);
let page="overview", snapshot=null, history=[], prior=null, busy=false, rows=[];
let latestMetrics=null, metricFlight=false, overviewFlight=false, metricTimer, overviewTimer, lastSuccess=0, failures=0, cpuValue=null;
const titles={pro:"Подписка PRO",monitoring:"Мониторинг пользователей",overview:"Обзор инфраструктуры",server:"Инфраструктура",satellite:"Спутниковые карты",data:"Данные и навигация",logs:"Журнал генератора",inventory:"Файлы и релизы",grounds:"Охотугодья"};
const fmt=n=>(Number(n)/1073741824).toFixed(2)+" ГиБ";
const pct=(n,d)=>d>0?Math.max(0,Math.min(100,n/d*100)):0;
function node(tag,text,cls){const e=document.createElement(tag);if(text!==undefined)e.textContent=text;if(cls)e.className=cls;return e}
function pill(s){return node("span",s,s==="active"?"pill ok":s==="failed"?"pill bad":"pill")}
function notify(s){$("notice").hidden=false;$("notice").textContent=s}
async function api(path,options={}){const r=await fetch("/ops/v2/"+path,{cache:"no-store",signal:AbortSignal.timeout(12000),...options});if(!r.ok){let m="HTTP "+r.status;try{m=(await r.json()).detail||m}catch{}throw Error(m)}return r.json()}
function go(next){if(!titles[next])return;page=next;for(const id of Object.keys(titles))$(id).hidden=id!==next;document.querySelectorAll("[data-page]").forEach(b=>b.setAttribute("aria-current",b.dataset.page===next?"page":"false"));$("title").textContent=titles[next];$("crumb").textContent=titles[next];document.querySelector(".sidebar").classList.remove("open");if(next==="satellite")loadPackages();if(next==="logs")loadLog();if(next==="inventory")loadInventory();if(next==="grounds")loadGrounds();if(next==="overview")chart()}
document.querySelectorAll("[data-page],[data-go]").forEach(b=>b.onclick=()=>go(b.dataset.page||b.dataset.go));
$("menu").onclick=()=>document.querySelector(".sidebar").classList.toggle("open");
$("theme").onclick=()=>{document.documentElement.classList.toggle("light");try{localStorage.setItem("qaz-admin-theme",document.documentElement.classList.contains("light")?"light":"dark")}catch{}chart()};
try{document.documentElement.classList.toggle("light",localStorage.getItem("qaz-admin-theme")==="light")}catch{}
function metric(name,value,detail,percent){const box=node("div",undefined,"metric");box.append(node("small",name),node("div",value,"value"),node("small",detail));if(percent!==null){const p=node("progress");p.max=100;p.value=percent;box.append(p)}return box}
function kv(parent,k,v){const row=node("div",undefined,"kv");row.append(node("span",k),node("strong",v));parent.append(row)}
function renderMetrics(d){
 latestMetrics=d;
 const m=d.memory,ram=pct(m.MemTotal-m.MemAvailable,m.MemTotal);
 cpuValue=null;
 if(prior&&d.cpu_total>prior.cpu_total)cpuValue=pct(d.cpu_total-prior.cpu_total-d.cpu_idle+prior.cpu_idle,d.cpu_total-prior.cpu_total);
 prior=d;history.push({cpu:cpuValue,ram});if(history.length>30)history.shift();
 paintMetrics();chart();
}
function paintMetrics(){
 const d=latestMetrics||snapshot;if(!d)return;
 const m=d.memory,ram=pct(m.MemTotal-m.MemAvailable,m.MemTotal),disk=pct(d.disk.used,d.disk.total),s=snapshot?.satellite;
 const values=[["CPU",cpuValue===null?"—":cpuValue.toFixed(1)+"%",d.cores+" vCPU",cpuValue],["Оперативная память",ram.toFixed(1)+"%",fmt(m.MemAvailable)+" доступно",ram],["Диск",disk.toFixed(1)+"%",fmt(d.disk.free)+" свободно",disk],["Спутниковые пакеты",s?String(s.count):"—",s?fmt(s.bytes):"Получение каталога",s?pct(s.count,s.target):null]];
 const target=$("metrics");
 if(target.children.length!==4)target.replaceChildren(...values.map(v=>metric(...v)));
 else values.forEach((v,i)=>{const el=target.children[i];el.children[1].textContent=v[1];el.children[2].textContent=v[2];let p=el.querySelector("progress");if(v[3]!==null){if(!p){p=node("progress");p.max=100;el.append(p)}p.value=v[3]}else if(p)p.remove()});
}
function render(d){const m4=d.migration||{};const states={running:"Выполняется",complete:"Завершено",paused:"Пауза",partial:"Остались квадраты с пропусками",failed:"Ошибка",interrupted:"Прервано"};$("migrationCount").textContent=(m4.converted||0)+" / "+(m4.total||0);$("migrationProgress").max=Math.max(1,m4.total||0);$("migrationProgress").value=m4.converted||0;$("migrationState").textContent=(states[m4.state]||"Не запущено")+(m4.cell?" · "+m4.cell:"")+" · свободно "+fmt(d.disk.free);$("migrationError").textContent=[m4.error,m4.blocked?"Пропущено: "+m4.blocked:"",...(m4.blocked_cells||[]).map(x=>x.cell+": "+x.reason)].filter(Boolean).join(" · ");snapshot=d;const m=(latestMetrics||d).memory;paintMetrics();
$("satCount").textContent=d.satellite.count+" / "+d.satellite.target;$("satProgress").max=d.satellite.target;$("satProgress").value=d.satellite.count;$("satDetail").textContent=pct(d.satellite.count,d.satellite.target).toFixed(1)+"% · "+fmt(d.satellite.bytes);
$("services").replaceChildren();$("serverServices").replaceChildren();for(const s of d.services){const tr=node("tr"),state=node("td");state.append(pill(s.state));tr.append(node("td",s.name),state,node("td",s.substate||s.loaded||"—"));$("services").append(tr);kv($("serverServices"),s.name,s.state+" / "+s.substate)}
const builder=d.services.find(s=>s.name==="qaz-satellite-worker.service");$("builder").textContent=builder?.state||"unknown";$("builder").className="pill "+(builder?.state==="active"?"ok":"");$("builderDetail").textContent=d.satellite.count+" опубликовано · "+fmt(d.satellite.bytes)+" · "+(builder?.result||"");$("start").disabled=busy||["active","activating","deactivating"].includes(builder?.state);$("stop").disabled=busy||!["active","activating"].includes(builder?.state);
$("system").replaceChildren();for(const [k,v] of [["Узел",d.hostname],["Uptime",Math.floor(d.uptime/3600)+" ч"],["CPU",d.cores+" vCPU"],["Load average",d.load.map(x=>x.toFixed(2)).join(" / ")],["RAM",fmt(m.MemAvailable)+" / "+fmt(m.MemTotal)],["SWAP свободно",fmt(m.SwapFree)+" / "+fmt(m.SwapTotal)],["Диск свободно",fmt(d.disk.free)+" / "+fmt(d.disk.total)]])kv($("system"),k,v);
$("datasets").replaceChildren();kv($("datasets"),"Адресная база V2",d.address.present?fmt(d.address.bytes)+" · файл есть":"Нет файла");kv($("datasets"),"Valhalla TAR",d.valhalla.present?fmt(d.valhalla.bytes)+" · файл есть":"Нет файла");kv($("datasets"),"Спутниковые MBTiles",d.satellite.count+" · "+fmt(d.satellite.bytes));$("routing").textContent=d.routing_port?"Порт движка 8002 доступен":"Движок не отвечает на порту 8002";chart()}
function chart(){if(page!=="overview")return;const c=$("chart"),ctx=c.getContext("2d"),w=c.width,h=c.height,style=getComputedStyle(document.documentElement);ctx.clearRect(0,0,w,h);ctx.strokeStyle=style.getPropertyValue("--line");for(let i=0;i<=4;i++){const y=12+(h-24)*i/4;ctx.beginPath();ctx.moveTo(38,y);ctx.lineTo(w-10,y);ctx.stroke();ctx.fillStyle=style.getPropertyValue("--muted");ctx.font="12px system-ui";ctx.fillText(100-i*25+"%",0,y+4)}for(const [key,color] of [["cpu","--accent"],["ram","--blue"]]){ctx.strokeStyle=style.getPropertyValue(color);ctx.lineWidth=2.5;ctx.beginPath();let started=false;history.forEach((v,i)=>{if(v[key]===null){started=false;return}const x=38+(w-48)*i/29,y=12+(h-24)*(1-v[key]/100);if(!started){ctx.moveTo(x,y);started=true}else ctx.lineTo(x,y)});ctx.stroke()}}
function connectionStatus(ok){
 $("connection").textContent=ok?"● LIVE":"ПЕРЕПОДКЛЮЧЕНИЕ";
 $("connection").className="pill "+(ok?"ok":"bad");
 $("updated").textContent=ok?"Автообновление · "+new Date(lastSuccess).toLocaleTimeString("ru-RU"):"Нет свежих данных · автоматическое переподключение";
}
async function pollMetrics(){
 if(metricFlight||document.hidden)return;
 metricFlight=true;
 try{const d=await api("metrics");renderMetrics(d);lastSuccess=Date.now();failures=0;connectionStatus(true)}
 catch(e){failures++;connectionStatus(false)}
 finally{metricFlight=false;clearTimeout(metricTimer);if(!document.hidden)metricTimer=setTimeout(pollMetrics,failures?Math.min(15000,1000*2**Math.min(failures,4)):1000)}
}
async function refresh(){
 if(overviewFlight||document.hidden)return;
 overviewFlight=true;
 try{render(await api("overview"));$("serviceUpdated").textContent="Службы и пакеты · "+new Date().toLocaleTimeString("ru-RU");
 if(page==="satellite")await loadPackages();if(page==="logs")await loadLog();
 if(page==="inventory")await loadInventory();if(page==="grounds")await loadGrounds()}
 catch(e){$("serviceUpdated").textContent="Службы и пакеты: данные устарели · "+e.message}
 finally{overviewFlight=false;clearTimeout(overviewTimer);if(!document.hidden)overviewTimer=setTimeout(refresh,5000)}
}
function renderPackages(){const q=$("filter").value.toUpperCase(),filtered=rows.filter(r=>r.id.includes(q));$("packages").replaceChildren();for(const r of filtered.slice(0,200)){const tr=node("tr"),td=node("td"),link=node("a","Скачать");link.href="https://maps.qaztrail.kz/satellite/"+encodeURIComponent(r.id)+".mbtiles";td.append(link);tr.append(node("td",r.id),node("td",(r.size_bytes/1048576).toFixed(2)+" МиБ"),node("td",String(r.tiles)),node("td",r.minzoom+"–"+r.maxzoom),td);$("packages").append(tr)}$("packageCount").textContent="Показано "+Math.min(filtered.length,200)+" из "+filtered.length}
async function loadPackages(){try{rows=(await api("packages")).packages;renderPackages()}catch(e){notify(e.message)}}
$("filter").oninput=renderPackages;
async function loadLog(){try{$("log").textContent=(await api("journal")).lines.join("\n")||"Нет записей"}catch(e){$("log").textContent=e.message}}
$("reloadLog").onclick=loadLog;
async function action(a){if(busy||!confirm(a==="start"?"Запустить или продолжить генерацию?":"Остановить генератор? Готовые карты сохранятся."))return;busy=true;$("start").disabled=$("stop").disabled=true;try{await api("satellite/"+a,{method:"POST",headers:{"X-Qaz-Action":"satellite"}});notify("Команда принята. Проверяйте состояние службы.")}catch(e){notify(e.message)}finally{busy=false;await refresh()}}
$("start").onclick=()=>action("start");$("stop").onclick=()=>action("stop");$("refresh").onclick=()=>{pollMetrics();refresh()};
document.addEventListener("visibilitychange",()=>{clearTimeout(metricTimer);clearTimeout(overviewTimer);if(!document.hidden){prior=null;pollMetrics();refresh()}});
window.addEventListener("online",()=>{clearTimeout(metricTimer);clearTimeout(overviewTimer);pollMetrics();refresh()});
pollMetrics();refresh();

async function loadInventory(){try{const d=await api("inventory");$("inventoryRows").replaceChildren();for(const x of d.items){const tr=node("tr"),td=node("td");let url=null;if(x.kind==="release")url="https://download.qaztrail.kz/"+encodeURIComponent(x.name);else if(x.id==="addresses")url="https://maps.qaztrail.kz/addresses-v2/"+encodeURIComponent(x.name);else if(x.id==="valhalla")url="https://maps.qaztrail.kz/valhalla/"+encodeURIComponent(x.name);if(url){const link=node("a","Скачать");link.href=url;td.append(link)}tr.append(node("td",x.name),node("td",x.kind==="release"?"IPA":"Данные"),node("td",(x.bytes/1048576).toFixed(2)+" МиБ"),node("td",new Date(x.modified*1000).toLocaleString("ru-RU")),td);$("inventoryRows").append(tr)}$("inventoryState").textContent=d.items.length?"Файлов: "+d.items.length:"Опубликованных файлов нет"}catch(e){$("inventoryState").textContent=e.message}}
$("reloadInventory").onclick=loadInventory;
async function loadGrounds(){const target=$("groundRows");try{const d=await api("grounds");target.replaceChildren();for(const x of d.items)kv(target,x.id,x.name);if(!d.items.length)target.textContent="Нет опубликованных границ"}catch(e){target.textContent=e.message}}
async function check(id,path,format){const b=$(id);b.disabled=true;$("checks").textContent="Проверка…";try{$("checks").textContent=format(await api(path))}catch(e){$("checks").textContent="Ошибка: "+e.message}finally{b.disabled=false}}
$("routeCheck").onclick=()=>check("routeCheck","route-check",d=>"Тест Алматы: "+d.length_km+" км · "+Math.round(d.seconds)+" с");
$("addressCheck").onclick=()=>check("addressCheck","address-check",d=>"Запрос «"+d.query+"»: "+d.matches+" результатов · "+d.sample.join(", "));
