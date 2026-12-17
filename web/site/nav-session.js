"use strict";
(function(root){
const KEY="qaztrail.navigation.session.v1",TTL=7*86400000;
function validate(s,decode,routeValidator,now=Date.now()){if(!s||s.version!==1||!Number.isFinite(s.updated)||s.updated<now-TTL||s.updated>now+5000||!Number.isFinite(s.progress)||s.progress<0)throw Error("Сессия устарела или повреждена");const v=routeValidator(s.trip,decode),count=v.legs.reduce((n,l)=>n+l.length,0);if(s.progress>count-1)throw Error("Некорректный прогресс");return {...s,stops:v.stops}}
function encode(trip,progress,now=Date.now()){const raw=JSON.stringify({version:1,trip,progress,updated:now});if(raw.length>2000000)throw Error("Сессия слишком велика для локального сохранения");return raw}
const api={KEY,TTL,validate,encode};if(typeof module!=="undefined")module.exports=api;else root.qazNavSession=api;
})(globalThis);
