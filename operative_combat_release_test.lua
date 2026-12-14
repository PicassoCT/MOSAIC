for _,path in ipairs({'scripts/operativeassetscript.lua','scripts/operativePropagatorScript.lua','scripts/operativeInvestigatorScript.lua'})do
 local f=assert(io.open(path));local source=f:read('*a');f:close()
 local fn=assert(source:match('(function closeCombatOS%(%).-\nend)'))
 assert(source:find('local boolWalking = false',1,true)<source:find('function closeCombatOS()',1,true),'combat exit reads a shadowed walking flag')
 for _,moving in ipairs({false,true})do
  local commands={};local alive=true;local armed=false
  local env=setmetatable({unitID=1,boolInClosedCombat=true,closeCombat={arenaID=90},
   eAnimState={fighting='fight',walking='walk',standing='stand'},
   Hide=function()end,StartThread=function()end,setViewRadius=function()end,maRa=function()return false end,
   Sleep=function(ms)coroutine.yield(ms)end,
   doesUnitExistAlive=function()return alive end,
   setOverrideAnimationState=function(u,l)commands[#commands+1]={upper=u,lower=l}end,
  },{__index=_G})
  env.showFireArm=function()
   assert(not env.boolInClosedCombat,'weapon restored during the encounter')
   armed=true
  end
  local code='local boolWalking = '..tostring(moving)..'\n'..fn
  if setfenv then setfenv(assert(loadstring(code)),env)()else assert(load(code,path,'t',env))()end
  local co=coroutine.create(env.closeCombatOS)
  for step=1,8 do
   local ok,ms=coroutine.resume(co);assert(ok,ms)
   if ms==500 then alive=false end
   if not env.boolInClosedCombat then break end
  end
  assert(not env.boolInClosedCombat,'arena destruction did not release combat state')
  assert(armed,path..': survivor did not retain its firearm')
  local final=commands[#commands]
  assert(final.upper==nil and final.lower==(moving and 'walk' or 'stand'),path..': survivor kept combat footwork or lost live locomotion')
 end
end
-- A delayed drop from an interrupted or old encounter must not disarm the
-- survivor. Only the still-active encounter can execute its scheduled drop.
local f=assert(io.open('scripts/operativeassetscript.lua'));local source=f:read('*a');f:close()
local drop=assert(source:match('(function delayedPieceDrop .-\nend)'))
for _,case in ipairs({'active','interrupted','replaced','arena_removed'})do
 local encounter={arenaID=90};local dropped=0
 local env=setmetatable({closeCombat=encounter,boolInClosedCombat=true,SFX={FALL=1},
  Sleep=function()coroutine.yield()end,Hide=function()end,
  Explode=function()dropped=dropped+1 end,
  doesUnitExistAlive=function()return case~='arena_removed' end,
 },{__index=_G})
 if setfenv then setfenv(assert(loadstring(drop)),env)()else assert(load(drop,'drop','t',env))()end
 local co=coroutine.create(function()env.delayedPieceDrop(1,100,encounter)end)
 assert(coroutine.resume(co))
 if case=='interrupted' then env.boolInClosedCombat=false end
 if case=='replaced' then env.closeCombat={arenaID=90} end
 local ok,err=coroutine.resume(co);assert(ok,err)
 assert(dropped==(case=='active' and 1 or 0),'stale delayed weapon drop: '..case)
end
print('PASS: survivor weapons and locomotion restored; interrupted/replaced encounter drops cancelled')
