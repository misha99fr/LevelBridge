local function run(all,...)
 local jobs,left={},select('#',...)
 for i,f in ipairs({...})do jobs[i]={co=coroutine.create(f)} end
 local ev={n=0}
 while left>0 do
  for i,j in ipairs(jobs)do
   if j.co and (not j.filter or j.filter==ev[1] or ev[1]=='terminate') then
    local ok,v=coroutine.resume(j.co,table.unpack(ev,1,ev.n));if not ok then error(v,0) end
    if coroutine.status(j.co)=='dead' then
     left=left-1;j.co=nil;if not all or left==0 then return i end
    else j.filter=v end
   end
  end
  ev=table.pack(coroutine.yield())
 end
end
return {waitForAll=function(...)return run(true,...)end,waitForAny=function(...)return run(false,...)end}
