// The track is a scrolling surface. Only a horizontal drag starting on the thumb commits.
;(()=>{
 const selector='input[type=range]:is([data-dim],[data-level],[data-field="brightness"],#slider)'
 function install(input){
  if(input.closest('.brightnessGrip'))return
  const wrap=document.createElement('span')
  wrap.className='brightnessGrip'
  input.before(wrap);wrap.append(input)
  let drag=null
  function notify(event){input.dispatchEvent(new Event(event,{bubbles:true}))}
  function cancel(){
   if(!drag)return
   const {value}=drag;drag=null;delete wrap.dataset.active
   if(input.valueAsNumber!==value){input.valueAsNumber=value;notify('input')}
  }
  wrap.onpointerdown=e=>{
   if(!e.isPrimary||e.button!==0||input.disabled)return
   const r=input.getBoundingClientRect(),width=r.width-18
   const min=Number(input.min||0),max=Number(input.max||100),value=input.valueAsNumber
   const dx=e.clientX-r.left-9-width*(value-min)/(max-min)
   if(width<=0||Math.hypot(dx,e.clientY-r.top-r.height/2)>9)return
   drag={id:e.pointerId,x:e.clientX,y:e.clientY,value,width,min,max}
   wrap.dataset.active="1";wrap.setPointerCapture(e.pointerId)
  }
  wrap.onpointermove=e=>{
   const d=drag
   if(!d||d.id!==e.pointerId)return
   const x=e.clientX-d.x,y=e.clientY-d.y
   if(!d.active){
    if(Math.hypot(x,y)<7)return
    if(Math.abs(x)<=Math.abs(y)*1.3)return cancel()
    d.active=true
   }
   input.valueAsNumber=Math.min(d.max,Math.max(d.min,d.value+x*(d.max-d.min)/d.width))
   notify('input')
  }
  wrap.onpointerup=e=>{
   if(!drag||drag.id!==e.pointerId)return
   const changed=drag.active&&drag.value!==input.valueAsNumber
   drag=null;delete wrap.dataset.active
   if(changed)notify('change')
  }
  wrap.onpointercancel=wrap.onlostpointercapture=cancel
 }
 const scan=()=>document.querySelectorAll(selector).forEach(install)
 new MutationObserver(records=>{if(records.some(r=>[...r.addedNodes].some(n=>n.nodeType===1)))scan()}).observe(document.body,{subtree:true,childList:true})
 scan()
})()
// A disposable virtual home. No API or account bridge is passed into this module.
function startDemo(root,leave) {
 paths.photo='M3 4H21V20H3ZM3 17L10 10L15 15L18 12L21 15M16 8H17';paths.tv='M2 4H22V18H2ZM8 21H16'
 const types={
  lamp:['Лампа','Яндекс • Умная лампочка E27','bulb',{brightness:['Яркость',1,100,'%'],warm:['Температура света',2700,6500,' К'],color:['Цвет свечения','color']}],
  plug:['Розетка','TP-Link Tapo P110','plug',{watts:['Нагрузка',0,3000,' Вт']}],
  speaker:['Колонка','Яндекс Станция Мини 3','speaker',{volume:['Громкость',0,100,'%'],quiet:['Не беспокоить','check'],track:['Плейлист',['Джаз','Для работы','Звуки леса']]}],
  air:['Датчик климата','Aqara Temperature & Humidity Sensor','sensor',{temp:['Температура',-10,45,' °C'],humidity:['Влажность',0,100,'%'],battery:['Заряд',0,100,'%']}],
  kettle:['Чайник','Xiaomi Mi Smart Kettle Pro','power',{target:['Нагреть до',40,100,' °C'],hold:['Поддерживать тепло','check']}],
  vacuum:['Робот-пылесос','Roborock S8','refresh',{mode:['Мощность',['Тихая','Обычная','Турбо']],zone:['Зона',['Вся квартира','Кухня','Гостиная','Спальня']],battery:['Заряд',0,100,'%']}],
  humid:['Увлажнитель','Xiaomi Smart Humidifier 2','power',{target:['Целевая влажность',30,80,'%'],mode:['Режим',['Авто','Ночной','Интенсивный']],water:['Вода',0,100,'%']}],
  motion:['Датчик движения','Aqara Motion Sensor P1','sensor',{detected:['Есть движение','check'],battery:['Заряд',0,100,'%']}]
 }
 const esc=v=>String(v??'').replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';')
 let next=1,devices,scenes,tab=0,room='',panel='',edit,adding=false,msg='',confirming=false
 const sensor=d=>['air','motion'].includes(d.type)
 function make(type,name,room,options={}){
  const d={id:next++,type,name:name||types[type][0],room,on:false,online:true,fav:false,current:24,progress:0,accent:'#b392ef',symbol:types[type][2]}
  for(const [k,[,min,max]] of Object.entries(types[type][3]))d[k]=Array.isArray(min)?min[0]:min==='check'?false:min==='color'?'#ffcc80':Math.round((min+max)/2)
  return Object.assign(d,options)
 }
 let collapsed=new Set(),category='',glass=true,sky=true,dock=true,auto=true, smart=true,weather=true,history=[],period=0,photos={},picker='',used={},updateNote='',check=true
 function reset(){
  devices=[
   make('speaker','Станция Мини','Ванная комната',{art:'mini'}),
   make('lamp','Гирлянда гостиная','Гостиная',{simple:true}),
   make('air','Датчик климата','Гостиная',{temp:21.3,humidity:32,battery:82,old:true}),
   make('lamp','Елка гостиная','Гостиная',{simple:true}),
   make('lamp','Лампа','Гостиная',{art:'table',brightness:72}),
   make('lamp','Лента','Гостиная',{art:'strip'}),make('speaker','Станция','Гостиная',{volume:38}),
   make('vacuum','Пылесос','Гостиная',{battery:92}),make('kettle','Чайник','Кухня',{target:90}),
   make('plug','Кофемашина','Кухня',{watts:850}),make('lamp','Свет на кухне','Кухня'),
   make('lamp','Ночник','Спальня',{brightness:24,color:'#efa8fa',art:'table'}),
   make('humid','Увлажнитель','Спальня',{target:50,water:75,on:true}),make('air','Датчик климата','Спальня',{temp:20.2,humidity:36,battery:83}),
   make('speaker','Станция Лайт','Спальня',{art:'mini'}),make('motion','Датчик движения','Прихожая',{battery:71})]
  const setup=[
   ['Блокировка повторов вечернего света','lamp',false],['Вечернее освещение будни','lamp',true,'Гостиная'],
   ['Вечернее освещение выходные','lamp',true],['Включи музыку','speaker',true],['Выкл','plug',false],['Выключение','lamp',false],
   ['Выключи все','all',false],['Выключи музыку','speaker',false],['Нестандартные шумы','speaker',true,'Спальня'],
   ['Разблокировка вечернего освещения','lamp',true,'Гостиная'],['Световой будильник','lamp',true,'Спальня'],['Сон','all',false],
   ['Увлажнитель включить','humid',true],['Увлажнитель выключить','humid',false]]
  scenes=setup.map(([name,type,value,r])=>({id:next++,name,actions:Object.fromEntries(devices.filter(d=>!sensor(d)&&(type==='all'||d.type===type)&&(!r||d.room===r)).map(d=>[d.id,value]))}))
  tab=0;room=panel=msg=category=picker='';edit=null;confirming=false;collapsed.clear();history=[];photos={};used={}
 }
 const btn=(key,label,cls='',title='')=>'<button type="button" data-demo="'+key+'" class="'+cls+'" '+(title?'aria-label="'+esc(title)+'"':'')+'>'+label+'</button>'
 const ids=()=>[...new Set(devices.map(d=>d.room))]
 function state(d){
  if(!d.online)return 'Нет связи'
  if(d.type==='air')return d.temp+' °C · '+d.humidity+'% · заряд '+d.battery+'%'
  if(d.type==='motion')return (d.detected?'Движение':'Спокойно')+' · '+d.battery+'%'
  if(d.type==='kettle')return d.current+' °C · '+(d.on?(d.current>=d.target?'Подогрев':'Нагрев до '+d.target+' °C'):'Выкл.')
  if(d.type==='vacuum')return (d.on?'Уборка '+d.progress+'%':'На базе')+' · '+d.battery+'%'
  if(!d.on)return d.type==='speaker'?'Пауза':'Выключено'
  return {lamp:d.brightness+'% · '+d.warm+' К',speaker:d.track+' · '+d.volume+'%',plug:d.watts+' Вт',humid:d.mode+' · '+d.target+'%'}[d.type]||'Включено'
 }
 function setPower(d,on){
  if(!d.online||sensor(d)||on&&((d.type==='vacuum'&&!d.battery)||(d.type==='humid'&&!d.water)))return false
  d.on=on;history.unshift(d.name+' · '+(on?'Вкл.':'Выкл.'));used[d.id]=(used[d.id]||0)+1
  if(d.type==='vacuum'&&!on)d.progress=0
  return true
 }
 function tile(d,scene=false){
  if(scene)return '<div class="sceneBox" style="'+tint('s'+d.id)+'">'+photo('s'+d.id)+btn('play:'+d.id,icon('play'),'play','Запустить '+d.name)+btn('scene:'+d.id,esc(d.name),'sceneName')+btn('star:'+d.id,icon('star'),'star '+(d.fav?'favorite':''),'Избранное')+'</div>'
  const on=d.online&&d.on
  const label=!d.online?'Нет связи':d.type==='air'?'≋ '+d.humidity+'%　♧ '+String(d.temp).replace('.',',')+'°':d.type==='speaker'&&!on?'♬  Умная колонка':d.type==='lamp'&&!on?'Выключено':state(d)
  const art=d.symbol===types[d.type][2]?(d.art||d.type):'custom'
  const slider=d.type==='lamp'&&!d.simple&&d.online?'<input type="range" min="0" max="100" aria-label="Яркость '+esc(d.name)+'" data-dim="'+d.id+'" value="'+(on?d.brightness:0)+'">':''
  return '<div class="unit '+(on?'lit':'')+'" style="--shine:'+(d.color||d.accent)+'">'+
    btn('device:'+d.id,'<span class="art '+art+'">'+(art==='custom'?icon(d.symbol):'')+'</span><b>'+esc(d.name)+'</b><small data-state="'+d.id+'">'+esc(label)+'</small>','openUnit')+
    (!sensor(d)&&d.type!=="speaker"&&d.online?btn('switch:'+d.id,icon('power'),'unitPower','Питание '+d.name):'')+slider+'</div>'
 }
 const colors=['','linear-gradient(135deg,#81528b85,#493c7370)','linear-gradient(135deg,#1d8a9975,#18334180)','linear-gradient(135deg,#be773e80,#57353285)']
 const tint=k=>photos[k]?'background:'+colors[photos[k]]:''
 const photo=k=>btn('cover:'+k,icon('photo'),'cover','Оформление')
 function dashboard(){
  const alert=devices.filter(d=>!d.online||d.battery<=20||d.water===0)
  let html=panelBox('<h2>♧　Диагностика</h2>'+(alert.map(d=>btn('device:'+d.id,esc(d.name)+' · '+(!d.online?'Нет связи':d.water===0?'Нет воды':'Заряд '+d.battery+'%'))).join('')||'<p>По доступным данным проблем со связью и зарядом нет.</p>'))
  const air=devices.filter(d=>d.type==='air'&&d.online)
  const score=Math.max(0,100-Math.round(air.reduce((s,d)=>s+Math.max(0,35-d.humidity,d.humidity-65)*2.5+Math.max(0,18-d.temp,d.temp-25)*4,0)/(air.length||1)))
  if(air.length)html+=panelBox('<h2>♨　Тепловая карта</h2><div class="pairs">'+air.map(d=>btn('device:'+d.id,esc(d.room)+'<strong>'+d.temp.toFixed(1)+'°</strong>≋　'+d.humidity+'%<small>'+esc(d.name)+'</small>'+(d.old?'<small>◷　Есть старые данные</small>':''),'weather t'+[18,21,25,28].filter(t=>d.temp>=t).length)).join('')+'</div><p class="fine">Синий — ниже 18°, голубой — до 21°, бирюзовый — до 25°, оранжевый — до 28°, красный — от 28°.</p><p class="fine">Подсказки появляются при влажности вне 35–65%. Нажмите на комнату, чтобы изменить показания.</p>')+
   panelBox('<small>⌂　Комфорт</small><strong>'+score+' / 100</strong><progress max="100" value="'+score+'"></progress>')
  return html+panelBox('<details><summary>Отчёт за неделю</summary>За время демо выполнено переключений: '+history.length+'. '+air.filter(d=>d.humidity<35).map(d=>esc(d.room)+' · включите увлажнитель').join(' ')+'</details><details><summary>История переключений</summary>'+ (history.map(esc).join('<br>')||'Пока пусто')+'</details><details><summary>Как считаются оценки</summary>Оценка снижается при температуре вне 18–25 °C и влажности вне 35–65%.</details>')+'<div class="switches">'+['Сутки','Неделя','Месяц','Год'].map((v,i)=>btn('period:'+i,v,period===i?'selected':'')).join('')+'</div><p>За период · '+history.length+' переключений в демо</p>'
 }
 const panelBox=content=>'<section class="panel">'+content+'</section>'
 const toggle=(k,label,v)=>'<label class="line">'+label+'<input type="checkbox" data-pref="'+k+'" '+(v?'checked':'')+'></label>'
 function settings(){
  return '<h3>⇩　Версия и обновления</h3>'+panelBox('<div class="row"><div><b>Made This Home · версия '+version+'</b><small>Made by Artem Sokolov</small><small>'+esc(updateNote)+'</small></div>'+btn('check','Проверить обновление','primary')+'</div><p class="fine">Деморежим. Все данные и действия смоделированы. Изменения сбросятся при выходе.</p>'+toggle('check','Проверять при запуске',check))+
   panelBox('<h2>◉　Оформление</h2>'+btn('theme',document.body.classList.contains('light')?'Светлая ↕':'Тёмная ↕','link')+toggle('glass','Liquid Glass',glass)+toggle('dock','Плавающее избранное',dock)+toggle('sky','Динамический фон',sky)+toggle('weather','Погода по геопозиции',weather)+(weather?btn('city','Москва　›','link'):'')+toggle('smart','Умное избранное',smart)+'<p class="fine">После двух обращений устройство появится на главной.</p>')+
   panelBox(btn('reset',confirming?'Подтвердить сброс':'Восстановить примеры')+' '+btn('exit','Выйти из демо','primary'))
 }
 function fields(d){
  return Object.entries(types[d.type][3]).map(([k,[label,min,max,u]])=>{
   const val=d[k],tag='data-field="'+k+'"'
   if(Array.isArray(min))return '<label class="line">'+label+'<select '+tag+'>'+min.map(x=>'<option '+(x===val?'selected':'')+'>'+esc(x)+'</option>').join('')+'</select></label>'
   if(typeof min==='string')return '<label class="line">'+label+'<input '+tag+' type="'+(min==='check'?'checkbox':'color')+'" '+(min==='check'?(val?'checked':''):'value="'+val+'"')+'></label>'
   return '<label class="range">'+label+' <output>'+val+u+'</output><input '+tag+' type="range" min="'+min+'" max="'+max+'" step="'+(k==='temp'?0.5:1)+'" value="'+val+'"></label>'
  }).join('')
 }
 const text=(k,label)=>'<label>'+label+'<input type="text" maxlength="52" autocomplete="off" data-field="'+k+'" value="'+esc(edit[k])+'"></label>'
 function editor(){
  if(panel==='add')return '<h2>Добавить устройство</h2><div class="grid">'+Object.entries(types).map(([k,v])=>btn('new:'+k,icon(v[2])+' '+v[0])).join('')+'</div>'+btn('back','Назад')
  const scene=panel==='scene'
  let html='<div class="row">'+btn('back','Отменить')+btn('save','Сохранить','primary')+'</div><h2>'+(scene?'Сценарий':esc(types[edit.type][1]))+'</h2><div class="panel edit">'+text('name','Название')+toggle('fav','Избранное',edit.fav)
  if(scene){
   html+='<p>Выберите, что произойдёт при запуске.</p>'+devices.filter(d=>!sensor(d)).map(d=>'<label class="line"><span>'+esc(d.name)+'<br><small>'+esc(d.room)+'</small></span><select data-action="'+d.id+'">'+['Пропустить','Включить','Выключить'].map((v,i)=>'<option value="'+i+'" '+((edit.actions[d.id]===undefined?0:edit.actions[d.id]?1:2)===i?'selected':'')+'>'+v+'</option>').join('')+'</select></label>').join('')
  }else{
   html+=text('room','Комната')+'<div class="switches">'+ids().map((r,i)=>btn('room:'+i,esc(r))).join('')+'</div>'
   html+='<label class="line">В сети<input type="checkbox" data-field="online" '+(edit.online?'checked':'')+'></label>'
   if(!sensor(edit))html+='<label class="line">'+(edit.type==='speaker'?'Воспроизведение':'Включено')+'<input type="checkbox" data-field="on" '+(edit.on?'checked':'')+'></label>'
   html+=fields(edit)+'<h2>Значок</h2><div class="switches">'+['bulb','plug','speaker','power','sensor','refresh','home'].map(s=>btn('symbol:'+s,icon(s),edit.symbol===s?'selected':'',s)).join('')+'</div>'
   if(edit.type!=='lamp')html+='<label class="line">Цвет значка<input type="color" data-field="accent" value="'+edit.accent+'"></label>'
  }
  html+='</div><div class="row">'+(!adding?btn('delete',confirming?'Подтвердить удаление':'Удалить'):'')+btn('save','Сохранить','primary')+'</div>'
  return html
 }
 function paint(){
  root.className='sample'+(glass?' glassy':'')+(sky?' cloudy':'')
  const note=msg?'<div class="note" role="status">'+esc(msg)+'</div>':''
  if(panel){root.innerHTML='<main class="demoEdit">'+note+editor()+'</main>';return}
  let html='<header><b>Made This</b>'+btn('tab:2',icon('chart'),tab===2?'selected':'','Статистика')+btn('tab:3',icon('settings'),tab===3?'selected':'','Настройки')+'</header>'+note
  const group=(title,body)=>body?'<h2>'+title+'</h2><div class="pairs">'+body+'</div>':''
  if(tab===0){
   const cats=[['Свет','bulb',['lamp']],['Климат','sensor',['humid','kettle']],['ТВ и колонки','tv',['speaker']],['Датчики','sensor',['motion','air']],['Розетки','plug',['plug']],['Уборка','refresh',['vacuum']]]
   html+=(weather?'<div class="city">☁　Москва　<b>0°</b></div>':'')+'<div class="cats">'+cats.map(([title,sym,kinds],i)=>{
    const entries=devices.filter(d=>kinds.includes(d.type))
    return !entries.length?'':btn('cat:'+i,icon(sym)+'<span>'+title+'<small>'+entries.length+(i===2?' устр.':' · '+entries.filter(d=>d.on).length+' вкл.')+'</small></span>',category===String(i)?'selected':'')
   }).join('')+'</div>'
   if(!category){
    html+=group('Избранное',devices.filter(d=>d.fav).map(d=>tile(d)).join('')+scenes.filter(d=>d.fav).map(d=>tile(d,true)).join(''))
    if(smart)html+=group('Умное избранное',devices.filter(d=>used[d.id]>=2&&!d.fav).slice(0,4).map(d=>tile(d)).join(''))
   }
   for(const [i,r] of ids().entries()){
    const list=devices.filter(d=>r===d.room&&(!category||cats[+category][2].includes(d.type)))
    if(!list.length)continue
    const lights=list.filter(d=>d.type==='lamp'&&d.online)
    html+='<section class="roomBlock" style="'+tint('r'+i)+'"><div class="roomHeading">'+btn('collapse:'+i,esc(r)+(collapsed.has(r)?' ›':' ﹀'),'name')+(lights.length?btn('all:'+i,lights.some(d=>d.on)?'Выключить всё':'Включить всё','all'):'')+photo('r'+i)+'</div>'+(collapsed.has(r)?'':'<div class="pairs">'+list.map(d=>tile(d)).join('')+'</div>')+'</section>'
   }
   html+=btn('add','＋ Добавить устройство')
  }else if(tab===1)html+='<div class="pairs scenarios">'+scenes.map(s=>tile(s,true)).join('')+'</div>'+btn('newscene','＋ Создать сценарий')
  else if(tab===2)html+=dashboard()
  else html+=settings()
  if(picker)html+='<div class="swatchbar">'+['Сброс','Сирень','Море','Закат'].map((v,i)=>btn('paint:'+i,v)).join('')+btn('cover:','×')+'</div>'
  const fav=devices.filter(d=>d.fav)
  if(dock&&tab===0&&fav.length)html+='<div class="swatchbar">'+fav.map(d=>btn((sensor(d)?'device:':'switch:')+d.id,esc(d.name))).join('')+'</div>'
  root.innerHTML='<main>'+html+'<div class="endDemo">'+btn('exit','Выйти из деморежима')+'</div></main><nav>'+[[0,'home','Мой дом'],[1,'play','Сценарии'],[3,'settings','Настройки']].map(([i,s,t])=>btn('tab:'+i,icon(s)+t,tab===i?'current':'')).join('')+'</nav>'
 }
 function change(e){
  const el=e.target,k=el.dataset.field
  if(el.dataset.dim){
   const d=devices.find(x=>x.id===Number(el.dataset.dim))
   if(d&&e.type==='change'){d.brightness=+el.value||d.brightness;setPower(d,+el.value>0);paint()}
   return
  }
  if(el.dataset.pref&&e.type==='change'){
   const v=el.checked
   switch(el.dataset.pref){
    case 'glass':glass=v;break
    case 'sky':sky=v;break
    case 'dock':dock=v;break
    case 'weather':weather=v;break
    case 'smart':smart=v;break
    case 'check':check=v;break
    case 'fav':edit.fav=v;return
   }
   paint();return
  }
  if(!edit)return
  if(k){
   edit[k]=el.type==='checkbox'?el.checked:el.type==='range'?Number(el.value):el.value
   if(el.type==='range')(el.closest(".brightnessGrip")||el).previousElementSibling.textContent=el.value+types[edit.type][3][k][3]
  }else if(el.dataset.action){
   if(el.value==='0')delete edit.actions[el.dataset.action];else edit.actions[el.dataset.action]=el.value==='1'
  }
 }
 function click(e){
  const el=e.target.closest('[data-demo]');if(!el)return
  const [a,key]=el.dataset.demo.split(':'),id=Number(key),d=devices.find(x=>x.id===id),s=scenes.find(x=>x.id===id)
  msg=''
  if(!['delete','reset'].includes(a))confirming=false
  switch(a){
   case 'all':{
    const lamps=devices.filter(x=>x.room===ids()[id]&&x.type==='lamp'&&x.online)
    const on=!lamps.some(x=>x.on)
    lamps.forEach(x=>setPower(x,on));break
   }
   case 'cat':category=category===key?'':key;break
   case 'period':period=id;break
   case 'city':msg='Москва · пример погоды в деморежиме';break
   case 'check':updateNote='Демо · версия '+version;break
   case 'cover':picker=key;break
   case 'paint':photos[picker]=id;picker='';break
   case 'collapse':{let r=ids()[id];if(collapsed.has(r))collapsed.delete(r);else collapsed.add(r);break}
   case 'exit':root.className='';clearInterval(tick);root.removeEventListener('click',click);root.removeEventListener('input',change);root.removeEventListener('change',change);leave();return
   case 'tab':picker='';tab=id;window.scrollTo(0,0);break
   case 'filter':room=['',...ids()][id];break
   case 'star':(d||s).fav=!(d||s).fav;break
   case 'switch':if(!setPower(d,!d.on))msg='Проверьте связь, заряд и уровень воды';break
   case 'play':{
    let count=0
    for(const item of devices)if(item.id in s.actions&&setPower(item,s.actions[item.id]))count++
    msg=s.name+' · выполнено '+count+' из '+Object.keys(s.actions).length;break
   }
   case 'theme':document.body.classList.toggle('light');break
   case 'reset':if(confirming)reset();else confirming=true;break
   case 'add':panel='add';break
   case 'device':case 'scene':adding=false;edit=JSON.parse(JSON.stringify(d||s));panel=a;break
   case 'new':adding=true;edit=make(key,'',room||ids()[0]||'Гостиная');panel='device';break
   case 'newscene':adding=true;edit={id:next++,name:'Новый сценарий',actions:{}};panel='scene';break
   case 'symbol':edit.symbol=key;break
   case 'room':edit.room=ids()[id];break
   case 'save':{
    edit.name=edit.name.trim()
    if(!edit.name||panel==='device'&&!edit.room.trim()){msg='Укажите название и комнату';break}
    if(panel==='scene'&&!Object.keys(edit.actions).length){msg='Добавьте действие';break}
    if(panel==='device'){
     edit.room=edit.room.trim()
     if(edit.type==="speaker"&&edit.on!==devices.find(x=>x.id===edit.id)?.on)history.unshift(edit.name+" · "+(edit.on?"Вкл.":"Выкл."));if(!edit.online||sensor(edit)||edit.type==='vacuum'&&!edit.battery||edit.type==='humid'&&!edit.water)edit.on=false
     category='';collapsed.delete(edit.room);if(room)room=edit.room
    }
    const list=panel==='device'?devices:scenes
    if(adding)list.push(edit);else list[list.findIndex(x=>x.id===edit.id)]=edit
    edit=null;panel='';break
   }
   case 'delete':
    if(!confirming){confirming=true;break}
    devices=devices.filter(x=>x.id!==edit.id);scenes=scenes.filter(x=>x.id!==edit.id)
    for(const item of scenes)delete item.actions[edit.id]
    if(!ids().includes(room))room=''
    confirming=false;edit=null;panel='';break
   case 'back':edit=null;panel='';break
  }
  paint()
  if(['device','scene','add','new','newscene','save','back','delete'].includes(a))window.scrollTo(0,0)
 }
 reset();paint()
 root.addEventListener('click',click);root.addEventListener('input',change);root.addEventListener('change',change)
 const tick=setInterval(()=>{
  if(panel)return
  for(const d of devices){
   if(!d.on||!d.online)continue
   let finished=false
   if(d.type==='kettle'){
    d.current=Math.min(d.target,d.current+3)
    if(d.current>=d.target&&!d.hold){d.on=false;finished=true}
   }else if(d.type==='vacuum'){
    d.progress+=2;if(d.progress%10===0)d.battery--
    if(d.progress>=100||d.battery<=0){setPower(d,false);finished=true}
   }else continue
   if(finished){paint();continue}
   root.querySelectorAll('[data-state="'+d.id+'"]').forEach(el=>el.textContent=state(d))
  }
 },1000)
}
