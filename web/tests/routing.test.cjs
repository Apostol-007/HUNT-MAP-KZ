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

test("4x4 cannot use foot-only or private roads",()=>{for(const properties of [{highway:"footway"},{highway:"track",access:"private"},{highway:"track",motor_vehicle:"no"},{highway:"track",smoothness:"impassable"},{highway:"track",ford:"yes"}])assert.throws(()=>graph(fc(line([[76,43],[76.01,43]],properties)),"offroad"))});
test("4x4 respects one way",()=>{const g=graph(fc(line([[76,43],[76.01,43]],{highway:"track",oneway:"yes"})),"offroad");assert.throws(()=>path(g,[76.008,43],[76.002,43]))});
test("car avoids rough route when paved alternative exists",()=>{const a=[76,43],b=[76.01,43],c=[76.005,43.002],d=fc(line([a,b],{highway:"track",surface:"dirt"}),line([a,c,b],{highway:"residential",surface:"asphalt"}));assert.equal(path(graph(d,"auto"),a,b).length,3);assert.equal(path(graph(d,"offroad"),a,b).length,2)});
test("offroad ETA is based on physical distance",()=>{const t=route(fc(line([[76,43],[76.01,43]],{highway:"track"})),[[76.001,43],[76.009,43]],"offroad").trip;assert.equal(t.mode,"offroad");assert.ok(Math.abs(t.summary.time-t.summary.length*180)<.01)});

test("overlapping identical packs deduplicate edges",()=>{const p=fc(line([[76,43],[76.01,43]]));const g=graph([p,p],"auto");assert.equal(g.segments.length,1);assert.equal(g.edges[0].length,1);assert.equal(g.edges[1].length,1)});
test("A star retains weighted road choice",()=>{const a=[76,43],b=[76.01,43],c=[76.005,43.002];const d=fc(line([a,b],{highway:"track"}),line([a,c,b]));assert.equal(path(graph(d,"auto"),a,b).length,3)});
