const $=id=>document.getElementById(id);
const main=$("main"), dialog=$("dialog");
const tokenInput=$("token");
function apiToken(){return localStorage.getItem("posApiToken")||"";}
if(tokenInput){tokenInput.value=apiToken();tokenInput.onchange=()=>localStorage.setItem("posApiToken",tokenInput.value.trim());}
function apiFetch(url,options={}){const headers={...(options.headers||{})};const token=apiToken();if(token)headers.Authorization="Bearer "+token;return fetch(url,{...options,headers});}
const empty=()=>({format:"nasipadang-snapshot",version:1,exportedAtMillis:Date.now(),categories:[],foods:[],tables:[],orders:[],expenses:[]});
let state={data:empty(),revision:0,dirty:false}, section="Overview", period="DAY", offset=0, historyStatus="ALL", from="", to="", question="", answer="";
let includeExpenses=false, aiPeriod="DAY", aiBusy=false, aiAnswer="", aiError="", aiStatus="";
const expenseCategories={STOCK:"Stock / ingredients",RENT:"Rent",WAGES:"Staff wages",UTILITIES:"Utilities",OTHER:"Other"};
function saleLabel(o){
  if(o.channel==="DELIVERY"){
    const partner=({GRABFOOD:"GrabFood",SHOPEEFOOD:"ShopeeFood",OTHER:o.deliveryOtherName})[o.deliveryPartner];
    return partner?"Delivery · "+partner:"Delivery";
  }
  return ({DINE_IN:"Dine-in",TAKEAWAY:"Takeaway"})[o.channel]||(o.tableId?"Dine-in":"Takeaway");
}
function expenseMerge(old,incoming){
  const merged=new Map(old.map(e=>[e.id,e]));
  for(const e of incoming){
    const p=merged.get(e.id);
    if(!p||e.updatedAtMillis>p.updatedAtMillis||(e.updatedAtMillis===p.updatedAtMillis&&e.voided&&!p.voided))merged.set(e.id,e);
  }
  return [...merged.values()];
}
const money=n=>(n<0?"-":"")+"RM"+(Math.floor(Math.abs(n)/100))+"."+String(Math.abs(n)%100).padStart(2,"0");
const orderNo=o=>o.orderNo||String(o.id).slice(0,8).toUpperCase();
const dayFmt=new Intl.DateTimeFormat("en-CA",{timeZone:"Asia/Kuala_Lumpur",year:"numeric",month:"2-digit",day:"2-digit"});
function day(ms=Date.now()){const p=Object.fromEntries(dayFmt.formatToParts(new Date(ms)).map(x=>[x.type,x.value]));return p.year+"-"+p.month+"-"+p.day;}
function shift(d,n){const v=new Date(d+"T12:00:00Z");v.setUTCDate(v.getUTCDate()+n);return v.toISOString().slice(0,10);}
function monthShift(d,n){const v=new Date(d.slice(0,7)+"-01T12:00:00Z");v.setUTCMonth(v.getUTCMonth()+n);return v.toISOString().slice(0,10);}
function range(p,off,today=day()){
  if(p==="DAY"){const a=shift(today,off);return [a,shift(a,1)];}
  if(p==="WEEK"){const w=new Date(today+"T12:00:00Z").getUTCDay();const a=shift(today,-((w+6)%7)+off*7);return [a,shift(a,7)];}
  const a=monthShift(today,off);return [a,monthShift(a,1)];
}
function summary(data,[start,end]){
  let gross=0,refund=0,count=0,discount=0,cash=0,noncash=0;const items=new Map();
  const inRange=t=>t!=null&&day(t)>=start&&day(t)<end;
  for(const o of data.orders){
    if(!["PAID","REFUNDED"].includes(o.status)||!o.payment)continue;
    if(inRange(o.payment.paidAtMillis)){
      gross+=o.payment.amountSen;count++;discount+=o.discountSen||0;
      if(o.payment.method==="CASH")cash+=o.payment.amountSen;else noncash+=o.payment.amountSen;
      for(const l of o.lines||[]){
        const x=items.get(l.foodItemId)||{id:l.foodItemId,name:l.itemName,qty:0,revenue:0};
        x.qty+=l.quantity;x.revenue+=l.quantity*l.unitPriceSen;items.set(l.foodItemId,x);
      }
    }
    if(o.status==="REFUNDED"&&inRange(o.statusChangedAtMillis))refund+=o.payment.amountSen;
  }
  return {gross,refund,net:gross-refund,count,average:count?Math.round(gross/count):0,discount,cash,noncash,items:[...items.values()]};
}
const dtFmt=new Intl.DateTimeFormat("en-CA",{timeZone:"Asia/Kuala_Lumpur",year:"numeric",month:"2-digit",day:"2-digit",hour:"2-digit",minute:"2-digit",hourCycle:"h23"});
function dateTime(ms){if(ms==null)return "";const p=Object.fromEntries(dtFmt.formatToParts(new Date(ms)).map(x=>[x.type,x.value]));return p.year+"-"+p.month+"-"+p.day+" "+p.hour+":"+p.minute;}
function cashCalculation(o){
  if(!o||!o.payment||o.payment.method!=="CASH")return "";
  const total=o.payment.amountSen??o.totalSen??0,received=o.payment.amountReceivedSen??total,change=o.payment.changeSen??(received-total);
  return "Cash received "+money(received)+" − Total "+money(total)+" = Change "+money(change);
}
function cashSummary(date){
  const data=state.data;let opening=0,counted=null;
  for(const s of data.cashSessions||[])if(s.id===date){opening=s.openingCashSen||0;if(typeof s.countedCashSen==="number")counted=s.countedCashSen;}
  let cashSales=0,cashRefunds=0,otherCashIn=0,cashOut=0;
  for(const o of data.orders){
    if(!o.payment||!["PAID","REFUNDED"].includes(o.status)||o.payment.method!=="CASH")continue;
    if(day(o.payment.paidAtMillis)===date)cashSales+=o.payment.amountSen;
    if(o.status==="REFUNDED"&&day(o.statusChangedAtMillis)===date)cashRefunds+=o.payment.amountSen;
  }
  for(const m of data.cashMovements||[]){
    if(m.voided||m.date!==date)continue;
    if(m.direction==="IN")otherCashIn+=m.amountSen;else if(m.direction==="OUT")cashOut+=m.amountSen;
  }
  for(const e of data.expenses||[]){if(e.voided||e.date!==date)continue;cashOut+=e.amountSen;}
  const totalCashIn=cashSales+otherCashIn,totalCashOut=cashOut+cashRefunds,expected=opening+totalCashIn-totalCashOut;
  return {date,opening,cashSales,otherCashIn,totalCashIn,cashRefunds,cashOut,totalCashOut,expected,counted,discrepancy:counted==null?null:counted-expected};
}
function niceMaxSen(value){
  if(value<=0)return 100;
  const pow=Math.pow(10,Math.floor(Math.log10(value))),f=value/pow;
  return Math.ceil(f<=1?1:f<=2?2:f<=5?5:10)*pow;
}
function ringgitTick(sen){
  const v=Math.abs(sen)/100;
  return (sen<0?"-":"")+"RM"+v.toFixed(v>=10000?0:2);
}
function chartSvg(points,{xTitle,yTitle,line=false}={}){
  const NS="http://www.w3.org/2000/svg",W=760,H=280,left=80,right=18,top=34,bottom=62;
  const el=(tag,attrs,text)=>{const e=document.createElementNS(NS,tag);for(const [k,v] of Object.entries(attrs||{}))e.setAttribute(k,v);if(text!=null)e.textContent=text;return e;};
  const svg=el("svg",{viewBox:"0 0 "+W+" "+H,role:"img","aria-label":yTitle+" by "+xTitle,class:"chart"});
  const pw=W-left-right,ph=H-top-bottom;
  let maxV=0,minV=0;
  for(const p of points){maxV=Math.max(maxV,p[1]||0);minV=Math.max(minV,p[2]||0);}
  const high=niceMaxSen(Math.max(1000,maxV)),low=minV>0?-niceMaxSen(Math.max(1000,minV)):0;
  const yOf=v=>top+ph-(v-low)/(high-low)*ph;
  for(let i=0;i<=4;i++){
    const v=low+(high-low)*i/4,y=yOf(v);
    svg.append(el("line",{x1:left,x2:W-right,y1:y,y2:y,stroke:"#00000018","stroke-width":1}));
    svg.append(el("line",{x1:left-4,x2:left,y1:y,y2:y,stroke:"#493b32","stroke-width":1}));
    svg.append(el("text",{x:left-7,y:y+4,"text-anchor":"end","font-size":10,fill:"#3c2b20"},ringgitTick(v)));
  }
  svg.append(el("line",{x1:left,x2:W-right,y1:top+ph,y2:top+ph,stroke:"#493b32","stroke-width":1.5}));
  svg.append(el("line",{x1:left,x2:left,y1:top,y2:top+ph,stroke:"#493b32","stroke-width":1.5}));
  svg.append(el("text",{x:left,y:16,"font-size":11,fill:"#176a70"},yTitle));
  svg.append(el("text",{x:left+pw/2,y:H-16,"text-anchor":"middle","font-size":11,fill:"#176a70"},xTitle));
  if(!points.length){svg.append(el("text",{x:left+pw/2,y:top+ph/2,"text-anchor":"middle","font-size":12,fill:"#493b32"},"No data for this period."));return svg;}
  const slot=pw/points.length,zeroY=yOf(0);
  if(low<0)svg.append(el("line",{x1:left,x2:W-right,y1:zeroY,y2:zeroY,stroke:"#493b32","stroke-width":1.2}));
  if(line){
    const coords=points.map((p,i)=>[left+slot*(i+0.5),yOf(p[1]||0)]);
    svg.append(el("polyline",{fill:"none",stroke:"#b83c16","stroke-width":2.5,"stroke-linejoin":"round","stroke-linecap":"round",points:coords.map(c=>c[0].toFixed(1)+","+c[1].toFixed(1)).join(" ")}));
    points.forEach((p,i)=>{
      if((p[1]||0)<=0)return;
      const [x,y]=coords[i];
      svg.append(el("circle",{cx:x,cy:y,r:3.5,fill:"#b83c16"}));
      if(slot>=44)svg.append(el("text",{x,y:Math.max(12,y-8),"text-anchor":"middle","font-size":9,fill:"#3c2b20"},money(p[1])));
    });
  } else {
    const bw=Math.max(2,Math.min(28,slot*0.62));
    points.forEach((p,i)=>{
      const x=left+slot*(i+0.5),pos=p[1]||0,neg=p[2]||0;
      if(pos>0){const half=neg>0?bw/2:bw;svg.append(el("rect",{x:x-half,y:yOf(pos),width:half*2,height:Math.max(0,zeroY-yOf(pos)),fill:"#176a70"}));}
      if(neg>0){const half=pos>0?bw/2:bw;svg.append(el("rect",{x:x-half,y:zeroY,width:half*2,height:Math.max(0,yOf(-neg)-zeroY),fill:"#b83c16"}));}
    });
    if(points.length<=10)points.forEach((p,i)=>{
      const x=left+slot*(i+0.5);
      if((p[1]||0)>0)svg.append(el("text",{x,y:yOf(p[1])-5,"text-anchor":"middle","font-size":9,fill:"#3c2b20"},money(p[1])));
      if((p[2]||0)>0)svg.append(el("text",{x,y:Math.min(H-bottom-2,yOf(-p[2])+13),"text-anchor":"middle","font-size":9,fill:"#3c2b20"},money(p[2])));
    });
  }
  const every=Math.max(1,Math.ceil(points.length/Math.max(1,Math.floor(pw/70))));
  for(let i=0;i<points.length;i+=every)svg.append(el("text",{x:left+slot*(i+0.5),y:top+ph+18,"text-anchor":"middle","font-size":10,fill:"#3c2b20"},points[i][0]));
  return svg;
}
function salesSeries(r,period){
  if(period==="DAY"){
    const hours=Array.from({length:24},(_,i)=>[String(i).padStart(2,"0")+":00",0]);
    const hourFmt=new Intl.DateTimeFormat("en-GB",{timeZone:"Asia/Kuala_Lumpur",hour:"2-digit",hourCycle:"h23"});
    for(const o of state.data.orders){
      if(!["PAID","REFUNDED"].includes(o.status)||!o.payment)continue;
      if(day(o.payment.paidAtMillis)!==r[0])continue;
      hours[Number(hourFmt.format(new Date(o.payment.paidAtMillis)))][1]+=o.payment.amountSen;
    }
    return hours;
  }
  const out=[];
  for(let d=r[0];d<r[1];d=shift(d,1))out.push([d,summary(state.data,[d,shift(d,1)]).gross]);
  return out;
}
function flowSeries(r,period){
  const hourly=period==="DAY";
  const labels=hourly?Array.from({length:24},(_,i)=>String(i).padStart(2,"0")+":00"):(()=>{const a=[];for(let d=r[0];d<r[1];d=shift(d,1))a.push(d);return a;})();
  const map=new Map(labels.map(l=>[l,[l,0,0]]));
  const hourFmt=new Intl.DateTimeFormat("en-GB",{timeZone:"Asia/Kuala_Lumpur",hour:"2-digit",hourCycle:"h23"});
  const bucket=ms=>hourly?hourFmt.format(new Date(ms))+":00":day(ms);
  for(const o of state.data.orders){
    if(!o.payment||!["PAID","REFUNDED"].includes(o.status)||o.payment.method!=="CASH")continue;
    if(day(o.payment.paidAtMillis)>=r[0]&&day(o.payment.paidAtMillis)<r[1]){const k=bucket(o.payment.paidAtMillis);map.get(k)[1]+=o.payment.amountSen;}
    if(o.status==="REFUNDED"&&typeof o.statusChangedAtMillis==="number"&&day(o.statusChangedAtMillis)>=r[0]&&day(o.statusChangedAtMillis)<r[1]){const k=bucket(o.statusChangedAtMillis);map.get(k)[2]+=o.payment.amountSen;}
  }
  for(const m of state.data.cashMovements||[]){
    if(m.voided||m.date<r[0]||m.date>=r[1])continue;
    let k=m.date;
    if(hourly){const t=typeof m.createdAtMillis==="number"?m.createdAtMillis:null;k=t!=null&&day(t)===m.date?bucket(t):(m.direction==="IN"?"00:00":"12:00");}
    const slot=map.get(k);if(!slot)continue;
    if(m.direction==="IN")slot[1]+=m.amountSen;else if(m.direction==="OUT")slot[2]+=m.amountSen;
  }
  for(const e of state.data.expenses||[]){
    if(e.voided||e.date<r[0]||e.date>=r[1])continue;
    const k=hourly?"12:00":e.date,slot=map.get(k);if(slot)slot[2]+=e.amountSen;
  }
  return [...map.values()];
}
function advicePayload(q,p){
  const r=range(p,0),prevR=range(p,-1),s=summary(state.data,r),prev=summary(state.data,prevR);
  const channels={},methods={},topFoods={},lowFoods={},byExpense={};
  for(const o of state.data.orders){
    if(!["PAID","REFUNDED"].includes(o.status)||!o.payment||day(o.payment.paidAtMillis)<r[0]||day(o.payment.paidAtMillis)>=r[1])continue;
    const ch=saleLabel(o),m=o.payment.method||"Unknown";
    channels[ch]=(channels[ch]||0)+o.payment.amountSen;
    methods[m]=(methods[m]||0)+o.payment.amountSen;
  }
  const foods=[...s.items].sort((a,b)=>b.qty-a.qty);
  foods.slice(0,15).forEach(x=>topFoods[x.name]=x.qty);
  [...foods].reverse().slice(0,5).forEach(x=>lowFoods[x.name]=x.qty);
  let expensesSen=0;
  for(const e of state.data.expenses||[])if(!e.voided&&e.date>=r[0]&&e.date<r[1]){expensesSen+=e.amountSen;const n=expenseCategories[e.category]||e.category;byExpense[n]=(byExpense[n]||0)+e.amountSen;}
  const sales=salesSeries(r,p),peak=[...sales].filter(x=>x[1]>0).sort((a,b)=>b[1]-a[1])[0];
  const cash=cashSummary(shift(r[1],-1));
  return {question:q,period:p,dateRange:r[0]+" to "+shift(r[1],-1),grossSen:s.gross,refundSen:s.refund,netSen:s.net,payments:s.count,byChannel:channels,byMethod:methods,topFoods,discountSen:s.discount,cashSalesSen:s.cash,nonCashSalesSen:s.noncash,previousNetSen:prev.net,previousGrossSen:prev.gross,previousPayments:prev.count,previousRange:prevR[0]+" to "+shift(prevR[1],-1),expensesSen,byExpense,lowFoods,peakHour:peak?peak[0]:null,cash,reportingPeriodStart:null};
}
async function askOpenAi(){
  if(aiBusy)return;
  const q=question.trim();
  if(!q){status("Enter a sales question first.");return;}
  aiBusy=true;aiError="";aiAnswer="";render();
  try{
    const r=await apiFetch("/api/sales-advice",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(advicePayload(q,aiPeriod))});
    if(r.status===503){aiError="OpenAI is not set up on the service. Set OPENAI_API_KEY and OPENAI_MODEL, then restart the service.";return;}
    if(r.status===401){aiError="The service token was refused. Check the service token.";return;}
    if(!r.ok)throw Error("AI response failed");
    aiAnswer=(await r.json()).answer;
  }catch(e){aiError="OpenAI could not respond. Check the service address and try again.";}
  finally{aiBusy=false;render();}
}
function node(tag,text,cls){const e=document.createElement(tag);if(text!=null)e.textContent=text;if(cls)e.className=cls;return e;}
function button(label,fn,cls){const b=node("button",label,cls);b.type="button";b.onclick=fn;return b;}
function row(...children){const r=node("div",null,"row");r.append(...children);return r;}
function card(title){const c=node("section",null,"card");if(title)c.append(node("h2",title));return c;}
function toggle(label,checked,change){
  const wrap=node("label",null,"field"),input=node("input");input.type="checkbox";input.checked=checked;
  input.onchange=()=>change(input.checked);wrap.append(node("span",label),input);return wrap;
}
function status(t){$("status").textContent=t;}
function saveFile(name,data){const url=URL.createObjectURL(new Blob([JSON.stringify(data,null,2)],{type:"application/json"}));const a=node("a");a.href=url;a.download=name;a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);}
function dbOpen(){return new Promise((resolve,reject)=>{const r=indexedDB.open("nasi-dashboard",1);r.onupgradeneeded=()=>r.result.createObjectStore("state");r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error);});}
async function dbGet(){const db=await dbOpen();return new Promise((resolve,reject)=>{const tx=db.transaction("state","readonly");const r=tx.objectStore("state").get("workspace");r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error);tx.oncomplete=()=>db.close();});}
async function persist(){const db=await dbOpen();return new Promise((resolve,reject)=>{const tx=db.transaction("state","readwrite");tx.objectStore("state").put(state,"workspace");tx.oncomplete=()=>{db.close();resolve();};tx.onerror=()=>{db.close();reject(tx.error);};});}
async function changed(){state.dirty=true;await persist();render();status("Changes saved in this browser. Save to the local service when available.");}
function validate(data){
  if(!data||data.format!=="nasipadang-snapshot"||data.version!==1||!["categories","foods","tables","orders"].every(k=>Array.isArray(data[k])))throw Error("Unsupported snapshot.");
  for(const k of ["categories","foods","tables","orders"])if(data[k].some(x=>!x||typeof x.id!=="string")||new Set(data[k].map(x=>x.id)).size!==data[k].length)throw Error("Invalid IDs.");
  if(data.expenses!=null&&(!Array.isArray(data.expenses)||data.expenses.some(e=>!e||typeof e.id!=="string"||!expenseCategories[e.category]||!Number.isSafeInteger(e.amountSen)||e.amountSen<=0||!/^\d{4}-\d{2}-\d{2}$/.test(e.date)||!Number.isSafeInteger(e.updatedAtMillis))))throw Error("Invalid expenses.");
  return data;
}
function mergeSnapshot(incoming,keepMenu){
  validate(incoming);const old=state.data;
  const orders=new Map(old.orders.map(o=>[o.id,o]));
  const rank={UNPAID:0,PAID:1,CANCELLED:1,REFUNDED:2};
  for(const o of incoming.orders){const prev=orders.get(o.id);if(!prev||(rank[o.status]??0)>=(rank[prev.status]??0))orders.set(o.id,o);}
  const tables=new Map(old.tables.map(t=>[t.id,t]));incoming.tables.forEach(t=>tables.set(t.id,t));
  state.data={...incoming,categories:keepMenu?old.categories:incoming.categories,foods:keepMenu?old.foods:incoming.foods,
    tables:[...tables.values()],orders:[...orders.values()],expenses:expenseMerge(old.expenses||[],incoming.expenses||[])};
}
async function loadRemote(){
  const r=await apiFetch("/api/workspace");if(!r.ok)throw Error("Local service unavailable.");
  const remote=await r.json();if(remote.data)validate(remote.data);return remote;
}
async function sync(){
  if(!state.dirty){status("No unsaved changes.");return;}
  try{
    const r=await apiFetch("/api/workspace",{method:"PUT",headers:{"Content-Type":"application/json"},body:JSON.stringify({revision:state.revision,data:state.data})});
    if(r.status===409){status("The service has a newer copy. Export your snapshot before reloading.");return;}
    if(!r.ok)throw Error("Save failed.");
    state.revision=(await r.json()).revision;state.dirty=false;await persist();status("Saved to the local service.");
  }catch(e){status("Local service unavailable. Your browser copy is retained.");}
}
function showDialog(title,contents,actions){
  dialog.replaceChildren(node("h2",title),...contents,...actions,button("Close",()=>dialog.close()));dialog.showModal();
}
function field(label,value="",type="text"){
  const wrap=node("label",null,"field"), input=node("input");input.type=type;input.value=value;wrap.append(node("span",label),input);return [wrap,input];
}
function editCategory(c){
  const [f,input]=field("Category name",c?.name||"");
  showDialog(c?"Edit category":"Add category",[f],[button("Save",async()=>{
    const name=input.value.trim();if(!name||name.length>80){input.setCustomValidity("Enter up to 80 characters.");input.reportValidity();return;}
    if(state.data.categories.some(x=>x.id!==c?.id&&x.name.toLowerCase()===name.toLowerCase())){status("Category already exists.");return;}
    if(c)c.name=name;else state.data.categories.push({id:crypto.randomUUID(),name});
    dialog.close();await changed();
  })]);input.oninput=()=>input.setCustomValidity("");
}
function parseMoney(s){if(!/^\d{1,6}(\.\d{1,2})?$/.test(s.trim()))return null;const [a,b=""]=s.trim().split(".");const n=Number(a)*100+Number(b.padEnd(2,"0"));return n>0?n:null;}
function foodImage(photo){
  if(!photo)return node("span","🍽","food-placeholder");
  const img=node("img",null,"food-photo");img.alt="";img.src="data:image/jpeg;base64,"+photo;return img;
}
async function resizePhoto(file){
  const bitmap=await createImageBitmap(file);
  try{
    const scale=Math.min(1,512/Math.max(bitmap.width,bitmap.height));
    const canvas=document.createElement("canvas");canvas.width=Math.max(1,Math.round(bitmap.width*scale));
    canvas.height=Math.max(1,Math.round(bitmap.height*scale));
    canvas.getContext("2d").drawImage(bitmap,0,0,canvas.width,canvas.height);
    const photo=canvas.toDataURL("image/jpeg",.75).split(",")[1];
    if(!photo||photo.length>250000)throw Error("Photo is too large.");
    return photo;
  }finally{bitmap.close();}
}
function editFood(f){
  if(!state.data.categories.length){status("Add a category first.");return;}
  const [n,name]=field("Food name",f?.name||"");
  const [p,price]=field("Price (RM)",f?(f.priceSen/100).toFixed(2):"");price.inputMode="decimal";
  const catWrap=node("label",null,"field"), cat=node("select");catWrap.append(node("span","Category"),cat);
  state.data.categories.forEach(c=>{const o=node("option",c.name);o.value=c.id;cat.append(o);});if(f)cat.value=f.categoryId;
  const enabled=node("label",null,"field"), check=node("input");check.type="checkbox";check.checked=f?f.enabled:true;enabled.append(node("span","Available"),check);
  let photo=f?.photoBase64||null, loading=false;
  const photoField=node("label",null,"field"), picker=node("input"), preview=node("div",null,"row");
  picker.type="file";picker.accept="image/*";
  const refreshPhoto=()=>{preview.replaceChildren(foodImage(photo));if(photo)preview.append(button("Remove photo",()=>{photo=null;refreshPhoto();}));};
  refreshPhoto();photoField.append(node("span","Menu photo (optional)"),picker,preview);
  picker.onchange=async()=>{if(!picker.files[0])return;loading=true;try{photo=await resizePhoto(picker.files[0]);refreshPhoto();}
    catch(e){status("Could not open this photo.");}finally{loading=false;}};
  showDialog(f?"Edit food":"Add food",[n,p,catWrap,enabled,photoField],[button("Save",async()=>{
    if(loading){status("Please wait for the photo to finish loading.");return;}
    const label=name.value.trim(),sen=parseMoney(price.value);
    if(!label||label.length>80||sen==null){status("Enter a valid food name and price.");return;}
    if(state.data.foods.some(x=>x.id!==f?.id&&x.categoryId===cat.value&&x.name.toLowerCase()===label.toLowerCase())){status("Food already exists in this category.");return;}
    const value={id:f?.id||crypto.randomUUID(),categoryId:cat.value,name:label,priceSen:sen,enabled:check.checked};
    if(photo)value.photoBase64=photo;
    if(f&&!photo)delete f.photoBase64;
    if(f)Object.assign(f,value);else state.data.foods.push(value);dialog.close();await changed();
  })]);
}
function overview(){
  const r=range(period,offset),s=summary(state.data,r),prev=summary(state.data,range(period,offset-1));
  main.append(node("h2","Sales overview"),row(...["DAY","WEEK","MONTH"].map(p=>button(p.toLowerCase(),()=>{period=p;offset=0;render();},p===period?"active":"")),
    button("Print report",()=>window.print(),"primary")));
  main.append(row(button("Previous",()=>{offset--;render();}),node("strong",r[0]+" to "+shift(r[1],-1)),button("Next",()=>{offset=Math.min(0,offset+1);render();})));
  const grid=node("div",null,"grid");
  for(const [label,value] of [["Total sales",money(s.gross)],["Orders",s.count],["Average order value",money(s.average)],["Cash sales",money(s.cash)],["Non-cash sales",money(s.noncash)],["Total discounts",money(s.discount)],["Refunds",money(s.refund)],["Net sales",money(s.net)]]){
    const c=card();c.append(node("div",label,"muted"),node("div",String(value),"metric"));grid.append(c);
  }
  main.append(grid,node("p","Total sales is payments received after discounts. Net sales is total sales less refunds issued during the period. Only cash sales enter the physical cash drawer.","muted"),
    node("p","Previous period net: "+money(prev.net)+" · Change: "+money(s.net-prev.net),"muted"));
  const salesCard=card("Sales graph");
  salesCard.append(node("p","X-axis: "+(period==="DAY"?"time of payment (hour)":"date")+". Y-axis: sales in RM. Real payments in this period only.","muted"));
  if(!s.gross)salesCard.append(node("p","No payments in this period."));
  salesCard.append(chartSvg(salesSeries(r,period),{xTitle:period==="DAY"?"Time (hour of payment)":"Date",yTitle:"Sales (RM)",line:true}));
  main.append(salesCard);
  const flowCard=card("Cash In / Cash Out graph");
  flowCard.append(node("p","X-axis: "+(period==="DAY"?"time":"date")+". Y-axis: RM. Cash In is above zero (teal). Cash Out is below zero (orange). Expenses without a time appear at 12:00 on a one-day graph.","muted"));
  flowCard.append(chartSvg(flowSeries(r,period),{xTitle:period==="DAY"?"Time":"Date",yTitle:"Amount (RM)"}));
  main.append(flowCard);
  const channels=new Map(),methods=new Map();
  for(const o of state.data.orders){
    if(!["PAID","REFUNDED"].includes(o.status)||!o.payment||day(o.payment.paidAtMillis)<r[0]||day(o.payment.paidAtMillis)>=r[1])continue;
    const channel=saleLabel(o),method=o.payment.method||"Unknown";
    channels.set(channel,(channels.get(channel)||0)+o.payment.amountSen);
    methods.set(method,(methods.get(method)||0)+o.payment.amountSen);
  }
  for(const [title,values] of [["Sales by order type",channels],["Sales by payment method",methods]]){
    const box=card(title);box.append(node("p","Gross payments before refunds.","muted"));
    if(!values.size)box.append(node("p","No payments in this period."));
    for(const [label,value] of values)box.append(node("p",label+" · "+money(value)));
    main.append(box);
  }
  const cashDate=shift(r[1],-1),cs=cashSummary(cashDate),cashCard=card("Cash position · "+cashDate);
  for(const [label,value] of [["Opening cash",money(cs.opening)],["Cash sales",money(cs.cashSales)],["Other Cash In",money(cs.otherCashIn)],["Total Cash In",money(cs.totalCashIn)],["Cash Out",money(cs.totalCashOut)],["Expected cash in drawer",money(cs.expected)],["Actual counted cash",cs.counted==null?"Not counted yet":money(cs.counted)],["Cash discrepancy",cs.discrepancy==null?"Not available":money(cs.discrepancy)]])
    cashCard.append(node("p",label+" · "+value));
  cashCard.append(node("p","Cash sales are added from paid cash orders and are never recorded again by hand.","muted"));
  main.append(cashCard);
  main.append(toggle("Include Cash Out entries in net view",includeExpenses,v=>{includeExpenses=v;render();}));
  if(includeExpenses){
    const out=(state.data.expenses||[]).filter(e=>!e.voided&&e.date>=r[0]&&e.date<r[1]);
    const total=out.reduce((sum,e)=>sum+e.amountSen,0),box=card("Recorded Cash Out");
    for(const category of Object.keys(expenseCategories)){
      const amount=out.filter(e=>e.category===category).reduce((sum,e)=>sum+e.amountSen,0);
      if(amount)box.append(node("p",expenseCategories[category]+" · "+money(amount)));
    }
    box.append(node("p","Cash Out · "+money(total)),node("strong","Net sales less recorded Cash Out · "+money(s.net-total)),
      node("p","Includes only Cash Out entries recorded in this dashboard.","muted"));main.append(box);
  }
  const slips=state.data.orders.filter(o=>o.payment&&["PAID","REFUNDED"].includes(o.status)&&day(o.payment.paidAtMillis)>=r[0]&&day(o.payment.paidAtMillis)<r[1])
    .sort((a,b)=>b.payment.paidAtMillis-a.payment.paidAtMillis).slice(0,12);
  const slipsCard=card("Sales order slips");
  slipsCard.append(node("p","Paid orders in this period. Cash slips show the cash received and change calculation. Tap Details for the full slip.","muted"));
  if(!slips.length)slipsCard.append(node("p","No paid orders in this period."));
  for(const o of slips){
    const box=node("div",null,"slip");
    box.append(node("strong","Order "+orderNo(o)+" · "+saleLabel(o)+" · "+money(o.totalSen)));
    box.append(node("p",dateTime(o.payment.paidAtMillis)+" · Paid by "+(o.payment.method||"Unknown")+(o.status==="REFUNDED"?" · Refunded":"")));
    const lines=(o.lines||[]).map(l=>l.quantity+" × "+l.itemName);if(lines.length)box.append(node("p",lines.join(", ")));else if(o.description)box.append(node("p",o.description));
    const calc=cashCalculation(o);if(calc)box.append(node("strong",calc));
    box.append(button("Details",()=>orderDetails(o)));
    slipsCard.append(box);
  }
  main.append(slipsCard);
  const c=card("Itemised sales before refunds");
  if(!s.items.length)c.append(node("p","No itemised sales in this period."));
  const foodTotal=s.items.reduce((sum,x)=>sum+x.revenue,0);
  for(const x of s.items.sort((a,b)=>b.revenue-a.revenue))c.append(node("p",x.name+" · "+x.qty+" portions · "+money(x.revenue)+" · "+(foodTotal?(x.revenue*100/foodTotal).toFixed(1):"0")+"% of food revenue"));
  main.append(c,node("p","Quick totals do not include food quantities. Ingredient costs are not recorded yet.","muted"));
}
function history(){
  main.append(node("h2","Transaction history"));
  const select=node("select");for(const v of ["ALL","PAID","CANCELLED","REFUNDED"]){const o=node("option",v);o.value=v;select.append(o);}select.value=historyStatus;select.onchange=()=>{historyStatus=select.value;render();};
  const [a,ai]=field("From",from,"date"),[b,bi]=field("To",to,"date");
  ai.onchange=()=>{from=ai.value;render();};bi.onchange=()=>{to=bi.value;render();};main.append(row(select,a,b));
  const list=state.data.orders.filter(o=>o.status!=="UNPAID"&&(historyStatus==="ALL"||o.status===historyStatus))
    .filter(o=>{const d=day(o.statusChangedAtMillis||o.payment?.paidAtMillis||o.createdAtMillis);return (!from||d>=from)&&(!to||d<=to);})
    .sort((a,b)=>(b.statusChangedAtMillis||b.payment?.paidAtMillis||b.createdAtMillis)-(a.statusChangedAtMillis||a.payment?.paidAtMillis||a.createdAtMillis));
  if(!list.length)main.append(node("p","No matching transactions."));
  for(const o of list){
    const c=card("Order "+orderNo(o));
    c.classList.add("history-"+o.status.toLowerCase());
    const label=o.status.charAt(0)+o.status.slice(1).toLowerCase();
    const channel=saleLabel(o);
    c.append(node("p",label+" · "+channel+" · "+day(o.statusChangedAtMillis||o.payment?.paidAtMillis||o.createdAtMillis)+" · "+money(o.totalSen)),button("Details",()=>orderDetails(o)));main.append(c);
  }
}
function moneyOut(){
  main.append(node("h2","Cash Out"),node("p","Record expenses such as ingredients, rent or wages. These count as Cash Out.","muted"));
  main.append(button("Add expense",()=>{
    const [a,amount]=field("Amount (RM)"),[d,date]=field("Date",day(),"date"),[n,note]=field("Note (optional)");
    const wrap=node("label",null,"field"),cat=node("select");wrap.append(node("span","Category"),cat);
    for(const [key,label] of Object.entries(expenseCategories)){const option=node("option",label);option.value=key;cat.append(option);}
    showDialog("Add expense",[wrap,a,d,n],[button("Save expense",async()=>{
      const value=parseMoney(amount.value);
      if(value==null||!date.value||note.value.trim().length>200){status("Enter a valid amount, date and note.");return;}
      (state.data.expenses||=[]).push({id:crypto.randomUUID(),category:cat.value,amountSen:value,date:date.value,
        note:note.value.trim(),voided:false,updatedAtMillis:Date.now()});
      dialog.close();await changed();
    },"primary")]);
  },"primary"));
  const expenses=[...(state.data.expenses||[])].sort((a,b)=>b.date.localeCompare(a.date)||b.updatedAtMillis-a.updatedAtMillis);
  if(!expenses.length)main.append(node("p","No expenses recorded yet."));
  for(const e of expenses){
    const box=card(expenseCategories[e.category]||"Expense");
    box.append(node("p",e.date+" · "+money(e.amountSen)),node("p",e.note||""));
    if(e.voided)box.append(node("strong","Voided"));
    else box.append(button("Void expense",async()=>{
      if(!confirm("Void this expense? It will stop counting in reports."))return;
      e.voided=true;e.updatedAtMillis=Date.now();await changed();
    }));
    main.append(box);
  }
}
function orderDetails(o){
  const lines=(o.lines||[]).map(l=>node("p",l.quantity+" × "+l.itemName+" · "+money(l.quantity*l.unitPriceSen)));
  const charges=(o.charges||[]).map(c=>node("p",c.description+" · "+money(c.amountSen)));
  const contents=[node("p","Order "+orderNo(o)+" · "+saleLabel(o)+" · "+o.status),...lines,...charges];
  if(o.description)contents.push(node("p",o.description));
  if(o.discountSen)contents.push(node("p","Discount · -"+money(o.discountSen)));
  contents.push(node("strong","Total "+money(o.totalSen)));
  if(o.payment){
    contents.push(node("p","Paid by "+(o.payment.method||"Unknown")));
    if(o.payment.method==="CASH"){
      contents.push(node("p","Cash received "+money(o.payment.amountReceivedSen??o.payment.amountSen)));
      contents.push(node("p","Change "+money(o.payment.changeSen??0)));
      const calc=cashCalculation(o);
      if(calc)contents.push(node("strong",calc));
    }
  }
  if(o.statusReason)contents.push(node("p",o.statusReason));
  showDialog("Sales slip "+orderNo(o),contents,[]);
}
function menu(){
  const heading=node("div",null,"section-heading");
  const title=node("div");title.append(node("h2","Menu management"),node("p",state.data.foods.length+" foods · "+state.data.categories.length+" categories","muted"));
  heading.append(title,row(button("Add category",()=>editCategory(null)),button("Add food",()=>editFood(null),"primary")));
  const search=node("input");search.type="search";search.placeholder="Find food";search.setAttribute("aria-label","Find food");
  const groups=node("div",null,"menu-groups");
  main.append(heading,search,groups);
  for(const c of state.data.categories){
    const box=card();box.classList.add("menu-group");
    const head=node("div",null,"section-heading");head.append(node("h2",c.name),button("Edit category",()=>editCategory(c)));
    box.append(head);
    for(const f of state.data.foods.filter(x=>x.categoryId===c.id)){
      const item=row(foodImage(f.photoBase64),node("span",f.name+" · "+money(f.priceSen)+(f.enabled?"":" · Disabled")),button("Edit",()=>editFood(f)));
      item.classList.add("food-row");item.dataset.name=f.name.toLowerCase();box.append(item);
    }groups.append(box);
  }
  search.oninput=()=>{
    const q=search.value.trim().toLowerCase();
    for(const group of groups.children){
      const foods=[...group.querySelectorAll(".food-row")];
      foods.forEach(f=>f.hidden=!f.dataset.name.includes(q));
      group.hidden=!!q&&!foods.some(f=>!f.hidden);
    }
  };
  if(!state.data.categories.length)main.append(node("p","Import a tablet snapshot or add a category."));
  main.append(node("p","Export the menu and import it on the tablet to apply changes.","muted"));
}
function ask(q){
  const text=q.trim().toLowerCase(),has=(...words)=>words.some(w=>text.includes(w));
  const p=has("month","bulan")?"MONTH":has("week","minggu")?"WEEK":"DAY";
  const off=has("yesterday","semalam","last week","last month","minggu lepas","bulan lepas")?-1:0;
  const r=range(p,off),s=summary(state.data,r),label=r[0]+" to "+shift(r[1],-1);
  if(has("compare","banding")&&has("today","hari ini")&&has("yesterday","semalam")){
    const a=summary(state.data,range("DAY",0)),b=summary(state.data,range("DAY",-1));
    return "Net sales today "+money(a.net)+", yesterday "+money(b.net)+", change "+money(a.net-b.net)+".";
  }
  if(has("average","purata","avg"))return s.count?"Average payment for "+label+": "+money(s.average)+".":"No payments recorded for "+label+".";
  const food=state.data.foods.filter(f=>text.includes(f.name.toLowerCase())).sort((a,b)=>b.name.length-a.name.length)[0];
  if(food&&has("how many","portion","berapa","quantity","pcs")){
    const n=s.items.find(x=>x.id===food.id)?.qty||0;return food.name+": "+n+" portions for "+label+", before refunds.";
  }
  if(has("top","best","highest","terlaris","paling")){
    const revenue=has("revenue","hasil","ringgit"),top=s.items.sort((a,b)=>revenue?b.revenue-a.revenue:b.qty-a.qty)[0];
    return top?top.name+" led for "+label+": "+top.qty+" portions, "+money(top.revenue)+" before refunds.":"No itemised sales for "+label+".";
  }
  if(has("refund","pulangan"))return "Full refunds for "+label+": "+money(s.refund)+".";
  if(has("sales","jualan","earn","revenue","gross","net"))return "For "+label+", gross "+money(s.gross)+", refunds "+money(s.refund)+", net "+money(s.net)+" across "+s.count+" payments.";
  return "Ask about sales, refunds, average payments, top foods or portions.";
}
function assistant(){
  main.append(node("h2","Sales assistant"));
  const info=card("OpenAI advice");
  info.append(node("p",aiStatus==="configured"?"OpenAI is set up on the service. Ask a question to get advice with figures, reasons and a recommended action.":"OpenAI is not set up on the service yet. Add OPENAI_API_KEY and OPENAI_MODEL to the service environment, then restart the service. Local answers work offline without OpenAI.","muted"));
  main.append(info);
  const [f,input]=field("Your question",question);input.oninput=()=>question=input.value;main.append(f);
  main.append(row(...["DAY","WEEK","MONTH"].map(p=>button(p.toLowerCase(),()=>{aiPeriod=p;render();},p===aiPeriod?"active":""))));
  main.append(row(button("Ask locally",()=>{answer=ask(question);render();}),button(aiBusy?"Asking OpenAI…":"Ask OpenAI",askOpenAi,"primary")));
  if(answer){const c=card("Local answer");c.append(node("p",answer));main.append(c);}
  if(aiError){const c=card("OpenAI advice");c.append(node("p",aiError));main.append(c);}
  if(aiAnswer){const c=card("OpenAI advice");c.append(node("p",aiAnswer));main.append(c);}
  for(const q of ["What is our top-selling lauk today?","How much did we earn this week?","Compare today with yesterday","What is the average payment this month?"])
    main.append(button(q,()=>{question=q;answer=ask(q);render();}));
}
function render(){
  $("nav").replaceChildren(...["Overview","History","Menu","Cash Out","Assistant"].map(s=>button(s,()=>{section=s;render();},s===section?"active":"")));
  main.replaceChildren();({Overview:overview,History:history,Menu:menu,"Cash Out":moneyOut,Assistant:assistant}[section])();
}
$("import").onchange=async e=>{
  const file=e.target.files[0];e.target.value="";if(!file)return;
  try{
    const incoming=validate(JSON.parse(await file.text()));
    const hasMenu=state.data.categories.length||state.data.foods.length;
    const keep=hasMenu?confirm("Keep the dashboard menu? Choose Cancel to use the tablet menu."):false;
    mergeSnapshot(incoming,keep);await changed();status("Tablet snapshot imported. Save to the local service when ready.");
  }catch(err){status("Import failed: "+err.message);}
};
$("catalog").onclick=()=>saveFile("nasipadang-catalog.json",{format:"nasipadang-catalog",version:1,categories:state.data.categories,foods:state.data.foods});
$("backup").onclick=()=>saveFile("nasipadang-snapshot.json",state.data);
$("sync").onclick=sync;
$("reload").onclick=async()=>{
  if(state.dirty&&!confirm("Discard unsaved browser changes and load the service copy? Export a snapshot first if needed."))return;
  try{
    const remote=await loadRemote();
    state={data:remote.data||empty(),revision:remote.revision,dirty:false};
    await persist();render();status("Service copy loaded.");
  }catch(e){status("Could not load the service copy. Your browser copy is retained.");}
};
window.addEventListener("online",()=>{if(state.dirty)status("Connection restored. Save your changes to the local service.");});
async function start(){
  try{const cached=await dbGet();if(cached)state=cached;}catch(e){status("Browser storage is unavailable.");}
  render();
  apiFetch("/api/health").then(r=>r.ok?r.json():null).then(h=>{if(h){aiStatus=h.ai==="configured"?"configured":"not configured";render();}}).catch(()=>{});
  if(!state.dirty){try{const remote=await loadRemote();if(remote.data){state={data:remote.data,revision:remote.revision,dirty:false};await persist();render();}else{state.revision=remote.revision;await persist();}}catch(e){status("Offline. Showing the last saved browser copy.");}}
  if("serviceWorker" in navigator)navigator.serviceWorker.register("/sw.js").catch(()=>{});
}
start();
