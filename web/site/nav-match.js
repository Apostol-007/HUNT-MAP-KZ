"use strict";
(function(root){
// Prefer the current route section at junctions. Only search further ahead
// when local matching fails. Never silently skip an intermediate destination.
function match({points,cursor,progress,legEnds,threshold,project,reacquire=false}){
const end=legEnds.find(i=>i>progress+0.001)??points.length-1,start=Math.max(0,cursor-2),limit=Math.min(end,points.length-1);
function scan(from,to){let best={d:Infinity,index:cursor,t:0};for(let i=from;i<to;i++){const q=project(points[i],points[i+1]);if(Number.isFinite(q.d)&&q.d<best.d){best={d:q.d,index:i,t:q.t}}}return best}
const local=scan(start,Math.min(limit,cursor+151));if(local.d<=threshold)return local;
if(reacquire||local.d>threshold){const far=scan(Math.min(limit,cursor+151),limit);if(far.d<local.d)return far}
return local
}
const api={match};if(typeof module!=="undefined")module.exports=api;else root.qazNavMatch=api;
})(globalThis);
