-- ./run.sh --game /path/to/MOSAIC -- lua tests/honeypot_test.lua
-- Exercise real definition inheritance, the synced contact gadget and the LOS ring.
local path = 'luarules/gadgets/game_honeypot.lua'
local cfg = dofile('luarules/configs/electronic_warfare.lua')
local radius = cfg.honeypotRadius
Game = {gameSpeed=30, mapName='Test', mapSizeX=8192, mapSizeZ=8192}
GG = {unitFactor=1, InstanceCulture='international'}
CMD = {MOVE=10, SELFD=65, INSERT=1}
Spring = {GetModOptions=function() return {} end}

local function normalize(t)
    local copy = {}
    for k,v in pairs(t) do
        if type(v)=='table' then normalize(v) end
        copy[type(k)=='string' and k:lower() or k] = v
    end
    for k in pairs(t) do t[k]=nil end
    for k,v in pairs(copy) do t[k]=v end
    return t
end
VFS = {Include=function(file)
    if file=='gamedata/VFSUtils.lua' then return end
    if file=='gamedata/system.lua' then return {lowerkeys=normalize} end
    if file=='gamedata/sidedata.lua' then return {{shortName='protagon'},{shortName='antagon'}} end
    return dofile(file)
end}
local pre = assert(io.open('gamedata/unitdefs_pre.lua'))
local source = pre:read('*a')
pre:close()
assert((loadstring or load)(source:sub(1,assert(source:find('local sharedEnv =',1,true))-1)))()
Abstract = dofile('baseclasses/units/Abstract.lua').Abstract
Building = dofile('baseclasses/units/Buildings.lua').Building
local icons = dofile('units/shared/abstracts/Icons.lua')
local hp, ecm = assert(icons.icon_honeypot), assert(icons.icon_emc)
assert(hp.canmove and hp.maxvelocity>0 and hp.maxvelocity<ecm.maxvelocity)
assert(not hp.canattack and not next(hp.weapons) and ecm.weapons[1], 'ECM marker leaked or disappeared')
local hack = assert(dofile('weapons/ecmvtolhack.lua').ecmvtolhack)
assert(ecm.canmanualfire and ecm.weapons[1].name=='marker')
assert(ecm.weapons[2].name=='ecmvtolhack' and ecm.weapons[2].onlytargetcategory=='AIR')
assert(not hp.canmanualfire and not icons.icon_cameradeception.canmanualfire)
assert(not next(icons.icon_cameradeception.weapons))
assert(hack.commandfire and hack.projectiles==0 and hack.damage.default==0)
assert(hack.range==cfg.hijackRadius and hack.heightmod==0 and hack.reloadtime==cfg.lockSeconds)
assert(hp.canselfdestruct==false and hp.reclaimable==false and hp.capturable==false)
assert(hp.cantbetransported and hp.blocking==false and hp.sightdistance==0)
assert(hp.buildcostmetal==2*ecm.buildcostmetal and hp.buildcostenergy==2*ecm.buildcostenergy)
assert(dofile('gamedata/IconTypes.lua')[hp.icontype].bitmap=='unitpics/'..hp.buildpic)
local producers = dofile('units/shared/house_expansions/hivemind.lua')
for _,name in ipairs({'hivemind','aicore'}) do
    local count = {}
    for _,unit in ipairs(producers[name].buildoptions) do count[unit]=(count[unit] or 0)+1 end
    assert(count.icon_honeypot==1 and count.icon_emc==1 and count.icon_cameradeception==1, name)
end

UnitDefs,UnitDefNames = {},{}
local function register(name)
    local def = {name=name, id=#UnitDefs+1, buildOptions={}}
    UnitDefs[def.id],UnitDefNames[name] = def,def
end
for name in pairs(icons) do register(name) end
for _,name in ipairs({'protagonsafehouse','antagonsafehouse','launcherstep','biopayload',
        'informationpayload','potemkinpayload','physicspayload'}) do register(name) end
dofile('scripts/lib_mosaic.lua')
local trap, carrier = UnitDefNames.icon_honeypot.id,UnitDefNames.icon_emc.id
assert(getIconTypes(UnitDefs)[trap], 'Honeypot missing from software rendering')
assert(not getECMIconTypes(UnitDefs)[trap] and getECMIconTypes(UnitDefs)[carrier], 'ECM can eat its counter')

-- A trap cannot be used as an invulnerable traffic barrier or ordinary target.
local neutral,blocking
Spring.SetUnitNeutral=function(id,state) assert(id==10); neutral=state end
Spring.SetUnitBlocking=function(id,state,solid,projectiles)
    assert(id==10 and solid==false and projectiles==false)
    blocking=state
end
script,unitID,y_axis={},10,2
piece=function(name) return name end
include=function() end
Move,Spin,StartThread=function() end,function() end,function() end
dofile('scripts/'..hp.script)
script.Create()
assert(neutral and blocking==false)

local function world()
    local w = {units={}, deaths=0, frame=0}
    local function unit(id) return assert(w.units[id], 'stale or double-removed unit '..id) end
    Spring = {
        GetTeamList=function() return {3,2,1} end,
        GetTeamUnitsByDefs=function(team,defs)
            local ids = {}
            for id,u in pairs(w.units) do
                if team==u.team then
                    for _,def in ipairs(type(defs)=='table' and defs or {defs}) do
                        if def==u.def then ids[#ids+1]=id end
                    end
                end
            end
            return ids
        end,
        GetUnitDefID=function(id) return w.units[id] and w.units[id].def end,
        GetUnitTeam=function(id) return unit(id).team end,
        GetUnitPosition=function(id) local u=unit(id); return u.x,u.y,u.z end,
        GetUnitIsBeingBuilt=function(id) return unit(id).building end,
        AreTeamsAllied=function(a,b) return a==b or (a~=2 and b~=2) end,
        DestroyUnit=function(id,selfd,reclaim)
            assert(not selfd and reclaim, 'software should vanish without collateral')
            local u=unit(id)
            w.units[id]=nil
            w.deaths=w.deaths+1
            w.gadget:UnitDestroyed(id,u.def,u.team)
        end,
        SpawnCEG=function() end,
    }
    function w:reload()
        gadgetHandler={IsSyncedCode=function() return true end}
        gadget={}
        dofile(path)
        self.gadget=gadget
        gadget:Initialize()
    end
    function w:add(id,def,team,x,z,building)
        assert(not self.units[id])
        self.units[id]={def=def,team=team,x=x or 0,z=z or 0,y=0,building=building or false}
        if not building then self.gadget:UnitFinished(id,def,team) end
        return self.units[id]
    end
    function w:tick()
        self.frame=self.frame+1
        self.gadget:GameFrame(self.frame)
    end
    w:reload()
    return w
end

local w=world()
local g=w.gadget
for _,paralyze in ipairs({true,false}) do
    local damage,impulse=g:UnitPreDamaged(10,trap,1,1e9,paralyze)
    assert(damage==0 and impulse==0)
    damage,impulse=g:UnitPreDamaged(11,carrier,1,13,paralyze)
    assert(damage==13 and impulse==1, 'immunity leaked to ECM')
end
assert(not g:AllowCommand(10,trap,1,CMD.SELFD,{}))
assert(not g:AllowCommand(10,trap,1,CMD.INSERT,{0,CMD.SELFD,0}))
assert(g:AllowCommand(10,trap,1,CMD.MOVE,{0,0,0}) and g:AllowCommand(11,carrier,1,CMD.SELFD,{}))
assert(not g:AllowUnitTransfer(10,trap,1,2,true) and g:AllowUnitTransfer(10,trap,1,3,false))
assert(g:AllowUnitTransfer(11,carrier,1,2,true))

-- A single defender absorbs two full waves. An ally joins for the third.
w:add(10,trap,1)
w:add(12,carrier,1)
w:add(13,carrier,3)
w:add(14,UnitDefNames.icon_bribe.id,2)
w:add(15,carrier,2,radius+1)
for wave=1,3 do
    if wave==3 then w:add(11,trap,3) end
    for id=100,227 do w:add(id,carrier,2,(id-100)*radius/127).y=800 end
    w:tick()
    assert(w.deaths==128*wave, 'missed simultaneous, boundary or repeated contact')
    assert(w.units[10] and (wave<3 or w.units[11]), 'allied traps reacted')
    for id=12,15 do assert(w.units[id], 'friendly, unrelated or distant unit removed') end
end
-- Ownership changes are live and a destroyed ID can be reused.
w.units[13].team=2
w:tick()
assert(not w.units[13] and w.deaths==385)

-- Reverse creation order without changing IDs. The lowest-ID pair reacts first.
for _,order in ipairs({{10,20,30},{30,20,10},{20,10,30}}) do
    for count=1,2 do
        w=world()
        w:add(40,carrier,2)
        for _,id in ipairs(order) do
            if count==2 or id~=30 then w:add(id,trap,id==20 and 2 or 1) end
        end
        w:tick()
        assert(not w.units[10] and not w.units[20])
        if count==1 then
            assert(w.units[40] and w.deaths==2,'paired trap ate ECM before cancellation')
        else
            assert(w.units[30] and not w.units[40] and w.deaths==3,'2:1 reaction lost the survivor')
        end
    end
end

-- At 30 Hz a charge grazes z=159 in one 60-elmo step. Both endpoints are outside.
w=world()
w:add(10,trap,1)
w:add(20,carrier,2,-30,radius-1)
w:add(21,carrier,2,-30,radius+1)
w:tick()
assert(w.deaths==0)
w.units[20].x,w.units[21].x=30,30
w:tick()
assert(not w.units[20] and w.units[21] and w.deaths==1,'swept contact or near miss wrong')

-- An idle unit's past path cannot hit an opponent that did not exist at that time.
for _,def in ipairs({trap,carrier}) do
    w=world()
    local mover=w:add(10,def,1,-240)
    for i=1,480 do mover.x=mover.x+1;w:tick() end
    w:add(20,def==trap and carrier or trap,2)
    w:tick()
    assert(w.deaths==0,'retroactive hit across idle interval')
end

w=world()
w:add(10,trap,1,0,0,true)
w:add(11,carrier,2)
w:add(12,carrier,2,0,0,true)
w:add(13,trap,2,radius+1)
w:reload()
w:tick()
assert(w.deaths==0,'unfinished trap became active on reload')
w.units[10].building=false
w.gadget:UnitFinished(10,trap,1)
w:reload()
w:tick()
assert(not w.units[11] and w.units[12] and w.deaths==1,'reload lost contacts or consumed unfinished ECM')
w.units[13].x=radius
w:tick()
assert(not w.units[10] and not w.units[13] and w.deaths==3,'trap contact at radius failed')

-- Draw-time visibility must override the last six-frame cache immediately.
w=world()
w:add(10,trap,2,radius)
w:add(11,carrier,1)
w:add(12,trap,2,0,0,true)
local selected,visible,drawn={11},true,{}
Spring.GetSelectedUnits=function() return selected end
Spring.GetSpectatingState=function() return false,false end
Spring.GetMyAllyTeamID=function() return 1 end
Spring.IsUnitInLos=function() return visible end
Spring.IsUnitInView=function() return true end
gl={Color=function() end,DrawGroundCircle=function(x,y,z,r) drawn[#drawn+1]=r end}
gadgetHandler={IsSyncedCode=function() return false end}
gadget={}
dofile(path)
gadget:GameFrame(6)
gadget:DrawWorldPreUnit()
assert(#drawn==2 and drawn[1]==cfg.hijackRadius and drawn[2]==radius)
visible,drawn=false,{}
gadget:DrawWorldPreUnit()
assert(#drawn==1 and drawn[1]==cfg.hijackRadius, 'hidden Honeypot leaked through stale ring')
selected,drawn={},{}
gadget:GameFrame(12)
gadget:DrawWorldPreUnit()
assert(#drawn==0,'ring remained without EW selection')
print('PASS: Honeypot definitions, both menus, immunity, 3 x 128 ECMs, stable 1:1 and 2:1, movement, reload, LOS')
