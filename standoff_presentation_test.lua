local e=setmetatable({},{__index=_G});local rules={};local sounds,texts,circles={},{},{}
e.widget={};e.Spring={GetGameRulesParam=function(k) return rules[k] end,GetGameFrame=function() return 100 end,
 IsGUIHidden=function() return false end,GetGroundHeight=function() return 0 end,GetUnitPosition=function() return 100,60,200 end,
 Echo=function(t) texts[#texts+1]=t end,PlaySoundFile=function(path) sounds[#sounds+1]=path end}
local files=false
e.VFS={Include=function(p) return dofile(p) end,FileExists=function() return files end}
e.gl={GetViewSizes=function() return 1920,1080 end,Color=function() end,DepthTest=function() end,LineWidth=function() end,
 Text=function(t) texts[#texts+1]=t end,DrawGroundCircle=function(x,y,z,r) circles[#circles+1]={x,z,r} end}
setfenv(assert(loadfile('luaui/widgets_mosaic/gui_eye_for_an_eye.lua')),e)();e.widget:Initialize()
rules.standoff_announcement=1;rules.standoff_announcement_serial=1;rules.standoff_active=1;rules.standoff_host=20
e.widget:GameFrame(6);assert(#sounds==0 and #texts==1,'missing recordings must retain text PSA')
e.widget:DrawScreen();e.widget:DrawWorld();assert(#circles==1)
files=true;rules.standoff_announcement=2;rules.standoff_announcement_serial=2
rules.standoff_active=0;rules.standoff_strike_frame=1450
rules.standoff_strike_1_x=100;rules.standoff_strike_1_z=200;rules.standoff_strike_2_x=500;rules.standoff_strike_2_z=700
rules.launch_retaliation_count=1;rules.launch_retaliation_1_frame=700;rules.launch_retaliation_1_x=1200;rules.launch_retaliation_1_z=800
e.widget:GameFrame(12);e.widget:GameFrame(18)
assert(#sounds==1 and sounds[1]=='sounds/civilian/standoff/defused.ogg','PSA repeated or wrong file')
e.widget:DrawScreen();e.widget:DrawWorld();assert(#circles==4,'both doctrine sites and separate launch reply must be marked')
rules.standoff_announcement=3;rules.standoff_announcement_serial=3;e.widget:GameFrame(24)
assert(sounds[2]=='sounds/civilian/standoff/ended.ogg')
e.widget:Initialize();e.widget:GameFrame(30);assert(#sounds==2,'reload replayed stale warning')
print('PASS PSA missing-audio fallback, exact filenames, one-shot events, two doctrine sites and independent launch reply')

-- Local rendering state must not feed back into synced evacuation. Preserve
-- hidden weapon meshes and no-select flags when reserve visibility is released.
local masks={};local u={[1]={draw=false,map=false,select=false},[2]={draw=true,map=true,select=true}}
local g=setmetatable({},{__index=_G});g.gadget={};g.gadgetHandler={IsSyncedCode=function() return false end,
 AddSyncAction=function(_,name,fn) masks[name]=fn end,RemoveSyncAction=function(_,name) masks[name]=nil end}
g.Spring={ValidUnitID=function(id) return u[id]~=nil end,GetAllUnits=function() return {1,2} end,GetUnitRulesParam=function() return 0 end,
 GetUnitNoDraw=function(id) return u[id].draw end,GetUnitNoMinimap=function(id) return u[id].map end,GetUnitNoSelect=function(id) return u[id].select end,
 SetUnitNoDraw=function(id,v) u[id].draw=v end,SetUnitNoMinimap=function(id,v) u[id].map=v end,SetUnitNoSelect=function(id,v) u[id].select=v end}
setfenv(assert(loadfile('luarules/gadgets/game_eye_for_an_eye.lua')),g)();g.gadget:Initialize()
for id=1,2 do masks.standoff_reserve(nil,id,1);masks.standoff_reserve(nil,id,1);assert(u[id].draw and u[id].map and u[id].select) end
masks.standoff_reserve(nil,1,0);assert(not u[1].draw and not u[1].map and not u[1].select)
g.gadget:Shutdown();assert(u[2].draw and u[2].map and u[2].select)
print('PASS local visibility/selection snapshot and restoration without synced reads')
