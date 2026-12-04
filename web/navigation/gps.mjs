// Browser GPS continuity policy aligned with HuntCore. Coordinates in WGS84.
export function distance(a,b) {
  const rad = Math.PI/180;
  const h = Math.sin((b.lat-a.lat)*rad/2)**2 + Math.cos(a.lat*rad)*Math.cos(b.lat*rad)*Math.sin((b.lon-a.lon)*rad/2)**2;
  return 6371000*2*Math.atan2(Math.sqrt(Math.max(0,h)),Math.sqrt(Math.max(0,1-h)));
}
export class GPSContinuityFilter {
  accepted = null;
  candidate = null;
  reacquired = false;
  accept(fix) {
    this.reacquired = false;
    if (!fix || ![fix.lat,fix.lon,fix.accuracy,fix.timestamp].every(Number.isFinite) || Math.abs(fix.lat)>90 || Math.abs(fix.lon)>180 || fix.accuracy<0 || fix.accuracy>100) return false;
    const previous = this.accepted;
    if (!previous) { this.accepted={...fix}; return true; }
    const dt=(fix.timestamp-previous.timestamp)/1000;
    if (dt<=0) return false;
    const plausible=(a,b)=>b.timestamp>a.timestamp && distance(a,b)<=80*(b.timestamp-a.timestamp)/1000+a.accuracy+b.accuracy;
    if (dt>120 || plausible(previous,fix)) {
      this.reacquired=dt>120;
    } else {
      const p=this.candidate, gap=p?(fix.timestamp-p.timestamp)/1000:0;
      if (!(p && gap>=1 && gap<=15 && plausible(p,fix) && distance(p,fix)<=p.accuracy+fix.accuracy+30)) {
        this.candidate={...fix}; return false;
      }
      this.reacquired=true;
    }
    this.accepted={...fix}; this.candidate=null; return true;
  }
}
