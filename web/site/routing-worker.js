"use strict";
const valid=p=>Array.isArray(p)&&p.length>=2&&Number.isFinite(p[0])&&Number.isFinite(p[1])&&Math.abs(p[0])<=180&&Math.abs(p[1])<=85;
const dist=(a,b)=>{const r=Math.PI/180,h=Math.sin((b[1]-a[1])*r/2)**2+Math.cos(a[1]*r)*Math.cos(b[1]*r)*Math.sin((b[0]-a[0])*r/2)**2;return 12742017.6*Math.asin(Math.sqrt(Math.min(1,h)))};
const car=new Set("motorway motorway_link trunk trunk_link primary primary_link secondary secondary_link tertiary tertiary_link unclassified residential living_street service track road".split(" "));
const foot=new Set("footway path pedestrian steps track living_street residential service unclassified tertiary secondary primary road bridleway cycleway".split(" "));
const deny=new Set(["no","private","agricultural","forestry","destination","customers","delivery","permit"]);
function graph(d,mode){
 if(!["auto","pedestrian"].includes(mode))throw Error("Локальный граф: только авто и пешком");
 if(d?.type!=="FeatureCollection"||!Array.isArray(d.features))throw Error("Нужен GeoJSON дорожной сети");
 const nodes=[],edges=[],ids=new Map(),segments=[];let vertices=0;
 const node=(p,level)=>{const k=p[0].toFixed(6)+","+p[1].toFixed(6)+":"+level;if(ids.has(k))return ids.get(k);if(nodes.length>=200000)throw Error("Лимит 200 000 узлов");const i=nodes.length;ids.set(k,i);nodes.push(p.slice(0,2));edges.push([]);return i};
 for(const f of d.features){const p=f.properties||{},tag=k=>String(p[k]??p.tags?.[k]??"").trim().toLowerCase(),h=tag("highway");
 if(!(mode==="auto"?car:foot).has(h)||deny.has(tag("access"))||tag("construction")||tag("access:conditional")||tag("oneway:conditional")||tag("motor_vehicle:conditional")||tag("foot:conditional"))continue;
 if((mode==="auto"?["vehicle","motor_vehicle","motorcar"]:["foot"]).some(k=>deny.has(tag(k))||tag(k)==="use_sidepath"))continue;
 const one=tag("oneway"),backOnly=mode==="auto"&&one==="-1",direct=mode==="auto"&&(backOnly||["yes","true","1"].includes(one)||tag("junction")==="roundabout"||h==="motorway");
 const level=tag("layer")|| (tag("bridge")==="yes"?"1":tag("tunnel")==="yes"?"-1":"0");
 const lines=f.geometry?.type==="LineString"?[f.geometry.coordinates]:f.geometry?.type==="MultiLineString"?f.geometry.coordinates:[];
 for(const line of lines){if(!Array.isArray(line))continue;let prev=null;for(const p of line){if(++vertices>400000)throw Error("Слишком большой пакет");if(!valid(p)){prev=null;continue}const i=node(p,level);if(prev!==null&&prev!==i){const len=dist(nodes[prev],nodes[i]);if(len>0&&len<20000){const forward=!backOnly,backward=!direct||backOnly;segments.push({a:prev,b:i,len,forward,backward});if(forward)edges[prev].push([i,len]);if(backward)edges[i].push([prev,len])}}prev=i}}
 }
 if(!segments.length)throw Error("Нет доступной дорожной сети");return {nodes,edges,segments};
}
function snap(g,p){let best=null;const k=Math.max(.01,Math.cos(p[1]*Math.PI/180));for(const s of g.segments){const a=g.nodes[s.a],b=g.nodes[s.b],dx=(b[0]-a[0])*k,dy=b[1]-a[1],den=dx*dx+dy*dy;if(!den)continue;const t=Math.max(0,Math.min(1,((p[0]-a[0])*k*dx+(p[1]-a[1])*dy)/den)),xy=[a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t],d=dist(p,xy);if(!best||d<best.d)best={s,t,xy,d}}if(!best||best.d>50)throw Error("Точка дальше 50 м от доступной дороги");return best}
class Heap{constructor(){this.a=[]}push(v){const a=this.a;let i=a.length;a.push(v);while(i){const p=(i-1)>>1;if(a[p][0]<=v[0])break;a[i]=a[p];i=p}a[i]=v}pop(){const a=this.a,top=a[0],v=a.pop();if(a.length){let i=0;while(i*2+1<a.length){let j=i*2+1;if(j+1<a.length&&a[j+1][0]<a[j][0])j++;if(a[j][0]>=v[0])break;a[i]=a[j];i=j}a[i]=v}return top}}
function path(g,a,b){const from=snap(g,a),to=snap(g,b),n=g.nodes.length,S=n,T=n+1,extra=new Map(),add=(x,y,d)=>{if(!extra.has(x))extra.set(x,[]);extra.get(x).push([y,d])};if(from.s.forward)add(S,from.s.b,(1-from.t)*from.s.len);if(from.s.backward)add(S,from.s.a,from.t*from.s.len);if(to.s.forward)add(to.s.a,T,to.t*to.s.len);if(to.s.backward)add(to.s.b,T,(1-to.t)*to.s.len);
 if(from.t<1e-8)add(S,from.s.a,0);if(from.t>1-1e-8)add(S,from.s.b,0);if(to.t<1e-8)add(to.s.a,T,0);if(to.t>1-1e-8)add(to.s.b,T,0);
 if(from.s===to.s&&((from.s.forward&&to.t>=from.t)||(from.s.backward&&to.t<=from.t)))add(S,T,Math.abs(to.t-from.t)*from.s.len);
 const ds=new Float64Array(n+2).fill(Infinity),prev=new Int32Array(n+2).fill(-1),heap=new Heap();ds[S]=0;heap.push([0,S]);while(heap.a.length){const [cost,u]=heap.pop();if(cost!==ds[u])continue;if(u===T)break;for(const [v,len] of [...(g.edges[u]||[]),...(extra.get(u)||[])]){const d=cost+len;if(d<ds[v]){ds[v]=d;prev[v]=u;heap.push([d,v])}}}if(!Number.isFinite(ds[T]))throw Error("Нет непрерывного пути в загруженной сети");const pts=[];for(let i=T;i!==-1;i=prev[i])pts.push(i===S?from.xy:i===T?to.xy:g.nodes[i]);return pts.reverse().filter((p,i,a)=>!i||dist(p,a[i-1])>.01)}
function encode(pts){let a=0,b=0,out="";function enc(v){v=v<0?~(v<<1):v<<1;while(v>=32){out+=String.fromCharCode((32|(v&31))+63);v>>>=5}out+=String.fromCharCode(v+63)}for(const p of pts){const y=Math.round(p[1]*1e6),x=Math.round(p[0]*1e6);enc(y-a);enc(x-b);a=y;b=x}return out}
function route(data,stops,mode){const g=graph(data,mode),legs=[];let length=0;for(let i=1;i<stops.length;i++){const pts=path(g,stops[i-1],stops[i]);if(pts.length<2)throw Error("Точки совпадают");const len=pts.reduce((s,p,j)=>s+(j?dist(p,pts[j-1]):0),0);length+=len;legs.push({shape:encode(pts),maneuvers:[{begin_shape_index:0,instruction:"Следуйте по линии загруженной дороги"},{begin_shape_index:pts.length-1,instruction:"Конец участка маршрута"}]})}return {trip:{offline:true,mode,summary:{length:length/1000,time:length/(mode==="auto"?40:4.5)*3.6},legs}}}
if(typeof self!=="undefined")self.onmessage=e=>{try{const {id,data,stops,mode}=e.data;const result=stops?route(data,stops,mode):{nodes:graph(data,"pedestrian").nodes.length};self.postMessage({id,result})}catch(err){self.postMessage({id:e.data.id,error:err.message})}};
if(typeof module!=="undefined")module.exports={graph,path,route};
