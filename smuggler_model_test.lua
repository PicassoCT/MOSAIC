local f=assert(io.open('objects3d/armsdealersmuggleroutpost.dae'));local xml=f:read('*a');f:close()
local pieces={};local count=0
for name in xml:gmatch('<node id="([^"]+)"') do count=count+1;pieces[name]=count end
local hidden,rules,turns={},{},{}
local e={script={},unitID=1,x_axis=1,y_axis=2,COB={YARD_OPEN=1,INBUILDSTANCE=2},
 piece=function(name) return assert(pieces[name],name..' missing from exported model') end,
 Hide=function(id) hidden[id]=true end,SetUnitValue=function() end,WaitForTurn=function() end,
 Turn=function(id,axis,angle) turns[#turns+1]={id,axis,angle} end,
 Spring={SetUnitNanoPieces=function(_,p) assert(p[1]==pieces.buildspot) end,
 SetUnitRulesParam=function(_,key,value,access) assert(access.inlos and not access.public);rules[key]=value end,
 GetUnitRulesParam=function(_,key) return rules[key] end}}
setmetatable(e,{__index=_G});setfenv(assert(loadfile('scripts/armsdealersmuggleroutpostscript.lua')),e)()
e.script.Create();assert(rules.smuggler_camo_count==1 and rules.smuggler_camo_piece_1==pieces.netting)
assert(not hidden[pieces.netting] and hidden[pieces.buildspot])
for n=1,5 do assert(not e.script.AimWeapon(n,.5,.25),'concealed outpost fired') end
rules.smuggler_revealed=1
for n=1,5 do
 assert(e.script.AimWeapon(n,.5,.25));assert(e.script.QueryWeapon(n)~=e.script.AimFromWeapon(n))
 assert(turns[#turns][2]==1 and turns[#turns][3]==-.25,'weapon elevation not applied')
end
e.script.Killed();assert(rules.smuggler_camo_count==0)
print('PASS: exported piece names, hidden locators, net-only camouflage, reveal gate and five independent yaw/pitch weapons')
