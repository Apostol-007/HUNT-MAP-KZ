"use strict";
// A browser stops GPS when the screen turns off: keep it on while recording or navigating.
(()=>{
let sentinel=null,pending=false;
async function sync(){
 const wanted=!document.hidden&&(document.body.classList.contains("navigating")||!!window.qazField?.recording());
 if(wanted&&!sentinel&&!pending&&navigator.wakeLock){pending=true;try{const s=await navigator.wakeLock.request("screen");sentinel=s;s.addEventListener("release",()=>{if(sentinel===s)sentinel=null})}catch{}finally{pending=false}}
 else if(!wanted&&sentinel){const s=sentinel;sentinel=null;try{await s.release()}catch{}}
}
document.addEventListener("visibilitychange",sync);setInterval(sync,3000);
})();
