const $=id=>document.getElementById(id);
let token='', devices=[], timer=null, generation=0, active=null;
const map=new maplibregl.Map({container:'map',center:[67,48],zoom:4,style:{version:8,sources:{osm:{type:'raster',tiles:['https://tile.openstreetmap.org/{z}/{x}/{y}.png'],tileSize:256,attribution:'© OpenStreetMap contributors'}},layers:[{id:'base',type:'raster',source:'osm'}]}});
map.addControl(new maplibregl.NavigationControl());
const markers=new Map();
function clear(){for(const marker of markers.values())marker.remove();markers.clear();devices=[];$('devices').replaceChildren();$('count').textContent='';}
function render(){
 const list=$('devices');list.replaceChildren();
 const query=$('search').value.toLowerCase();
 const visible=devices.filter(d=>d.label.toLowerCase().includes(query)&&$(d.status==='online'?'online':'offline').checked);
 const ids=new Set(visible.map(d=>d.id));
 for(const [id,m] of markers)if(!ids.has(id)){m.remove();markers.delete(id);}
 for(const d of visible){
  const has=Number.isFinite(d.lat)&&Number.isFinite(d.lon);
  const label=d.label+' · '+(d.status==='online'?'GPS актуален':'Последняя позиция');
  const button=document.createElement('button');button.textContent=label;button.disabled=!has;
  button.onclick=()=>map.flyTo({center:[d.lon,d.lat],zoom:13});list.append(button);
  if(!has){markers.get(d.id)?.remove();markers.delete(d.id);continue;}
  let m=markers.get(d.id);
  const color=d.status==='online'?'#25bd82':'#919aa3';
  if(m&&m.getElement().dataset.status!==d.status){m.remove();markers.delete(d.id);m=null;}
  if(!m){m=new maplibregl.Marker({color}).setLngLat([d.lon,d.lat]).addTo(map);m.getElement().dataset.status=d.status;markers.set(d.id,m);}
  m.setLngLat([d.lon,d.lat]);
  const detail=document.createElement('div');detail.textContent=label+' | ±'+Math.round(d.accuracy)+' м | '+new Date(d.measured_at*1000).toLocaleString();
  m.setPopup(new maplibregl.Popup().setDOMContent(detail));
 }
 $('count').textContent='Устройств: '+devices.length+' / актуальных: '+devices.filter(d=>d.status==='online').length;
}
function stop(){generation++;clearTimeout(timer);active?.abort();active=null;token='';clear();$('status').textContent='Нет подключения';}
async function refresh(epoch){
 if(!token||epoch!==generation)return;
 const controller=new AbortController();active=controller;
 const timeout=setTimeout(()=>controller.abort(),10000);
 try{
  const response=await fetch('/v1/monitoring/admin/devices',{headers:{Authorization:'Bearer '+token},cache:'no-store',signal:controller.signal});
  if(epoch!==generation)return;
  if([401,403].includes(response.status)){stop();$('status').textContent='Доступ отклонён';return;}
  if(!response.ok)throw Error('HTTP '+response.status);
  const body=await response.json();if(epoch!==generation)return;
  devices=body.devices;render();$('status').textContent='Обновлено: '+new Date().toLocaleTimeString();
 }catch(e){if(epoch===generation){clear();$('status').textContent='Связь потеряна';}}
 finally{clearTimeout(timeout);if(epoch===generation){active=null;timer=setTimeout(()=>refresh(epoch),5000);}}
}
$('login').onsubmit=e=>{e.preventDefault();const value=$('token').value;stop();token=value;$('token').value='';refresh(generation);};
$('logout').onclick=stop;
for(const id of ['online','offline','search'])$(id).addEventListener('input',render);
window.addEventListener('pagehide',stop);
