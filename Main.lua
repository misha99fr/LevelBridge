-- LevelBridge • native MineOS catalogue and CC application launcher
local GUI,system,screen=require('GUI'),require('System'),require('Screen')
local fs,event=require('Filesystem'),require('Event')
local root=fs.path(system.getCurrentScript())
local base=require('Paths').user.applicationData..'LevelBridge/'
if not fs.isDirectory(base) then assert(fs.makeDirectory(base)) end
local version='0.3.0-preview.6'
local receipt=base..'accepted-version.txt'
local accepted=fs.exists(receipt) and fs.read(receipt)==version
local checked=false
local R={}
local function init()
 local ok,r=pcall(function()return assert(loadfile(root..'Runtime.lua'))()(root,base)end)
 if not ok then GUI.alert('LevelBridge: '..tostring(r));return false end
 R=r;return true
end
local sw,sh=screen.getResolution()
if sw<76 or sh<24 then GUI.alert('LevelBridge: нужно разрешение от 76x24');return end
if accepted and not init() then return end
local W,H=math.min(122,sw-2),math.min(36,sh-4)
local ws,win=system.addWindow(GUI.filledWindow(1,1,W,H,0x1C1D21))
local title=win:addChild(GUI.object(12,2,W-12,1));title.blockScreenEvents=false
local view=win:addChild(GUI.object(1,4,W,H-3))
local ink,side,panel,detail,accent,dim,white,green=0x1C1D21,0x232429,0x2B2C31,0x35363B,0xFFC65A,0xACABB4,0xF6F5F2,0x79D7AF
local palette={0xf0f0f0,0xf2b233,0xe57fd8,0x99b2f2,0xdede6c,0x7fcc19,0xf2b2cc,0x4c4c4c,0x999999,0x4c99b2,0xb266e5,0x3366cc,0x7f664c,0x57a64e,0xcc4c4c,0x111111}
local tabs={'Магазин','Мои приложения','Проверка'}
local demo={name='CC Terminal',author='LevelBridge',code='demo.local',demo=true}
local tab,offset,chosen,query,editing,confirm=1,0,nil,'',false,nil
local zones={};local S=W<88 and 17 or 21;local D=math.min(33,math.floor(W*0.33));local right=W-D+1
local visible=math.floor((view.height-5)/4)
local function clip(s,n)
 s=tostring(s):gsub('%c',' ');if unicode.len(s)>n then return unicode.sub(s,1,n-1)..'…' end;return s
end
local function text(x,y,s,c,max)screen.drawText(view.x+x-1,view.y+y-1,c,clip(s,max or W-x+1)) end
local function rect(x,y,w,h,c)screen.drawRectangle(view.x+x-1,view.y+y-1,w,h,c,white,' ') end
local function zone(x,y,w,h,fn)zones[#zones+1]={x,y,w,h,fn}end
local function button(x,y,width,label,bg,fg,fn)
 rect(x,y,width,1,bg);text(x+math.max(0,math.floor((width-unicode.len(label))/2)),y,label,fg,width);zone(x,y,width,1,fn)
end
-- Mark only explicitly tested catalogue revisions; installation is not a test.
local checks={
 yroL1H1q={'1667403124202',2,'Проверен запуск редактора. Не все команды доступны.'},
 Vp3aStgl={'1611243175537',1,'Результат остаётся на экране до нажатия F12.'},
 nCRVC0sJ={'1611476841868',3,'Компоненты загрузчика LevelOS, не отдельное приложение.'},
 yrpUGKn3={'1723387019598',3,'Самому редактору нужен полный API Shapescape.'},
 yqOLqC2m={'1663793359278',3,'Нужны окна и скрипты полного Shapescape.'},
 mOEOetye={'1771802386337',3,'Для edit.sgui нужны полный Shapescape и API окон.'},
 YkJ10exd={'1622565474910',2,'Демо: переключение экранов двери, без управления редстоуном.'},
 V69p1EZ6={'1722861749724',1,'Проверено: запуск в MineOS, меню выбора сложности.'},
 WNQekvHQ={'1700021732937',1,'Работает ввод и echo. Команды MineOS недоступны.'},
 GKP6PsgR={'1666539604456',1,'Проверены игровой цикл и ввод. Графика упрощена.'},
 bpBYV1aG={'1747120574470',3,'Нет WebSocket и вывода звука CC.'},
 z1xtxlzY={'1611408684075',1,'Проверены вычисления в MineOS. Управление мышью.'},
 ZXoL3W7X={'1617875782253',1,'Демо интерфейса. Операции с кошельком не реализованы автором.'},
 ['0y4jPBJv']={'1743574547287',3,'Нужны динамик CC и декодер DFPWM.'},
 c1e07i7q={'1743574725242',3,'Нет динамика CC и декодера DFPWM.'},
 ['0c5LSg9s']={'1723317291347',3,'Нужны Shapescape и доступ к инвентарям.'}
}
local badges={'✓ Совместимо','~ Частично','× Не поддерживается','? Не проверено','! Ошибка запуска'}
local tones={green,accent,0xFF9583,dim,0xFF9583}
local function status(a)
 if a.demo then return 1,'Проверка терминала без сети.' end
 local v=checks[a.code]
 if R.failed[a.code] and not (v and v[1]==a.revision and v[2]==3) then return 5,tostring(R.failed[a.code]) end
 if v and v[1]==a.revision then return v[2],v[3] end
 return 4,'Запускайте только знакомые приложения.'
end
local function list()
 local rows,seen={},{}
 local function add(a)
  if query=='' or (a.name..' '..a.author):lower():find(query:lower(),1,true) then rows[#rows+1]=a end
 end
 if tab==3 then add(demo) else
  for _,a in ipairs(R.rows)do seen[a.code]=true;if tab==1 or R.pkg.installed[a.code] then add(a) end end
  if tab==2 then for id,name in pairs(R.pkg.installed)do if not seen[id] then add({name=name,code=id,author='Локальный пакет'}) end end end
 end
 return rows
end
local function icon(x,y,a,bg)
 local raw=R.pkg.icons[a.code];local tile=({0x5F55AA,0x207582,0x9A4B69,0x4365A7})[(a.code:byte(1) or 0)%4+1]
 if not raw then rect(x,y,6,3,tile);text(x+2,y+1,a.demo and '>_' or a.name:sub(1,2):upper(),white,2);return end
 for row=0,2 do for col=0,2 do
  local pos=row*9+col+1;local n=math.max(0,raw:byte(pos)-128)
  local function pixel(i)
   local k=pos+(math.floor(n/2^i)%2==1 and 3 or 6);local c=tonumber(raw:sub(k,k),16);return c and palette[c+1] or bg
  end
  for dx=0,1 do screen.set(view.x+x+col*2+dx-1,view.y+y+row-1,pixel(4+dx),pixel(dx),'▀') end
 end end
end
local function selectTab(i)tab=i;chosen=nil;offset=0;query='';confirm=nil;R.message=nil end
local function back()R.stop();R.message='Возврат в магазин';confirm=nil end
local function run(a)editing=false;confirm=nil;R.run(a,view.width,view.height-2)end
local function change(a,action)
 if confirm~=action then confirm=action;return end
 confirm=nil;R.begin(action=='add' and 'Установка' or 'Удаление',function()
  if action=='add' then R.pkg.install(a) else R.pkg.remove(a.code) end
 end)
end
local function proceed()
 if accepted or not checked or not init() then return end
 accepted=true
 local ok,saved=pcall(fs.write,receipt,version)
 if not ok or not saved then R.message='Не удалось сохранить выбор. При следующем запуске предупреждение появится снова.' end
end
local function toggle()checked=not checked end
-- A native MineOS window. Only LevelBridge guests expose a stop action.
local manager
win.levelBridgeTask=function()
 local r=R
 return r.job or 'LevelBridge',r.task,r.finished,function(expected)
  if expected and expected==r.task then
   r.stop();r.message='Задача остановлена';editing=false;confirm=nil
  end
 end
end
local function openTasks()
 if manager then manager:focus();ws:draw();return end
 local width,height=math.min(76,W-2),math.min(21,H-1)
 local _,m=system.addWindow(GUI.filledWindow(1,1,width,height,ink),true)
 manager=m;m.actionButtons.maximize.disabled=true
 local heading=m:addChild(GUI.object(12,2,width-12,1));heading.blockScreenEvents=false
 heading.draw=function(o)screen.drawText(o.x,o.y,white,'Диспетчер задач   /   MineOS')end
 local area=m:addChild(GUI.object(1,4,width,height-3))
 local offset,selected,armed=0,win,nil
 local rows={};local count=area.height-8
 local function windows()
  local container=system.getWindowsContainer and system.getWindowsContainer() or win.parent
  local list={};local valid=false
  for _,v in ipairs(container.children)do
   if v~=m and v.focus and v.minimize then
    list[#list+1]=v;if v==selected then valid=true end
   end
  end
  if not valid then selected=list[1];armed=nil end
  return list
 end
 local function info(v)
  if v.levelBridgeTask then return v.levelBridgeTask() end
  local path=v.dockIcon and v.dockIcon.path or ''
  return (v.titleLabel and v.titleLabel.text) or path:match('([^/]+)%.app/?$') or v.title or 'Окно MineOS'
 end
 local function label(x,y,value,color,limit)screen.drawText(area.x+x-1,area.y+y-1,color,clip(value,limit or width-x+1))end
 local function block(x,y,w,color)screen.drawRectangle(area.x+x-1,area.y+y-1,w,1,color,white,' ')end
 local function btn(x,text,enabled,bg)
  block(x,area.height-1,18,enabled and bg or detail);label(x+1,area.height-1,text,enabled and white or dim,17)
 end
 area.draw=function()
  local total=computer.totalMemory();local used=math.max(0,total-computer.freeMemory());local ratio=used/math.max(1,total)
  label(3,1,('RAM  %d / %d КиБ  ·  %d%%'):format(math.floor(used/1024),math.floor(total/1024),math.floor(ratio*100)),white)
  block(3,2,width-4,detail);local bar=math.floor((width-4)*ratio);if bar>0 then block(3,2,bar,ratio>0.85 and accent or green) end
  local list=windows();offset=math.max(0,math.min(offset,#list-count));rows={}
  label(3,4,'Окна: '..#list,dim);label(width-33,4,'Среда',dim);label(width-17,4,'Состояние',dim)
  for i=1,count do
   local v=list[i+offset];if not v then break end;rows[i]=v
   local name,task,finished=info(v);local y=4+i
   if v==selected then block(2,y,width-2,detail) end
   label(3,y,name,v==selected and accent or white,width-37)
   label(width-33,y,v.levelBridgeTask and 'LevelBridge' or 'MineOS',dim)
   label(width-17,y,v.hidden and 'Свёрнуто' or finished and 'Завершено' or task and 'Выполняется' or 'Открыто',task and green or dim)
  end
  local task=selected and select(2,info(selected));if task~=armed then armed=nil end
  label(3,area.height-3,armed and 'Несохранённые данные пропадут. Подтвердите остановку.' or 'Выберите окно. Остановить можно только задачу LevelBridge.',armed and accent or dim,width-4)
  btn(3,'Перейти',selected~=nil,0x276D65);btn(24,selected and selected.hidden and 'Развернуть' or 'Свернуть',selected~=nil,panel)
  btn(width-19,armed and 'Подтвердить' or 'Остановить',task~=nil,0xA54540)
 end
 area.eventHandler=function(_,o,e,_,a,b,c)
  if m.hidden then return end
  if e=='scroll' then offset=offset-c;armed=nil
  elseif e=='touch' then
   local x,y=math.ceil(a)-o.x+1,math.ceil(b)-o.y+1
   if rows[y-4] then selected=rows[y-4];armed=nil
   elseif y==o.height-1 and selected then
    windows();if not selected then return end
    local _,task,_,stop=info(selected)
    if x>=3 and x<21 then armed=nil;selected:focus()
    elseif x>=24 and x<42 then armed=nil;selected:minimize()
    elseif x>=width-19 and x<width-1 and task and stop then
     if armed==task then stop(task);armed=nil else armed=task end
    else armed=nil end
   else armed=nil end
  else return end
  ws:draw()
 end
 local refresh=event.addHandler(function()if not m.hidden then ws:draw()end end,1)
 local close=m.remove
 m.remove=function(self,...)
  if manager~=m then return end
  manager=nil;event.removeHandler(refresh);return close(self,...)
 end
 ws:draw()
end
local function decline()win:remove()end
local function warning(h)
 local x=math.floor((W-66)/2)+1;local y=math.floor((h-15)/2)+1
 rect(1,1,W,h,ink);rect(x,y,66,15,panel);rect(x,y,1,15,accent)
 text(x+4,y+1,'Внимание!',accent);text(x+40,y+1,version,dim)
 text(x+4,y+3,'Это предварительная версия LevelBridge.',white)
 text(x+4,y+4,'Большинство приложений могут не запуститься',white)
 text(x+4,y+5,'или работать с ошибками.',white)
 text(x+4,y+7,'В каталоге есть сторонние программы. Запускайте',dim)
 text(x+4,y+8,'только те, которым доверяете.',dim)
 rect(x+4,y+10,5,1,checked and green or 0x61636A)
 rect(x+(checked and 7 or 4),y+10,2,1,white)
 text(x+11,y+10,'Я принимаю',checked and green or white)
 zone(x+4,y+10,18,1,toggle)
 button(x+4,y+12,14,'Выйти',detail,white,decline)
 button(x+44,y+12,18,'Продолжить',checked and accent or detail,checked and ink or dim,proceed)
end
title.draw=function(o)
 screen.drawText(o.x,o.y,white,'LevelBridge');screen.drawText(o.x+14,o.y,dim,'/   '..clip(R.job or '0.3 · Preview 6',o.width-18))
end
view.draw=function(o)
 local h=o.height;zones={}
 if not accepted then warning(h);return end
 rect(1,1,W,h,panel)
 if R.flush then
  button(W-15,1,15,'Задачи  F10',detail,white,openTasks)
  button(2,1,17,'< Назад   F12',accent,ink,back);text(21,1,R.job..(R.finished and '  /  Завершено' or ''),white,W-37)
  R.left,R.top=o.x,o.y+2;R.flush(true);return
 end
 rect(1,1,S,h,side);rect(right,1,D,h,detail)
 text(3,2,'LEVEL / STORE',accent)
 for i,label in ipairs(tabs)do
  local y=h<21 and 3+i*2 or 3+i*3
  if tab==i then rect(1,y,S,1,ink);rect(1,y,1,1,accent) end
  text(3,y,label,tab==i and white or dim,S-2);zone(1,y,S,2,function()selectTab(i)end)
 end
 button(2,h-5,S-2,'Задачи  F10',ink,accent,openTasks)
 text(3,h-4,R.online and 'В сети' or 'Локальный список',R.online and green or dim,S-2)
 button(2,h-2,S-2,'Обновить',detail,white,function()R.begin('Обновление',R.refresh)end)
 local rows=list();local width=right-S-1
 offset=math.max(0,math.min(offset,#rows-visible));local current
 for _,a in ipairs(rows)do if a.code==chosen then current=a end end
 current=current or rows[offset+1];chosen=current and current.code
 rect(S+2,2,width-3,1,ink);text(S+3,2,(editing and '> ' or '  ')..(query=='' and not editing and 'Поиск по каталогу' or query)..(editing and '_' or ''),editing and accent or dim,width-5)
 zone(S+2,2,width-3,1,function()editing=true end)
 for i=1,visible do
  local a=rows[offset+i];if not a then break end
  local y=4+(i-1)*4;local bg=a==current and detail or panel
  rect(S+1,y,width,3,bg);if a==current then rect(S+1,y,1,3,accent)end
  icon(S+3,y,a,bg);text(S+10,y,a.name,white,width-14);text(S+10,y+1,'@'..a.author,dim,width-11)
  local st=status(a);local installed=R.pkg.installed[a.code]
  text(S+10,y+2,badges[st],tones[st],width-11)
  if installed and width>=40 then text(right-13,y+2,'Установлено',dim,12)
  elseif installed then text(right-3,y,'HD',dim,2) end
  zone(S+1,y,width,3,function()chosen=a.code;confirm=nil;R.message=nil end)
 end
 text(S+3,h-1,#rows==0 and 'Ничего не найдено' or ((offset+1)..'–'..math.min(offset+visible,#rows)..' / '..#rows),dim)
 button(right-10,h-1,4,'<',ink,white,function()offset=offset-visible;chosen=nil;confirm=nil;R.message=nil end)
 button(right-5,h-1,4,'>',ink,white,function()offset=offset+visible;chosen=nil;confirm=nil;R.message=nil end)
 local x,n=right+2,D-4
 if current then
  local a=current;local installed=R.pkg.installed[a.code]
  text(x,2,a.name,white,n);text(x,3,'@'..a.author,dim,n)
  text(x,5,a.demo and 'Встроенный тест' or 'ID  '..a.code,dim,n)
  local st=status(a);text(x,6,badges[st],tones[st],n)
  if st==3 and not installed then
   rect(x,8,n,1,ink);text(x+1,8,'Недоступно',dim,n-1)
  elseif installed or a.demo then
   if st==3 then rect(x,8,n,1,ink);text(x+1,8,'Запуск недоступен',dim,n-1) else button(x,8,n,'Запустить',accent,ink,function()run(a)end) end
   if installed then button(x,10,n,confirm=='del' and 'Удалить пакет?' or 'Удалить',ink,0xFF9583,function()change(a,'del')end) end
  else
   button(x,8,n,confirm=='add' and 'Подтвердить' or 'Установить',accent,ink,function()change(a,'add')end)
  end
 end
 local hint;if current then local st;st,hint=status(current) end
 local msg=R.message or hint or ''
 if current and status(current)==3 and not R.task then msg=hint end
 if confirm then msg=confirm=='add' and 'Загрузить с Leveloper? Нажмите ещё раз.' or 'Сохранения останутся. Нажмите ещё раз.' end
 local lines,line={},''
 for word in tostring(msg):gmatch('%S+') do
  if line~='' and unicode.len(line..' '..word)>n then lines[#lines+1]=line;line='' end
  while unicode.len(word)>n do lines[#lines+1]=unicode.sub(word,1,n);word=unicode.sub(word,n+1) end
  line=(line=='' and '' or line..' ')..word
 end
 lines[#lines+1]=line
 for i=1,math.min(#lines,h-12) do text(x,11+i,lines[i],confirm and accent or dim,n) end
end
local function handle(workspace,o,e,addr,a,b,c)
 if win.hidden then return end
 local keyboard=e=='key_down' or e=='key_up' or e=='clipboard'
 if keyboard and win.parent.children[#win.parent.children]~=win then return end
 if not accepted then
  if e=='touch' then
   local x,y=math.ceil(a)-o.x+1,math.ceil(b)-o.y+1
   for _,z in ipairs(zones)do if x>=z[1] and y>=z[2] and x<z[1]+z[3] and y<z[2]+z[4] then z[5]();break end end
  elseif e=='key_down' and b==57 then toggle()
  elseif e=='key_down' and b==28 then proceed()
  elseif e=='key_down' and b==1 then decline()
  else return end
  ws:draw();return
 end
 if e=='key_down' and b==68 then openTasks();return end
 if e=='touch' and R.flush and b<o.y+1 and a>=o.x+W-16 then openTasks();return end
 if e=='key_down' and b==88 and (R.task or R.finished) then back();ws:draw();return end
 if R.flush then
  if e=='touch' and b<o.y+2 then if a>=o.x+1 and a<=o.x+17 then back() end
  elseif e=='key_down' then R.send('key',b,false);if a>=32 and a<256 then R.send('char',string.char(a))end
  elseif e=='key_up' then R.send('key_up',b)
  elseif e=='clipboard' then R.send('paste',a)
  elseif e=='touch' or e=='drop' or e=='drag' or e=='scroll' then
   if b>=o.y+2 then R.send(({touch='mouse_click',drop='mouse_up',drag='mouse_drag',scroll='mouse_scroll'})[e],e=='scroll' and -c or c+1,math.floor(a-o.x+1),math.floor(b-o.y-1)) end
  else return end
 elseif R.task then return
 elseif e=='touch' then
  editing=false;local x,y=a-o.x+1,b-o.y+1
  for _,z in ipairs(zones)do if x>=z[1] and y>=z[2] and x<z[1]+z[3] and y<z[2]+z[4] then z[5]();break end end
 elseif e=='scroll' then offset=offset-c;chosen=nil;confirm=nil;R.message=nil
 elseif e=='key_down' and editing then
  if b==14 then query=unicode.sub(query,1,math.max(0,unicode.len(query)-1)) elseif b==28 or b==1 then editing=false elseif a>=32 and a<127 and #query<32 then query=query..string.char(a) end
  offset=0;chosen=nil;confirm=nil;R.message=nil
 elseif e=='key_down' and b==1 then confirm=nil;editing=false;query=''
 else return end
 ws:draw()
end
view.eventHandler=function(...)
 local ok,err=pcall(handle,...);if not ok then if R.stop then R.stop() end;R.message=tostring(err);ws:draw()end
end
local timer=event.addHandler(function()
 if R.task then
  local ok,dirty=pcall(R.tick)
  if not ok then R.stop();R.message=tostring(dirty) end
  if dirty and not win.hidden then ws:draw() end
 end
end,0.1)
local remove=win.remove
win.remove=function(self,...)
 if manager then manager:remove() end
 event.removeHandler(timer);if R.stop then R.stop() end;return remove(self,...)
end
win.actionButtons.maximize.disabled=true
ws:draw()

