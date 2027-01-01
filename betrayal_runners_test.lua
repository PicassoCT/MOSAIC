-- Lua 5.1+: exercise the real gadget through Spring call-ins.
local function world()
    local w={frame=0,units={},next=100,orders={},reveals=0,blocked=false}
    GG={GameConfig={espionage={raids={revealedGraphLifetimeFrames=9000}}}}
    Game={mapSizeX=10000,mapSizeZ=10000}
    CMD={STOP=0,MOVE=10,ATTACK=20,FIRE_STATE=45,MOVE_STATE=50,CLOAK=95,SELFD=65,LOAD_UNITS=75}
    UnitDefs={[1]={name='operative',humanName='Operative',speed=60,maxWeaponRange=0},
        [2]={name='safehouse',humanName='Safehouse',speed=0,maxWeaponRange=0},
        [3]={name='deaddropicon',speed=0,maxWeaponRange=0},
        [4]={name='turret',speed=0,maxWeaponRange=600},[5]={name='house',speed=0},
        [6]={name='charge',speed=0,maxWeaponRange=0}}
    UnitDefNames={deaddropicon={id=3},operativeasset={id=1}}
    local function list(predicate)
        local out={};for id,u in pairs(w.units) do if not u.dead and predicate(id,u) then out[#out+1]=id end end
        table.sort(out);return out
    end
    function w:add(id,def,team,x,z,builder)
        self.units[id]={def=def,team=team,x=x,y=0,z=z,hp=400,maxHP=750,rules={},cloak=false,experience=2}
        if self.g then self.g:UnitCreated(id,def,team,builder) end
        return id
    end
    function w:tick(frame) self.frame=frame;self.g:GameFrame(frame) end
    function w:kill(id,attacker)
        local u=self.units[id];local a=attacker and self.units[attacker]
        u.dead=true
        self.g:UnitDestroyed(id,u.def,u.team,attacker,a and a.def,a and a.team)
    end
    function w:hit(id,attacker,damage,direct)
        local u,a=self.units[id],self.units[attacker]
        a.target=direct and id or nil
        local amount=self.g:UnitPreDamaged(id,u.def,u.team,damage,false,1,nil,attacker,a.def,a.team)
        if self.absorb then amount=0 end
        u.hp=u.hp-amount
        self.g:UnitDamaged(id,u.def,u.team,amount,false,1,nil,attacker,a.def,a.team)
        if u.hp<=0 then self:kill(id,attacker) end
    end
    function w:runner()
        for id in pairs(GG.BetrayalRunners) do return id end
    end
    function w:drop()
        for id,u in pairs(self.units) do if not u.dead and u.rules.betrayal_drop==1 then return id end end
    end
    Spring={
        GetGaiaTeamID=function() return 0 end,GetGameFrame=function() return w.frame end,
        GetAllyTeamList=function() return {0,1,2,3} end,GetTeamList=function() return {0,1,2,3} end,
        AreTeamsAllied=function(a,b) return a==b end,
        ValidUnitID=function(id) return w.units[id]~=nil end,
        GetUnitIsDead=function(id) return not w.units[id] or w.units[id].dead end,
        GetUnitDefID=function(id) return w.units[id] and w.units[id].def end,
        GetUnitTeam=function(id) return w.units[id] and w.units[id].team end,
        GetUnitPosition=function(id) local u=w.units[id];if u then return u.x,u.y,u.z end end,
        GetUnitHealth=function(id) local u=w.units[id];if u then return u.hp,u.maxHP,0,0,u.built or 1 end end,
        GetUnitExperience=function(id) return w.units[id].experience end,
        GetUnitRotation=function() return 0,0,0 end,
        SetUnitRotation=function() end,
        GetUnitBuildFacing=function() return 0 end,
        GetUnitCollisionVolumeData=function(id) return 130,50,130,0,15,0 end,
        GetUnitTransporter=function(id) return w.units[id].transporter end,
        GetUnitCurrentCommand=function(id) local t=w.units[id].target;if t then return CMD.ATTACK,0,0,t end end,
        GetAllUnits=function() return list(function() return true end) end,
        GetTeamUnits=function(t) return list(function(id,u) return u.team==t end) end,
        GetUnitsInCylinder=function(x,z,r) return list(function(id,u) return (x-u.x)^2+(z-u.z)^2<=r*r end) end,
        GetGroundHeight=function(x,z) return w.ground and w.ground(x,z) or 0 end,
        TestMoveOrder=function(def,x,y,z) return not w.blocked and (not w.walkable or w.walkable(x,z)) end,
        SetUnitCloak=function(id,b) w.units[id].cloak=b end,
        SetUnitStealth=function(id,b) w.units[id].stealth=b end,
        SetUnitAlwaysVisible=function(id,b) w.units[id].visible=b end,
        SetUnitLosMask=function(id,a,b) w.units[id].losMask=b end,
        SetUnitLosState=function(id,a,b) w.units[id].los=b end,
        SetUnitRulesParam=function(id,key,v) w.units[id].rules[key]=v end,
        SetUnitTooltip=function(id,t) w.units[id].tooltip=t end,
        SetUnitHealth=function(id,t) w.units[id].hp=t.health end,
        SetUnitExperience=function(id,v) w.units[id].experience=v end,
        GiveOrderToUnit=function(id,c,p)
            local u=w.units[id]
            assert(w.g:AllowCommand(id,u.def,u.team,c,p),'internal escape order blocked')
            w.orders[id]={cmd=c,p=p}
        end,
        CreateUnit=function(def,x,y,z,f,team)
            if w.failCreate then return nil end
            if type(def)=='string' then def=UnitDefNames[def].id end
            w.next=w.next+1;w:add(w.next,def,team,x,z);return w.next
        end,
        DestroyUnit=function(id) w:kill(id) end,
    }
    VFS={Include=function(p) if p=='luarules/configs/operative_water.lua' or p=='luarules/configs/betrayal.lua' or p=='scripts/lib_unit_replacement.lua' then return dofile(p) end end}
    gadgetHandler={IsSyncedCode=function() return true end}
    function getOperativeTypeTable() return {[1]=true} end
    function getSafeHouseTypeTable() return {[2]=true} end
    function getHouseTypeTable() return {[5]=true} end
    function getInterrogateAbleTypeTable() return {[1]=true,[2]=true} end
    -- Load the production graph helpers, not another implementation of the graph.
    local f=assert(io.open('scripts/lib_mosaic.lua'));local source=f:read('*a');f:close()
    local start=assert(source:find('    function initalizeInheritanceManagement',1,true))
    local stop=assert(source:find('    function infectWanderlostNearby',start,true))
    assert(loadstring(source:sub(start,stop-1)))()
    start=assert(source:find('    function getChildrenOfUnit',stop,true))
    stop=assert(source:find('    function GetUnitDefRealRadius',start,true))
    assert(loadstring(source:sub(start,stop-1)))()
    gadget={};dofile('luarules/gadgets/game_treasonAndBetrayal.lua');w.g=gadget;gadget:Initialize()
    w:add(10,1,1,2000,2000)
    w:add(11,2,1,2200,2000,10)
    w:add(12,1,1,2300,2000,11)
    w:add(13,2,1,2500,2000,12)
    w:add(20,1,2,5000,2000)
    w:add(21,2,2,5200,2000,20)
    w:add(30,4,1,2000,2200)
    w:add(60,5,0,3400,3100)
    return w
end
local function eq(a,b,msg) assert(a==b,(msg or 'mismatch')..': '..tostring(a)..' ~= '..tostring(b)) end
local w=world()
w:hit(12,30,10,false);w:tick(15);eq(w:runner(),nil,'splash must not defect')
w:hit(12,30,50,true);w:tick(30)
local runner=assert(w:runner());local u=w.units[runner]
eq(u.team,2);eq(u.hp,340,'injuries preserved');eq(u.experience,2)
eq(u.visible,true);eq(u.los,15);eq(u.cloak,false)
assert(w.units[12].dead);assert(not getChildrenOfUnit(1,11)[12],'old identity stays in graph')
assert(not w.g:AllowUnitCloak(runner))
assert(not w.g:AllowCommand(runner,1,2,CMD.CLOAK,{1}))
assert(not w.g:AllowCommand(runner,1,2,CMD.MOVE,{1,0,1}))
assert(not w.g:AllowUnitTransport(44,4,2,runner))
assert(not w.g:AllowCommand(44,4,2,CMD.LOAD_UNITS,{runner}))
assert(not w.g:AllowUnitTransfer(runner))
assert((u.x-2300)^2+(u.z-2000)^2>=600^2-0.1,'one escape away from execution point')
eq(GG.BetrayalRunners[runner].escapeHouse,60,'escape must use a real nearby house')
local house=w.units[60]
assert((u.x-house.x)^2+(u.z-house.z)^2>130^2/2,'emerge outside the house collision volume')
for _,id in ipairs({10,11,13,20,21}) do
    local contact=w.units[id]
    assert((u.x-contact.x)^2+(u.z-contact.z)^2>=900^2,'clearance applies to contacts on both sides')
end
eq(GG.RevealedLocations,nil,'no intel before rendezvous')
-- A mobile operator can intercept the runner without exposing the safehouse.
w.units[20].x,w.units[20].z=u.x,u.z
w:tick(45);w:tick(90);eq(GG.RevealedLocations,nil,'debrief takes time')
w:tick(105);eq(w:runner(),nil);eq(u.rules.betrayal_delivered,1)
local loc=GG.RevealedLocations[1];assert(loc.revealedUnits[11].boolIsParent)
eq(loc.revealedUnits[13].boolIsParent,false);eq(loc.revealedUnits[10],nil,'no recursive graph reveal')
assert(not w.g:AllowUnitCloak(runner),'delivery must not restore cloak')
assert(w.g:AllowCommand(runner,1,2,CMD.MOVE,{1,0,1}),'delivered operative is usable')
w:kill(runner,30)
local fresh=w.units[assert(w:drop(),'delivered operative has a new employer')]
w.units[10].x,w.units[10].z=fresh.x,fresh.z;w:tick(120)
local new=GG.RevealedLocations[2]
assert(new.teamID==2 and new.revealedUnits[20] and not new.revealedUnits[11],'old dossier was recycled')

w=world();w:hit(12,30,50,true);w:tick(15);runner=assert(w:runner());w:kill(runner,30)
local drop=assert(w:drop());eq(GG.RevealedLocations,nil)
u=w.units[drop];assert((u.x-2300)^2+(u.z-2000)^2>=300^2,'backup must escape execution trap')
w.units[20].x,w.units[20].z=u.x,u.z;w:tick(30)
assert(w.units[drop].dead);assert(GG.RevealedLocations[1].revealedUnits[11])

w=world();w:hit(12,30,500,true);drop=assert(w:drop());eq(w:runner(),nil,'fatal hit cannot resurrect victim')
u=w.units[drop];w.units[10].x,w.units[10].z=u.x,u.z;w:tick(15)
eq(GG.RevealedLocations,nil,'former allies suppress package');assert(u.dead)

w=world();assert(not w.g:AllowCommand(12,1,1,CMD.SELFD,{}));w:tick(75)
eq(w:runner(),nil);w.g:AllowCommand(12,1,1,CMD.SELFD,{});w:tick(150)
eq(w:runner(),nil,'cancelled order must not defect');assert(not w.units[12].dead)
w.g:AllowCommand(12,1,1,CMD.SELFD,{});w:tick(300);assert(w:runner(),'Ctrl+D must trigger defection')

w=world();w.g:AllowCommand(11,2,1,CMD.SELFD,{});w:tick(150)
assert(w.units[11].dead);assert(w:drop(),'safehouse demolition must preserve connections')

w=world();w:kill(20);w:kill(21);w:hit(12,30,50,true);w:tick(15)
eq(w:runner(),nil);eq(w.units[12].rules.betrayal_pending,1)
w:add(25,1,2,5000,2000);w:tick(30);assert(w:runner(),'late recipient should permit escape')

w=world();w.blocked=true;w:hit(12,30,50,true);w:tick(15);runner=assert(w:runner())
eq(w.units[runner].x,2300,'no illegal teleport when every tested point blocked')
w:tick(930);assert(w:drop(),'stuck runner leaves recoverable evidence')

w=world();w.failCreate=true;w:hit(12,30,500,true)
assert(GG.RevealedLocations[1],'unit cap must not erase the evidence')

w=world();w:hit(12,30,500,true);drop=assert(w:drop());w:kill(13)
w:add(13,1,1,2600,2400) -- engine reused the dead child's ID
u=w.units[drop];w.units[20].x,w.units[20].z=u.x,u.z;w:tick(15)
eq(GG.RevealedLocations[1].revealedUnits[13],nil,'recycled IDs cannot fabricate contacts')
-- The containing civilian building can kill an attached safehouse indirectly.
w=world();w:add(40,5,0,2200,2000);GG.houseHasSafeHouseTable={[40]=11}
w:hit(40,30,100,true);w:kill(11)
drop=assert(w:drop(),'occupied-building execution loses its attacker in safehouse death')
u=w.units[drop];w.units[20].x,w.units[20].z=u.x,u.z;w:tick(15)
assert(GG.RevealedLocations[1].revealedUnits[10])
assert(GG.RevealedLocations[1].revealedUnits[12])

-- Destroyed rendezvous targets are replaced; a receiver has to remain for the debrief.
w=world();w:hit(12,30,50,true);w:tick(15);runner=assert(w:runner())
u=w.units[runner];local originalRecipient=u.rules.betrayal_recipient
w:kill(originalRecipient);w:tick(30)
assert(GG.BetrayalRunners[runner].recipient~=originalRecipient)
w.units[21].x,w.units[21].z=u.x,u.z
w:tick(45);w:tick(105);eq(u.rules.betrayal_delivered,1)

-- First surviving damage schedules the escape for the very next frame, and a
-- same-frame turret volley cannot execute the witness during that handoff.
w=world();w:tick(16);w:hit(12,30,50,true);w:hit(12,30,500,true)
eq(w.units[12].hp,350);eq(w.units[12].rules.betrayal_pending,1)
w:tick(17);runner=assert(w:runner(),'escape cannot wait for the 15-frame update')
eq(w.units[runner].hp,350)
w:hit(runner,30,500,true);assert(w.units[runner].dead,'handoff protection must not cover the chase')

w=world();w.absorb=true;w:hit(12,30,50,true);w:tick(15)
eq(w:runner(),nil,'fully absorbed damage cannot start an escape')
w.absorb=false;w:hit(12,30,50,true);w:tick(16);assert(w:runner())

-- No receiving team means one short handoff, not renewable invulnerability.
w=world();w:kill(20);w:kill(21);w:hit(12,30,50,true);w:tick(1)
w:hit(12,30,50,true);eq(w.units[12].hp,300)
w:hit(12,30,500,true);assert(w.units[12].dead);assert(w:drop())

local function escapedHouse(w)
    w:hit(12,30,50,true);w:tick(1)
    return GG.BetrayalRunners[assert(w:runner())].escapeHouse
end
-- Candidate ranking considers the new start and receiver together, including
-- a third team; it must not commit to the receiver nearest the desired distance
-- from the old execution site.
w=world();w:add(25,1,3,2300,4100)
eq(escapedHouse(w),60)
eq(GG.BetrayalRunners[w:runner()].recipient,20,'reconsider receiver from the chosen house')
w=world();w.units[20].x=9000;w.units[21].x=9200
eq(escapedHouse(w),60,'a longer-than-ideal run is still preferable to abandoning a safe escape')

-- A contact close to the only candidate excludes it regardless of allegiance,
-- cloak, completion or ability to receive secrets right now.
for _,team in ipairs({1,2,3}) do
    for _,def in ipairs({1,2}) do
        w=world();w:add(25,def,team,3400,3100);w.units[25].built=0.5;w.units[25].cloak=true
        eq(escapedHouse(w),nil,'unsafe house near a contact must be rejected')
    end
end
-- Occupied houses, weapon envelopes, unarmed charges and impassable/wet exits
-- are unsuitable. No acceptable house means no invented open-ground teleport.
w=world();GG.houseHasSafeHouseTable={[60]=21};eq(escapedHouse(w),nil)
for _,team in ipairs({1,2,3}) do
    w=world();w:add(31,4,team,3400,3100);eq(escapedHouse(w),nil)
    w=world();w:add(31,6,team,3400,3100);eq(escapedHouse(w),nil)
end
w=world();w:add(31,4,1,5400,3100);UnitDefs[4].maxWeaponRange=2200
eq(escapedHouse(w),nil,'weapons outside the old 1800 search still threaten the exit')
w=world();w.ground=function() return -10 end;eq(escapedHouse(w),nil)
w=world();w.units[60].built=0.5;eq(escapedHouse(w),nil)
w=world();w:kill(60);eq(escapedHouse(w),nil)
w=world();w.units[60].x=6500;eq(escapedHouse(w),nil,'building must be nearby')
w=world();w.walkable=function(x,z) return x>3400 end
eq(escapedHouse(w),60);assert(w.units[w:runner()].x>3400,'choose an unblocked exit')

print('PASS betrayal: execution, cancellation, escape, rendezvous, death, evidence, visibility, graph identity')

-- Every cause of death uses the same one-contact rule, including friendly fire.
local function onlyContact(loc)
    local id=next(loc.revealedUnits)
    assert(id and not next(loc.revealedUnits,id),'exactly one surviving contact')
    return id
end
for _,case in ipairs({'land','wade','water','air','passenger','friendly','enemy'}) do
    w=world()
    if case=='water' then w.ground=function(x,z) return x<2500 and -30 or 5 end end
    if case=='wade' then w.ground=function(x,z) return x<2500 and -5 or 5 end end
    if case=='air' then w.units[12].y=30 end
    if case=='passenger' then w.units[12].transporter=30 end
    w:kill(12,case=='enemy' and 20 or case=='friendly' and 30 or nil)
    drop=assert(w:drop(),'no drop for '..case)
    eq(w:runner(),nil,'death cannot resurrect a runner')
    u=w.units[drop]
    assert(u.visible and u.los==15 and u.rules.betrayal_drop_expires==5400)
    assert(not w.ground or w.ground(u.x,u.z)>=0)
    assert((u.x-2300)^2+(u.z-2000)^2>=900^2,'too near execution site')
    w.units[20].x,w.units[20].z=u.x,u.z;w:tick(15)
    local contact=onlyContact(GG.RevealedLocations[1])
    assert(contact==11 or contact==13)
end
w=world();w.ground=function() return -30 end;w:kill(12)
assert(not w:drop());onlyContact(GG.RevealedLocations[1])
w=world();w.units[12].built=.5;w:kill(12);assert(not w:drop(),'cancelled construction')
w=world();GG.UnitReplacement={oldID=12};w:kill(12);GG.UnitReplacement=nil;assert(not w:drop(),'ownership swap')
w=world();w:kill(12)
u=w.units[assert(w:drop())];w:kill(11)
w.units[20].x,w.units[20].z=u.x,u.z;w:tick(15)
eq(onlyContact(GG.RevealedLocations[1]),13,'surviving child must still count')
-- Pre-position an executioner and collectors at the first candidate site.
w=world();w:tick(7);w:kill(12);local bait=w.units[w:drop()]
w=world();w:add(40,1,1,bait.x,bait.z);w:add(41,1,2,bait.x,bait.z)
w.units[10].x=2300;w:tick(7);w:kill(12,10)
local first=assert(w:drop());local a=w.units[first]
for _,id in ipairs({10,20,40,41}) do
    local q=w.units[id];assert((a.x-q.x)^2+(a.z-q.z)^2>=600^2,'instant collector '..id)
end
w:tick(15);assert(not a.dead and not GG.RevealedLocations)
w.units[20].x,w.units[20].z=a.x+130,a.z
w:tick(90);w:kill(20,10)
local second=w.next;local b=w.units[second]
assert(second~=first and b.rules.betrayal_drop==1 and not a.dead)
assert((a.x-b.x)^2+(a.z-b.z)^2>=300^2,'overlapping caches')
eq(a.rules.betrayal_drop_expires,5407);eq(b.rules.betrayal_drop_expires,5490)
w:tick(5406);assert(not a.dead and not b.dead)
w:tick(5407);assert(a.dead and not b.dead,'off-tick expiry')
w.units[10].x,w.units[10].z=b.x,b.z
w:tick(5490);assert(b.dead and not GG.RevealedLocations,'pickup after expiry')
print('PASS: independent public caches, remote placement, one contact, expiry before pickup')
