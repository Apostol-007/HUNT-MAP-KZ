"use strict";
(()=>{
let popup=null,pin=null,serial=0;
function close(){serial++;popup?.remove();popup=null;pin?.remove();pin=null}
function open(xy,mark,ground){if(!valid(xy)||!loaded)return;close();const token=serial,box=document.createElement("div"),title=document.createElement("strong"),coord=document.createElement("p"),actions=document.createElement("div"),status=document.createElement("p");box.className="point-menu";title.textContent=mark?.title||"Выбранная точка";coord.className="point-coords";coord.textContent=xy[1].toFixed(6)+", "+xy[0].toFixed(6);actions.className="point-actions";status.className="point-status";status.setAttribute("role","status");box.append(title,coord);if(mark?.kind){const p=document.createElement("p");p.textContent=mark.kind;box.append(p)}if(mark?.notes){const p=document.createElement("p");p.textContent=mark.notes;box.append(p)}if(ground){const p=document.createElement("p");p.textContent=(ground.name||"Участок")+" · "+(ground.source_kind==="coverage"?"Ориентировочная зона, не юридическая граница":"Геометрия не подтверждает право охоты");box.append(p)}box.append(actions,status);
function add(label,fn,cls=""){const b=document.createElement("button");b.type="button";b.textContent=label;b.className=cls;b.onclick=async()=>{try{await fn()}catch(e){status.textContent=e.message}};actions.append(b);return b}
const route=add("Маршрут сюда",async()=>{route.disabled=true;status.textContent="Определяем ваше местоположение…";try{const p=await window.qazRoute.currentPosition();if(token!==serial)return;if(p.accuracy>1000&&!confirm("Позиция приблизительная ±"+Math.round(p.accuracy)+" м. Использовать для планирования?")){status.textContent="Выберите начало маршрута вручную";route.disabled=false;return}close();await window.qazRoute.fromHere(p,xy,mark?.title||coord.textContent)}catch(e){if(token===serial){status.textContent=e.message+". Выберите начало на карте.";route.disabled=false}}},"point-primary");
add("Выбрать начало на карте",()=>{close();window.qazRoute.pickOrigin(xy,mark?.title||coord.textContent)});
add(mark?"Редактировать метку":"Новая метка",()=>{close();if(mark)window.qazMarks.edit(mark);else window.qazMarks.newAt(xy)});
if(mark)add("Перетащить метку",()=>{close();window.qazMarks.drag(mark.id)});
if(stops.length>=2&&stops.length<8&&!document.body.classList.contains("navigating"))add("Добавить через эту точку",()=>{close();window.qazRoute.addVia(xy)});
if(!mark)add("Быстрая метка",()=>{window.qazMarks.quickAt(xy);close()});
add("Копировать координаты",async()=>{await navigator.clipboard.writeText(coord.textContent);status.textContent="Координаты скопированы"});
if(mark)add("Удалить метку",()=>{if(confirm("Удалить "+mark.title+"?")){window.qazMarks.remove(mark.id);close()}},"point-danger");
if(!mark){const el=document.createElement("div");el.className="qaz-selection-pin";pin=new maplibregl.Marker({element:el,anchor:"center"}).setLngLat(xy).addTo(map)}
const instance=new maplibregl.Popup({closeOnClick:false,closeButton:true,maxWidth:"310px",offset:12}).setLngLat(xy).setDOMContent(box).addTo(map);popup=instance;instance.on("close",()=>{if(popup===instance){popup=null;serial++;pin?.remove();pin=null}});
}
window.qazPointMenu={open,close};
})();
