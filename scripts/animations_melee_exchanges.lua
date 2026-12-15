-- Short paired exchanges for the existing arena and keyframe players.
-- Source axes, as in the operative animation banks; setupAnimation converts once.
local M={}
local fightingStyles
local function getFightingStyles()
 if not fightingStyles then fightingStyles=include('lib_melee_fighting_styles.lua') end
 return fightingStyles
end
local struggleProfiles={
 [9]={name='CHOKEHOLD',frames=54},
 [10]={name='THROW',frames=60},
 [11]={name='ELBOW_CHECK',frames=21},
 [12]={name='FIREARM_RUSH',frames=24},
 [13]={name='KNIFE',frames=30},
 [14]={name='KNIFE_DISARM',frames=24},
 [15]={name='GROUND',frames=99},
 [16]={name='RECOVER',frames=39},
 [17]={name='EXHAUSTED',frames=99},
 [18]={name='HEAVY_HOOK',frames=30},
 [19]={name='DRIVING_KICK',frames=42},
 [20]={name='HEAD_CHECK',frames=24},
 [21]={name='KNEE_CHECK',frames=30},
 [22]={name='WALL_IMPACT',frames=48},
 [23]={name='CAR_IMPACT',frames=48},
 [30]={name='FINISH_STRANGLE',frames=144},
 [31]={name='FINISH_NECK_TWIST',frames=90},
 [32]={name='FINISH_GUN_TAKEDOWN',frames=54},
 [33]={name='FINISH_EXECUTION',frames=84},
 [34]={name='HURT_ABDOMEN',frames=42},
 [35]={name='HURT_FACE',frames=42},
 [36]={name='HURT_RIBS',frames=42},
}
local pairedFootwork={MELEE_STEP_ADVANCE=true,MELEE_STEP_RETREAT=true,MELEE_BRACE=true}
local bracedStyles={[7]=true,[9]=true,[10]=true,[22]=true,[23]=true,[30]=true,[31]=true,[32]=true,[33]=true}
local axes={x_axis,y_axis,z_axis}
local parts={'center','Torso','Head','UpArm1','UpArm2','LowArm1','LowArm2'}
local profiles={
 {name='JAB',lead=1,shoulder=-105,elbow=-18,spread=9,twist=9,lean=5,frames=18},
 {name='CROSS',lead=2,shoulder=-116,elbow=-22,spread=12,twist=16,lean=7,frames=21},
 {name='HOOK',lead=1,shoulder=-82,elbow=-78,spread=35,twist=20,lean=4,frames=21},
 {name='ELBOW',lead=2,shoulder=-94,elbow=-115,spread=30,twist=15,lean=5,frames=18},
 {name='SHOVE',lead=1,shoulder=-100,elbow=-30,spread=15,twist=5,lean=9,frames=24,both=true},
 {name='BODY',lead=2,shoulder=-70,elbow=-24,spread=8,twist=12,lean=13,frames=21},
 {name='CLINCH',lead=1,shoulder=-92,elbow=-88,spread=20,twist=10,lean=7,frames=27,both=true},
}
local guard={center={0,0,0},Torso={4,0,0},Head={7,0,0},UpArm1={-55,-15,0},UpArm2={-55,15,0},LowArm1={-95,0,12},LowArm2={-95,0,-12}}
local strikeDirections={
 JAB={{.18,-.97,.12},{.04,-1,.03}},
 CROSS={{.12,-.96,.20},{-.10,-1,.05}},
 HOOK={{.70,-.70,.12},{-.80,-.60,.05}},
 ELBOW={{.45,-.82,.35},{-.30,.45,.84}},
 SHOVE={{.20,-.97,-.10},{.08,-1,.05}},
 BODY={{.18,-.75,-.64},{.05,-.98,-.20}},
 CLINCH={{.50,-.75,.43},{-.35,-.72,.60}},
}
local function blendDirection(a,b,w,side)
 return {side*(a[1]+(b[1]-a[1])*w),a[2]+(b[2]-a[2])*w,a[3]+(b[3]-a[3])*w}
end
local function pose(p,defend,weight,retarget,pressure)
 local value={}
 for _,part in ipairs(parts) do value[part]={guard[part][1],guard[part][2],guard[part][3]} end
 local sign=p.lead==1 and 1 or -1
 value.Torso={4+(defend and -5 or p.lean)*weight,0,sign*p.twist*weight*(defend and -.5 or 1)}
 value.Head={7+(defend and 6 or -3)*weight,0,-sign*5*weight}
 for arm=1,2 do
  if defend then
   value['UpArm'..arm]={-55-25*weight,(arm==1 and -1 or 1)*(15+8*weight),0}
   value['LowArm'..arm]={-95-12*weight,0,(arm==1 and 1 or -1)*12}
  elseif arm==p.lead or p.both then
   value['UpArm'..arm]={-55+(p.shoulder+55)*weight,(arm==1 and -1 or 1)*(15+(p.spread-15)*weight),0}
   value['LowArm'..arm]={-95+(p.elbow+95)*weight,0,(arm==1 and 1 or -1)*12*(1-weight)}
  end
 end
 if retarget then
  for arm=1,2 do
   local side=arm==1 and -1 or 1
   local upper,lower={.35,-.40,-.84},{-.12,-.45,.89}
   -- Keep waiting hands beside the face/ribs. The old forward guard placed
   -- both partners' palms in the contact space even between strikes.
   if pressure then upper,lower={.22,-.12,-.97},{-.12,-.22,arm==p.lead and .97 or .88} end
   local targetUpper,targetLower,w=upper,lower,0
   if defend then
    targetUpper,targetLower,w={.40,-.50,-.72},{-.10,-.32,.94},weight
    if pressure then targetUpper,targetLower={.27,-.06,-.96},{-.10,-.18,.98} end
   elseif arm==p.lead or p.both then targetUpper,targetLower,w=strikeDirections[p.name][1],strikeDirections[p.name][2],weight end
   value['UpArm'..arm],value['LowArm'..arm]=retarget(arm,
    blendDirection(upper,targetUpper,w,side),blendDirection(lower,targetLower,w,side))
  end
 end
 return value
end
local function contactClip(p,defend,retarget)
 -- Start loading the next strike immediately; keep its contact at frame 12.
 -- A shared six-frame neutral hold plus the outgoing recovery looked like
 -- both fighters were waiting with their hands joined.
 local beats=defend and {{0,0},{9,.22},{12,.22},{15,1},{p.frames+3,0}}
     or {{0,0},{3,-.12},{9,-.35},{12,1},{15,.88},{p.frames+3,0}}
 local result={}
 local previous=pose(p,defend,beats[1][2],retarget,true)
 for i=1,#beats-1 do
  local nextBeat=beats[i+1]
  local target=pose(p,defend,nextBeat[2],retarget,true)
  local seconds=(nextBeat[1]-beats[i][1])/30
  local commands={}
  for _,part in ipairs(parts)do for axis=1,3 do
   local angle=math.rad(target[part][axis])
   local delta=(angle-math.rad(previous[part][axis])+math.pi)%(2*math.pi)-math.pi
   commands[#commands+1]={c='turn',p=part,a=axes[axis],t=angle,s=math.max(.01,math.abs(delta)/seconds)}
  end end
  result[#result+1]={time=beats[i][1],commands=commands}
  previous=target
 end
 result[#result+1]={time=p.frames+3,commands={}}
 return result
end
local function clip(p,defend,retarget,contactReactions)
 if contactReactions then return contactClip(p,defend,retarget) end
 local result={};local last=pose(p,defend,0,retarget,contactReactions)
 local beats={{0,0},{3,.16},{6,1},{9,.88},{p.frames-3,0}}
 for i,beat in ipairs(beats) do
  local target=pose(p,defend,beat[2],retarget,contactReactions);local commands={}
  local seconds=(i==1 and 3 or beat[1]-beats[i-1][1])/30
  for _,part in ipairs(parts) do for axis=1,3 do
   local delta=(math.rad(target[part][axis]-last[part][axis])+math.pi)%(2*math.pi)-math.pi
   if i==1 or math.abs(delta)>1e-7 then
    commands[#commands+1]={c='turn',p=part,a=axes[axis],t=math.rad(target[part][axis]),s=i==1 and 12 or math.abs(delta)/seconds}
   end
  end end
  -- Targets are reached at the beat; commands begin in the preceding interval.
  result[#result+1]={time=i==1 and 0 or beats[i-1][1]+6,commands=commands}
  last=target
 end
 result[#result+1]={time=p.frames+6,commands={}}
 return result
end
local function footwork(direction,contactReactions)
 local result={};local previous
 if contactReactions then
  -- The advancing foot plants at contact; the retreat starts afterwards.
  local beats=direction==1 and {{0,0},{3,1},{9,.35},{21,0},{24,0}}
      or direction==-1 and {{0,0},{12,0},{18,-1},{24,0},{27,0}}
      or {{0,0},{27,0}}
  for i,beat in ipairs(beats) do
   local stride=beat[2]*18
   local values={UpLeg1={-8+stride,0,4},UpLeg2={-8-stride,0,-4},
    LowLeg1={16+math.max(0,-stride),0,0},LowLeg2={16+math.max(0,stride),0,0}}
   local commands={}
   for _,part in ipairs({'UpLeg1','UpLeg2','LowLeg1','LowLeg2'})do
    for axis=1,3 do
     local value=math.rad(values[part][axis])
     local prior=previous and math.rad(previous[part][axis]) or 0
     local seconds=i==1 and .1 or (beat[1]-beats[i-1][1])*.033
     commands[#commands+1]={c='turn',p=part,a=axes[axis],t=value,s=math.max(.01,math.abs(value-prior)/seconds)}
    end
   end
   result[#result+1]={time=i==1 and 0 or beats[i-1][1]+3,commands=commands}
   previous=values
  end
  result[#result+1]={time=30,commands={}}
  return result
 end
 for frame=0,24,3 do
  local stride=direction*14*math.sin(frame*math.pi/12)
  local target={UpLeg1={-8+stride,0,4},UpLeg2={-8-stride,0,-4},
   LowLeg1={16+math.max(0,-stride)*1.5,0,0},LowLeg2={16+math.max(0,stride)*1.5,0,0}}
  local commands={}
  for _,part in ipairs({'UpLeg1','UpLeg2','LowLeg1','LowLeg2'})do for axis=1,3 do
   local value=math.rad(target[part][axis])
   local delta=previous and math.rad(target[part][axis]-previous[part][axis]) or 0
   if not previous or math.abs(delta)>1e-7 then commands[#commands+1]={c='turn',p=part,a=axes[axis],t=value,s=previous and math.abs(delta)/.1 or 4}end
  end end
  result[#result+1]={time=frame,commands=commands};previous=target
 end
 result[#result+1]={time=27,commands={}}
 return result
end
function M.register(bank,id,rigOptions)
 local retarget=id and include('lib_animation_arm_retarget.lua').new(id,rigOptions)
 local style=rigOptions and rigOptions.fightingStyle
 local FightingStyles=style and getFightingStyles()
 if style and retarget then retarget=FightingStyles.retarget(retarget,style) end
 bank.MELEE_STEP_ADVANCE=footwork(1,rigOptions and rigOptions.contactReactions)
 bank.MELEE_STEP_RETREAT=footwork(-1,rigOptions and rigOptions.contactReactions)
 bank.MELEE_BRACE=footwork(0,rigOptions and rigOptions.contactReactions)
 for _,p in ipairs(profiles) do
  bank['MELEE_'..p.name..'_ATTACK']=clip(p,false,retarget,rigOptions and rigOptions.contactReactions)
  bank['MELEE_'..p.name..'_DEFEND']=clip(p,true,retarget,rigOptions and rigOptions.contactReactions)
 end
 if retarget then include('animations_melee_environment.lua').register(bank,retarget,axes) end
 if rigOptions and rigOptions.contactReactions then
  include('animations_melee_struggle.lua').register(bank,retarget,axes)
  include('animations_melee_armed_ground.lua').register(bank,retarget,axes)
  include('animations_melee_heavy_impacts.lua').register(bank,retarget,axes)
 end
 if style then FightingStyles.apply(bank,style,axes) end
end
function M.identity(id)
 if not Spring.GetUnitDefID or not UnitDefs then return end
 local def=UnitDefs[Spring.GetUnitDefID(id)]
 if not def then return end
 return getFightingStyles().forName(def.name)
end
function M.chooseStyle(id,previous)
 local key=M.identity(id)
 if key then return getFightingStyles().choose(key,previous,math.random) end
 local style=math.random(1,previous and 7 or 8)
 if previous and style>=previous then style=style+1 end
 return style
end
function M.tempo(id)
 local key=M.identity(id)
 return key and getFightingStyles().profiles[key].tempo or getFightingStyles().defaultTempo
end
function M.speed(arena,speed)
 return (speed or 1)*(Spring.GetUnitRulesParam(arena,'melee_speed') or 1)
end
function M.select(name,arena,id)
 if (name~='FIGHTING' and not pairedFootwork[name]) or not arena or not Spring.ValidUnitID(arena) or Spring.GetUnitIsDead(arena) then return name end
 local epoch=Spring.GetUnitRulesParam(arena,'melee_exchange')
 if pairedFootwork[name] then return name,epoch end
 local index=Spring.GetUnitRulesParam(arena,'melee_style')
 local profile=profiles[index] or struggleProfiles[index]
 if not profile then return name,epoch end -- retain the original authored fight as a variation
 local attacker=Spring.GetUnitRulesParam(arena,'melee_attacker')
 return 'MELEE_'..profile.name..(attacker==id and '_ATTACK' or '_DEFEND'),epoch
end
function M.duration(style)
 local profile=profiles[style] or struggleProfiles[style]
 -- Original FIGHTING banks end at frame 50. Preserve that complete variation.
 return profile and (profile.frames+6)*1000/30 or 1800
end
function M.footwork(arena,id,legacy,standing)
 if standing then return 'MELEE_BRACE' end
 local style=arena and Spring.GetUnitRulesParam(arena,'melee_style')
 if not style or style==8 then return legacy end
 if bracedStyles[style] then return 'MELEE_BRACE' end
 return Spring.GetUnitRulesParam(arena,'melee_attacker')==id and 'MELEE_STEP_ADVANCE' or 'MELEE_STEP_RETREAT'
end
function M.stale(arena,epoch)
 return epoch and (not arena or not Spring.ValidUnitID(arena) or Spring.GetUnitIsDead(arena)
     or Spring.GetUnitRulesParam(arena,'melee_exchange')~=epoch)
end
function M.wait(arena,epoch,milliseconds)
 if not epoch then Sleep(milliseconds);return true end
 -- Stay in the existing player coroutine, but observe a new paired beat on
 -- the next simulation frame instead of sleeping through a long keyframe.
 while milliseconds>0 do
  local step=math.min(33,milliseconds)
  Sleep(step)
  if M.stale(arena,epoch) then return false end
  milliseconds=milliseconds-step
 end
 return true
end
function M.waitKey(arena,epoch,nextTime,interval,speed)
 local style=epoch and Spring.GetUnitRulesParam(arena,'melee_style')
 if style==22 or style==23 then
  local started=Spring.GetUnitRulesParam(arena,'melee_start_frame')
  if started then
   local target=started+math.ceil(nextTime/speed)
   while Spring.GetGameFrame()<target do
    Sleep(33)
    if M.stale(arena,epoch) then return false end
   end
   return true
  end
 end
 return M.wait(arena,epoch,interval*33*math.abs(1/speed))
end
return M
