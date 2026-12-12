local f=assert(io.open('objects3d/armsdealersmuggleroutpost.dae'));local xml=f:read('*a');f:close()
local pieces={};local count=0
for node in xml:gmatch('<node%s+([^>]+)>') do
 local name=node:match('name="([^"]+)"') or node:match('id="([^"]+)"')
 if name then count=count+1;pieces[name]=count end
end
local hidden,rules,turns={},{},{}
local e={script={},unitID=1,x_axis=1,y_axis=2,COB={YARD_OPEN=1,INBUILDSTANCE=2},
 piece=function(name) return assert(pieces[name],name..' missing from exported model') end,
 Hide=function(id) hidden[id]=true end,SetUnitValue=function() end,WaitForTurn=function() end,
 Turn=function(id,axis,angle) turns[#turns+1]={id,axis,angle} end,
 Spring={SetUnitNanoPieces=function(_,p) assert(p[1]==pieces.Base) end,
 SetUnitRulesParam=function(_,key,value,access) assert(access.inlos and not access.public);rules[key]=value end,
 GetUnitRulesParam=function(_,key) return rules[key] end}}
setmetatable(e,{__index=_G});setfenv(assert(loadfile('scripts/armsdealersmuggleroutpostscript.lua')),e)()
e.script.Create();assert(rules.smuggler_camo_count==1 and rules.smuggler_camo_piece_1==pieces.netting)
assert(not hidden[pieces.netting] and not hidden[pieces.Base])
for _,name in ipairs({'mg1','mg002','mg003','mg004','center','Turret','aimpiece'}) do assert(not hidden[pieces[name]],name..' must remain visible') end
for n=1,5 do assert(not e.script.AimWeapon(n,.5,.25),'concealed outpost fired') end
rules.smuggler_revealed=1
for n=1,5 do
 assert(e.script.AimWeapon(n,.5,.25));assert(e.script.QueryWeapon(n)==(n==5 and pieces.aimpiece or e.script.AimFromWeapon(n)))
 local elevation=n==5 and math.pi/2-.25 or -.25
 assert(turns[#turns][2]==1 and math.abs(turns[#turns][3]-elevation)<1e-8,'weapon elevation not applied')
end
e.script.Killed();assert(rules.smuggler_camo_count==0)
print('PASS: exported piece names, visible authored guns, net-only camouflage, reveal gate and four single-piece MGs and upright mortar aiming')
