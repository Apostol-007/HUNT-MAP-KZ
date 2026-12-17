"use strict";
(function(root){
const text=(x,n)=>typeof x==="string"&&x.trim().length>0&&x.length<=n;
const date=x=>typeof x==="string"&&/^\d{4}-\d\d-\d\dT/.test(x)&&Number.isFinite(Date.parse(x));
function https(x){try{const u=new URL(x);return u.protocol==="https:"&&!!u.hostname&&!u.username&&!u.password}catch{return false}}
const keys=(o,k)=>o&&typeof o==="object"&&!Array.isArray(o)&&Object.keys(o).every(x=>k.includes(x));
function validate(p){if(!keys(p,["schema_version","source","source_url","license","generated_at","ground_id","taxa"])||p.schema_version!==1||!text(p.source,200)||!https(p.source_url)||!text(p.license,200)||!date(p.generated_at)||!text(p.ground_id,150)||!Array.isArray(p.taxa)||p.taxa.length>10000)throw Error("Некорректный каталог");
const seen=new Set();for(const t of p.taxa){if(!keys(t,["id","scientific_name","name_ru","name_kk","category","evidence_count","latest_evidence_at","source_record_url"])||!text(t.id,150)||seen.has(t.id)||!text(t.scientific_name,200)||!["confirmed","probable","historical","no_data"].includes(t.category)||!Number.isSafeInteger(t.evidence_count)||t.evidence_count<0||t.category==="confirmed"&&!t.evidence_count||t.name_ru!=null&&!text(t.name_ru,200)||t.name_kk!=null&&!text(t.name_kk,200)||t.latest_evidence_at!=null&&!date(t.latest_evidence_at)||t.source_record_url!=null&&!https(t.source_record_url))throw Error("Некорректная запись вида или запрещённые поля");seen.add(t.id)}return p}
function sanitize(o,locations,photos){const v={...o};if(!locations)for(const k of ["point","accuracyMeters","fixAt","altitudeMeters","groundID","groundName"])delete v[k];if(!photos)delete v.photoJPEG;return v}
const api={validate,sanitize};if(typeof module!=="undefined")module.exports=api;else root.qazLibraryCore=api;
})(globalThis);
