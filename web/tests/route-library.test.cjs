const test=require("node:test"),assert=require("node:assert/strict"),c=require("../site/route-library-core.js");const t={mode:"auto",summary:{length:10,time:600},legs:[{shape:"a"},{shape:"b"}]},decode=s=>s==="a"?[[76,43],[76.1,43]]:[[76.1,43],[76.2,43]];
test("legacy route recovers endpoints for each leg",()=>assert.deepEqual(c.validate(t,decode).stops,[[76,43],[76.1,43],[76.2,43]]));
test("original requested stops retained",()=>{const p=[[76,43],[76.11,43],[76.2,43]];assert.deepEqual(c.validate({...t,requestedStops:p},decode).stops,p)});
test("invalid coordinates or summary rejected",()=>{assert.throws(()=>c.validate(t,()=>[[76,43],[76,99]]));assert.throws(()=>c.validate({...t,summary:{length:-1,time:5}},decode))});
test("GPX escapes names and preserves leg boundaries",()=>{const s=c.gpx("A & <B>",c.validate(t,decode).legs);assert.ok(s.includes("A &amp; &lt;B&gt;"));assert.equal((s.match(/<trkseg>/g)||[]).length,2);assert.ok(s.includes('lat="43" lon="76.2"'))});
