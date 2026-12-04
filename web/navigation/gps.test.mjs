import test from 'node:test';
import assert from 'node:assert/strict';
import {GPSContinuityFilter} from './gps.mjs';
const fix=(lat,seconds)=>({lat,lon:76,accuracy:5,timestamp:seconds*1000});
test('reject spike and duplicate',()=>{
 const f=new GPSContinuityFilter();
 assert.equal(f.accept(fix(43,0)),true);
 assert.equal(f.accept(fix(44,1)),false);
 assert.equal(f.accept(fix(43.0001,2)),true);
 assert.equal(f.accept(fix(43.0001,2)),false);
});
test('reacquire and signal segment break',()=>{
 const f=new GPSContinuityFilter();
 assert.equal(f.accept(fix(43,0)),true);
 assert.equal(f.accept(fix(44,1)),false);
 assert.equal(f.accept(fix(44.00001,3)),true);
 assert.equal(f.reacquired,true);
 assert.equal(f.accept(fix(45,124)),true);
 assert.equal(f.reacquired,true);
});
test('invalid coordinates',()=>{
 const f=new GPSContinuityFilter();
 assert.equal(f.accept(fix(91,0)),false);
 assert.equal(f.accept({...fix(43,0),accuracy:NaN}),false);
});
