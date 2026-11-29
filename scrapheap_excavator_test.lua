local model=dofile(assert(arg[1]))
local motion=dofile('scripts/lib_scrapheap_excavator.lua')
local g=assert(motion.geometry(model.infos,{}))
assert(#model.names==146)
local sites=motion.parkingSites(g)
for _,p in ipairs(sites) do assert(motion.pathClear(g,p.x,p.z,p.x,p.z,0,0)) end
assert(not motion.pathClear(g,g.positions.Base[1],g.positions.Base[3],g.positions.Base[1],g.positions.Base[3],0,0),
    'fixture must expose the old authored position overlapping rubble')
local low={boxes={{minX=-20,maxX=20,minZ=-20,maxZ=20,minY=-5,maxY=12,sinking=true}}}
assert(not motion.pathClear(low,100,0,-100,0,0,0),'clear endpoints cannot authorize a route through rubble')
assert(motion.pathClear(low,100,0,-100,0,0,13),'sunken rubble should release its corridor')
low.boxes[1].maxY=111
assert(not motion.pathClear(low,100,0,-100,0,0,90),'still-visible upper ruins must keep blocking')
low.boxes[1].maxY=12;low.boxes[1].sinking=false
assert(not motion.pathClear(low,100,0,-100,0,0,90),'non-sinking pieces must stay obstacles')
local growth=false
for _,p in ipairs(sites) do
 local previous=-1
 for _,sink in ipairs({0,20,40,60,90}) do
  local far=0
  for depth=0,150,2 do
   if not motion.pathClear(g,p.x,p.z,p.x+p.dx*depth,p.z+p.dz*depth,0,sink) then break end
   far=depth
  end
  assert(far>=previous,'sinking must never close a previously clear corridor')
  if sink>0 and far>previous then growth=true end
  previous=far
 end
end
assert(growth,'actual model must unlock some inward travel as it sinks')
local ikCount=0
for reach=26,58,4 do for height=-4,26,5 do
 local target=motion.solveArm(g,reach,height,math.rad(45))
 if target then
  -- Independent forward evaluation of the actual authored vectors, using the
  -- engine's negated-piece-rotation convention (not a rest-angle solver).
  local a,b=g.infos.ExArmLow.offset,g.infos.Shovell.offset
  local u,v=target.boom,target.boom+target.stick
  local y=a[2]*math.cos(u)-a[3]*math.sin(u)+b[2]*math.cos(v)-b[3]*math.sin(v)
  local z=a[2]*math.sin(u)+a[3]*math.cos(u)+b[2]*math.sin(v)+b[3]*math.cos(v)
  assert(math.abs(y-height)<1e-5 and math.abs(z-reach)<1e-5,'IK sign/rest-angle mismatch')
  assert(math.abs(-(target.boom+target.stick+target.bucket)-math.rad(45))<1e-8)
  ikCount=ikCount+1
 end
end end
assert(ikCount>30)
local folded=assert(motion.solveArm(g,20,20,math.rad(55)))
local angles={ExArm=folded.boom,ExArmLow=folded.stick,Shovell=folded.bucket}
local function foldedPoint(name,p)
 local info=model.infos[name];local a=angles[name] or 0
 local v={p[1]+info.offset[1],math.cos(a)*p[2]-math.sin(a)*p[3]+info.offset[2],
  math.sin(a)*p[2]+math.cos(a)*p[3]+info.offset[3]}
 if model.infos[info.parent] then return foldedPoint(info.parent,v) end
 return v
end
for _,name in ipairs({'Base','Excavator','ExYaw','ExArm','ExArmLow','Shovell'}) do
 local info=model.infos[name]
 for i=1,2 do for j=1,2 do for k=1,2 do
  local b={info.min,info.max};local p=foldedPoint(name,{b[i][1],b[j][2],b[k][3]})
  local dx,dz=p[1]-g.positions.Base[1],p[3]-g.positions.Base[3]
  assert(math.sqrt(dx*dx+dz*dz)<=motion.profile.radius,'folded piece outside travel footprint: '..name)
  assert(p[2]-g.trackBottom<=motion.profile.height,'folded piece exceeds clearance height')
 end end end
end
print('PASS actual-model swept clearance, sinking gates, tall ruins and independent IK forward checks')

local function simulate(paused,seed)
 local state={time=0,tasks={},moves={},turns={},visible={},dumps=0,travel=0,shownAt=nil, samples=0,trace={}}
 local ids={};for id,name in ipairs(model.names) do ids[name]=id;state.visible[id]=true end
 local env=setmetatable({script={},unitID=1,Game={mapSizeX=8192,mapSizeZ=8192},
  x_axis=1,y_axis=3,z_axis=2,GG={CityRubble={[1]={elapsed=0}}}}, {__index=_G})
 local taskSerial=0
 local function schedule(co,...)
  local ok,delay=coroutine.resume(co,...);assert(ok,delay)
  if coroutine.status(co)~='dead' then taskSerial=taskSerial+1;state.tasks[#state.tasks+1]={co=co,wake=state.time+(delay or 0),serial=taskSerial} end
 end
 env.StartThread=function(fn,...) schedule(coroutine.create(fn),...) end
 env.Sleep=function(ms) assert(ms>0);return coroutine.yield(ms) end
 env.piece=function(name)return assert(ids[name],name) end
 local function value(store,p,axis)
  local a=store[p] and store[p][axis]
  if not a then return 0 end
  local t=a.duration==0 and 1 or math.min(1,(state.time-a.start)/a.duration)
  return a.from+(a.to-a.from)*t
 end
 local function animate(store,p,axis,target,speed)
  local from=value(store,p,axis);store[p]=store[p] or {}
  store[p][axis]={from=from,to=target,start=state.time,duration=speed==0 and 0 or math.abs(target-from)/speed*1000}
 end
 env.Move=function(p,axis,target,speed)
  animate(state.moves,p,axis,target,speed or 0)
  if p==ids.excavatorcenter and speed and speed>0 then state.travel=state.travel+1 end
 end
 env.Turn=function(p,axis,target,speed) animate(state.turns,p,axis,target,speed or 0) end
 local function wait(store,p,axis)
  local a=store[p] and store[p][axis];if a and a.start+a.duration>state.time+.001 then env.Sleep(a.start+a.duration-state.time) end
 end
 env.WaitForMove=function(p,axis)wait(state.moves,p,axis)end
 local captureDump
 env.WaitForTurn=function(p,axis)
  wait(state.turns,p,axis)
  if p==ids.Shovell and axis==1 and captureDump then captureDump() end
 end
 env.Show=function(id)state.visible[id]=true;if id==ids.Base then state.shownAt=state.shownAt or state.time;state.lastShown=state.time end end
 env.Hide=function(id)state.visible[id]=false end
 env.showT=function(t)for _,id in ipairs(t) do env.Show(id) end end
 env.hideT=function(t)for _,id in ipairs(t) do env.Hide(id) end end
 env.foreach=function(t,f)for _,id in ipairs(t or {}) do f(id) end end
 env.getPieceTableByNameGroups=function()
  local groups={}
  for id,name in ipairs(model.names) do local key=name:gsub('%d+$','');groups[key]=groups[key] or {};table.insert(groups[key],id) end
  return groups
 end
 env.getGameConfig=function()return {city={rubble={decayFrames=9000},disappearanceTimeMs=300000}}end
 env.include=function(path)if path=='lib_scrapheap_excavator.lua' then return motion end end
 local function localPoint(name,point)
  local id=ids[name];local info=model.infos[name];local v={point[1],point[2],point[3]}
  local rz=value(state.turns,id,3);local c,s=math.cos(rz),math.sin(rz);v[1],v[2]=c*v[1]-s*v[2],s*v[1]+c*v[2]
  local rx=value(state.turns,id,1);c,s=math.cos(rx),math.sin(rx);v[2],v[3]=c*v[2]-s*v[3],s*v[2]+c*v[3]
  local ry=value(state.turns,id,2);c,s=math.cos(ry),math.sin(ry);v[1],v[3]=c*v[1]+s*v[3],-s*v[1]+c*v[3]
  for axis=1,3 do v[axis]=v[axis]+info.offset[axis]+value(state.moves,id,axis) end
  if ids[info.parent] then return localPoint(info.parent,v) end
  return v
 end
 captureDump=function()
  local angle=-(value(state.turns,ids.ExArm,1)+value(state.turns,ids.ExArmLow,1)+value(state.turns,ids.Shovell,1))
  if math.abs(angle-math.rad(-65))>1e-6 or math.abs(value(state.turns,ids.Excavator,2))<0.1 then return end
  local p=localPoint('Shovell',{0,0,0})
  assert(p[2]+motion.bucketBottom(g,angle)>=-1,'dump bucket below ground')
  state.dumps=state.dumps+1
  local t={time=state.time,name='dump',moves={}}
  for _,n in ipairs({'Base','Excavator','ExArm','ExArmLow','Shovell','excavatorcenter'}) do
   t[n]={};t.moves[n]={};for axis=1,3 do t[n][axis]=value(state.turns,ids[n],axis);t.moves[n][axis]=value(state.moves,ids[n],axis) end
  end
  state.trace[#state.trace+1]=t
 end
 env.Spring={
  PlaySoundFile=function(path)
   assert(path:match('^sounds/building/collapse/collapse[1-4]%.ogg$'),'excavator work sound must remain disabled')
  end,SetUnitAlwaysVisible=function()end,
  GetUnitPieceMap=function()return ids end,GetUnitPieceInfo=function(_,p)return model.infos[model.names[p]]end,
  GetUnitPosition=function()return 4096,10,4096 end,
  GetUnitVectors=function()return {0,0,1},{0,1,0},{-1,0,0}end,
  GetGroundHeight=function()state.samples=state.samples+1;return 10 end,
  GetUnitPiecePosDir=function(_,id)local p=localPoint(model.names[id],{0,0,0});return p[1]+4096,p[2]+10,p[3]+4096,0,1,0 end,
  SpawnCEG=function()error('excavator must not emit dust effects')end,
  UnitScript={GetPieceTranslation=function(p)return value(state.moves,p,1),value(state.moves,p,2),value(state.moves,p,3)end},
  DestroyUnit=function()error('managed rubble lifetime must remain city-owned')end,
 }
 math.randomseed(seed or 73)
 local chunk=assert(loadfile('scripts/gCScrapHeap.lua','t',env));if setfenv then setfenv(chunk,env) end;chunk()
 env.StartThread(env.script.Create)
 for _,name in ipairs({'Base','Excavator','ExYaw','ExArm','ExArmLow','Shovell'}) do assert(not state.visible[ids[name]],'arrival leak: '..name) end
 local chosenVisible={};for name,id in pairs(ids) do chosenVisible[name]=state.visible[id] end
 -- Machine visibility is deliberately excluded by geometry(), independent of Show.
 local active=assert(motion.geometry(model.infos,chosenVisible))
 
 while #state.tasks>0 and state.time<295000 do
  table.sort(state.tasks,function(a,b)return a.wake==b.wake and a.serial<b.serial or a.wake<b.wake end)
  local task=table.remove(state.tasks,1)
  -- Independently sample body footprint and all folded pieces during movement.
  local stop=math.min(task.wake,295000)
  while state.time<stop do
   state.time=math.min(stop,state.time+100)
   env.GG.CityRubble[1].elapsed=paused and 0 or state.time*30/1000
   if state.visible[ids.Base] then
    local drop=-value(state.moves,ids.center,2)
    for _,p in ipairs({{-20,-10,-25},{15,-10,-25},{-20,-10,34},{15,-10,34},{0,-10,0}}) do
     local point=localPoint('Base',p)
     for _,box in ipairs(active.boxes) do
      if point[1]>box.minX and point[1]<box.maxX and point[3]>box.minZ and point[3]<box.maxZ then
       assert(box.maxY-(box.sinking and drop or 0)<=point[2]+1,'tracks entered visible rubble: '..box.name)
      end
     end
    end
   end
  end
  if task.wake<=295000 then schedule(task.co) end
 end
 assert(state.shownAt and state.shownAt>=60010,'arrival delay changed')
 if paused or seed~=73 then assert(state.dumps>=1,'no complete working cycles occurred: shown='..tostring(state.shownAt)..' dumps='..state.dumps..' samples='..state.samples..' lastShown='..tostring(state.lastShown)) end
 assert(state.travel>0,'safe arrival/reposition never happened')
 assert(state.samples<15000,'terrain sampling regressed to per-frame/per-piece polling')
 print('PASS coroutine run '..(paused and 'paused rubble' or 'sinking rubble')..': '..state.dumps..' dumps, '..state.samples..' height samples; no track/rubble overlaps')
 if paused and os.getenv('EXCAVATOR_TRACE_PATH') then
  local function json(v)
   if type(v)=='table' then
    local parts={}
    if #v>0 then for _,x in ipairs(v) do parts[#parts+1]=json(x) end;return '['..table.concat(parts,',')..']' end
    for k,x in pairs(v) do parts[#parts+1]=string.format('%q',k)..':'..json(x) end
    return '{'..table.concat(parts,',')..'}'
   elseif type(v)=='string' then return string.format('%q',v) else return tostring(v) end
  end
  local f=assert(io.open(os.getenv('EXCAVATOR_TRACE_PATH'),'w'));f:write(json({trace=state.trace,visible=chosenVisible}));f:close()
 end
 return state
end
simulate(true)
for seed=1,8 do simulate(false,seed) end
simulate(false,73) -- tall late ruins may never become reachable before reconstruction
