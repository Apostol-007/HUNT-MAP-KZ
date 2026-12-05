const test=require("node:test"),assert=require("node:assert/strict"),{graph,path,route}=require("../site/routing-worker.js");
const line=(coordinates,properties={highway:"residential"})=>({type:"Feature",geometry:{type:"LineString",coordinates},properties});
const fc=(...features)=>({type:"FeatureCollection",features});
test("same segment and long edge projection",()=>{const g=graph(fc(line([[76,43],[76.01,43]])),"auto");const p=path(g,[76.002,43],[76.008,43]);assert.equal(p.length,2);assert.ok(Math.abs(p[0][0]-76.002)<1e-8)});
test("oneway reverse refused",()=>{const g=graph(fc(line([[76,43],[76.01,43]],{highway:"residential",oneway:"yes"})),"auto");assert.throws(()=>path(g,[76.008,43],[76.002,43]),/Нет непрерывного/)});
test("private and untagged excluded",()=>{assert.throws(()=>graph(fc(line([[76,43],[76.01,43]],{highway:"residential",access:"private"})),"auto"));assert.throws(()=>graph(fc(line([[76,43],[76.01,43]],{})),"auto"))});
test("crossing without shared node disconnected",()=>{const g=graph(fc(line([[76,43],[76.01,43]]),line([[76.005,42.995],[76.005,43.005]])),"auto");assert.throws(()=>path(g,[76.001,43],[76.005,43.004]))});
test("off network rejected",()=>{const g=graph(fc(line([[76,43],[76.01,43]])),"auto");assert.throws(()=>path(g,[76,43.01],[76.01,43]))});
test("trip is marked offline",()=>{const t=route(fc(line([[76,43],[76.01,43]])),[[76.001,43],[76.009,43]],"auto").trip;assert.equal(t.offline,true);assert.ok(t.summary.length>0&&t.legs[0].shape)});

test("adjacent packages connect at shared node",()=>{const g=graph([fc(line([[76,43],[76.01,43]])),fc(line([[76.01,43],[76.02,43]]))],"auto");assert.equal(path(g,[76.001,43],[76.019,43]).length,3)});
test("separate packages do not invent links",()=>{const g=graph([fc(line([[76,43],[76.01,43]])),fc(line([[76.011,43],[76.02,43]]))],"auto");assert.throws(()=>path(g,[76.001,43],[76.019,43]))});
