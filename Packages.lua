-- OC packages: LB2 multi-file archives and original LB1 packages. Sources are
-- data on disk; only the explicit launcher compiles them in an app environment.
return function(E,base,fetch)
 local M,installed={},{}
 local diskOK,disk=true,require('Filesystem')
 local io={open=disk.open}
 local folder=base..'packages/'
 local function valid(id)return type(id)=='string' and #id<=40 and id:match('^[%w_-]+$') end
 local function filename(id)return folder..'app-'..id..'.pkg' end
 local function clean(s)return (s:gsub('[^%w _%-]',''):sub(1,32)) end
 -- Parse only fixed-size colour cells. No Lua evaluation of downloaded icons.
 local icons={}
 local function unpackIcon(raw)
  if not raw or #raw~=27 then return end
  local rows={}
  for i=1,27,9 do
   local text,colors=raw:sub(i,i+2),raw:sub(i+3,i+8)
   if colors:find('[^0-9a-f ]') then return end
   for j=1,3 do local b=text:byte(j);if b~=32 and (b<128 or b>159) then return end end
   rows[#rows+1]={text,colors:sub(1,3),colors:sub(4)}
  end
  return rows
 end
 function M.icon(project,id)
  local src=project:match('<icon>(.-)</icon>');if not src or #src>2048 then return '' end
  local rows={}
  for s,f,g in src:gmatch('{%s*"([^"]-)"%s*,%s*"([0-9a-f ]+)"%s*,%s*"([0-9a-f ]+)"')do
   s=s:gsub(string.char(194)..'([\128-\159])','%1'):gsub('%z',' ')
   if #s~=3 or #f~=3 or #g~=3 then return '' end
   rows[#rows+1]=s..f..g
  end
  local raw=table.concat(rows);local icon=unpackIcon(raw)
  if not icon then return '' end
  icons[id]=raw
  return icon
 end
 local function mount(id,name,icon)
  installed[id]=name
  if unpackIcon(icon) then icons[id]=icon end
 end
 if diskOK and disk.isDirectory(folder) then
  for _,entry in ipairs(disk.list(folder) or {}) do
   local id=entry:match('^app%-([%w_-]+)%.pkg$')
   if valid(id) then
    local f=io.open(filename(id),'rb')
    if f then local name=f:read('*l');local icon=f:read(27);f:close();if name and #name>0 and name==clean(name) then mount(id,name,icon) end end
   end
  end
 end
 local function log(id,msg)
  local f=io.open(base..'compat.log','a');if f then f:write(id..': '..tostring(msg):sub(1,300)..'\n');f:close() end
 end
 -- LB2: keep the existing title line and 27-byte icon, then length-prefixed files.
 local marker=string.char(0)..'LB2:'
 local function checkPath(p)
  assert(#p>0 and #p<=240 and not p:find('[%c:]') and not p:find(string.char(92),1,true) and not p:find('//',1,true) and not p:match('^/') and not p:match('/$'),'Invalid path')
  for k in p:gmatch('[^/]+') do assert(k~='.' and k~='..','Invalid path') end
 end
 local function unpackFiles(s)
  if s:sub(1,#marker)~=marker then return {['main.lua']=s} end
  local out,pos,count={},#marker+1,0
  while pos<=#s do
   local a,b,n,m=s:find('(%d+):(%d+):',pos);assert(a==pos,'Broken package')
   n,m=tonumber(n),tonumber(m);count=count+1
   assert(count<=64 and n<=240 and m<=131072 and b+n+m<=#s,'Invalid record')
   local p=s:sub(b+1,b+n);checkPath(p);assert(not out[p],'Duplicate path')
   out[p]=s:sub(b+n+1,b+n+m);pos=b+n+m+1
  end
  assert(out['main.lua'],'Needs main.lua');return out
 end
 local function download(id)
  local function get(p)
   local encoded=p:gsub('[^%w_.~-]',function(c)return ('%%%02X'):format(c:byte())end)
   local s,err=fetch('https://old.leveloper.cc/sGet.php','path='..encoded..'&code='..id)
   if not s then error((p~='' and p or 'Store')..': '..tostring(err),0) end
   if s:match('^40[139]%s') or s:match('^40[139]$') then error('Unavailable: '..p,0) end
   return s
  end
  local names,seen,folders={},{},0
  local function scan(dir,depth)
   folders=folders+1;assert(depth<=6 and folders<=20,'Too many folders')
   local index=get(dir);assert(index:find('<version>',1,true) or index:find('<file>',1,true) or index:find('<folder>',1,true),'Invalid listing')
   for _,kind in ipairs({'file','folder'}) do
    for entry in index:gmatch('<'..kind..'>(.-)</'..kind..'>') do
     local name=assert(entry:match('<name>(.-)</name>'),'Missing name')
     assert(not name:find('/',1,true),'Invalid name');checkPath(name)
     local file=dir=='' and name or dir..'/'..name;checkPath(file)
     assert(not seen[file],'Duplicate entry');seen[file]=kind
     if kind=='folder' then scan(file,depth+1) else
      names[#names+1]=file;assert(#names<=64,'Too many files')
     end
    end
   end
  end
  scan('',0);assert(seen['main.lua']=='file','Needs main.lua')
  local chunks,total={marker},0
  for _,file in ipairs(names) do
   local data=get(file);total=total+#data
   assert(#data<=131072 and total<=393216,'Package exceeds limit')
   if file=='main.lua' then
    assert(#data>0,'Empty main.lua');local fn,why=load(data,'@'..id,'t',{});assert(fn,why)
   end
   chunks[#chunks+1]=#file..':'..#data..':'..file;chunks[#chunks+1]=data
  end
  return table.concat(chunks)
 end
 function M.install(app)
  local id=app.code;assert(valid(id),'Invalid project')
  assert(diskOK,'No filesystem');assert(not installed[id] and not disk.exists(filename(id)),'Already installed')
  local src=download(id)
  local name=clean(app.name);if name=='' then name=id end
  if not disk.isDirectory(folder) then assert(disk.makeDirectory(folder)) end
  local dest=filename(id);local tmp=dest..'.part';assert(not disk.exists(tmp),'Check leftover .part')
  local icon=icons[id] or string.rep('-',27)
  local f=assert(io.open(tmp,'wb'));local ok,err=f:write(name..'\n'..icon..src);local done,reason=f:close()
  if not ok or (not done and reason) or disk.size(tmp)~=#src+#name+28 then disk.remove(tmp);error(err or reason or 'Write failed') end
  assert(disk.rename(tmp,dest));mount(id,name,icon);
 end
 function M.remove(id)
  assert(valid(id) and installed[id],'Not installed');assert(disk.remove(filename(id)))
  installed[id]=nil
  
 end
 local function copy(t,keys)
  local out={};if keys then for k in keys:gmatch('%S+')do out[k]=t[k] end else for k,v in pairs(t)do out[k]=v end end;return out
 end
 -- App paths are virtual keys, never host paths. Only the validated project ID
 -- determines the save file. Keep save data separate from installed code.
 local function appFS(id,bundle)
  local store=folder..'save-'..id..'.dat'
  local limit=65536
  local entries={['']=true}
  local function norm(...)
   local parts={}
   for i=1,select('#',...) do
    local s=select(i,...);assert(type(s)=='string' and not s:find('%z'),'Invalid path')
    for k in s:gmatch('[^/\\]+') do
     if k=='..' then assert(#parts>0,'Outside app folder');table.remove(parts)
     elseif k~='.' then parts[#parts+1]=k end
    end
   end
   local name=table.concat(parts,'/');assert(#name<=240,'Path too long');return name
  end
  for k,v in pairs(bundle) do
   local prefix=''
   for part in k:gmatch('[^/]+') do
    prefix=norm(prefix,part)
    if prefix~=k then entries[prefix]=true else entries[k]=v end
   end
  end
  local fs={combine=norm}
  function fs.getDir(p)return norm(p):match('^(.*)/') or '' end
  function fs.getName(p)return norm(p):match('[^/]*$') end
  function fs.exists(p)return entries[norm(p)]~=nil end
  function fs.isDir(p)return entries[norm(p)]==true end
  function fs.isReadOnly(p)return bundle[norm(p)]~=nil end
  function fs.getSize(p)local v=entries[norm(p)];return type(v)=='string' and #v or 0 end
  function fs.list(p)
   p=norm(p);assert(entries[p]==true,'Not a directory');local out={}
   for k in pairs(entries)do if k~='' and fs.getDir(k)==p then out[#out+1]=k end end
   table.sort(out);return out
  end
  local function encode()
   local out={}
   for k,v in pairs(entries)do if k~='' and not bundle[k] then
    out[#out+1]=#k..':'..(v==true and '-' or tostring(#v))..':'..k..(v==true and '' or v)
   end end
   return table.concat(out)
  end
  function fs.getFreeSpace()return math.max(0,limit-#encode()) end
  function fs.getCapacity()return limit end
  function fs.getDrive()return 'hdd' end
  local backup=store..'.bak';local temp=store..'.tmp'
  if not disk.exists(store) and disk.exists(backup) then assert(disk.rename(backup,store)) end
  if disk.exists(store) then
   assert(disk.size(store)<=limit,'Save too large')
   local f=assert(io.open(store,'rb'));local s=f:read('*a') or '';f:close()
   local i=1
   while i<=#s do
    local a,b,n,m=s:find('(%d+):([%d%-]+):',i);assert(a==i,'Bad save')
    n=tonumber(n);local size=m=='-' and 0 or tonumber(m)
    assert(n<=240 and size and b+n+size<=#s,'Bad save size')
    local k=norm(s:sub(b+1,b+n));assert(not entries[k] or entries[k]==true and m=='-','Bad save key')
    entries[k]=m=='-' or s:sub(b+n+1,b+n+size);i=b+n+size+1
   end
  end
  local function save()
   local s=encode();assert(#s<=limit,'Save limit: 64 KiB')
   local f=assert(io.open(temp,'wb'));local ok,err=f:write(s);local closed,why=f:close()
   assert(ok,err);assert(closed or not why,why);assert(disk.size(temp)==#s,'Incomplete save')
   if disk.exists(backup)then assert(disk.remove(backup)) end
   if disk.exists(store)then assert(disk.rename(store,backup)) end
   local done,msg=disk.rename(temp,store)
   if not done then if disk.exists(backup) then disk.rename(backup,store) end;error(msg or 'Save failed') end
   if disk.exists(backup)then disk.remove(backup) end
  end
  local function mkdir(p)
   local prefix=''
   for part in p:gmatch('[^/]+')do
    prefix=norm(prefix,part);assert(not entries[prefix] or entries[prefix]==true,'Not a directory');entries[prefix]=true
   end
  end
  function fs.makeDir(p)mkdir(norm(p));save() end
  function fs.delete(p)
   p=norm(p);assert(p~='','Read only');for k in pairs(bundle) do assert(k~=p and k:sub(1,#p+1)~=p..'/','Read only') end
   for k in pairs(entries)do if k==p or k:sub(1,#p+1)==p..'/' then entries[k]=nil end end;save()
  end
  function fs.open(p,mode)
   p=norm(p);mode=mode or 'r';local m=mode:sub(1,1);local binary=mode:sub(2)=='b'
   if entries[p]==true then return nil,'Is a directory' end
   local h,closed={},false
   local function check()assert(not closed,'File closed') end
   if m=='r' then
    local s=entries[p];if not s then return nil,'No such file' end;local pos=1
    function h.readAll()check();local text=s:sub(pos);pos=#s+1;return text end
    function h.read(n)
     check();if pos>#s then return nil end
     if binary and not n then pos=pos+1;return s:byte(pos-1) end
     n=n or 1;assert(n>=0);local v=s:sub(pos,pos+n-1);pos=pos+#v;return v
    end
    function h.readLine(keep)
     check();if pos>#s then return nil end
     local j=s:find('\n',pos,true);if not j then return h.readAll() end
     local v=s:sub(pos,keep and j or j-1);pos=j+1;if not keep then v=v:gsub('\r$','') end;return v
    end
   elseif m=='w' or m=='a' then
    if fs.isReadOnly(p)then return nil,'Read only' end
    mkdir(fs.getDir(p));if m=='w' or not entries[p] then entries[p]='' end
    function h.write(v)
     check();v=binary and type(v)=='number' and string.char(v) or tostring(v)
     assert(#entries[p]+#v<=limit,'Save limit: 64 KiB');entries[p]=entries[p]..v
    end
    function h.writeLine(v)h.write(tostring(v)..'\n')end
    function h.flush()check();save()end
   else return nil,'Unsupported mode' end
   function h.close()check();if h.flush then h.flush()end;closed=true end
   return h
  end
  return fs
 end

 function M.run(id)
  assert(valid(id) and installed[id],'Not installed')
  local f=assert(io.open(filename(id),'rb'));local data=f:read('*a');f:close()
  local src=data:match('^[^\n]*\n(.*)$');assert(src and #src>27,'Invalid package');local bundle=unpackFiles(src:sub(28));src=bundle['main.lua'];data=nil
  if src:find('lUtils.shapescape',1,true) then error('Нужен Shapescape из LevelOS. Пакет установлен, но запуск пока не поддерживается.',0) end
  local env=copy(E,'assert error ipairs pairs next tostring tonumber type select pcall xpcall unpack print write sleep _VERSION')
  for _,k in ipairs({'table','string','math','colors','keys','bit32','parallel'}) do if E[k] then env[k]=copy(E[k]) end end
  env.colours=env.colors;env._G=env
  -- Package-local modules only. Never fall through to OpenOS require.
  local function expect(index,value,...)
   local actual=type(value)
   for i=1,select('#',...) do if actual==select(i,...) then return value end end
   error('bad argument #'..tostring(index)..' ('..table.concat({...},' or ')..' expected, got '..actual..')',3)
  end
  local checks={expect=expect}
  function checks.field(t,k,...) expect(1,t,'table');return expect(k,t[k],...) end
  function checks.range(x,min,max)
   expect(1,x,'number');min=min or -math.huge;max=max or math.huge
   if x~=x or x<min or x>max then error('number outside allowed range',2) end
   return x
  end
  setmetatable(checks,{__call=function(_,...)return expect(...)end})
  -- No compatible peripherals are exposed yet: find returns zero values.
  env.peripheral={find=function()end,getNames=function()return {} end,isPresent=function()return false end}
  local ready,app=pcall(appFS,id,bundle)
  if not ready then log(id,app);E.lUtils.popup('Save error',tostring(app):sub(1,135),36,11,{'OK'});return false,app end
  env.fs=app
  local loaded,loading={['cc.expect']=checks},{}
  local function localLoad(p)
   p=app.combine(p);local src=bundle[p]
   if not src then return nil,'Not in package: '..p end
   return load(src,'@'..id..'/'..p,'t',env)
  end
  env.loadfile=localLoad
  function env.dofile(p)return assert(localLoad(p))() end
  function env.require(name)
   if loaded[name]~=nil then return loaded[name] end
   assert(type(name)=='string' and not loading[name],'Circular module')
   local path=name:gsub('%.lua$',''):gsub('%.','/')
   for _,p in ipairs({name,path..'.lua',path..'/init.lua','lib/'..path..'.lua'}) do
    local key=app.combine(p)
    if bundle[key] then
     local fn=assert(localLoad(key));loading[name]=true
     local ok,value=pcall(fn,name,key);loading[name]=nil
     if not ok then error(value,2) end
     if value==nil then value=true end;loaded[name]=value;return value
    end
   end
   error('Missing CC module: '..name,2)
  end

  env.shell={dir=function()return '' end,resolve=app.combine,getRunningProgram=function()return 'main.lua' end}
  env.textutils=copy(E.textutils,'serialize serialise unserialize unserialise')
  env.term=copy(E.term,'clear clearLine getCursorPos setCursorPos setCursorBlink getCursorBlink getSize setTextColor setBackgroundColor getTextColor getBackgroundColor setTextColour setBackgroundColour isColor isColour scroll write blit')
  env.os=copy(E.os,'pullEvent pullEventRaw clock time date epoch startTimer cancelTimer sleep')
  env.paintutils={drawPixel=function(x,y,c)if c then env.term.setBackgroundColor(c) end;env.term.setCursorPos(x,y);env.term.write(' ')end}
  local fn,err=load(src,'@'..id,'t',env)
  local ok=false;if fn then ok,err=pcall(fn) end
  if not ok then
   log(id,err)
   local msg=tostring(err)
   if msg:find("global 'LevelOS'",1,true) or msg:find("global 'lUtils'",1,true) then
    msg='Нужен API LevelOS. Эта версия лаунчера его не поддерживает.'
   end
   E.lUtils.popup('Compatibility',unicode.sub(msg,1,135),36,11,{'OK'})
  end
  return ok,err
 end
 M.installed=installed
 M.icons=icons
 return M
end

