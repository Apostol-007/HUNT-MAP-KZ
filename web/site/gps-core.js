"use strict";
(function(root){
function read(position,now=Date.now()){const c=position?.coords,t=position?.timestamp;if(!c||!Number.isFinite(t)||t<now-30000||t>now+5000||!Number.isFinite(c.longitude)||Math.abs(c.longitude)>180||!Number.isFinite(c.latitude)||Math.abs(c.latitude)>85||!Number.isFinite(c.accuracy)||c.accuracy<0)return null;return {xy:[c.longitude,c.latitude],at:t,accuracy:c.accuracy,speed:Number.isFinite(c.speed)&&c.speed>=0?c.speed:null,altitude:Number.isFinite(c.altitude)?c.altitude:null,heading:Number.isFinite(c.heading)&&c.heading>=0&&c.heading<360?c.heading:null}}
function state(f,now=Date.now()){if(!f||now-f.at>30000||f.at>now+5000)return "waiting";return f.accuracy<=50?"precise":f.accuracy<=1000?"approximate":"coarse"}
function error(code){return code===1?"Геолокация запрещена. Разрешите доступ к местоположению в настройках сайта и устройства.":code===2?"Позиция временно недоступна. Ожидаем сигнал.":code===3?"Истекло время ожидания GPS. Продолжаем поиск.":"Геолокация недоступна"}
const api={read,state,error};if(typeof module!=="undefined")module.exports=api;else root.qazGPSCore=api;
})(globalThis);
