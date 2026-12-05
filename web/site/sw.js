"use strict";
const SHELL="qaz-shell-v7.0",DATA="qaz-map-data-v1",MAX=3500;
const assets=["/","/index.html","/style.css?v=7.0","/map.js?v=6.7","/field.js?v=6.1","/offline.js?v=4.0","/vendor/maplibre-gl.js","/vendor/maplibre-gl.css","/manifest.webmanifest","/icon.svg","/grounds-bundled.geojson","/route-ui.js?v=5.3","/navigation.js?v=5.8","/weather.js?v=6.1","/weather-motion.js?v=5.1","/offline-routing.js?v=6.8","/routing-worker.js?v=6.6","/address-regions.js?v=6.8","/expedition.js?v=5.7","/terrain-core.js?v=6.5","/field-pro.js?v=6.5","/astro-core.js?v=6.1","/astro-ui.js?v=6.1","/library-core.js?v=6.2","/library-ui.js?v=6.4","/marks-core.js?v=6.3","/marks-ui.js?v=6.4","/library-extras.js?v=6.4","/relief.js?v=6.5","/vector-core.js?v=6.7","/vector-regions.js?v=6.8","/region-core.js?v=6.8","/region-bundles.js?v=6.9","/region-remote.js?v=6.9","/release-ui.js?v=7.0","/legal/index.json","/legal/approval-hunting-rules.pdf","/legal/approval-voucher-form-rules.pdf","/legal/wildlife-protection.pdf","/legal/rules-civil-service-weapons.pdf"];
self.addEventListener("install",e=>e.waitUntil((async()=>{const c=await caches.open(SHELL);await c.addAll(assets.map(u=>new Request(u,{cache:"reload"})));await self.skipWaiting()})()));
self.addEventListener("activate",e=>e.waitUntil((async()=>{for(const k of await caches.keys())if(k.startsWith("qaz-shell-")&&k!==SHELL)await caches.delete(k);await self.clients.claim()})()));
function allowed(u){return u.origin===self.location.origin&&(/^\/v1\/web\/(satellite\/|coverage$)|^\/v1\/catalog\/grounds$|^\/v1\/grounds\//.test(u.pathname))||u.protocol==="https:"&&u.hostname==="tiles.openfreemap.org"}
let queue=Promise.resolve();
function store(req,res){queue=queue.catch(()=>{}).then(async()=>{const c=await caches.open(DATA);await c.put(req,res);const keys=await c.keys();for(const k of keys.slice(0,Math.max(0,keys.length-MAX)))await c.delete(k)});return queue}
self.addEventListener("fetch",e=>{
 const req=e.request,u=new URL(req.url);if(req.method!=="GET")return;
 if(req.mode==="navigate"&&u.origin===self.location.origin&&(u.pathname==="/"||u.pathname==="/index.html")){e.respondWith((async()=>{const hit=await (await caches.open(SHELL)).match("/index.html");if(hit)return hit;return fetch(req)})());return}
 if(u.origin===self.location.origin&&assets.includes(u.pathname+u.search)){e.respondWith(caches.open(SHELL).then(async c=>(await c.match(req))||fetch(req)));return}
 if(!allowed(u))return;
 e.respondWith((async()=>{const pinned=u.origin===self.location.origin&&u.pathname.startsWith("/v1/web/satellite/")?await (await caches.open("qaz-pinned-satellite-v1")).match(req):null;if(pinned)return pinned;const c=await caches.open(DATA),hit=await c.match(req);if(hit&&!/\/v1\/(catalog\/grounds|grounds\/)/.test(u.pathname))return hit;let res;try{res=await fetch(req)}catch(e){if(hit)return hit;throw e}if(!res.ok&&hit)return hit;if(res.ok&&res.type!=="opaque"){try{await store(req,res.clone())}catch{}}return res})());
});
