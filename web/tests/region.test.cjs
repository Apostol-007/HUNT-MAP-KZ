const test=require("node:test"),assert=require("node:assert/strict"),c=require("../site/region-core.js"),v=require("../site/vector-core.js");const roads={type:"FeatureCollection",features:[{type:"Feature",properties:{highway:"residential"},geometry:{type:"LineString",coordinates:[[76,43],[76.1,43.1]]}}]},p={schema:"qaz-region-v1",id:"test",name:"Test",source:"OSM",license:"ODbL",map:roads,roads,addresses:[{lon:76.05,lat:43.05,name:"Test"}]};
test("unified pack accepted",()=>assert.equal(c.validate(p,v.normalize).addresses.length,1));
test("outside addresses refused",()=>assert.throws(()=>c.validate({...p,addresses:[{lon:80,lat:43,name:"x"}]},v.normalize)));
test("missing graph refused",()=>assert.throws(()=>c.validate({...p,roads:null},v.normalize)));
test("unsafe ID refused",()=>assert.throws(()=>c.validate({...p,id:"../x"},v.normalize)));
