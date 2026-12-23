// A disposable virtual home. No API or account bridge is passed into this module.
function startDemo(root,leave) {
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
 function reset(){
  devices=[make('lamp','Свет у дивана','Гостиная',{on:true,brightness:72,fav:true}),
   make('speaker','Станция Мини','Гостиная',{volume:38}),make('air','Климат','Гостиная',{temp:22.5,humidity:45,battery:82}),
   make('vacuum','Пылесос','Гостиная',{battery:92}),make('kettle','Чайник','Кухня',{target:90}),
   make('plug','Кофемашина','Кухня',{watts:850}),make('lamp','Ночник','Спальня',{brightness:24,color:'#efa8fa'}),
   make('humid','Увлажнитель','Спальня',{target:50,water:75}),make('air','Климат','Спальня',{temp:20,humidity:39,battery:16}),
   make('motion','Движение','Прихожая',{battery:71}),make('plug','Торшер','Прихожая',{online:false})]
  const actions=fn=>Object.fromEntries(devices.filter(d=>!sensor(d)&&fn(d)!==undefined).map(d=>[d.id,fn(d)]))
  scenes=[
   {id:next++,name:'Вечер дома',fav:true,actions:actions(d=>['lamp','speaker'].includes(d.type)?true:undefined)},
   {id:next++,name:'Уборка',actions:actions(d=>d.type==='vacuum'?true:undefined)},
   {id:next++,name:'Я ушёл',actions:actions(()=>false)}]
  tab=0;room=panel=msg='';edit=null;confirming=false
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
  d.on=on
  if(d.type==='vacuum'&&!on)d.progress=0
  return true
 }
 function tile(d,scene=false){
  const k=scene?'scene':'device',on=!scene&&d.online&&d.on
  const action=scene?'play':sensor(d)||!d.online?'device':'switch'
  return '<div class="card demoTile '+(on?'active':'')+'" style="--accent:'+(d.color||d.accent||'#bf9bf5')+'"><div class="row">'+
   btn(action+':'+d.id,icon(scene?'play':d.symbol),'icon',action==='play'?'Запустить':action==='switch'?'Переключить':'Настроить')+
   btn('star:'+d.id,icon('star'),'star '+(d.fav?'favorite':''),'Избранное')+'</div>'+
   btn(k+':'+d.id,'<b>'+esc(d.name)+'</b><small>'+(scene?'Действий · '+Object.keys(d.actions).length:esc(types[d.type][1]))+'</small><small data-state="'+d.id+'">'+(scene?'Изменить сценарий':esc(state(d)))+'</small>','tileBody')+'</div>'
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
  let html='<div class="row">'+btn('back','Отменить')+btn('save','Сохранить','primary')+'</div><h2>'+(scene?'Сценарий':esc(types[edit.type][1]))+'</h2><div class="panel edit">'+text('name','Название')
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
  let html='<div class="row">'+brand+btn('exit','Выйти')+'</div><div class="note">Деморежим · данные смоделированы</div>'
  if(msg)html+='<div class="note" role="status">'+esc(msg)+'</div>'
  if(panel){root.innerHTML='<main class="demoEdit">'+html+editor()+'</main>';return}
  const grid=(title,content)=>content?'<h2>'+esc(title)+'</h2><div class="grid">'+content+'</div>':''
  if(tab===0){
   html+='<div class="row hero"><h1>Дом</h1>'+btn('add','＋ Устройство','primary')+'</div><p>Нажмите значок для управления, а название для редактирования.</p><br><div class="switches">'+['',...ids()].map((r,i)=>btn('filter:'+i,esc(r||'Все'),room===r?'selected':'')).join('')+'</div>'
   if(!room)html+=grid('Избранное',devices.filter(d=>d.fav).map(d=>tile(d)).join('')+scenes.filter(s=>s.fav).map(s=>tile(s,true)).join(''))
   for(const r of ids())if(!room||r===room)html+=grid(r,devices.filter(d=>d.room===r).map(d=>tile(d)).join(''))
  }else if(tab===1)html+='<div class="row hero"><h1>Сценарии</h1>'+btn('newscene','Создать','primary')+'</div>'+grid('Мои сценарии',scenes.map(s=>tile(s,true)).join(''))
  else if(tab===2){
   html+=grid('Климат',devices.filter(d=>d.type==='air'&&d.online).map(d=>btn('device:'+d.id,esc(d.room)+'<br>'+state(d))).join(''))
   const warnings=devices.filter(d=>!d.online||d.battery<=20||d.water===0)
   html+=grid('Диагностика',warnings.map(d=>btn('device:'+d.id,esc(d.name)+'<br>'+(!d.online?'Нет связи':d.water===0?'Нет воды':'Заряд '+d.battery+'%'))).join(''))||'<h2>Нет предупреждений</h2>'
  }else html+='<h2>Демонстрационный дом</h2><div class="panel"><p>Это примеры устройств реальных моделей. Функции и показания условные. Команды остаются внутри деморежима. При выходе изменения сбросятся.</p><div class="line">Оформление'+btn('theme','Сменить тему')+'</div>'+btn('reset',confirming?'Подтвердить сброс':'Восстановить примеры')+'</div>'
  root.innerHTML='<main>'+html+'</main><nav>'+brand+['Дом','Сценарии','Статистика','Настройки'].map((t,i)=>btn('tab:'+i,icon(['home','play','chart','settings'][i])+t,tab===i?'selected':'')).join('')+'</nav>'
 }
 function change(e){
  const el=e.target,k=el.dataset.field
  if(!edit)return
  if(k){
   edit[k]=el.type==='checkbox'?el.checked:el.type==='range'?Number(el.value):el.value
   if(el.type==='range')el.previousElementSibling.textContent=el.value+types[edit.type][3][k][3]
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
   case 'exit':clearInterval(tick);root.removeEventListener('click',click);root.removeEventListener('input',change);root.removeEventListener('change',change);leave();return
   case 'tab':tab=id;window.scrollTo(0,0);break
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
     if(!edit.online||!setPower(edit,edit.on))edit.on=false
     if(room)room=edit.room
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
