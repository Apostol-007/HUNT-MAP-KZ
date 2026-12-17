const test=require("node:test"),assert=require("node:assert/strict"),c=require("../site/marks-core.js");
const m={id:"12345678-1234-1234-1234-123456789abc",title:"Лагерь",coordinate:{latitude:43,longitude:76},symbol:"tent.fill",colorHex:"#ff9f0a"};
test("IPA coordinates accepted",()=>{const v=c.normalize(m);assert.equal(v.lat,43);assert.equal(v.kind,"Лагерь");assert.equal(v.colorHex,"#FF9F0A")});
test("duplicate IDs do not overwrite",()=>{const v=c.normalize(m),r=c.merge([v],[{...m,title:"new"}],()=> "new");assert.equal(r.skipped,1);assert.equal(r.result[0].title,"Лагерь")});
test("invalid coordinates rejected",()=>assert.throws(()=>c.normalize({...m,lat:91})));
test("merge rejects malformed file without mutating existing",()=>{const a=[c.normalize(m)];assert.throws(()=>c.merge(a,[{title:"x",lat:0,lng:0},{title:"bad"}],()=>"new"));assert.equal(a.length,1)});
