"use strict";
(function(root){
const MAX_VERTICES=180000,MAX_FEATURES=40000;
const point=p=>Array.isArray(p)&&p.length>=2&&Number.isFinite(p[0])&&Number.isFinite(p[1])&&Math.abs(p[0])<=180&&Math.abs(p[1])<=85;
function normalize(raw){
 if(raw?.type!=="FeatureCollection"||!Array.isArray(raw.features)||raw.features.length>MAX_FEATURES)throw Error("Неверный GeoJSON или превышен лимит объектов");
 let vertices=0,w=Infinity,s=Infinity,e=-Infinity,n=-Infinity;const features=[];
 function coord(p){if(!point(p)||++vertices>MAX_VERTICES)throw Error("Некорректная координата или превышен лимит 180 000 вершин");w=Math.min(w,p[0]);e=Math.max(e,p[0]);s=Math.min(s,p[1]);n=Math.max(n,p[1]);return p.slice(0,2)}
 function line(a,min=2){if(!Array.isArray(a)||a.length<min)throw Error("Некорректная геометрия");return a.map(coord)}
 function ring(a){const p=line(a,4);if(p[0][0]!==p.at(-1)[0]||p[0][1]!==p.at(-1)[1])throw Error("Незамкнутый контур");return p}
 function polygon(a){if(!Array.isArray(a)||!a.length)throw Error("Пустой полигон");return a.map(ring)}
 for(const f of raw.features){
  const g=f?.geometry,p=f?.properties||{},tag=k=>typeof (p[k]??p.tags?.[k])==="string"?(p[k]??p.tags[k]).slice(0,120):"";
  const h=tag("highway"),natural=tag("natural"),water=tag("water"),land=tag("landuse"),place=tag("place"),building=tag("building");
  let kind=h?"road":tag("railway")?"rail":tag("waterway")||water||natural==="water"?"water":building?"building":land||["wood","scrub","grassland"].includes(natural)?"land":tag("boundary")?"boundary":place?"place":"";
  if(!kind||!g)continue;
  let c;switch(g.type){case "Point":c=coord(g.coordinates);break;case "MultiPoint":c=line(g.coordinates,1);break;case "LineString":c=line(g.coordinates);break;case "MultiLineString":if(!Array.isArray(g.coordinates)||!g.coordinates.length)throw Error("Пустая линия");c=g.coordinates.map(a=>line(a));break;case "Polygon":c=polygon(g.coordinates);break;case "MultiPolygon":if(!Array.isArray(g.coordinates)||!g.coordinates.length)throw Error("Пустой полигон");c=g.coordinates.map(polygon);break;default:continue}
  features.push({type:"Feature",geometry:{type:g.type,coordinates:c},properties:{kind,highway:h,name:tag("name:ru")||tag("name")||tag("name:kk"),surface:tag("surface")}});
 }
 if(!features.length)throw Error("Нет поддерживаемых картографических объектов");
 if(e-w>3||n-s>3)throw Error("Разделите карту на районы до 3° × 3°");
 return {data:{type:"FeatureCollection",features},bounds:[w,s,e,n],vertices};
}
const api={normalize};if(typeof module!=="undefined")module.exports=api;else root.qazVectorCore=api;
})(globalThis);
