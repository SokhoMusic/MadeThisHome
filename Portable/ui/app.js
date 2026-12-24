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
 const homes=new Map(),rooms=new Map(),devices=new Map(),scenes=new Map()
 const list=x=>Array.isArray(x)?x:[]
 const id=x=>typeof x==='string'?x:x?.id||''
 const home=x=>x.household_id||id(x.household)||''
 function ensure(k,name){
  if(k&&!homes.has(k))homes.set(k,{id:k,name:name||'Дом '+(homes.size+1)})
 }
 function add(map,entries,k=''){
  for(const entry of list(entries)){
   const key=id(entry);if(!key)continue
   const old=map.get(key)||{},item=typeof entry==='string'?{}:entry
   const household_id=home(item)||home(old)||k
   map.set(key,{...old,...item,id:key,household_id})
   ensure(household_id,item.household?.name)
  }
 }
 for(const h of list(input.households)){
  const k=id(h);if(!k)continue
  ensure(k,h.name);add(rooms,h.rooms,k);add(devices,h.devices,k);add(scenes,h.scenarios,k)
 }
 add(rooms,input.rooms);add(devices,input.devices);add(scenes,input.scenarios)
 for(const r of rooms.values()){
  add(devices,r.devices,home(r))
  for(const x of list(r.devices)){
   const d=devices.get(id(x));if(d&&!d.room)d.room=r.id
  }
  if(!home(r))r.household_id=[...devices.values()].find(d=>id(d.room)===r.id&&home(d))?.household_id||''
 }
 const rows=m=>[...m.values()].filter(x=>x.name||x.type)
 for(const d of devices.values()){
  d.room=id(d.room)||d.room_id||''
  d.household_id=home(d)||home(rooms.get(d.room)||{})
 }
 return {...input,rooms:[...rooms.values()],devices:rows(devices),scenarios:rows(scenes),households:[...homes.values()]}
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
  const r=out.find(r=>r.id===d.room||r.devices?.includes(d.id))
  if(!r&&house&&(data.rooms||[]).some(x=>x.id===d.room||x.devices?.includes(d.id)))continue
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
function card(d,scene=false){
 const idx=items.push({d,scene})-1
 const fav=favorites.has((scene?'s:':'d:')+d.id),on=online(d)&&power(d)?.state?.value===true
 const type=d.type||'',p=power(d),b=brightness(d),level=Number(b?.state?.value??0)
 const kind=scene?'play':type.includes('light')?'bulb':type.includes('socket')?'plug':type.includes('speaker')?'speaker':type.includes('sensor')?'sensor':'power'
 let control=scene||online(d)&&p?button('go:'+idx,(scene?'Запустить ':on?'Выключить ':'Включить ')+d.name,icon(kind)):icon(kind)
 const state=scene?'Сценарий':!online(d)?'Нет связи':p?on?'Включено':'Выключено':''
 const readings=props(d).map(([k,v])=>'<small>'+units[k][0]+' · '+display(k,v)+'</small>').join('')
 const slider=b&&online(d)&&(!p||on)&&b.parameters?.random_access!==false?'<input aria-label="Яркость" type="range" data-level="'+idx+'" min="'+Number(b.parameters?.range?.min??1)+'" max="'+Number(b.parameters?.range?.max??100)+'" value="'+level+'"><small>Яркость · '+level+'%</small>':''
 return '<div class="card '+(on?'active':'')+'"><div class="row">'+control+button('fav:'+idx,fav?'Убрать из избранного':'В избранное',icon('star'),'star '+(fav?'favorite':''))+'</div><b>'+esc(d.name)+'</b><small>'+state+'</small>'+slider+readings+(!state&&!readings&&!slider?'<small>Нет доступных команд</small>':'')+'</div>'
}
const group=(title,html)=>html?'<h2>'+esc(title)+'</h2><div class="grid">'+html+'</div>':''
const panel=html=>'<section class="panel">'+html+'</section>'
const brand='<div class="brand">'+logo+'<span>Made This Home</span></div>'
function stats(rs){
 let alerts=[],climate=[]
 for(const r of rs){
  let values=[]
  for(const d of r.items){
   const battery=props(d).find(([k])=>k==='battery_level')?.[1]
   let warn=[]
   if(!online(d))warn.push('Нет связи')
   if(battery==='low'||typeof battery==='number'&&battery>=0&&battery<=20)warn.push(battery==='low'?'Низкий заряд':'Заряд '+battery+'%')
   if(warn.length)alerts.push('<div class="line"><div>'+esc(d.name)+'<br><small>'+esc(r.name)+'</small></div><b>'+warn.join(' · ')+'</b></div>')
   if(!online(d)||!/(sensor|thermostat|smart_speaker|humidifier|air_conditioner)/.test(d.type||''))continue
   for(const [k,v] of props(d))if(['temperature','humidity','co2_level'].includes(k))values.push('<div class="line"><small>'+units[k][0]+'</small><b>'+display(k,v)+'</b></div>')
  }
  if(values.length)climate.push(panel('<b>'+esc(r.name)+'</b>'+values.join('')))
 }
 return (climate.length?'<h2>Климат по комнатам</h2>'+climate.join(''):'')+'<h2>Диагностика</h2>'+panel(alerts.join('')||'По доступным данным проблем нет')
}
function render(){
 if(demo)return
 items=[]
 const update=latest?'<div class="note">Доступна версия '+esc(latest)+button('update','Обновить','Скачать','')+'</div>':''
 if(!logged){
  root.innerHTML='<div class="login">'+logo+'<h1>Made This Home</h1><p>Свет, климат и сценарии вашего дома в одном месте.</p>'+button(loginPending?'cancel':'login','Яндекс ID',loginPending?'Отменить вход':'<span class="ya">Я</span> Войти через Яндекс ID','primary')+(!loginPending?button('demo','Деморежим','Попробовать без входа',''):'')+'<small>Версия '+version+'</small>'+update+'</div>';return
 }
 const rs=rooms(),dev=rs.flatMap(r=>r.items),sc=scenes(),houses=data.households||[]
 let html='<header class="row">'+brand+button('refresh','Обновить данные',icon('refresh'))+'</header>'+update

 if(notice)html+=panel(esc(notice))
 html+='<div class="hero"><h1>'+tabs[page]+'</h1>'+(page===0?'<p>Устройств · '+dev.length+'　 Включено · '+dev.filter(d=>online(d)&&power(d)?.state?.value).length+'</p>':'')+'</div>'
 if(houses.length&&page!==3)html+='<select aria-label="Дом" id="house">'+houses.map(h=>'<option value="'+esc(h.id)+'" '+(house===h.id?'selected':'')+'>'+esc(h.name)+'</option>').join('')+'</select>'
 if(page===0){
  html+='<div class="switches">'+['Все','Свет','Включены','Без связи'].map((l,i)=>button('filter:'+i,l,l,filter===['all','light','on','off'][i]?'selected':'')).join('')+'</div>'
  if(filter==='all'){
   const count=d=>(usage[period()+':'+d.id]||[]).filter(t=>Date.now()-t<2419200000).length
   html+=group('Избранное',dev.filter(d=>favorites.has('d:'+d.id)).map(d=>card(d)).join('')+sc.filter(s=>favorites.has('s:'+s.id)).map(s=>card(s,true)).join(''))
   html+=group('Умное избранное',dev.filter(d=>online(d)&&!favorites.has('d:'+d.id)&&count(d)>=2).sort((a,b)=>count(b)-count(a)).slice(0,4).map(d=>card(d)).join(''))
  }
  const groups=rs.map(r=>group(r.name,r.items.filter(d=>filter==='all'||filter==='light'&&d.type?.includes('light')||filter==='on'&&online(d)&&power(d)?.state?.value||filter==='off'&&!online(d)).map(d=>card(d)).join(''))).join('')
  html+=groups||panel(busy?'Загружаем дом…':'Нет подходящих устройств')
 }else if(page===1)html+=group('Мои сценарии',sc.map(d=>card(d,true)).join(''))||panel('Сценариев пока нет')
 else if(page===2)html+=stats(rs)
 else html+=panel('<b>Оформление</b><div class="line">Светлая тема'+button('theme','Сменить тему',document.body.classList.contains('light')?'Выкл.':'Вкл.','')+'</div>')+panel('<b>Умное избранное</b><p>Подсказки учитывают ваши действия за 28 дней в это время суток.</p><br>'+button('clear','Сбросить историю','Сбросить историю',''))+panel(brand+'<p>Версия '+version+' · Made by Artem Sokolov</p><br>'+button('check','Проверить обновления','Проверить обновления',''))+button('logout','Выйти','Выйти из аккаунта','')
 root.innerHTML='<main>'+html+'</main><nav>'+brand+tabs.map((t,i)=>button('tab:'+i,t,icon(['home','play','chart','settings'][i])+t,page===i?'selected':'')).join('')+'</nav>'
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
  if(!Array.isArray(next.devices)&&!Array.isArray(next.households))throw Error('Яндекс не передал данные дома')
  data=normalizeHomes(next);notice=''
  if(!profile){
   profile='home.'+(data.uid||data.households?.[0]?.id||'local')
   let prefs=JSON.parse(prefsStore.getItem(profile)||'{}')
   favorites=new Set(prefs.favorites||[]);usage=prefs.usage||{}
  }
  if(!data.households.some(h=>h.id===house)){
   const saved=prefsStore.getItem(profile+'.house')
   house=(data.households.find(h=>h.id===saved)||data.households.find(h=>data.devices.some(d=>d.household_id===h.id))||data.households[0])?.id||''
   filter='all'
  }
 }catch(e){if(epoch===current)notice=e.message}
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
   const result=JSON.parse(await rpc(scene?'scenarios/'+d.id+'/actions':'devices/actions',body)||'{}')
   if(current!==epoch)return
   if(result.status==='error'||result.devices?.some(x=>x.capabilities?.some(c=>c.state?.action_result?.status==='ERROR')))throw Error('Яндекс отклонил команду')
   if(!scene)cap.state.value=value
   setTimeout(()=>{if(epoch===current)refresh()},1700)
  }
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
 const [act,n]=el.dataset.act.split(':')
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
    epoch++;if(!demo)await rpc('logout')
    if(profile){prefsStore.removeItem(profile);prefsStore.removeItem(profile+'.house')}
    page=0;demo=logged=busy=false;favorites=new Set();usage={};data={};profile=house=notice='';filter='all';break
   case 'refresh':if(demo)toast('Демонстрационные данные');else refresh();return
   case 'tab':page=Number(n);window.scrollTo(0,0);break
   case 'filter':filter=['all','light','on','off'][n];break
   case 'fav':{
    const {d,scene}=items[n],key=(scene?'s:':'d:')+d.id
    if(favorites.has(key))favorites.delete(key);else favorites.add(key)
    save();break
   }
   case 'go':return run(items[n])
   case 'theme':prefsStore.setItem('theme',document.body.classList.toggle('light')?'light':'dark');break
   case 'check':return updates(true)
   case 'update':await rpc('download');return
   case 'clear':usage={};save();toast('История очищена');break
  }
  render()
 }catch(err){toast(err.message)}
}
root.oninput=e=>{if(e.target.matches('[data-level]'))e.target.nextElementSibling.textContent='Яркость · '+e.target.value+'%'}
root.onchange=e=>{
 if(e.target.id==='house'){house=e.target.value;prefsStore.setItem(profile+'.house',house);filter='all';render()}
 if(e.target.matches('[data-level]'))run(items[e.target.dataset.level],Number(e.target.value))
}
document.body.classList.toggle('light',prefsStore.getItem('theme')==='light')
render()
rpc('start').then(v=>{if(!demo&&!loginPending){logged=v==='ok';if(logged)refresh();render()}updates()}).catch(()=>render())
setInterval(()=>{if(!document.hidden&&!document.querySelector('input:focus,select:focus')&&page!==3)refresh()},30000)
document.addEventListener('visibilitychange',()=>{if(!document.hidden)refresh()})
