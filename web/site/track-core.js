"use strict";
(function(root){
// Thin out a 1 Hz GPS stream. A standing user keeps the track alive once a minute.
const MIN_METERS=5,KEEP_ALIVE=60000,JOIN_METERS=50;
function keep(prev,next,distance){if(!prev)return true;const dt=next.at-prev.at;if(!(dt>=1000))return false;return dt>=KEEP_ALIVE||distance(prev.xy,next.xy)>=MIN_METERS}
// A pause that ends where it began leaves no unknown section on the way back.
function returnable(segments,distance){const s=segments.filter(x=>x.length);for(let i=1;i<s.length;i++)if(distance(s[i-1].at(-1).xy,s[i][0].xy)>JOIN_METERS)return false;return s.length>0}
const xml=s=>String(s).replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"})[c]).replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/g,"");
function gpx(track){const seg=track.segments.filter(s=>s.length).map(s=>"<trkseg>"+s.map(p=>'<trkpt lat="'+p.xy[1]+'" lon="'+p.xy[0]+'">'+(Number.isFinite(p.alt)?"<ele>"+p.alt+"</ele>":"")+"<time>"+new Date(p.at).toISOString()+"</time></trkpt>").join("")+"</trkseg>").join("");return '<?xml version="1.0" encoding="UTF-8"?><gpx version="1.1" creator="QAZ TRAIL" xmlns="http://www.topografix.com/GPX/1/1"><trk><name>'+xml(track.name)+"</name>"+seg+"</trk></gpx>"}
const api={keep,returnable,gpx,xml};if(typeof module!=="undefined")module.exports=api;else root.qazTrackCore=api;
})(globalThis);
