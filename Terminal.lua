return function(E,gpu,u)
local hex='0123456789abcdef'
local C={};E.colors=C;E.colours=C
local P={0xf0f0f0,0xf2b233,0xe57fd8,0x99b2f2,0xf2de6c,0x7fcc19,0xf2b2cc,0x4c4c4c,0x999999,0x4c99b2,0xb266e5,0x3366cc,0x7f664c,0x57a64e,0xcc4c4c,0x111111}
local pal={};local i=0
for k in ('white orange magenta lightBlue yellow lime pink gray lightGray cyan purple blue brown green red black'):gmatch('%S+') do C[k]=2^i;pal[2^i]=P[i+1];i=i+1 end
C.grey=C.gray;C.lightGrey=C.lightGray
function C.toBlit(c)return ('%x'):format(math.floor(math.log(c)/math.log(2)+0.5)) end
function C.fromBlit(c)return 2^tonumber(c,16) end
function C.packRGB(r,g,b)return math.floor(r*255)*65536+math.floor(g*255)*256+math.floor(b*255) end
function C.unpackRGB(n)return math.floor(n/65536)/255,math.floor(n/256)%256/255,n%256/255 end
local function glyph(b)
 if b==223 then return u.char(9600) end
 if b>=32 and b<127 then return string.char(b) end
 if b>=128 and b<160 then
  local mask=0;for j,d in ipairs({1,8,2,16,4}) do if math.floor((b-128)/2^(j-1))%2==1 then mask=mask+d end end
  return mask==0 and ' ' or u.char(10240+mask)
 end
 return ({[16]='>',[17]='<',[24]='^',[25]='v',[30]='^',[31]='v',[215]='x'})[b] or ' '
end
local function create(parent,x,y,w,h,visible)
 local t,rows,p={}, {},{};local a,b,fg,bg,blink=1,1,1,32768,false
 visible=visible~=false
 for k,v in pairs(pal) do p[k]=v end
 local function blank()return {(' '):rep(w),C.toBlit(fg):rep(w),C.toBlit(bg):rep(w)} end
 for j=1,h do rows[j]=blank() end
 local function push(j)
  if visible and parent and rows[j] then parent.setCursorPos(x,y+j-1);parent.blit(table.unpack(rows[j])) end
 end
 function t.getLine(j)return table.unpack((assert(rows[j],'bad row '..j))) end
 function t.getSize()return w,h end
 function t.getPosition()return x,y end
 function t.setCursorPos(i,j)a,b=math.floor(i),math.floor(j) end
 function t.getCursorPos()return a,b end
 function t.getCursorBlink()return blink end
 function t.setCursorBlink(v)blink=v end
 function t.isColor()return true end
 function t.setTextColor(v)fg=v end
 function t.getTextColor()return fg end
 function t.getBackgroundColor()return bg end
 function t.setBackgroundColor(v)bg=v end
 function t.setPaletteColor(c,r,g,bl)p[c]=g and C.packRGB(r,g,bl) or r end
 function t.getPaletteColor(c)return C.unpackRGB(p[c]) end
 function t.nativePaletteColor(c)return C.unpackRGB(pal[c]) end
 function t.blit(s,f,g)
  local function normalize(v,c)
   local fill=C.toBlit(c)
   return v:sub(1,#s):lower():gsub('[^0-9a-f]',fill)..fill:rep(math.max(0,#s-#v))
  end
  if #f~=#s or f:find('[^0-9a-f]') then f=normalize(f,fg) end
  if #g~=#s or g:find('[^0-9a-f]') then g=normalize(g,bg) end
  local row=rows[b];local l,r=math.max(1,a),math.min(w,a+#s-1)
  if row and l<=r then
   for k,v in ipairs({s,f,g}) do row[k]=row[k]:sub(1,l-1)..v:sub(l-a+1,r-a+1)..row[k]:sub(r+1) end
   push(b)
  end;a=a+#s
 end
 function t.write(s)s=tostring(s);t.blit(s,C.toBlit(fg):rep(#s),C.toBlit(bg):rep(#s)) end
 function t.clearLine()if rows[b] then rows[b]=blank();push(b) end end
 function t.clear()for j=1,h do rows[j]=blank();push(j) end end
 function t.redraw()for j=1,h do push(j) end end
 function t.setVisible(v)visible=v;if v then t.redraw() end end
 function t.isVisible()return visible end
 function t.restoreCursor()if parent then parent.setCursorPos(x+a-1,y+b-1);parent.setCursorBlink(blink) end end
 function t.scroll(n)local q={};for j=1,h do q[j]=rows[j+n] or blank() end;rows=q;t.redraw() end
 function t.reposition(nx,ny,nw,nh,np)
  x,y,w,h,parent=nx,ny,nw or w,nh or h,np or parent
  local q={};for j=1,h do q[j]=blank();if rows[j] then for k=1,3 do q[j][k]=(rows[j][k]..q[j][k]):sub(1,w) end end end;rows=q;t.redraw()
 end
 local aliases={};for k,v in pairs(t)do aliases[k:gsub('Color','Colour')]=v end;for k,v in pairs(aliases)do t[k]=v end
 return t,p
end
local w,h=gpu.getResolution();local native,p=create(nil,1,1,w,h);local cur=native
E.window={create=function(...)return (create(...)) end};E.term={native=function()return native end,current=function()return cur end,redirect=function(t)local old=cur;cur=t;return old end}
for k in pairs(native)do E.term[k]=function(...)return cur[k](...)end end
local prev={};local old={}
return function(force)
 if force then prev={} end
 for k,v in pairs(p)do if old[k]~=v then prev={};old[k]=v end end
 for j=1,h do
  local s,f,g=native.getLine(j);local key=s..f..g
  if prev[j]~=key then
   local i=1;while i<=w do
    local a,b=f:sub(i,i),g:sub(i,i);local r=i+1
    while r<=w and f:sub(r,r)==a and g:sub(r,r)==b do r=r+1 end
    gpu.setForeground(p[C.fromBlit(a)]);gpu.setBackground(p[C.fromBlit(b)])
    gpu.set(i,j,(s:sub(i,r-1):gsub('.',function(c)return glyph(c:byte())end)));i=r
   end;prev[j]=key
  end
 end
end
end
