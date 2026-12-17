const test=require("node:test"),assert=require("node:assert/strict"),c=require("../site/astro-core.js");
test("equinox day length near twelve hours",()=>{const t=Date.UTC(2026,2,20);const e=c.events(t,t+86400000,[0,0]);assert.ok(e.sunrise<e.sunset);assert.ok(e.daylight>11*3600000&&e.daylight<13*3600000);assert.ok(e.illumination>=0&&e.illumination<=1)});
test("polar day has no fabricated crossing",()=>{const t=Date.UTC(2026,5,21);const e=c.events(t,t+86400000,[0,80]);assert.equal(e.sunrise,null);assert.equal(e.sunset,null)});
test("wind from ahead and right",()=>{assert.ok(Math.abs(c.relativeWind(0,20,0).head-20)<.001);assert.ok(Math.abs(c.relativeWind(90,20,0).cross-20)<.001);assert.equal(c.relativeWind(0,20,0).downwind,180)});
