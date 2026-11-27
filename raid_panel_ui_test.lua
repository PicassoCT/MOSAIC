local wire=dofile('luarules/gadgets/include/raid_wire.lua')
local view={id=1,house=10,targetName='Launcher / Al Amal Avenue',attackerTeam=1,defenderTeam=2,round=2,
 phase='placement',progress=62,remaining=8.4,ap=3,dp=3,result=10,layout=2,line='Team Standby',
 x=50,y=0,z=70,side=1,empty=0,sequence=5,reason='',kills=2,volleyRound=1,
 figures={{id=20,side=1,owner=8,x=-33,z=-22,angle=.1,dead=0}},objective={x=17,z=21}}
local public={};for k,v in pairs(view)do public[k]=v end;public.side=0;public.figures={}
local raw,world=wire.Encode({view}),wire.Encode({public})
local messages,draws={},{}
local now=0
local colour={1,1,1,1};local mode,vertices,width,clip
local function copy(t)local r={};for i,v in ipairs(t)do r[i]=v end;return r end
local function emit(kind,args)draws[#draws+1]={kind=kind,args=args,colour=copy(colour),width=width or 1,clip=clip}end
local gl={Color=function(r,g,b,a)colour={r,g,b,a}end,Rect=function(...)emit('rect',{...})end,
 Text=function(...)emit('text',{...})end,GetTextWidth=function(s)return #s*.55 end,
 LineWidth=function(w)width=w end,Vertex=function(x,y)vertices[#vertices+1]={x,y}end,
 PushAttrib=function()end,PopAttrib=function()end,
 Scissor=function(x,y,w,h)clip=x and {x,y,w,h} or nil end}
gl.BeginEnd=function(m,fn)mode=m;vertices={};fn();emit(m,vertices)end
local S={GetMyPlayerID=function()return 8 end,GetPlayerRulesParam=function(_,key)if key=='raid_panel_private'then return raw end end,
 GetGameRulesParam=function()return world end,GetViewGeometry=function()return 1280,900 end,
 GetGameSeconds=function()return now end,IsGUIHidden=function()return false end,
 WorldToScreenCoords=function()return 180,720,.5 end,GetMouseState=function()return 500,500 end,
 SendLuaRulesMsg=function(msg)messages[#messages+1]=msg end}
local env=setmetatable({widget={},Spring=S,gl=gl,WG={},GL={LINES='line',TRIANGLES='polygon',TRIANGLE_FAN='polygon'},
 VFS={Include=function(p)return dofile(p)end}},{__index=_G})
assert(loadfile('luaui/widgets_mosaic/cmd_snipeminigame.lua','t',env))()
local w=env.widget;w:SetConfigData({x=340,y=100,open=true});w:Initialize();w:DrawScreen()
local function seen(text)for _,d in ipairs(draws)do if d.kind=='text' and d.args[1]:find(text,1,true)then return true end end end
assert(seen('RAID CONTROL') and seen('DEPLOY & AIM') and seen('YOU ARE ATTACKING'))
assert(w:MousePress(600,400,1));w:MouseMove(650,420);w:MouseRelease(650,420,1)
assert(messages[1]:find('RAIDUI|place|1|2|6|',1,true),'UI did not send round-scoped atomic placement')
local fx=650-33/(60.34*2)*440;local fy=416+22/(63.05*2)*440
w:MousePress(fx,fy,1);w:MouseMove(fx+50,fy);w:MouseRelease(fx+50,fy,1)
assert(messages[2]:find('RAIDUI|aim|1|2|7|20|',1,true))
w:MousePress(fx,fy,3);assert(messages[3]:find('RAIDUI|undo|1|2|8|20|',1,true))
w:MousePress(937,737,1);assert(w:GetConfigData().open==false)
assert(not w:MousePress(600,400,1),'closed panel intercepted the world')
view.phase='reveal';view.progress=87;view.sequence=8
view.figures[#view.figures+1]={id=21,side=2,owner=9,x=24,z=29,angle=-2.4,dead=0}
view.figures[#view.figures+1]={id=22,side=2,owner=9,x=-8,z=43,angle=-1.8,dead=0}
view.figures[#view.figures+1]={id=23,side=1,owner=8,x=-44,z=14,angle=.25,dead=0}
raw=wire.Encode({view});public.figures=view.figures;public.phase='reveal';world=wire.Encode({public})
w:Update(.2);env.WG.RaidPanel.Open(1);draws={};w:DrawScreen()
assert(seen('LOCKED / REVEAL'))
w:MousePress(600,400,1);w:MouseRelease(650,420,1);assert(#messages==3,'reveal accepted input')
-- Move and resize the actual panel; settings survive a reload without touching the server.
w:MousePress(500,740,1);w:MouseMove(520,750);w:MouseRelease(520,750,1)
assert(w:GetConfigData().x==360 and w:GetConfigData().y==110)
w:MousePress(912,747,1);assert(w:GetConfigData().expanded)
w:KeyPress(27);assert(not w:GetConfigData().open and #messages==3)
w:SetConfigData({x=340,y=100,open=true});draws={};w:DrawScreen()
local output=os.getenv('RAID_PANEL_PREVIEW')
if output then
 local function encode(v)
  if type(v)=='string'then return '"'..v:gsub('\\','\\\\'):gsub('"','\\"'):gsub('\n','\\n')..'"' end
  if type(v)=='number'then return tostring(v)end
  if type(v)=='table'then
   local a={};if #v>0 then for _,x in ipairs(v)do a[#a+1]=encode(x)end;return '['..table.concat(a,',')..']'end
   for k,x in pairs(v)do a[#a+1]=encode(k)..':'..encode(x)end;return '{'..table.concat(a,',')..'}'
  end
  return 'null'
 end
 local f=assert(io.open(output,'w'));f:write(encode(draws));f:close()
end
w:Shutdown();assert(not env.WG.RaidPanel)
env.widget={}
assert(loadfile('luaui/widgets_mosaic/cmd_snipeminigame.lua','t',env))()
w=env.widget;w:SetConfigData({x=340,y=100,expanded=true,open=false});w:Initialize()
assert(not w:GetConfigData().open and w:GetConfigData().expanded,'reload reopened a deliberately closed panel')
env.WG.RaidPanel.Open(1);draws={};w:DrawScreen()
assert(seen('LOCKED / REVEAL') and #messages==3,'reload failed to recover the current server state')
w:Shutdown()
print('PASS: actual panel draw and mouse paths, atomic placement/aim/undo, lockout, close/reopen, private snapshots, move/resize and saved settings')
