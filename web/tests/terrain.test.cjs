const test=require("node:test"),assert=require("node:assert/strict"),c=require("../site/terrain-core.js");
test("tile names and dimensions",()=>{assert.equal(c.tileName([76.5,43.2]),"N43E076.hgt");assert.equal(c.tileName([-1.2,-2.5]),"S03W002.hgt");assert.equal(c.dimension(1201*1201*2),1201);assert.equal(c.dimension(30),0)});
test("big endian elevation and nodata",()=>{const b=new ArrayBuffer(1201*1201*2),v=new DataView(b);v.setInt16(0,100);v.setInt16(2,200);v.setInt16(2402,300);v.setInt16(2404,400);assert.ok(Math.abs(c.elevation(b,[76+.5/1200,44-.5/1200])-250)<.001);v.setInt16(0,-32768);assert.equal(c.elevation(b,[76+.5/1200,44-.5/1200]),null)});
test("profile never bridges missing values",()=>{const s=c.stats([{d:0,h:100},{d:100,h:120},{d:200,h:null},{d:300,h:400},{d:400,h:380}]);assert.equal(s.count,4);assert.equal(s.up,20);assert.equal(s.down,20);assert.equal(s.grade,20)});
test("stations bounded",()=>{const s=c.stations([[76,43],[77,43]],()=>100000);assert.equal(s.length,512);assert.equal(s.at(-1).d,100000)});
test("sun at equator noon and midnight",()=>{assert.ok(c.sunAltitude(Date.UTC(2026,2,20,12),[0,0])>80);assert.ok(c.sunAltitude(Date.UTC(2026,2,20,0),[0,0])< -80)});

test("relief grid derives from actual HGT heights",()=>{const b=new ArrayBuffer(1201*1201*2),v=new DataView(b);for(let i=0;i<b.byteLength;i+=2)v.setInt16(i,1234);const r=c.relief(b,76,43,4);assert.equal(r.faces.length,32);assert.ok(r.heights.every(h=>Math.abs(h-1234)<1e-6))});
test("relief excludes missing elevation",()=>{const b=new ArrayBuffer(1201*1201*2),v=new DataView(b);for(let i=0;i<b.byteLength;i+=2)v.setInt16(i,-32768);assert.equal(c.relief(b,76,43,4).faces.length,0)});
