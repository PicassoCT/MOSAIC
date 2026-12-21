local function loadIn(path,env)
 setmetatable(env,{__index=_G})
 if setfenv then local f=assert(loadfile(path));setfenv(f,env);return f()end
 return assert(loadfile(path,'t',env))()
end
local function world(minutes)
 local w={frame=0,pos={0,542,0},pad={500,200,600},alive=true,padAlive=true,team=0,
  rules={},moves={},controlled=false,retired=0,landed=0,destroyed=0}
 local env={GG={VTOLFlightPads={{unitID=10,plane=2}}},CMD={STOP=0,MOVE=10,FIRE_STATE=45},
  math=setmetatable({random=function()return minutes or 1 end},{__index=math}),Sleep=coroutine.yield}
 env.GG.PoliceSpinners={Retire=function()w.retired=w.retired+1 end,Landed=function()w.landed=w.landed+1 end}
 env.Spring={GetGaiaTeamID=function()return 0 end,
  GetUnitPosition=function()return (unpack or table.unpack)(w.pos)end,
  GetUnitTeam=function()return w.team end,GetGameFrame=function()return w.frame end,
  GetUnitRulesParam=function(_,key)return w.rules[key]end,
  SetUnitRulesParam=function(_,key,value)w.rules[key]=value end,
  ValidUnitID=function(id)return id==1 and w.alive or id==10 and w.padAlive end,
  GetUnitIsDead=function(id)return id==1 and not w.alive or id==10 and not w.padAlive end,
  GetUnitPiecePosDir=function(id,piece)assert(id==10 and piece==2);return (unpack or table.unpack)(w.pad)end,
  GetGroundHeight=function()return 0 end,
  GiveOrderToUnit=function(_,cmd,p)if cmd==10 then w.pos={p[1]+50,p[2]+100,p[3]}end end,
  DestroyUnit=function(_,selfd,reclaim)assert(not selfd and reclaim);w.destroyed=w.destroyed+1;w.alive=false end,
  MoveCtrl={Enable=function()w.controlled=true end,Disable=function()w.controlled=false end,
   SetVelocity=function()end,SetPosition=function(_,x,y,z)w.pos={x,y,z};w.moves[#w.moves+1]={x,y,z}end},
 }
 local life=loadIn('scripts/lib_police_spinner_lifetime.lua',env)(1)
 local thread=coroutine.create(life.Run)
 local delay
 function w.step()
  w.frame=w.frame+(delay or 0)*.03
  local ok,value=coroutine.resume(thread);assert(ok,value);delay=value
 end
 w.env,w.life,w.thread=env,life,thread
 return w
end
do
 local w=world();w.step()
 assert(w.rules.police_spinner_until==1800 and w.retired==0,'normal one-minute service life changed')
 w.step();assert(w.retired==1 and w.env.GG.VTOLPadReservations['10:2']==1)
 for _=1,240 do if coroutine.status(w.thread)=='dead' then break end;w.step()end
 assert(w.destroyed==1 and w.landed==1 and not w.controlled)
 assert(math.abs(w.pos[1]-500)<1e-6 and math.abs(w.pos[2]-200)<1e-6 and math.abs(w.pos[3]-600)<1e-6)
 assert(not next(w.env.GG.VTOLPadReservations),'landed spinner held pad reservation')
 for i=1,60 do assert(w.moves[i][2]>=320,'alignment clipped roof')end
 for i=61,200 do assert(w.moves[i][1]==500 and w.moves[i][3]==600,'descent was not vertical')end
end
do
 local w=world();w.step();w.step();w.step();w.padAlive=false
 for _=1,6 do w.step()end
 assert(w.destroyed==0 and not next(w.env.GG.VTOLPadReservations),'destroyed pad became a ground landing')
 w.life.Shutdown();assert(not w.controlled)
end
do
 local w=world()
 w.step();w.step();w.step();w.team=1;w.step()
 assert(w.destroyed==0 and not w.controlled and not next(w.env.GG.VTOLPadReservations))
end
print('PASS: unchanged service life, real-pad approach/alignment/descent, retirement after touchdown, destroyed pad and capture cleanup')
do
 local w=world(2);w.env.GG.VTOLPadReservations['10:2']=10
 w.step();assert(w.rules.police_spinner_until==3600,'two-minute lifespan variation lost')
 w.step();assert(w.retired==1 and w.destroyed==0 and w.controlled,'occupied pads need an airborne wait')
 assert(w.env.GG.VTOLPadReservations['10:2']==10,'spinner stole another reservation')
 w.env.GG.VTOLPadReservations['10:2']=nil
 for _=1,245 do if coroutine.status(w.thread)=='dead' then break end;w.step()end
 assert(w.landed==1 and w.destroyed==1)
end
print('PASS: two-minute lifetime variation and reservation-aware landing retry')
