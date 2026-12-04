"use strict";
const $=id=>document.getElementById(id), FC=features=>({type:"FeatureCollection",features}), F=(type,coordinates,properties={})=>({type:"Feature",geometry:{type,coordinates},properties});
let map,base,mode="standard",tool="",stops=[],measures=[],saved=[],routes=[],routeIndex=0,routeSeq=0,searchSeq=0,stopMarkers=[],searchMarker,gpsMarker,coverageOn=false,groundsOn=true,imported=FC([]),coverageData=FC([]),groundsData=FC([]),routeData=FC([]),measureData=FC([]),loaded=false,styleSwitch=false;
const STYLE="https://tiles.openfreemap.org/styles/liberty";
const satURL=location.origin+"/v1/web/satellite/{z}/{x}/{y}";
function message(s){$("message").textContent=s;$("mapStatus").textContent=s}
async function get(url,timeout=20000){const r=await fetch(url,{signal:AbortSignal.timeout(timeout)});if(!r.ok){let d;try{d=await r.json()}catch{}throw Error(d?.detail||"HTTP "+r.status)}return r.json()}
function panel(open){$("panel").hidden=!open;$("panelToggle").setAttribute("aria-expanded",String(open))}
$("panelToggle").onclick=()=>panel($("panel").hidden);$("panelClose").onclick=()=>panel(false);$("quickLayers").onclick=()=>{panel(true);$("standard").scrollIntoView({block:"nearest"})};
function dataSource(id,d){const s=map?.getSource(id);if(s)s.setData(d)}
function put(id,d,layers){map.addSource(id,{type:"geojson",data:d});for(const l of layers)map.addLayer({source:id,...l})}
function line(id,color,width,filter){return {id,type:"line",...(filter?{filter}:{}),layout:{"line-join":"round","line-cap":"round"},paint:{"line-color":color,"line-width":width}}}
const polygonFilter=["==",["geometry-type"],"Polygon"],lineFilter=["==",["geometry-type"],"LineString"],pointFilter=["==",["geometry-type"],"Point"];
function fill(id,color,opacity){return {id,type:"fill",filter:polygonFilter,paint:{"fill-color":color,"fill-opacity":opacity}}}
function circle(id,color){return {id,type:"circle",filter:pointFilter,paint:{"circle-color":color,"circle-radius":6,"circle-stroke-color":"#fff","circle-stroke-width":2}}}
function paintOverlays(){
 put("qaz-coverage",coverageData,[fill("qaz-coverage-fill","#8ac954",.14),line("qaz-coverage-edge","#6cad29",1.5)]);
 put("qaz-grounds",groundsData,[fill("qaz-grounds-fill","#e6b453",.24),line("qaz-grounds-edge","#ffbd49",2.5),{id:"qaz-grounds-label",type:"symbol",minzoom:7,layout:{"text-field":["coalesce",["get","name"],"Участок"],"text-font":["Noto Sans Regular"],"text-size":12,"text-max-width":12},paint:{"text-color":"#fff2ca","text-halo-color":"#28231a","text-halo-width":1.8}}]);
 put("qaz-imported",imported,[fill("qaz-import-fill","#e77aff",.14),line("qaz-import-line","#b94ce6",3),circle("qaz-import-point","#b94ce6")]);
 put("qaz-marks",FC(saved.map(p=>F("Point",[p.lng,p.lat],{title:p.title||"Метка"}))),[circle("qaz-marks-dot","#87c83a")]);
 put("qaz-measure",measureData,[fill("qaz-measure-fill","#ffbb44",.18),line("qaz-measure-line","#e98b1d",3),circle("qaz-measure-dot","#e98b1d")]);
 put("qaz-field",FC([]),[line("qaz-field-line","#ef9d37",4)]);
 put("qaz-return",FC([]),[line("qaz-return-line","#c36bff",5)]);
 window.qazField?.paint();
 put("qaz-car",FC([]),[circle("qaz-car-dot","#ffbd49")]);window.qazNav?.paint();
 put("qaz-route",routeData,[line("qaz-route-outline","#173b66",8),line("qaz-route-line","#38a6ff",5)]);
}
function configureStyle(){
 const style=structuredClone(base);
 // Keep the full vector basemap underneath satellite for uncovered areas.
 if(mode!=="standard"){
 style.sources["qaz-satellite"]={type:"raster",tiles:[satURL],tileSize:256,minzoom:8,maxzoom:13,bounds:[46,40,88,56],attribution:"ESA WorldCover 2021 · CC BY 4.0"};
 const raster={id:"qaz-satellite-layer",type:"raster",source:"qaz-satellite",paint:{"raster-opacity":Math.min(.88,Number($("opacity").value)/100),"raster-fade-duration":150}};
 if(mode==="hybrid"){
 // Preserve real transportation geometry and labels above the imagery.
 const overlay=style.layers.filter(l=>(l.type==="line"&&/transportation|road|rail|boundary/.test((l["source-layer"]||"")+" "+l.id))||l.type==="symbol");
 const keep=new Set(overlay.map(l=>l.id));
 style.layers=[...style.layers.filter(l=>!keep.has(l.id)),raster,...overlay];
 }else style.layers.push(raster);
 }
 return style;
}
function setMode(next){if(!loaded||styleSwitch||next===mode)return;mode=next;styleSwitch=true;for(const id of ["standard","satellite","hybrid"])$(id).setAttribute("aria-pressed",String(id===mode));map.setStyle(configureStyle(),{diff:false});message(mode==="standard"?"Векторная карта":mode==="hybrid"?"Спутник + векторные дороги и названия":"Спутник ESA · вне покрытия видна векторная карта")}
for(const id of ["standard","satellite","hybrid"])$(id).onclick=()=>setMode(id);
$("opacity").oninput=()=>{if(map?.getLayer("qaz-satellite-layer"))map.setPaintProperty("qaz-satellite-layer","raster-opacity",Number($("opacity").value)/100)};
function valid(p){return Array.isArray(p)&&p.length>=2&&Number.isFinite(p[0])&&Number.isFinite(p[1])&&Math.abs(p[0])<=180&&Math.abs(p[1])<=85}
function marker(p,cls,text){const e=document.createElement("div");e.className=cls;if(text)e.textContent=text;return new maplibregl.Marker({element:e}).setLngLat(p).addTo(map)}
function focus(p,z=13){if(map&&valid(p))map.easeTo({center:p,zoom:Math.max(map.getZoom(),z),duration:350})}
function select(p,explicit=false){if(!valid(p))return;if(tool==="route"){if(window.qazRoute?.pick(p))return;if(stops.length>=8){message("Не более 8 точек");return}stops.push(p);drawStops();message("Точка "+stops.length+" добавлена")}else if(tool==="distance"||tool==="area"){measures.push(p);drawMeasure()}else if(tool==="mark"){const title=prompt("Название метки","Метка");if(title===null)return;saved.push({lng:p[0],lat:p[1],title:title.trim().slice(0,100)||"Метка"});persistMarks();message("Метка сохранена")}else if(explicit){searchMarker?.remove();searchMarker=marker(p,"qaz-pin");message(p[1].toFixed(6)+", "+p[0].toFixed(6))}}
function setTool(next){tool=tool===next?"":next;for(const [id,t] of [["routeMode","route"],["measure","distance"],["area","area"],["mark","mark"]])$(id).setAttribute("aria-pressed",String(tool===t));if(map)map.getCanvas().style.cursor=tool?"crosshair":"";message(tool?"Нажмите на карту или выберите результат поиска":"Просмотр карты")}
for(const [id,t] of [["routeMode","route"],["measure","distance"],["area","area"],["mark","mark"]])$(id).onclick=()=>{if(t==="distance"||t==="area"){measures=[];measureData=FC([]);dataSource("qaz-measure",measureData);$("measureInfo").textContent=""}setTool(t);if(innerWidth<=700&&tool)panel(false)};
$("quickRoute").onclick=()=>{panel(true);$("profile").scrollIntoView({block:"nearest"})};
function invalidateRoute(){window.qazNav?.reset();if($("routeSummary"))$("routeSummary").hidden=true;routeSeq++;routes=[];routeData=FC([]);dataSource("qaz-route",routeData);$("alternatives").replaceChildren();$("routeInfo").textContent="";$("build").disabled=false}
function drawStops(){invalidateRoute();window.qazRoute?.sync();stopMarkers.forEach(m=>m.remove());stopMarkers=[];$("stops").replaceChildren();stops.forEach((p,i)=>{stopMarkers.push(marker(p,"qaz-stop",i===0?"A":i===stops.length-1?"B":String(i+1)));const li=document.createElement("li");li.textContent=p[1].toFixed(5)+", "+p[0].toFixed(5)+" ";const b=document.createElement("button");b.textContent="×";b.setAttribute("aria-label","Удалить точку "+(i+1));b.onclick=()=>{stops.splice(i,1);drawStops()};li.append(b);$("stops").append(li)})}
$("clearRoute").onclick=()=>{stops=[];drawStops()};$("profile").onchange=()=>{invalidateRoute();window.qazRoute?.calculate()};
function decode(s){if(typeof s!=="string")throw Error("Нет геометрии");let i=0,lat=0,lon=0,out=[];function delta(){let v=0,shift=0,c;do{if(i>=s.length||shift>30)throw Error("Некорректная геометрия");c=s.charCodeAt(i++)-63;if(c<0||c>63)throw Error("Некорректная геометрия");v|=(c&31)<<shift;shift+=5}while(c>=32);return v&1?~(v>>1):v>>1}while(i<s.length){lat+=delta();lon+=delta();const p=[lon/1e6,lat/1e6];if(!valid(p))throw Error("Некорректная координата");out.push(p)}return out}
async function requestRoute(points,mode){if(navigator.onLine){try{return await get("/v1/web/route?"+new URLSearchParams({points:points.map(p=>p[1]+","+p[0]).join(";"),mode}))}catch(e){try{return await window.qazOfflineRoute.route(points,mode)}catch(local){throw Error(e.message+" · офлайн: "+local.message)}}}return window.qazOfflineRoute.route(points,mode)}
function routeCoords(trip){return trip.legs.flatMap(l=>decode(l.shape))}
function fit(points){if(!points.length)return;const bounds=new maplibregl.LngLatBounds();points.forEach(p=>bounds.extend(p));map.fitBounds(bounds,{padding:{top:85,bottom:90,left:!$("routePanel").hidden&&innerWidth>740?Math.min(410,innerWidth*.45):45,right:45},maxZoom:15,duration:450})}
function drawRoute(i){const trip=routes[i],points=routeCoords(trip);if(points.length<2)throw Error("Маршрут без геометрии");routeIndex=i;routeData=FC([F("LineString",points)]);dataSource("qaz-route",routeData);fit(points);window.qazRoute?.summary(trip);window.qazNav?.select(trip);$("routeInfo").textContent=trip.summary.length.toFixed(2)+" км · "+Math.round(trip.summary.time/60)+" мин\n"+trip.legs.flatMap(l=>(l.maneuvers||[]).map(m=>m.instruction)).filter(Boolean).join("\n");if(tool==="route")setTool("route")}
$("build").onclick=async()=>{if(!loaded||stops.length<2){message("Укажите минимум две точки");return}invalidateRoute();const seq=routeSeq;$("build").disabled=true;$("routeInfo").textContent="Расчёт маршрута…";try{const data=await requestRoute(stops.slice(),$("profile").value);if(seq!==routeSeq)return;routes=[data.trip,...(data.alternates||[]).map(a=>a.trip)].filter(Boolean);routes.forEach((t,i)=>{const b=document.createElement("button");b.textContent=Math.round(t.summary.time/60)+" мин · "+t.summary.length.toFixed(1)+" км";b.onclick=()=>{drawRoute(i);for(const x of $("alternatives").children)x.setAttribute("aria-pressed",String(x===b))};b.setAttribute("aria-pressed",String(i===0));$("alternatives").append(b)});drawRoute(0);message((routes[0].offline?"Офлайн-маршрут: ":"Маршрут построен: ")+routes[0].summary.length.toFixed(2)+" км")}catch(e){if(seq===routeSeq)$("routeInfo").textContent=!navigator.onLine?"Офлайн: "+e.message:/Failed to fetch|Load failed|NetworkError/i.test(e.message)?"Нет связи с сервером маршрутизации. Повторите запрос.":"Маршрут недоступен: "+e.message}finally{if(seq===routeSeq)$("build").disabled=false}};
let gpsWatch=null,lastRouteFix=null;
function stopGPS(){lastRouteFix=null;$("hudSpeed").textContent="—";$("hudAccuracy").textContent="—";$("hudAltitude").textContent="—";$("hudCoords").textContent="GPS выключен";if(gpsWatch!==null){navigator.geolocation.clearWatch(gpsWatch);gpsWatch=null} $("quickLocate").setAttribute("aria-pressed","false");$("locate").setAttribute("aria-pressed","false")}
function locate(){if(!loaded)return;if(!navigator.geolocation){message("GPS недоступен");return}if(gpsWatch!==null){stopGPS();message("GPS остановлен");return}let first=true;gpsWatch=navigator.geolocation.watchPosition(p=>{const ll=[p.coords.longitude,p.coords.latitude];lastRouteFix={xy:ll,at:p.timestamp,accuracy:p.coords.accuracy};window.qazField?.fix(p);window.qazNav?.fix(p);$("hudSpeed").textContent=Number.isFinite(p.coords.speed)?Math.round(p.coords.speed*3.6):"—";$("hudAccuracy").textContent=Math.round(p.coords.accuracy)+" м";$("hudAltitude").textContent=Number.isFinite(p.coords.altitude)?Math.round(p.coords.altitude)+" м":"—";$("hudCoords").textContent=ll[1].toFixed(5)+", "+ll[0].toFixed(5);if(gpsMarker)gpsMarker.setLngLat(ll);else gpsMarker=marker(ll,"qaz-location");if(first){focus(ll);first=false}message("GPS · точность "+Math.round(p.coords.accuracy)+" м")},()=>{stopGPS();message("GPS недоступен")},{enableHighAccuracy:true,timeout:12000,maximumAge:5000});$("quickLocate").setAttribute("aria-pressed","true");$("locate").setAttribute("aria-pressed","true")}
window.addEventListener("pagehide",stopGPS);
$("locate").onclick=locate;$("quickLocate").onclick=locate;
$("search").onsubmit=async e=>{e.preventDefault();if(!loaded)return;const seq=++searchSeq,list=$("results"),q=$("query").value.trim();list.replaceChildren();const m=q.match(/^(-?\d+(?:\.\d+)?)\s*[,; ]\s*(-?\d+(?:\.\d+)?)$/);if(m){const p=[Number(m[2]),Number(m[1])];if(valid(p)){focus(p);select(p,true);return}}try{const items=await get("/v1/web/search?q="+encodeURIComponent(q));if(seq!==searchSeq)return;if(!items.length)list.textContent="Ничего не найдено";for(const item of items){const p=[item.lon,item.lat];if(!valid(p))continue;const b=document.createElement("button");b.textContent=[item.name,item.address,item.house].filter(Boolean).join(" · ");b.onclick=()=>{focus(p);select(p,true);list.replaceChildren();if(innerWidth<=700)panel(false)};list.append(b)}}catch{if(seq===searchSeq)list.textContent="Поиск недоступен"}};
$("coverage").onclick=async()=>{if(!loaded)return;coverageOn=!coverageOn;$("coverage").setAttribute("aria-pressed",String(coverageOn));if(!coverageOn){coverageData=FC([]);dataSource("qaz-coverage",coverageData);return}try{const d=await get("/v1/web/coverage");if(coverageOn){coverageData=d;dataSource("qaz-coverage",d);message("Опубликовано участков: "+d.features.length)}}catch{coverageOn=false;$("coverage").setAttribute("aria-pressed","false");message("Покрытие недоступно")}};
let groundSeq=0,groundsStarted=false;
function groundButtons(){for(const id of ["grounds","hudGrounds"])$(id).setAttribute("aria-pressed",String(groundsOn))}
async function loadGrounds(){
 const seq=++groundSeq;groundButtons();
 if(!groundsOn){groundsData=FC([]);dataSource("qaz-grounds",groundsData);$("hudGroundCount").textContent="Угодья выключены";return}
 $("hudGroundCount").textContent="Загрузка участков…";
 let features=[],published=0,errors=0;
 function add(d,extra={}){for(const f of d.type==="FeatureCollection"?d.features:d.type==="Feature"?[d]:[]){if(!["Polygon","MultiPolygon"].includes(f.geometry?.type))continue;features.push({...f,properties:{...f.properties,...extra,name:f.properties?.name||extra.name||"Участок"}})}}
 function show(){if(seq!==groundSeq||!groundsOn)return;groundsData=FC(features.slice());dataSource("qaz-grounds",groundsData);$("hudGroundCount").textContent=features.length+" участков"+(errors?" · часть недоступна":"")}
 try{add(await get("/grounds-bundled.geojson"),{source_kind:"coverage"});show()}catch{errors++}
 if(seq!==groundSeq)return;
 try{const records=await get("/v1/catalog/grounds");if(!Array.isArray(records))throw Error("Каталог");for(let i=0;i<records.length;i+=4){if(seq!==groundSeq)return;await Promise.all(records.slice(i,i+4).map(async item=>{if(typeof item.ground_id!=="string")return;try{const d=await get("/v1/grounds/"+encodeURIComponent(item.ground_id)+"/geojson");if(seq!==groundSeq)return;add(d,{source_kind:"published",name:item.name||item.ground_id});published++}catch{errors++}}));show()}}catch{errors++}
 show();if(seq===groundSeq)message(features.length?"Участки: "+features.length+" · серверных записей: "+published:"Границы недоступны. Проверьте загрузку данных.")
}
function toggleGrounds(){if(!loaded)return;groundsOn=!groundsOn;loadGrounds()}
$("grounds").onclick=toggleGrounds;$("hudGrounds").onclick=toggleGrounds;
groundButtons();
function distance(a,b){const r=Math.PI/180,dl=(b[0]-a[0])*r,dp=(b[1]-a[1])*r,h=Math.sin(dp/2)**2+Math.cos(a[1]*r)*Math.cos(b[1]*r)*Math.sin(dl/2)**2;return 6371008.8*2*Math.asin(Math.sqrt(Math.min(1,h)))}
function drawMeasure(){const features=measures.map(p=>F("Point",p));let d=0;for(let i=1;i<measures.length;i++)d+=distance(measures[i-1],measures[i]);if(tool==="area"&&measures.length>=3){features.push(F("Polygon",[[...measures,measures[0]]]));let sum=0;for(let i=0;i<measures.length;i++){const a=measures[i],b=measures[(i+1)%measures.length];let dl=(b[0]-a[0])*Math.PI/180;dl=Math.atan2(Math.sin(dl),Math.cos(dl));sum+=dl*(2+Math.sin(a[1]*Math.PI/180)+Math.sin(b[1]*Math.PI/180))}$("measureInfo").textContent=(Math.abs(sum)*6371008.8**2/2e6).toFixed(3)+" км² (оценка)"}else{if(measures.length>=2)features.push(F("LineString",measures));$("measureInfo").textContent=(d/1000).toFixed(3)+" км"}measureData=FC(features);dataSource("qaz-measure",measureData);message($("measureInfo").textContent)}
$("clearTool").onclick=()=>{measures=[];measureData=FC([]);dataSource("qaz-measure",measureData);$("measureInfo").textContent="";if(tool)setTool(tool)};
try{saved=JSON.parse(localStorage.getItem("qaztrail.web.points")||"[]").filter(p=>valid([p.lng,p.lat]))}catch{saved=[]}
function renderMarks(){const box=$("markList");box.replaceChildren();saved.forEach((p,i)=>{const row=document.createElement("div"),b=document.createElement("button"),edit=document.createElement("button"),del=document.createElement("button");row.className="field-row";b.textContent=p.title||"Метка";b.onclick=()=>focus([p.lng,p.lat]);edit.textContent="Имя";edit.onclick=()=>{const n=prompt("Название",p.title||"Метка");if(n!==null){p.title=n.trim().slice(0,100)||"Метка";persistMarks()}};del.textContent="×";del.onclick=()=>{if(confirm("Удалить метку?")){saved.splice(i,1);persistMarks()}};row.append(b,edit,del);box.append(row)})}
function persistMarks(){renderMarks();dataSource("qaz-marks",FC(saved.map(p=>F("Point",[p.lng,p.lat],{title:p.title||"Метка"}))));try{localStorage.setItem("qaztrail.web.points",JSON.stringify(saved))}catch{message("Хранилище браузера недоступно")}}
$("clearMarks").onclick=()=>{if(confirm("Удалить локальные метки?")){saved=[];persistMarks()}};
function exportFile(name,text,type){const url=URL.createObjectURL(new Blob([text],{type})),a=document.createElement("a");a.href=url;a.download=name;a.click();setTimeout(()=>URL.revokeObjectURL(url),1000)}
$("export").onclick=()=>exportFile("qaz-trail.geojson",JSON.stringify(FC([...saved.map(p=>F("Point",[p.lng,p.lat],{title:p.title||"Метка"})),...routeData.features,...imported.features,...measureData.features])),"application/geo+json");
$("exportGPX").onclick=()=>{const wp=saved.map(p=>'<wpt lat="'+p.lat+'" lon="'+p.lng+'"/>').join(""),track=routeData.features.length?'<trk><name>QAZ TRAIL</name><trkseg>'+routeData.features[0].geometry.coordinates.map(p=>'<trkpt lat="'+p[1]+'" lon="'+p[0]+'"/>').join("")+'</trkseg></trk>':"";exportFile("qaz-trail.gpx",'<?xml version="1.0" encoding="UTF-8"?><gpx version="1.1" creator="QAZ TRAIL" xmlns="http://www.topografix.com/GPX/1/1">'+wp+track+'</gpx>',"application/gpx+xml")};
$("importTrack").onchange=async e=>{if(!loaded)return;const f=e.target.files[0];if(!f)return;try{if(f.size>5*1024**2)throw Error("Максимум 5 МиБ");const text=await f.text();let features=[];if(/\.gpx$/i.test(f.name)){const xml=new DOMParser().parseFromString(text,"application/xml");if(xml.querySelector("parsererror"))throw Error("Некорректный GPX");const point=n=>[Number(n.getAttribute("lon")),Number(n.getAttribute("lat"))];for(const seg of xml.getElementsByTagNameNS("*","trkseg")){const pts=Array.from(seg.getElementsByTagNameNS("*","trkpt"),point);if(pts.length>=2)features.push(F("LineString",pts))}for(const seg of xml.getElementsByTagNameNS("*","rte")){const pts=Array.from(seg.getElementsByTagNameNS("*","rtept"),point);if(pts.length>=2)features.push(F("LineString",pts))}for(const n of xml.getElementsByTagNameNS("*","wpt"))features.push(F("Point",point(n)))}else{const d=JSON.parse(text);features=d.type==="FeatureCollection"?d.features:d.type==="Feature"?[d]:[]}
const all=[];for(const f of features){const g=f.geometry;if(!g||!["Point","LineString","Polygon"].includes(g.type))throw Error("Поддерживаются Point, LineString, Polygon");const pts=g.type==="Point"?[g.coordinates]:g.type==="LineString"?g.coordinates:g.coordinates.flat();if(!pts.every(valid))throw Error("Некорректные координаты");all.push(...pts);if(all.length>50000)throw Error("Максимум 50 000 координат")}if(!all.length)throw Error("Нет объектов");imported=FC(features.map(f=>F(f.geometry.type,f.geometry.coordinates)));dataSource("qaz-imported",imported);fit(all);message("Импортировано объектов: "+features.length)}catch(err){message(err.message)}finally{e.target.value=""}};
async function boot(){
 try{
 if(!window.maplibregl)throw Error("MapLibre не загружен");
 if("serviceWorker" in navigator){try{await Promise.race([(async()=>{await navigator.serviceWorker.register("/sw.js");await navigator.serviceWorker.ready;if(!navigator.serviceWorker.controller)await new Promise(resolve=>navigator.serviceWorker.addEventListener("controllerchange",resolve,{once:true}))})(),new Promise(resolve=>setTimeout(resolve,4000))])}catch{}}
 base=await get(STYLE,15000);
 if(base.version!==8||!Array.isArray(base.layers))throw Error("Некорректный стиль карты");
 let camera={center:[67,48],zoom:4.5};try{const c=JSON.parse(localStorage.getItem("qaztrail.camera")||"null");if(c&&valid(c.center)&&Number.isFinite(c.zoom)){camera={center:c.center,zoom:Math.max(2,Math.min(19,c.zoom))};if(["standard","satellite","hybrid"].includes(c.mode))mode=c.mode}}catch{}
 for(const id of ["standard","satellite","hybrid"])$(id).setAttribute("aria-pressed",String(id===mode));
 map=new maplibregl.Map({container:"map",style:configureStyle(),...camera,maxZoom:19,minZoom:2,maxPitch:0,attributionControl:true});
 map.addControl(new maplibregl.NavigationControl({showCompass:true}),"top-right");map.addControl(new maplibregl.ScaleControl({unit:"metric"}),"bottom-left");
 map.on("style.load",()=>{paintOverlays();window.qazWeather?.paint();loaded=true;styleSwitch=false;if(!groundsStarted){groundsStarted=true;loadGrounds()}message(mode==="standard"?"Карта готова":mode==="hybrid"?"Гибрид · дороги и названия":"Спутник · Z8–13")});
 map.on("rotateend",()=>window.qazWeather?.paint());
 map.on("moveend",()=>{try{localStorage.setItem("qaztrail.camera",JSON.stringify({center:map.getCenter().toArray(),zoom:map.getZoom(),mode}))}catch{}});
 map.on("click",e=>{if(!loaded)return;if(window.qazWeather?.pick([e.lngLat.lng,e.lngLat.lat]))return;if(tool){select([e.lngLat.lng,e.lngLat.lat]);return}if(!map.getLayer("qaz-grounds-fill"))return;const hits=map.queryRenderedFeatures(e.point,{layers:["qaz-grounds-fill"]});if(hits.length){const p=hits.find(x=>x.properties.source_kind==="published")?.properties||hits[0].properties;const content=document.createElement("div"),title=document.createElement("strong"),note=document.createElement("p");title.textContent=p.name||"Участок";note.textContent=p.source_kind==="coverage"?"Ориентировочная зона покрытия. Не юридическая граница охотугодья.":"Опубликованная геометрия. Не подтверждает право охоты.";content.append(title,note);new maplibregl.Popup().setLngLat(e.lngLat).setDOMContent(content).addTo(map)}});
 map.on("error",e=>{if(!loaded)message("Ошибка загрузки карты: "+(e.error?.message||"проверьте соединение"))});
 }catch(e){message("Карта недоступна: "+e.message);$("mapStatus").style.pointerEvents="auto";const b=document.createElement("button");b.textContent="Повторить";b.onclick=()=>location.reload();$("mapStatus").append(" ",b)}
}
function networkHUD(){$("hudNetwork").textContent=navigator.onLine?"ONLINE":"OFFLINE";$("hudNetwork").dataset.online=String(navigator.onLine)}
window.addEventListener("online",networkHUD);window.addEventListener("offline",networkHUD);networkHUD();
renderMarks();
boot();
