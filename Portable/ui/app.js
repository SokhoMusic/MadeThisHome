const root=document.querySelector('#root'),logo=document.querySelector('#logo').innerHTML
const paths={
 home:'M3 10L12 3L21 10V21H15V14H9V21H3Z',
 play:'M6 4L20 12L6 20Z',
 chart:'M4 20V13M12 20V4M20 20V9',
 settings:'M3 7H9M15 7H21M9 4H15V10H9ZM3 17H13M19 17H21M13 14H19V20H13Z',
 refresh:'M20 11A8 8 0 1 0 18 18M20 4V11H13',
 power:'M12 2V12M7 5A9 9 0 1 0 17 5',
 star:'M12 2L15 8.4L22 9.5L17 14.5L18 22L12 18.5L6 22L7 14.5L2 9.5L9 8.4Z',
 bulb:'M9 17C9 14 5 14 5 9A7 7 0 1 1 19 9C19 14 15 14 15 17ZM9 21H15',
 plug:'M8 3V8M16 3V8M5 8H19V11A7 7 0 0 1 5 11ZM12 18V22',
 sensor:'M9 14V5A3 3 0 0 1 15 5V14A5 5 0 1 1 9 14ZM12 10V18',
 speaker:'M5 3H19V21H5ZM9 14A3 3 0 1 1 15 14A3 3 0 1 1 9 14M11 7H13'
}
const icon=k=>'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="'+paths[k]+'"/></svg>'
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';')
const prefsStore=(()=>{
 const memory=new Map()
 return {
  getItem(k){try{return window.localStorage.getItem(k)??memory.get(k)}catch{return memory.get(k)}},
  setItem(k,v){memory.set(k,v);try{window.localStorage.setItem(k,v)}catch{}},
  removeItem(k){memory.delete(k);try{window.localStorage.removeItem(k)}catch{}}
 }
})()
function normalizeHomes(input){
 const homes=new Map(),rooms=new Map(),devices=new Map(),scenes=new Map(),groups=new Map()
 const list=x=>Array.isArray(x)?x:[]
 const id=x=>typeof x==='string'?x:x?.id||x?.device_id||''
 const home=x=>x?.household_id||id(x?.household)||''
 const refs=(o,key)=>[...list(o[key]),...list(o[key.slice(0,-1)+'_ids'])]
 function ensure(k,name){
  if(k&&!homes.has(k))homes.set(k,{id:k,name:name||'Дом '+(homes.size+1)})
 }
 function add(map,entries,k=''){
  for(const entry of list(entries)){
   const key=id(entry);if(!key)continue
   const old=map.get(key)||{},item=typeof entry==='string'?{}:entry
   const row={...old}
   for(const [field,value] of Object.entries(item)){
    if(value!=null&&value!==''&&(!Array.isArray(value)||value.length||!row[field]))row[field]=value
   }
   if(map===rooms||map===groups){
    row.devices=[...refs(old,'devices'),...refs(item,'devices')]
    delete row.device_ids
   }
   row.id=key;row.household_id=home(item)||home(old)||k
   map.set(key,row)
   ensure(row.household_id,item.household?.name)
  }
 }
 for(const h of [...list(input.households),...list(input.shared_households)]){
  const k=id(h);if(!k)continue
  ensure(k,h.name);add(rooms,refs(h,'rooms'),k);add(devices,refs(h,'devices'),k);add(groups,refs(h,'groups'),k);add(scenes,h.scenarios,k)
 }
 add(rooms,refs(input,'rooms'));add(devices,refs(input,'devices'));add(devices,input.shared_devices)
 add(groups,refs(input,'groups'));add(scenes,input.scenarios)
 for(const r of rooms.values()){
  add(devices,r.devices,home(r))
  for(const x of list(r.devices)){
   const d=devices.get(id(x));if(d&&!id(d.room)&&!d.room_id)d.room=r.id
  }
  r.devices=r.devices.map(id).filter(Boolean)
  if(!r.name)r.name='Комната'
 }
 for(const g of groups.values())add(devices,g.devices,home(g))
 for(const d of devices.values()){
  const embedded=d.room
  d.room=id(embedded)||id(d.room_id)
  if(d.room&&typeof embedded==='object'&&!rooms.has(d.room)){
   rooms.set(d.room,{id:d.room,name:embedded.name||'Комната',household_id:home(embedded)})
   ensure(home(embedded))
  }
  const r=rooms.get(d.room)
  if(r&&!home(r)&&home(d))r.household_id=home(d)
 }
 for(const d of devices.values()){
  const h=home(rooms.get(d.room))
  d.household_id=home(d)||h
  if(h&&h!==d.household_id)d.room=''
 }
 return {...input,rooms:[...rooms.values()],devices:[...devices.values()],scenarios:[...scenes.values()].filter(x=>x.name),households:[...homes.values()]}
}
async function completeDirectory(next,current){
 const directory=normalizeHomes(next)
 const queue=directory.devices.filter(d=>!d.name&&!d.type&&d.id!=='actions'&&/^[a-zA-Z0-9_-]{1,128}$/.test(d.id))
 async function worker(){
  while(queue.length&&epoch===current){
   const d=queue.shift()
   try{
    const info=JSON.parse(await rpc('devices/'+d.id))
    if(info.status==='error'||info.id&&info.id!==d.id||!(info.name||info.type||info.properties||info.capabilities))continue
    Object.assign(d,info,{id:d.id,name:info.name||'Устройство '+d.id.slice(-4),room:d.room||info.room?.id||info.room||'',household_id:d.household_id||info.household_id||''})
   }catch{ /* Unavailable references do not hide the rest of the home. */ }
  }
 }
 await Promise.all(Array.from({length:Math.min(3,queue.length)},worker))
 directory.devices=directory.devices.filter(d=>d.name||d.type)
 for(const d of directory.devices)if(!d.name)d.name='Устройство '+d.id.slice(-4)
 return directory
}
function extraControls(d,idx){
 if(!online(d))return ''
 return (d.capabilities||[]).map((cap,index)=>{
  const inst=cap.state?.instance||cap.parameters?.instance
  const label={volume:'Громкость',temperature:'Температура',mute:'Без звука',pause:'Пауза',backlight:'Подсветка',ionization:'Ионизация'}[inst]
  if(cap.type==='devices.capabilities.color_setting'&&cap.parameters?.color_model==='rgb'){
   const rgb=cap.state?.instance==='rgb'?Math.max(0,Math.min(16777215,Number(cap.state.value))):16777215
   return '<label class="line">Цвет<input type="color" value="#'+rgb.toString(16).padStart(6,'0')+'" data-color="'+idx+'"></label>'
  }
  if(!label||cap.parameters?.random_access===false)return ''
  const range=cap.parameters?.range
  if(cap.type==='devices.capabilities.range'&&range&&['volume','temperature'].includes(inst)){
   return '<label class="control">'+label+' <output>'+Number(cap.state?.value??range.min)+'</output><input type="range" min="'+Number(range.min)+'" max="'+Number(range.max)+'" step="'+Number(range.precision||1)+'" value="'+Number(cap.state?.value??range.min)+'" data-extra="'+idx+':'+index+'"></label>'
  }
  if(cap.type==='devices.capabilities.toggle'&&typeof cap.state?.value==='boolean')return button('toggle:'+idx+':'+index,label,label+' · '+(cap.state.value?'Вкл.':'Выкл.'),'')
  return ''
 }).join('')
}
async function controlBatch(entries){
 if(busy||demo||!logged||!entries.length)return
 const reqEpoch=epoch;busy=true
 try{
  const devices=entries.map(([d,c,value])=>({id:d.id,actions:[{type:c.type,state:{instance:c.state?.instance||c.parameters?.instance||'on',value}}]}))
  const result=JSON.parse(await rpc('devices/actions',{devices}))
  if(epoch!==reqEpoch)return
  if(result.status==='error'||result.devices?.some(x=>x.capabilities?.some(c=>c.state?.action_result?.status==='ERROR')))throw Error('Не все команды выполнены')
  for(const [d,c,value] of entries)c.state={...c.state,value}
  logAction(entries.map(([d,c,val])=>d.name+" · "+(typeof val==="boolean"?(val?"Вкл.":"Выкл."):val)).join(", "))
  if(entries.length===1)record(entries[0][0].id)
 }catch(e){toast(e.message)}
 finally{if(epoch===reqEpoch){busy=false;render();setTimeout(()=>{if(epoch===reqEpoch)refresh()},2000)}}
}

// Sensor history and room photos never leave the browser.
const localKey=(kind,key='')=>profile+'.'+kind+'.'+house+'.'+key
function readLocal(key,fallback){
 try{return JSON.parse(prefsStore.getItem(key))??fallback}catch{return fallback}
}
function recordReadings(){
 if(!profile||demo)return
 const now=Date.now(),key=localKey('readings'),samples=readLocal(key,[])
 if(now-(samples[0]?.time||0)<300000)return
 const values={}
 for(const r of rooms())for(const d of r.items.filter(online)){
  for(const [k,v] of props(d))if(['temperature','humidity','co2_level','electricity_meter'].includes(k)&&typeof v==='number')values[d.id+':'+k]=v
 }
 if(Object.keys(values).length)prefsStore.setItem(key,JSON.stringify([{time:now,values},...samples].slice(0,2016)))
}
function logAction(text){
 if(!profile||demo)return
 const key=localKey('activity')
 prefsStore.setItem(key,JSON.stringify([{time:Date.now(),text},...readLocal(key,[])].slice(0,150)))
}
function report(rs){
 const samples=readLocal(localKey('readings'),[]),events=readLocal(localKey('activity'),[])
 const names=new Map()
 for(const room of rs)for(const d of room.items)for(const [k] of props(d))names.set(d.id+':'+k,[room.name,d.name,k])
 const lines=[],comfort=[]
 for(const [key,[room,name,k]] of names){
  const series=samples.filter(x=>Number.isFinite(x.values[key])).reverse()
  if(!series.length)continue
  const values=series.map(x=>x.values[key]),last=values[values.length-1]
  if(k==='temperature'||k==='humidity'){
   const [min,max]=k==='temperature'?[18,25]:[35,65]
   comfort.push(Math.max(0,100-Math.max(0,min-last,last-max)*5))
  }
  if(series.length<2)continue
  const min=Math.min(...values),max=Math.max(...values),start=series[0].time,end=series[series.length-1].time
  const coords=series.map(x=>((x.time-start)*300/Math.max(1,end-start)).toFixed(2)+','+(max===min?26:48-44*(x.values[key]-min)/(max-min)).toFixed(2)).join(' ')
  const label=t=>new Date(t).toLocaleString('ru',{day:'numeric',month:'short',hour:'2-digit',minute:'2-digit'})
  let cost=''
  if(k==='electricity_meter'&&last>=values[0]){
   const delta=last-values[0],price=Number(prefsStore.getItem(localKey('price')))
   cost='<p>Расход '+delta.toFixed(2)+' кВт·ч'+(price?' · '+(price*delta).toFixed(2)+' ₽':'')+'</p>'
  }
  lines.push('<section class="panel"><small>'+esc(room)+' · '+esc(name)+'</small><b>'+units[k][0]+' · '+display(k,last)+'</b><svg class="trend" viewBox="0 0 300 52" preserveAspectRatio="none"><polyline points="'+coords+'"/></svg><small>'+label(start)+' — '+label(end)+'</small>'+cost+'</section>')
 }
 const score=comfort.length?Math.round(comfort.reduce((a,b)=>a+b)/comfort.length):0
 return (comfort.length?panel('<small>⌂　Комфорт</small><strong>'+score+' / 100</strong><progress max="100" value="'+score+'"></progress><p>Ориентир по температуре 18–25 °C и влажности 35–65%.</p>'):'')+
  (lines.length?'<h2>История показаний</h2>'+lines.join(''):'')+
  panel('<details><summary>Отчёт за неделю</summary><p>Команд за 7 дней · '+events.filter(e=>Date.now()-e.time<604800000).length+'</p><p>Замеров · '+samples.filter(e=>Date.now()-e.time<604800000).length+'</p></details><details><summary>История команд · '+events.length+'</summary>'+events.map(e=>'<div class="line"><small>'+new Date(e.time).toLocaleString('ru')+'</small>'+esc(e.text)+'</div>').join('')+'<p>Показания записываются раз в пять минут, пока эта вкладка открыта. На графиках до 2016 замеров.</p></details>')
}
function roomArt(i){
 const r=rooms()[i],key=localKey('photo',r.id||'other'),src=prefsStore.getItem(key)
 const photo=src&&/^data:image\/jpeg;base64,[a-zA-Z0-9+/=]+$/.test(src)
 const blur=Math.min(20,Math.max(0,Number(prefsStore.getItem(key+'.blur'))||0))
 return ['<details class="artTools"><summary>Фон комнаты</summary><input type="file" accept="image/*" data-room="'+i+'">'+(photo?'<label>Размытие<input type="range" min="0" max="20" value="'+blur+'" data-blur="'+i+'"></label>'+button('unphoto:'+i,'Убрать фото','Убрать фото',''):'')+'</details>',photo?'<img class="backdrop" alt="" src="'+src+'" style="filter:blur('+blur+'px)">':'']
}
function photoKey(i){return localKey('photo',rooms()[i].id||'other')}
function setPhoto(i,file){
 if(!file?.type.startsWith('image/')||file.size>15000000)return toast('Выберите изображение до 15 МБ')
 const key=photoKey(i),when=epoch,im=new Image(),url=URL.createObjectURL(file)
 im.onload=()=>{
  URL.revokeObjectURL(url)
  if(when!==epoch)return
  const scale=Math.min(1,920/Math.max(im.width,im.height)),canvas=document.createElement('canvas')
  canvas.width=im.width*scale;canvas.height=im.height*scale
  canvas.getContext('2d').drawImage(im,0,0,canvas.width,canvas.height)
  prefsStore.setItem(key,canvas.toDataURL('image/jpeg',.78));render()
 }
 im.onerror=()=>{URL.revokeObjectURL(url);toast('Не удалось открыть фото')}
 im.src=url
}
function clearAccount(){
 if(!profile)return
 try{for(const k of Object.keys(localStorage))if(k.startsWith(profile+'.'))prefsStore.removeItem(k)}catch{}
}

let seq=0
const waiting=new Map()
function receive(id,status,text){
 const fn=waiting.get(id);waiting.delete(id);if(fn)fn(status,text)
}
if(window.chrome?.webview)chrome.webview.addEventListener('message',e=>receive(...e.data))
function rpc(path,body={}){
 return new Promise((resolve,reject)=>{
  const id=++seq
  waiting.set(id,(status,data)=>status>=200&&status<300?resolve(data):reject(new Error(status===401?'Нужно снова войти через Яндекс ID':status===403?'Нет прав управления домом':'Не удалось выполнить запрос. Проверьте подключение.')))
  const host=window.HomeWeb||window.Native||window.chrome?.webview
  if(path==='start')setTimeout(()=>receive(id,0,''),6000)
  if(host)host.postMessage(JSON.stringify({id,path,body}));else receive(id,0,'')
 })
}
let demo=false,logged=false,loginPending=false,page=0,filter='all',house='',busy=false,epoch=0,latest='',timer,notice='',data={},favorites=new Set(),usage={},profile=''
const tabs=['Дом','Сценарии','Статистика','Настройки']
const online=d=>d.state!=='offline'
const capability=(d,key)=>(d.capabilities||[]).find(c=>c.type==='devices.capabilities.'+key)
const power=d=>capability(d,'on_off')
const brightness=d=>(d.capabilities||[]).find(c=>c.type==='devices.capabilities.range'&&(c.state?.instance||c.parameters?.instance)==='brightness')
const units={temperature:['Температура','°C'],humidity:['Влажность','%'],co2_level:['CO₂',' ppm'],battery_level:['Заряд','%'],power:['Мощность',' Вт'],illumination:['Освещённость',' лк'],motion:['Движение',''],open:['Открытие',''],water_leak:['Протечка',''],pressure:['Давление',''],electricity_meter:['Энергия',' кВт·ч']}
function props(d){
 return (d.properties||[]).map(p=>[p.state?.instance||p.parameters?.instance,p.state?.value]).filter(([k,v])=>units[k]&&v!=null)
}
function display(k,v){
 const events={detected:'Обнаружено',not_detected:'Нет',opened:'Открыто',closed:'Закрыто',low:'Низкий заряд',normal:'Норма',leak:'Протечка',dry:'Сухо'}
 return typeof v==='number'?Number(v.toFixed(1)).toLocaleString('ru')+units[k][1]:esc(events[v]||v)
}
function rooms(){
 const out=(data.rooms||[]).filter(r=>!house||!r.household_id||r.household_id===house).map(r=>({...r,items:[]}))
 const other={name:'Без комнаты',items:[]},seen=new Set()
 for(const d of data.devices||[]){
  if(!d.id||seen.has(d.id)||house&&d.household_id&&d.household_id!==house)continue
  seen.add(d.id)
  const r=out.find(r=>r.id===d.room)
  ;(r||other).items.push(d)
 }
 return [...out,other].filter(r=>r.items.length)
}
function scenes(){return (data.scenarios||[]).filter(s=>!house||!s.household_id||s.household_id===house)}
function period(){let h=new Date().getHours();return h<6||h>=23?0:h<12?1:h<18?2:3}
function save(){if(!demo&&profile)prefsStore.setItem(profile,JSON.stringify({favorites:[...favorites],usage}))}
function record(id){
 const k=period()+':'+id,now=Date.now()
 for(const key of Object.keys(usage))usage[key]=usage[key].filter(t=>now-t<2419200000)
 let log=usage[k]||[]
 if(!log.length||now-log[log.length-1]>30000)log.push(now)
 usage[k]=log;save()
}
let items=[]
const button=(action,label,content,css='icon')=>'<button class="'+css+'" data-act="'+action+'" aria-label="'+esc(label)+'">'+content+'</button>'
Object.assign(paths,{photo:'M3 4H21V20H3ZM3 17L10 10L15 15L18 12L21 15M16 8H17',tv:'M2 4H22V18H2ZM8 21H16'})
let detail='',cover='',collapsed=new Set()
const categories=[['Свет','bulb',/light/],['Климат','sensor',/humid|condition|thermostat|heater|kettle|purifier/],['ТВ и колонки','tv',/speaker|media|television/],['Датчики','sensor',/sensor/],['Розетки','plug',/socket|switch/],['Уборка','refresh',/vacuum/]]
const matches=(d,i)=>categories[i][2].test(d.type)
const lit=d=>online(d)&&power(d)?.state?.value===true
function art(d){
 const t=d.type||'',n=d.name||''
 if(/light/.test(t))return /лент/i.test(n)?'strip':/лампа|ночник|торшер/i.test(n)?'table':'lamp'
 if(/speaker/.test(t))return /мини|лайт|mini|lite/i.test(n)?'mini':'speaker'
 return /humid/.test(t)?'humid':/motion/.test(t)?'motion':/sensor|thermostat/.test(t)?'air':/socket/.test(t)?'plug':/vacuum/.test(t)?'vacuum':/kettle/.test(t)?'kettle':'custom'
}
const swatches=['','linear-gradient(135deg,#694c97,#313148)','linear-gradient(135deg,#176878,#263750)','linear-gradient(135deg,#a05447,#47304d)']
const tintFor=k=>swatches[Number(prefsStore.getItem(localKey('art',k)))]||''
const picture=(key,title)=>button('cover:'+key,title,icon('photo'),'cover')
function card(d,scene=false){
 const i=items.push({d,scene})-1,name=esc(d.name)
 if(scene)return '<div class="sceneBox" style="background:'+tintFor('s'+d.id)+'">'+picture('s'+i,'Обложка сценария')+button('go:'+i,'Запустить '+d.name,icon('play'),'play')+button('go:'+i,d.name,name,'sceneName')+button('fav:'+i,'Избранное',icon('star'),'star '+(favorites.has('s:'+d.id)?'favorite':''))+'</div>'
 const p=power(d),b=brightness(d),on=lit(d),kind=art(d)
 const readings=props(d).map(([k,v])=>display(k,v)).join('  ·  ')
 const state=!online(d)?'Нет связи':p?(on?'Включено':'Выключено'):readings||(/speaker/.test(d.type)?'Умная колонка':'Подробнее')
 const powerButton=p&&online(d)?button('go:'+i,'Питание '+d.name,icon('power'),'unitPower'):''
 const slider=b&&online(d)&&b.parameters?.random_access!==false?'<input aria-label="Яркость '+name+'" type="range" data-level="'+i+'" min="'+(p?0:Number(b.parameters?.range?.min??1))+'" max="'+Number(b.parameters?.range?.max??100)+'" value="'+(on||!p?Number(b.state?.value||0):0)+'">':''
 return '<div class="unit '+(on?'lit':'')+'" style="--shine:#ffcc80">'+button('detail:'+i,d.name,'<span class="art '+kind+'">'+(kind==='custom'?icon('power'):'')+'</span><b>'+name+'</b><small>'+state+'</small>','openUnit')+powerButton+slider+'</div>'
}
function roomView(r,i,cards){
 if(!cards)return ''
 const lamps=r.items.filter(d=>d.type?.includes('light')&&online(d)&&power(d))
 const text=lamps.some(lit)?'Выключить всё':'Включить всё'
 const hidden=collapsed.has(i),photo=roomArt(i)[1]
 return '<section class="roomBlock" style="background:'+tintFor('r'+(r.id||'other'))+'"><div class="roomHeading">'+button('collapse:'+i,r.name,esc(r.name)+(hidden?' ›':' ﹀'),'name')+(lamps.length?button('lights:'+i,text,text,'all'):'')+picture('r'+i,'Фон комнаты')+'</div>'+(hidden?'':'<div class="pairs roomGrid '+(photo?'withPhoto':'')+'">'+photo+cards+'</div>')+'</section>'
}
function enabled(k){return prefsStore.getItem(localKey(k))!=='off'}
function setting(k,label){return '<label class="line">'+label+'<input type="checkbox" data-pref="live" data-setting="'+k+'" '+(enabled(k)?'checked':'')+'></label>'}
const group=(title,html)=>html?'<h2>'+esc(title)+'</h2><div class="pairs">'+html+'</div>':''
const panel=html=>'<section class="panel">'+html+'</section>'
const brand='<div class="brand">'+logo+'<span>Made This Home</span></div>'
function stats(rs){
 let alerts=[],climate=[],hints=[]
 for(const r of rs){
  const values={}
  for(const d of r.items){
   const battery=props(d).find(([k])=>k==='battery_level')?.[1]
   let warn=[]
   if(!online(d))warn.push('Нет связи')
   if(battery==='low'||typeof battery==='number'&&battery>=0&&battery<=20)warn.push(battery==='low'?'Низкий заряд':'Заряд '+battery+'%')
   if(warn.length)alerts.push('<div class="line"><div>'+esc(d.name)+'<br><small>'+esc(r.name)+'</small></div><b>'+warn.join(' · ')+'</b></div>')
   if(!online(d)||!/(sensor|thermostat|smart_speaker|humidifier|air_conditioner)/.test(d.type||''))continue
   for(const [k,v] of props(d))if(['temperature','humidity','co2_level'].includes(k)&&Number.isFinite(v)){
    if(!values[k])values[k]=[];values[k].push(v)
   }
  }
  const mean=k=>values[k]?.length?values[k].reduce((a,b)=>a+b)/values[k].length:null
  const t=mean('temperature'),h=mean('humidity'),co=mean('co2_level')
  if(t===null&&h===null&&co===null)continue
  if(h!==null&&h<35)hints.push(esc(r.name)+' · включите увлажнитель')
  if(h>65||co>=1000)hints.push(esc(r.name)+' · проветрите комнату')
  const tone=t===null?'':' t'+[18,21,25,28].filter(n=>t>=n).length
  climate.push('<div class="weather'+tone+'">'+esc(r.name)+(t===null?'':'<strong>'+t.toFixed(1)+'°</strong>')+(h===null?'':'<div>≋　'+Math.round(h)+'%</div>')+(co===null?'':'<small>CO₂ · '+Math.round(co)+' ppm</small>')+'</div>')
 }
 return panel('<h2>♧　Диагностика</h2>'+(alerts.join('')||'<p>По доступным данным проблем со связью и зарядом нет.</p>'))+(climate.length?panel('<h2>♨　Тепловая карта</h2><div class="pairs">'+climate.join('')+'</div><p class="fine">Синий — ниже 18°, голубой — до 21°, бирюзовый — до 25°, оранжевый — до 28°, красный — от 28°.</p>'+hints.map(h=>'<p class="fine">'+h+'</p>').join('')):'')
}
function render(){
 if(demo)return
 items=[]
 const update=latest?'<div class="note">Доступна версия '+esc(latest)+button('update','Обновить','Скачать','')+'</div>':''
 root.className=logged?'sample'+(enabled('glass')?' glassy':'')+(enabled('sky')?' cloudy':''):''
 if(!logged){
  root.innerHTML='<div class="login">'+logo+'<h1>Made This Home</h1><p>Свет, климат и сценарии вашего дома в одном месте.</p>'+button(loginPending?'cancel':'login','Яндекс ID',loginPending?'Отменить вход':'<span class="ya">Я</span> Войти через Яндекс ID','primary')+(!loginPending?button('demo','Деморежим','Попробовать без входа',''):'')+'<small>Версия '+version+'</small>'+update+'</div>';return
 }
 const rs=rooms(),dev=rs.flatMap(r=>r.items),sc=scenes(),houses=data.households||[]
 const selected=dev.find(d=>d.id===detail)
 if(selected){
  const i=items.push({d:selected,scene:false})-1
  root.innerHTML='<main class="demoEdit">'+button('back','Назад','‹ Мой дом','link')+'<h2>'+esc(selected.name)+'</h2>'+panel((power(selected)&&online(selected)?button('go:0','Питание',lit(selected)?'Выключить':'Включить','primary'):'')+button('fav:0','Избранное',favorites.has('d:'+detail)?'★ В избранном':'☆ В избранное','')+extraControls(selected,i)+props(selected).map(([k,v])=>'<div class="line">'+units[k][0]+'<b>'+display(k,v)+'</b></div>').join(''))+'</main>'
  return
 }
 const home=houses.find(h=>h.id===house)
 let html='<header><b>'+esc(home?.name||'Мой дом')+'</b>'+button('tab:2','Статистика',icon('chart'),page===2?'selected':'')+button('tab:3','Настройки',icon('settings'),page===3?'selected':'')+'</header>'+update
 if(notice)html+=panel(esc(notice))
 if(houses.length>1&&page!==3)html+='<select aria-label="Дом" id="house">'+houses.map(h=>'<option value="'+esc(h.id)+'" '+(house===h.id?'selected':'')+'>'+esc(h.name)+' · '+data.devices.filter(d=>d.household_id===h.id).length+'</option>').join('')+'</select>'
 if(page===0){
  html+='<div class="cats">'+categories.map(([label,sym],i)=>{
   const list=dev.filter(d=>matches(d,i))
   return list.length?button('filter:'+i,label,icon(sym)+'<span>'+label+'<small>'+list.length+(i===2?' устр.':' · '+list.filter(lit).length+' вкл.')+'</small></span>',filter===String(i)?'selected':''):''
  }).join('')+['Включены','Без связи'].map((l,i)=>button('filter:'+(i+6),l,l,filter===String(i+6)?'selected':'')).join('')+'</div>'
  if(filter==='all'){
   const count=d=>(usage[period()+':'+d.id]||[]).filter(t=>Date.now()-t<2419200000).length
   html+=group('Избранное',dev.filter(d=>favorites.has('d:'+d.id)).map(d=>card(d)).join('')+sc.filter(s=>favorites.has('s:'+s.id)).map(s=>card(s,true)).join(''))
   if(enabled('smart'))html+=group('Умное избранное',dev.filter(d=>online(d)&&!favorites.has('d:'+d.id)&&count(d)>=2).sort((a,b)=>count(b)-count(a)).slice(0,4).map(d=>card(d)).join(''))
  }
  const groups=rs.map((r,i)=>roomView(r,i,r.items.filter(d=>filter==='all'||(filter==='6'?lit(d):filter==='7'?!online(d):matches(d,+filter))).map(d=>card(d)).join(''))).join('')
  html+=groups||panel(busy?'Загружаем дом…':'Нет подходящих устройств')
  html+=button('refresh','Обновить данные','Обновить данные','link')
 }else if(page===1)html+=sc.length?'<div class="pairs scenarios">'+sc.map(d=>card(d,true)).join('')+'</div>':panel('Сценариев пока нет')
 else if(page===2)html+=stats(rs)+report(rs)
 else html+='<h3>⇩　Версия и обновления</h3>'+panel('<div class="row"><div><b>Made This Home · версия '+version+'</b><small>Made by Artem Sokolov</small></div>'+button('check','Проверить обновления',window.HomeWeb?'Обновить страницу':'Проверить обновление','primary')+'</div>')+panel('<h2>Оформление</h2>'+button('theme','Сменить тему',document.body.classList.contains('light')?'Светлая ↕':'Тёмная ↕','link')+setting('glass','Liquid Glass')+setting('dock','Плавающее избранное')+setting('sky','Динамический фон')+setting('smart','Умное избранное')+button('clear','Сбросить историю','Сбросить историю','link'))+panel('<label>Тариф, ₽/кВт·ч <input type="number" id="tariff" min="0" step="0.01" value="'+Number(prefsStore.getItem(localKey('price'))||0)+'"></label>')+button('logout','Выйти','Выйти из аккаунта','')
 if(page===0&&!cover&&enabled('dock')){
  const pinned=dev.filter(d=>favorites.has('d:'+d.id))
  if(pinned.length)html+='<div class="swatchbar pinned">'+pinned.map(d=>{
   const i=items.push({d,scene:false})-1
   return button((power(d)&&online(d)?'go:':'detail:')+i,d.name,esc(d.name),lit(d)?'selected':'')
  }).join('')+'</div>'
 }
 if(cover)html+='<div class="swatchbar">'+['Сброс','Сирень','Море','Закат'].map((v,i)=>button('paint:'+i,v,v,'')).join('')+(cover[0]==='r'&&!window.Native?roomArt(+cover.slice(1))[0]:'')+button('close','Закрыть','×','')+'</div>'
 root.innerHTML='<main>'+html+'</main><nav>'+[[0,'home','Мой дом'],[1,'play','Сценарии'],[3,'settings','Настройки']].map(([i,k,t])=>button('tab:'+i,t,icon(k)+t,page===i?'current':'')).join('')+'</nav>' 
}
function toast(message){
 const el=document.querySelector('#toast')
 el.textContent=message;clearTimeout(timer);timer=setTimeout(()=>el.textContent='',3500)
}
async function refresh(){
 if(demo||busy||!logged)return
 const current=epoch
 busy=true
 try{
  const next=JSON.parse(await rpc('user/info'))
  if(epoch!==current)return
  if(!['devices','rooms','households','shared_households','shared_devices','groups'].some(k=>Array.isArray(next[k])))throw Error('Яндекс не передал данные дома')
  const directory=await completeDirectory(next,current)
  if(epoch!==current)return
  data=directory;notice=''
  if(!profile){
   profile='home.'+(data.uid||data.households?.[0]?.id||'local')
   let prefs=JSON.parse(prefsStore.getItem(profile)||'{}')
   favorites=new Set(prefs.favorites||[]);usage=prefs.usage||{}
  }
  if(!data.households.some(h=>h.id===house)){
   const saved=prefsStore.getItem(profile+'.house')
   house=(data.households.find(h=>h.id===saved&&data.devices.some(d=>d.household_id===h.id))||data.households.find(h=>data.devices.some(d=>d.household_id===h.id))||data.households.find(h=>h.id===saved)||data.households[0])?.id||''
   filter='all'
  }
  recordReadings()
 }catch(e){if(epoch===current){
   notice=e.message
   if(notice.includes('войти через')){logged=false;data={};house='';profile='';favorites.clear();usage={};toast(notice)}
  }}
 finally{if(epoch===current){busy=false;render()}}
}
async function run({d,scene},level){
 if(busy){toast('Дождитесь завершения запроса');return}
 const current=epoch
 busy=true
 try{
  const bright=level!==undefined
  const cap=bright?brightness(d):power(d),value=bright?level:!cap?.state?.value
  if(!demo){
   const body=scene?{}:{devices:[{id:d.id,actions:[{type:cap.type,state:{instance:bright?'brightness':'on',value}}]}]}
   if(!scene&&bright&&power(d)&&!lit(d))body.devices[0].actions.unshift({type:power(d).type,state:{instance:'on',value:true}})
   const result=JSON.parse(await rpc(scene?'scenarios/'+d.id+'/actions':'devices/actions',body)||'{}')
   if(current!==epoch)return
   if(result.status==='error'||result.devices?.some(x=>x.capabilities?.some(c=>c.state?.action_result?.status==='ERROR')))throw Error('Яндекс отклонил команду')
   if(!scene){cap.state={...cap.state,value};if(bright&&power(d))power(d).state={...power(d).state,value:true}}
   setTimeout(()=>{if(epoch===current)refresh()},1700)
  }
  logAction(d.name+' · '+(scene?'Сценарий':bright?level+'%':value?'Вкл.':'Выкл.'))
  if(!scene)record(d.id);else toast('Сценарий запущен')
 }catch(e){if(current===epoch)toast(e.message)}
 finally{if(current===epoch){busy=false;render()}}
}
async function updates(manual=false){
 try{
  const v=(await rpc('version')).trim()
  if(!/^\d+\.\d+\.\d+$/.test(v))throw Error()
  if(v.localeCompare(version,'en',{numeric:true})>0){latest=v;render()}
  else if(manual)toast('Установлена последняя версия')
 }catch(e){if(manual)toast('Не удалось проверить обновления')}
}
root.onclick=async e=>{
 const el=e.target.closest('[data-act]');if(!el)return
 const [act,n,extra]=el.dataset.act.split(':')
 try{
  switch(act){
   case 'login':{
    loginPending=true;const current=++epoch;render()
    try{await rpc('login');if(epoch===current)logged=true}
    catch(e){if(epoch===current)toast('Вход не завершён. Повторите попытку.')}
    if(current!==epoch)return
    loginPending=false;if(logged)refresh();break
   }
   case 'cancel':epoch++;loginPending=false;await rpc('cancel');break
   case 'demo':{
    epoch++;demo=true
    const light=document.body.classList.contains('light')
    startDemo(root,()=>{demo=false;document.body.classList.toggle('light',light);window.scrollTo(0,0);render()})
    return
   }
   case 'logout':
    cover=detail='';collapsed.clear();
    epoch++;if(!demo)await rpc('logout')
    clearAccount();if(profile){prefsStore.removeItem(profile);prefsStore.removeItem(profile+'.house')}
    page=0;demo=logged=busy=false;favorites=new Set();usage={};data={};profile=house=notice='';filter='all';break
   case 'refresh':if(demo)toast('Демонстрационные данные');else refresh();return
   case 'tab':cover='';page=Number(n);window.scrollTo(0,0);break
   case 'filter':filter=filter===n?'all':n;break
   case 'detail':detail=items[n].d.id;cover='';window.scrollTo(0,0);break
   case 'back':detail='';break
   case 'cover':cover=cover===n?'':n;break
   case 'close':cover='';break
   case 'paint':{
    const i=+cover.slice(1),key=cover[0]==='r'?'r'+(rooms()[i].id||'other'):'s'+items[i].d.id
    prefsStore.setItem(localKey('art',key),n);cover='';break
   }
   case 'collapse':if(collapsed.has(+n))collapsed.delete(+n);else collapsed.add(+n);break
   case 'fav':{
    const {d,scene}=items[n],key=(scene?'s:':'d:')+d.id
    if(favorites.has(key))favorites.delete(key);else favorites.add(key)
    save();break
   }
   case 'unphoto':prefsStore.removeItem(photoKey(n));break
   case 'lights':{
    const lamps=rooms()[n].items.filter(d=>d.type?.includes('light')&&online(d)&&power(d))
    const value=!lamps.some(d=>power(d).state?.value)
    return controlBatch(lamps.map(d=>[d,power(d),value]))
   }
   case 'toggle':{
    const d=items[n].d,c=d.capabilities[extra]
    return controlBatch([[d,c,!c.state.value]])
   }
   case 'go':return run(items[n])
   case 'theme':prefsStore.setItem('theme',document.body.classList.toggle('light')?'light':'dark');break
   case 'check':if(window.HomeWeb)location.reload();else await updates(true);return
   case 'update':await rpc('download');return
   case 'clear':usage={};save();toast('История очищена');break
  }
  render()
 }catch(err){toast(err.message)}
}
root.oninput=e=>{if(e.target.dataset.extra)e.target.previousElementSibling.textContent=e.target.value;if(e.target.matches('[data-level]'))e.target.setAttribute('aria-valuetext',e.target.value+'%')}
root.onchange=e=>{
 if(e.target.dataset.setting){prefsStore.setItem(localKey(e.target.dataset.setting),e.target.checked?'on':'off');render();return}
 if(e.target.dataset.room)return setPhoto(e.target.dataset.room,e.target.files[0])
 if(e.target.dataset.blur){
  prefsStore.setItem(photoKey(e.target.dataset.blur)+'.blur',e.target.value)
  render()
  return
 }
 if(e.target.dataset.color){
  const d=items[e.target.dataset.color].d
  return controlBatch([[d,{type:'devices.capabilities.color_setting',state:{instance:'rgb'}},parseInt(e.target.value.slice(1),16)]])
 }
 if(e.target.id==='tariff'){prefsStore.setItem(localKey('price'),String(Math.max(0,Number(e.target.value))));return}

 if(e.target.dataset.extra){
  const [i,k]=e.target.dataset.extra.split(':'),d=items[i].d
  return controlBatch([[d,d.capabilities[k],Number(e.target.value)]])
 }
 if(e.target.id==='house'){cover='';collapsed.clear();house=e.target.value;prefsStore.setItem(profile+'.house',house);filter='all';render()}
 if(e.target.matches('[data-level]')){
  const entry=items[e.target.dataset.level],d=entry.d,p=power(d),v=+e.target.value
  if(p&&!v)return controlBatch([[d,p,false]])
  run(entry,Math.max(v,brightness(d).parameters?.range?.min||1))
 }
}
document.body.classList.toggle('light',prefsStore.getItem('theme')==='light')
render()
rpc('start').then(v=>{if(!demo&&!loginPending){logged=v==='ok';if(logged)refresh();render()}updates()}).catch(()=>render())
setInterval(()=>{if(!document.hidden&&!document.querySelector('.brightnessGrip[data-active]')&&!cover&&!document.querySelector('input:focus,select:focus')&&page!==3)refresh()},30000)
document.addEventListener('visibilitychange',()=>{if(!document.hidden)refresh()})
