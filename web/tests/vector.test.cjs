const test=require("node:test"),assert=require("node:assert/strict"),c=require("../site/vector-core.js");const road={type:"Feature",properties:{highway:"primary",name:"Test"},geometry:{type:"LineString",coordinates:[[76,43],[76.01,43.01]]}};const fc=(...features)=>({type:"FeatureCollection",features});
test("real road preserved",()=>{const p=c.normalize(fc(road));assert.deepEqual(p.bounds,[76,43,76.01,43.01]);assert.equal(p.data.features[0].properties.kind,"road");assert.equal(p.vertices,2)});
test("invalid coordinates refused",()=>assert.throws(()=>c.normalize(fc({...road,geometry:{type:"LineString",coordinates:[[76,43],[76,95]]}}))));
test("unknown geometry not invented",()=>assert.throws(()=>c.normalize(fc({type:"Feature",geometry:{type:"Point",coordinates:[76,43]},properties:{}}))));
test("unclosed ring rejected",()=>assert.throws(()=>c.normalize(fc({type:"Feature",properties:{natural:"water"},geometry:{type:"Polygon",coordinates:[[[76,43],[76.1,43],[76.1,43.1],[76,43.1]]]}}))));
test("oversized geographic region refused",()=>assert.throws(()=>c.normalize(fc({...road,geometry:{type:"LineString",coordinates:[[76,43],[80,43]]}}))));
