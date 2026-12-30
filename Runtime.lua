-- LevelBridge: run one CC terminal as a child view of the MineOS window.
return function(root,base)
 local fs=require('Filesystem')
 local R={timers={},nextID=0}
 local E={_VERSION=_VERSION,unpack=table.unpack}
 for k in ('string math table bit32 assert error ipairs pairs next tostring tonumber type select pcall xpcall'):gmatch('%S+') do E[k]=_G[k] end
 E.parallel=assert(loadfile(root..'parallel.lua'))()
 E.keys={enter=28,space=57,backspace=14,leftCtrl=29,leftShift=42,rightShift=54,tab=15,left=203,right=205,up=200,down=208,delete=211,escape=1}
 for i,k in ipairs({30,48,46,32,18,33,34,35,23,36,37,38,50,49,24,25,16,19,22,47,17,45,21,44})do E.keys[string.char(96+i)]=k end
 E.keys.leftAlt=56;E.keys.rightAlt=184;E.keys.rightCtrl=157;E.keys.home=199;E.keys['end']=207
 for i=1,12 do E.keys['f'..i]=i<=10 and 58+i or 76+i end
 function E.keys.getName(code)for name,v in pairs(E.keys)do if v==code then return name end end end
 local function serialize(v)
  if type(v)=='string' then return string.format('%q',v) elseif type(v)~='table' then return tostring(v) end
  local t={};for k,x in pairs(v)do t[#t+1]='['..serialize(k)..']='..serialize(x)end;return '{'..table.concat(t,',')..'}'
 end
 local function decode(s)local f=load('return '..s,'data','t',{});if f then local ok,r=pcall(f);if ok then return r end end end
 E.textutils={serialize=serialize,unserialize=decode,serialise=serialize,unserialise=decode}
 local queue={};E.held={}
 local O={clock=computer.uptime,date=os and os.date,time=function()return computer.uptime()/3600%24 end,epoch=function()return math.floor(computer.uptime()*1000)end}
 E.os=O;function O.queueEvent(...)if #queue<128 then queue[#queue+1]=table.pack(...) end end;O.pullEventRaw=coroutine.yield;O.pullEvent=coroutine.yield
 function O.startTimer(dt)R.nextID=R.nextID+1;R.timers[R.nextID]=computer.uptime()+dt;return R.nextID end
 function O.cancelTimer(id)R.timers[id]=nil end
 function O.sleep(dt)local id=O.startTimer(dt or 0);repeat local _,n=O.pullEvent('timer') until n==id end;E.sleep=O.sleep
 E.lUtils={popup=function(_,message)R.error=tostring(message)end}
 local function fetch(url,post)
  local addr=component.list('internet')();if not addr then return nil,'Нет Internet Card' end
  local card=component.proxy(addr)
  if card.isHttpEnabled and not card.isHttpEnabled() then return nil,'HTTP отключён' end
  local ok,req=pcall(card.request,url,post,post and {['Content-Type']='application/x-www-form-urlencoded'} or {})
  if not ok or not req then return nil,'Ошибка подключения' end
  R.request=req
  local function receive()
   local deadline=computer.uptime()+12
   local function wait()if computer.uptime()>deadline then error('Тайм-аут',0) end;coroutine.yield('tick') end
   while true do local ready,why=req.finishConnect();if ready then break end;if why then return nil,'Сервер недоступен' end;wait() end
   local status=req.response();if status~=200 then return nil,'HTTP '..tostring(status) end
   local chunks,n={},0
   while true do
    local s,why=req.read(4096);if not s then if why then return nil,'Ошибка чтения' end;break end
    if #s==0 then wait() else
     n=n+#s;if n>(post and 262144 or 131072) then return nil,post and 'Файл больше 256 КиБ' or 'Каталог больше 128 КиБ' end
     chunks[#chunks+1]=s;if #chunks%8==0 then wait() end
    end
   end
   return table.concat(chunks)
  end
  local ok,s,why=pcall(receive);pcall(req.close);R.request=nil
  if not ok then return nil,tostring(s) end;return s,why
 end
 local P=assert(loadfile(root..'Packages.lua'))()(E,base,fetch);R.pkg=P
 function R.parse(raw)
  local rows,seen={},{}
  for part in raw:gmatch('<project>(.-)</project>') do
   local function field(k)return ((part:match('<'..k..'>(.-)</'..k..'>') or ''):gsub('[^ -~]',' '):sub(1,72)) end
   local id,title=field('code'),field('title')
   if #id<=40 and id:match('^[%w_-]+$') and title:find('%S') and not seen[id] then
    seen[id]=true;P.icon(part,id)
    rows[#rows+1]={code=id,name=title:gsub('_',' '),author=field('creator_name'),revision=field('version')}
    if #rows>=200 then break end
   end
  end
  if #rows>0 then R.rows=rows;return true end
 end
 local cache=base..'catalog.cache'
 if not (fs.exists(cache) and fs.size(cache)<=131072 and R.parse(fs.read(cache) or '')) then assert(R.parse(assert(fs.read(root..'catalog.seed'))),'Missing catalog') end
 function R.refresh()
  local reason
  for _,host in ipairs({'old','os'})do
   local s,why=fetch('https://'..host..'.leveloper.cc/sList.php');reason=why
   if s and R.parse(s) then fs.write(cache,s);R.online=true;return end
  end
  R.online=false;error(reason or 'Неверный ответ сервера',0)
 end
 function R.stop()
  if R.request then pcall(R.request.close);R.request=nil end
  R.finished=nil;R.activeID=nil;R.task=nil;queue={};E.held={};R.timers={};R.flush=nil;R.job=nil;R.filter=nil
 end
 function R.send(...)
  local name,k=...;if name=='key' then E.held[k]=true elseif name=='key_up' then E.held[k]=nil end
  if not R.task or R.filter and R.filter~=(...) then return false end
  local ok,v=coroutine.resume(R.task,...)
  if not ok or coroutine.status(R.task)=='dead' then
   if ok and R.activeID and R.flush and not R.error then
    R.failed[R.activeID]=nil;R.finished=true;R.task=nil;R.timers={};queue={};return true
   end
   local job=R.job;if R.activeID and (not ok or R.error) then local reason=tostring(R.error or v)
    R.failed[R.activeID]=reason
    pcall(function()fs.append(base..'compat.log','[Preview 6] '..R.activeID..': '..reason:sub(1,500)..string.char(10))end) end;R.stop();R.message=not ok and tostring(v) or R.error or (job..': готово');R.error=nil
  else R.filter=v end
  return true
 end
 function R.begin(job,fn)
  R.stop();R.job=job;R.error=nil;R.message=job..'...';R.task=coroutine.create(fn);R.send()
 end
 R.failed={}
 local terminal=assert(loadfile(root..'Terminal.lua'))()
 function R.run(app,width,height)
  R.begin(app.name,function()
   R.activeID=app.code
   local screen=require('Screen');local fg,bg=0xffffff,0
   local gpu={getResolution=function()return width,height end,setBackground=function(c)bg=c end,setForeground=function(c)fg=c end}
   function gpu.set(x,y,s)
    screen.drawRectangle(R.left+x-1,R.top+y-1,unicode.len(s),1,bg,fg,' ')
    screen.drawText(R.left+x-1,R.top+y-1,fg,s)
   end
   R.flush=terminal(E,gpu,unicode);R.width=width;R.height=height
   local t=E.term;E.write=t.write
   E.print=function(...)
    for i=1,select('#',...) do if i>1 then t.write(' ')end;t.write(tostring(select(i,...))) end
    local _,y=t.getCursorPos();if y>=height then t.scroll(1);y=height-1 end;t.setCursorPos(1,y+1)
   end
   if app.demo then
    t.setBackgroundColor(E.colors.blue);t.clear();t.setTextColor(E.colors.white)
    t.setCursorPos(4,3);t.write('LEVELBRIDGE  /  Terminal check')
    t.setCursorPos(4,5);t.write('Click or press a key. F12: return to Store.')
    while true do
     local e,a,b,c=O.pullEvent();t.setCursorPos(4,8);t.clearLine();t.write(e..'  '..tostring(a)..'  '..tostring(b)..'  '..tostring(c))
    end
   else P.run(app.code) end
  end)
 end
 function R.tick()
  if #queue>0 then local e=table.remove(queue,1);return R.send(table.unpack(e,1,e.n)) end
  if R.filter=='tick' then return R.send('tick') end
  for id,deadline in pairs(R.timers)do if computer.uptime()>=deadline then R.timers[id]=nil;return R.send('timer',id) end end
 end
 return R
end
