const $=id=>document.getElementById(id);
const main=$("main"), dialog=$("dialog");
const empty=()=>({format:"nasipadang-snapshot",version:1,exportedAtMillis:Date.now(),categories:[],foods:[],tables:[],orders:[],expenses:[]});
let state={data:empty(),revision:0,dirty:false}, section="Overview", period="DAY", offset=0, historyStatus="ALL", from="", to="", question="", answer="";
let showGraph=false, includeExpenses=false;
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
  let gross=0,refund=0,count=0;const items=new Map();
  const inRange=t=>t!=null&&day(t)>=start&&day(t)<end;
  for(const o of data.orders){
    if(!["PAID","REFUNDED"].includes(o.status)||!o.payment)continue;
    if(inRange(o.payment.paidAtMillis)){
      gross+=o.payment.amountSen;count++;
      for(const l of o.lines||[]){
        const x=items.get(l.foodItemId)||{id:l.foodItemId,name:l.itemName,qty:0,revenue:0};
        x.qty+=l.quantity;x.revenue+=l.quantity*l.unitPriceSen;items.set(l.foodItemId,x);
      }
    }
    if(o.status==="REFUNDED"&&inRange(o.statusChangedAtMillis))refund+=o.payment.amountSen;
  }
  return {gross,refund,net:gross-refund,count,average:count?Math.round(gross/count):0,items:[...items.values()]};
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
  const r=await fetch("/api/workspace");if(!r.ok)throw Error("Local service unavailable.");
  const remote=await r.json();if(remote.data)validate(remote.data);return remote;
}
async function sync(){
  if(!state.dirty){status("No unsaved changes.");return;}
  try{
    const r=await fetch("/api/workspace",{method:"PUT",headers:{"Content-Type":"application/json"},body:JSON.stringify({revision:state.revision,data:state.data})});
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
  for(const [label,value] of [["Gross sales",money(s.gross)],["Refunds",money(s.refund)],["Net sales",money(s.net)],["Payments",s.count],["Average payment",money(s.average)]]){
    const c=card();c.append(node("div",label,"muted"),node("div",String(value),"metric"));grid.append(c);
  }
  main.append(grid,node("p","Gross is payments received. Net sales is gross less refunds issued during the period.","muted"),
    node("p","Previous period net: "+money(prev.net)+" · Change: "+money(s.net-prev.net),"muted"));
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
  main.append(toggle("Show sales graph",showGraph,v=>{showGraph=v;render();}),
    toggle("Include Money out",includeExpenses,v=>{includeExpenses=v;render();}));
  if(includeExpenses){
    const out=(state.data.expenses||[]).filter(e=>!e.voided&&e.date>=r[0]&&e.date<r[1]);
    const total=out.reduce((sum,e)=>sum+e.amountSen,0),box=card("Recorded expenses");
    for(const category of Object.keys(expenseCategories)){
      const amount=out.filter(e=>e.category===category).reduce((sum,e)=>sum+e.amountSen,0);
      if(amount)box.append(node("p",expenseCategories[category]+" · "+money(amount)));
    }
    box.append(node("p","Money out · "+money(total)),node("strong","Net sales less recorded expenses · "+money(s.net-total)),
      node("p","Includes only expenses entered in Money out.","muted"));main.append(box);
  }
  const c=card("Itemised sales before refunds");
  if(!s.items.length)c.append(node("p","No itemised sales in this period."));
  for(const x of s.items.sort((a,b)=>b.qty-a.qty))c.append(node("p",x.name+" · "+x.qty+" portions · "+money(x.revenue)));
  main.append(c,node("p","Quick totals do not include food quantities. Discounts and ingredient costs are not recorded yet.","muted"));
  if(showGraph){
    const values=[];
    if(period==="DAY"){
      const hours=Array(24).fill(0),hourFmt=new Intl.DateTimeFormat("en-GB",{timeZone:"Asia/Kuala_Lumpur",hour:"2-digit",hourCycle:"h23"});
      for(const o of state.data.orders)if(["PAID","REFUNDED"].includes(o.status)&&o.payment&&day(o.payment.paidAtMillis)===r[0])
        hours[Number(hourFmt.format(new Date(o.payment.paidAtMillis)))]+=o.payment.amountSen;
      hours.forEach((v,i)=>{if(v)values.push([String(i).padStart(2,"0")+":00",v]);});
    }else for(let d=r[0];d<r[1];d=shift(d,1))values.push([d,summary(state.data,[d,shift(d,1)]).gross]);
    const max=Math.max(1,...values.map(x=>x[1])),chart=card(period==="DAY"?"Gross sales by hour":"Gross sales by day");
    if(!values.length)chart.append(node("p","No payments in this period."));
    for(const [d,v] of values){const bar=node("div",null,"bar"),span=node("span");span.style.width=(v/max*100)+"%";bar.append(span);chart.append(node("p",d+" · "+money(v)),bar);}
    main.append(chart);
  }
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
    const c=card("Order "+o.id.slice(0,8).toUpperCase());
    c.classList.add("history-"+o.status.toLowerCase());
    const label=o.status.charAt(0)+o.status.slice(1).toLowerCase();
    const channel=saleLabel(o);
    c.append(node("p",label+" · "+channel+" · "+day(o.statusChangedAtMillis||o.payment?.paidAtMillis||o.createdAtMillis)+" · "+money(o.totalSen)),button("Details",()=>orderDetails(o)));main.append(c);
  }
}
function moneyOut(){
  main.append(node("h2","Money out"),node("p","Record spending such as ingredients, rent or wages.","muted"));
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
  showDialog("Order "+o.id.slice(0,8).toUpperCase(),[node("p",o.status),...lines,...charges,node("p",o.description||""),node("strong","Total "+money(o.totalSen)),node("p",o.payment?"Payment: "+o.payment.method:"No payment"),node("p",o.statusReason||"")],[]);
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
  const [f,input]=field("Your question",question);input.oninput=()=>question=input.value;
  main.append(f,button("Ask",()=>{answer=ask(question);render();}));
  if(answer){const c=card("Answer");c.append(node("p",answer));main.append(c);}
  for(const q of ["What is our top-selling lauk today?","How much did we earn this week?","Compare today with yesterday","What is the average payment this month?"])
    main.append(button(q,()=>{question=q;answer=ask(q);render();}));
}
function render(){
  $("nav").replaceChildren(...["Overview","History","Menu","Money out","Assistant"].map(s=>button(s,()=>{section=s;render();},s===section?"active":"")));
  main.replaceChildren();({Overview:overview,History:history,Menu:menu,"Money out":moneyOut,Assistant:assistant}[section])();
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
  if(!state.dirty){try{const remote=await loadRemote();if(remote.data){state={data:remote.data,revision:remote.revision,dirty:false};await persist();render();}else{state.revision=remote.revision;await persist();}}catch(e){status("Offline. Showing the last saved browser copy.");}}
  if("serviceWorker" in navigator)navigator.serviceWorker.register("/sw.js").catch(()=>{});
}
start();
